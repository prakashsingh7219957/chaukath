"""Deterministic room dimension math, fit validation, paint calculator & prompt guardrails.

Prevents AI hallucinations in:
1. Diffusion prompts (strips accidental 'do not / no X / without X' leakage from positive prompts).
2. Cost breakdowns (forces total_min/total_max to match line-item sums).
3. Product recommendations (validates sofa/carpet/furniture dimensions against room L×W×H).
4. Paint & material quantities (computes real buckets/litres needed from paintable wall sqft).
"""

from __future__ import annotations

import math
import re
from typing import Any

CM_PER_FT = 30.48

# Matches phrases like "do not add windows", "don't change walls", "no plants", "without a rug"
_NEGATION_CLAUSE_RE = re.compile(
    r"\b(?:do\s+not|don't|never|avoid|without|no)\s+[^,.;]+",
    re.IGNORECASE,
)

# Common dimension text patterns e.g. "210 x 90 x 85 cm", "180cm x 120cm", "6x9 ft"
_DIM_CM_RE = re.compile(
    r"(\d+(?:\.\d+)?)\s*[x×]\s*(\d+(?:\.\d+)?)(?:\s*[x×]\s*(\d+(?:\.\d+)?))?\s*(cm|mm|m|ft|in)",
    re.IGNORECASE,
)


def sanitize_diffusion_prompts(
    design_prompt: str,
    negative_prompt: str = "",
    preserve_structure: bool = True,
) -> tuple[str, str]:
    """Ensure positive prompt contains zero negation phrases; move them cleanly to negative_prompt."""
    pos = (design_prompt or "").strip()
    extracted_negatives: list[str] = []

    def _capture(match: re.Match[str]) -> str:
        raw = match.group(0).strip()
        stripped = re.sub(
            r"^(?:do\s+not|don't|never|avoid|without|no)\s+",
            "",
            raw,
            flags=re.IGNORECASE,
        ).strip()
        # Strip action verbs like "add", "change", "put", "include" to leave pure noun phrase
        cleaned = re.sub(
            r"^(?:add|adding|change|changing|put|putting|include|including|have|having|create|creating|modify|modifying)\s+",
            "",
            stripped,
            flags=re.IGNORECASE,
        ).strip()
        if cleaned and len(cleaned) <= 60:
            extracted_negatives.append(cleaned)
        return ""

    pos = _NEGATION_CLAUSE_RE.sub(_capture, pos)
    pos = re.sub(r"\s*,\s*,+", ", ", pos)
    pos = re.sub(r"\s{2,}", " ", pos).strip(" ,.;")

    neg_parts: list[str] = []
    seen: set[str] = set()

    def _add_neg(term: str) -> None:
        t = term.strip(" ,.;")
        low = t.lower()
        if t and low not in seen:
            seen.add(low)
            neg_parts.append(t)

    for part in (negative_prompt or "").split(","):
        _add_neg(part)
    for part in extracted_negatives:
        _add_neg(part)
    if preserve_structure:
        for base in (
            "different room",
            "changed camera angle",
            "changed walls",
            "new windows",
            "extra doors",
            "altered ceiling height",
        ):
            _add_neg(base)

    return pos, ", ".join(neg_parts)


def compute_room_areas(room_context: dict[str, Any] | None) -> dict[str, Any]:
    """Compute floor area and paintable wall area using real door/window counts when provided."""
    ctx = dict(room_context or {})
    length_ft = _to_pos_float(ctx.get("length_ft"))
    width_ft = _to_pos_float(ctx.get("width_ft"))
    height_ft = _to_pos_float(ctx.get("height_ft")) or (9.5 if length_ft and width_ft else None)

    if length_ft and width_ft:
        ctx["floor_area_sqft"] = round(length_ft * width_ft, 1)
        if height_ft:
            gross_wall = 2.0 * (length_ft + width_ft) * height_ft
            ctx["gross_wall_area_sqft"] = round(gross_wall, 1)
            door_count = _to_nonneg_int(ctx.get("door_count"))
            window_count = _to_nonneg_int(ctx.get("window_count"))
            custom_deduction = _to_pos_float(ctx.get("opening_deduction_sqft"))
            walls = ctx.get("walls")
            scan_opening_area = 0.0
            has_scan_openings = False
            if isinstance(walls, list) and walls:
                confirmed_walls = 0
                for wall in walls:
                    if not isinstance(wall, dict):
                        continue
                    if wall.get("confirmed"):
                        confirmed_walls += 1
                    for op in wall.get("openings") or []:
                        if not isinstance(op, dict):
                            continue
                        ow = _to_pos_float(op.get("width_ft"))
                        oh = _to_pos_float(op.get("height_ft"))
                        if ow and oh:
                            has_scan_openings = True
                            scan_opening_area += ow * oh
                ctx["confirmed_wall_count"] = confirmed_walls
                ctx["total_wall_count"] = len(walls)

            if has_scan_openings:
                deduction = min(gross_wall * 0.65, scan_opening_area)
                ctx["opening_deduction_sqft"] = round(deduction, 1)
                ctx["opening_deduction_mode"] = "from_scan_openings"
                ctx["paintable_wall_sqft"] = round(max(0.0, gross_wall - deduction), 1)
            elif custom_deduction is not None:
                deduction = min(gross_wall * 0.65, custom_deduction)
                ctx["opening_deduction_sqft"] = round(deduction, 1)
                ctx["opening_deduction_mode"] = "custom_sqft"
                ctx["paintable_wall_sqft"] = round(max(0.0, gross_wall - deduction), 1)
            elif door_count is not None or window_count is not None:
                # Standard door ~3×7 ft (21 sqft), standard window ~4×4 ft (16 sqft)
                d_cnt = door_count or 0
                w_cnt = window_count or 0
                deduction = min(gross_wall * 0.65, (d_cnt * 21.0) + (w_cnt * 16.0))
                ctx["door_count"] = d_cnt
                ctx["window_count"] = w_cnt
                ctx["opening_deduction_sqft"] = round(deduction, 1)
                ctx["opening_deduction_mode"] = "from_counts"
                ctx["paintable_wall_sqft"] = round(max(0.0, gross_wall - deduction), 1)
            else:
                ctx["opening_deduction_sqft"] = round(gross_wall * 0.15, 1)
                ctx["opening_deduction_mode"] = "estimated_15pct"
                ctx["paintable_wall_sqft"] = round(gross_wall * 0.85, 1)
            ctx["height_ft_assumed"] = _to_pos_float(ctx.get("height_ft")) is None
    return ctx


def _to_nonneg_int(val: Any) -> int | None:
    if val is None or val == "":
        return None
    try:
        iv = int(val)
        return iv if iv >= 0 else None
    except (TypeError, ValueError):
        return None


def merge_room_context(
    existing: dict[str, Any] | None,
    incoming: dict[str, Any] | None,
) -> dict[str, Any]:
    """Persist known room dimensions & fixed elements across turns without overwriting with nulls."""
    merged: dict[str, Any] = dict(existing or {})
    inc = incoming or {}
    if not isinstance(inc, dict):
        return compute_room_areas(merged)

    scalar_fields = (
        "room_type",
        "length_ft",
        "width_ft",
        "height_ft",
        "door_count",
        "window_count",
        "opening_deduction_sqft",
        "dimensions_confidence",
        "dimensions_source",
        "scan_sensor",
        "wall_finish",
        "floor_material",
        "lighting",
        "style_summary",
    )
    for field in scalar_fields:
        val = inc.get(field)
        if val is None or val == "":
            continue
        # Never overwrite user-confirmed dimensions with a lower-confidence AI estimate
        if (
            field in ("length_ft", "width_ft", "height_ft")
            and merged.get("dimensions_source") == "user_provided"
            and inc.get("dimensions_source") != "user_provided"
        ):
            continue
        merged[field] = val

    if isinstance(inc.get("walls"), list) and inc["walls"]:
        merged["walls"] = inc["walls"]
    if isinstance(inc.get("placed_furniture"), list):
        merged["placed_furniture"] = inc["placed_furniture"]

    list_fields = ("fixed_elements", "existing_items", "locked_elements", "style_preferences")
    for field in list_fields:
        raw_new = inc.get(field)
        if isinstance(raw_new, list) and raw_new:
            combined: list[str] = []
            seen: set[str] = set()
            for item in [*(merged.get(field) or []), *raw_new]:
                s = str(item).strip()
                if s and s.lower() not in seen:
                    seen.add(s.lower())
                    combined.append(s)
            merged[field] = combined[:20]

    return compute_room_areas(merged)


def _to_pos_float(val: Any) -> float | None:
    try:
        f = float(val)
        return f if f > 0 else None
    except (TypeError, ValueError):
        return None


def extract_product_dims_cm(product: dict[str, Any]) -> tuple[float | None, float | None, float | None]:
    """Return (width_cm, depth_cm, height_cm) from structured cols or parsed dimensions string."""
    w = _to_pos_float(product.get("width_cm"))
    d = _to_pos_float(product.get("depth_cm"))
    h = _to_pos_float(product.get("height_cm"))
    if w or d or h:
        return w, d, h

    text = str(product.get("dimensions") or "")
    m = _DIM_CM_RE.search(text)
    if not m:
        return None, None, None
    unit = m.group(4).lower()
    scale = {
        "cm": 1.0,
        "mm": 0.1,
        "m": 100.0,
        "ft": 30.48,
        "in": 2.54,
    }[unit]
    w = float(m.group(1)) * scale
    d = float(m.group(2)) * scale
    h = float(m.group(3)) * scale if m.group(3) else None
    return round(w, 1), round(d, 1), round(h, 1) if h else None


def evaluate_product_fit(
    product: dict[str, Any],
    room_context: dict[str, Any] | None,
) -> dict[str, Any]:
    """Check whether a product physically fits known room dimensions and compute paint quantity."""
    ctx = compute_room_areas(room_context)
    length_ft = _to_pos_float(ctx.get("length_ft"))
    width_ft = _to_pos_float(ctx.get("width_ft"))
    height_ft = _to_pos_float(ctx.get("height_ft"))
    paintable_sqft = _to_pos_float(ctx.get("paintable_wall_sqft"))

    category = str(product.get("category") or "").lower()
    fit: dict[str, Any] = {
        "status": "unknown",  # fits | tight | oversized | quantity_computed | unknown
        "note": None,
        "recommended_qty": None,
    }

    # Paint / coating coverage calculation (2 coats standard)
    coverage = _to_pos_float(product.get("coverage_sqft"))
    if coverage and ("paint" in category or "coat" in category or "primer" in category):
        if paintable_sqft:
            # 2 coats standard; coverage_sqft is per-coat coverage per pack
            total_coverage_needed = paintable_sqft * 2.0
            packs = max(1, math.ceil(total_coverage_needed / coverage))
            est_cost = round(packs * float(product.get("price") or 0), 2)
            fit["status"] = "quantity_computed"
            fit["recommended_qty"] = packs
            fit["note"] = (
                f"~{packs} {product.get('unit_label', 'unit')}(s) for 2 coats "
                f"(~{round(paintable_sqft)} sqft wall area, est. ₹{int(est_cost):,})"
            )
            return fit
        fit["note"] = f"Covers ~{int(coverage)} sqft/coat per {product.get('unit_label', 'unit')}"
        return fit

    if not (length_ft and width_ft):
        w, d, h = extract_product_dims_cm(product)
        if w and d:
            fit["note"] = f"Product size: {round(w/CM_PER_FT, 1)}×{round(d/CM_PER_FT, 1)} ft — share room L×W to verify fit"
        return fit

    room_max_ft = max(length_ft, width_ft)
    room_min_ft = min(length_ft, width_ft)
    w_cm, d_cm, h_cm = extract_product_dims_cm(product)
    if not (w_cm and d_cm):
        return fit

    pw_ft = max(w_cm, d_cm) / CM_PER_FT
    pd_ft = min(w_cm, d_cm) / CM_PER_FT

    if height_ft and h_cm and (h_cm / CM_PER_FT) > (height_ft - 0.3):
        fit["status"] = "oversized"
        fit["note"] = (
            f"Too tall ({round(h_cm/CM_PER_FT, 1)} ft) for ~{height_ft} ft ceiling"
        )
        return fit

    if "carpet" in category or "rug" in category:
        # Rug should leave walking clearance (~1 ft perimeter ideally)
        if pw_ft > room_max_ft or pd_ft > room_min_ft:
            fit["status"] = "oversized"
            fit["note"] = (
                f"Rug ({round(pw_ft, 1)}×{round(pd_ft, 1)} ft) exceeds "
                f"room ({room_max_ft}×{room_min_ft} ft)"
            )
        elif pw_ft > room_max_ft - 1.0 or pd_ft > room_min_ft - 1.0:
            fit["status"] = "tight"
            fit["note"] = (
                f"Snug rug fit ({round(pw_ft, 1)}×{round(pd_ft, 1)} ft) in "
                f"{room_max_ft}×{room_min_ft} ft room"
            )
        else:
            fit["status"] = "fits"
            fit["note"] = (
                f"Fits {room_max_ft}×{room_min_ft} ft room with clean border clearance"
            )
        return fit

    # Furniture / general floor-standing items
    if pw_ft > room_max_ft * 0.9 or pd_ft > room_min_ft * 0.85:
        fit["status"] = "oversized"
        fit["note"] = (
            f"Large ({round(pw_ft, 1)}×{round(pd_ft, 1)} ft) for "
            f"{room_max_ft}×{room_min_ft} ft room — tight walkway"
        )
    elif pw_ft > room_max_ft * 0.72:
        fit["status"] = "tight"
        fit["note"] = (
            f"Fits tightly ({round(pw_ft, 1)} ft wide vs {room_max_ft} ft wall)"
        )
    else:
        fit["status"] = "fits"
        fit["note"] = (
            f"Fits well ({round(pw_ft, 1)}×{round(pd_ft, 1)} ft in "
            f"{room_max_ft}×{room_min_ft} ft room)"
        )
    return fit


def validate_cost_breakdown(breakdown: dict[str, Any] | None) -> dict[str, Any] | None:
    """Recompute totals strictly from line items so AI can never hallucinate mismatched sums."""
    if not isinstance(breakdown, dict):
        return None
    raw_items = breakdown.get("items")
    if not isinstance(raw_items, list) or not raw_items:
        return None

    clean_items: list[dict[str, Any]] = []
    total_min = 0.0
    total_max = 0.0
    for item in raw_items:
        if not isinstance(item, dict):
            continue
        amin = max(0.0, float(item.get("amount_min") or 0))
        amax = max(amin, float(item.get("amount_max") or amin))
        clean_items.append(
            {
                "category": str(item.get("category") or "Item").strip(),
                "description": str(item.get("description") or "").strip(),
                "amount_min": round(amin),
                "amount_max": round(amax),
            }
        )
        total_min += amin
        total_max += amax

    if not clean_items:
        return None

    return {
        "title": str(breakdown.get("title") or "Estimated Budget").strip(),
        "total_min": round(total_min),
        "total_max": round(total_max),
        "items": clean_items,
        "disclaimer": str(
            breakdown.get("disclaimer")
            or "Indicative INR estimate summed from items above. Confirm final quotes with sellers & pros."
        ).strip(),
    }


def extract_user_dimensions(text: str) -> dict[str, Any]:
    """Deterministically parse explicit room dimensions & ceiling height typed by user."""
    if not text:
        return {}
    out: dict[str, Any] = {}
    m = re.search(
        r"\b(\d+(?:\.\d+)?)\s*(?:ft|feet|')?\s*(?:x|×|by)\s*(\d+(?:\.\d+)?)(?:\s*(?:ft|feet|')?\s*(?:x|×|by)\s*(\d+(?:\.\d+)?))?\s*(ft|feet|'|m|meters|cm)\b",
        text,
        re.IGNORECASE,
    )
    if m:
        unit = m.group(4).lower()
        factor = 1.0
        if unit in ("m", "meters"):
            factor = 3.28084
        elif unit == "cm":
            factor = 1.0 / CM_PER_FT
        a = round(float(m.group(1)) * factor, 1)
        b = round(float(m.group(2)) * factor, 1)
        c = round(float(m.group(3)) * factor, 1) if m.group(3) else None
        if 3 <= a <= 80 and 3 <= b <= 80:
            out["length_ft"] = max(a, b)
            out["width_ft"] = min(a, b)
            out["dimensions_source"] = "user_provided"
            out["dimensions_confidence"] = "high"
            if c and 6 <= c <= 20:
                out["height_ft"] = c

    if "height_ft" not in out:
        hm = re.search(
            r"(?:ceiling(?:\s+height)?\s*(?:is|of|:)?\s*(\d+(?:\.\d+)?)\s*(ft|feet|'|m|meters)?|(\d+(?:\.\d+)?)\s*(ft|feet|'|m|meters)\s*(?:tall\s+)?ceiling)",
            text,
            re.IGNORECASE,
        )
        if hm:
            val_raw = hm.group(1) or hm.group(3)
            unit_raw = (hm.group(2) or hm.group(4) or "ft").lower()
            factor = 3.28084 if unit_raw in ("m", "meters") else 1.0
            h_ft = round(float(val_raw) * factor, 1)
            if 6 <= h_ft <= 20:
                out["height_ft"] = h_ft
    return out
