"""Native AWS Bedrock Converse tool definitions & thin single-purpose skills.

Replaces fragile keyword regexes and overloaded monolithic JSON prompts with
native `toolConfig` function calling supported by Qwen3, Claude Sonnet 4.6,
and Claude Opus 4.6.
"""

from __future__ import annotations

from typing import Any

from app.services.room_math import (
    evaluate_product_fit,
    sanitize_diffusion_prompts,
    validate_cost_breakdown,
)

CHAUKATH_TOOL_CONFIG: dict[str, Any] = {
    "tools": [
        {
            "toolSpec": {
                "name": "generate_room_design",
                "description": (
                    "Generate or edit an interior room mockup image based on the user's "
                    "uploaded room photo. Call this tool whenever the user wants to visualize, "
                    "preview, refresh, change, swap, add, remove, or improve anything in their "
                    "room photo (including follow-up adjustments or after providing dimensions "
                    "for a previously requested visual change). Do NOT call if no room photo "
                    "exists in the conversation."
                ),
                "inputSchema": {
                    "json": {
                        "type": "object",
                        "properties": {
                            "edit_instruction": {
                                "type": "string",
                                "description": (
                                    "Clear positive description of ONLY what the updated room "
                                    "should look like, honoring real lighting, scale, and layout."
                                ),
                            },
                            "mode": {
                                "type": "string",
                                "enum": ["redesign", "replace"],
                                "description": (
                                    "Use 'replace' ONLY when swapping ONE specific named object "
                                    "so every other pixel stays identical; use 'redesign' when "
                                    "replacing multiple items (e.g. desk + chair + cabinet) or "
                                    "redesigning an entire corner."
                                ),
                            },
                            "change_scope": {
                                "type": "string",
                                "enum": ["furniture_replacement", "light_refresh", "full_remodel"],
                                "description": (
                                    "Use 'furniture_replacement' (DEFAULT when upgrading, "
                                    "swapping, or resizing furniture!) so the renderer breaks "
                                    "free of old furniture outlines and draws brand-new pieces. "
                                    "Use 'light_refresh' ONLY for decluttering/recoloring without "
                                    "changing furniture shapes. Use 'full_remodel' when changing "
                                    "walls, paint, and flooring together."
                                ),
                            },
                            "target_object": {
                                "type": "string",
                                "description": (
                                    "Short noun phrase for the exact existing object to replace "
                                    "when mode is 'replace' (otherwise empty string)."
                                ),
                            },
                            "preserve_structure": {
                                "type": "boolean",
                                "description": (
                                    "True unless the user explicitly wants to change walls, "
                                    "windows, doors, wall paint, or flooring."
                                ),
                            },
                        },
                        "required": ["edit_instruction", "mode", "change_scope", "preserve_structure"],
                    }
                },
            }
        },
        {
            "toolSpec": {
                "name": "search_catalog",
                "description": (
                    "Search real verified products currently listed in Chaukath's PostgreSQL "
                    "marketplace, automatically checking physical fit against the room size. "
                    "Always call this before recommending or promising product options."
                ),
                "inputSchema": {
                    "json": {
                        "type": "object",
                        "properties": {
                            "category": {
                                "type": "string",
                                "description": "Product category (e.g. Furniture, Carpets, Paints, Lighting, Décor, Materials, or empty for all).",
                            },
                            "query": {
                                "type": "string",
                                "description": "Optional search keyword such as sofa, study table, pooja, rug, matte paint.",
                            },
                        },
                    }
                },
            }
        },
        {
            "toolSpec": {
                "name": "find_professionals",
                "description": (
                    "Search real verified interior designers, carpenters, electricians, "
                    "painters, plumbers, or contractors in Chaukath's database."
                ),
                "inputSchema": {
                    "json": {
                        "type": "object",
                        "properties": {
                            "category": {
                                "type": "string",
                                "description": "Optional specialization category.",
                            },
                            "city": {
                                "type": "string",
                                "description": "Optional city filter.",
                            },
                        },
                    }
                },
            }
        },
        {
            "toolSpec": {
                "name": "save_room_details",
                "description": (
                    "Save or update known room type, dimensions (in feet), finishes, or "
                    "elements that must stay unchanged. Call when the user shares measurements "
                    "(convert metres to feet: 1m = 3.28084ft) or you observe new fixed elements."
                ),
                "inputSchema": {
                    "json": {
                        "type": "object",
                        "properties": {
                            "room_type": {"type": "string"},
                            "length_ft": {"type": "number"},
                            "width_ft": {"type": "number"},
                            "height_ft": {"type": "number"},
                            "wall_finish": {"type": "string"},
                            "floor_material": {"type": "string"},
                            "lighting": {"type": "string"},
                            "locked_elements": {
                                "type": "array",
                                "items": {"type": "string"},
                            },
                        },
                    }
                },
            }
        },
        {
            "toolSpec": {
                "name": "estimate_budget",
                "description": (
                    "Emit an indicative INR (₹) cost breakdown card when the user asks "
                    "for budget, pricing, or renovation cost estimates."
                ),
                "inputSchema": {
                    "json": {
                        "type": "object",
                        "properties": {
                            "title": {"type": "string"},
                            "total_min": {"type": "number"},
                            "total_max": {"type": "number"},
                            "items": {
                                "type": "array",
                                "items": {
                                    "type": "object",
                                    "properties": {
                                        "category": {"type": "string"},
                                        "description": {"type": "string"},
                                        "amount_min": {"type": "number"},
                                        "amount_max": {"type": "number"},
                                    },
                                    "required": [
                                        "category",
                                        "description",
                                        "amount_min",
                                        "amount_max",
                                    ],
                                },
                            },
                        },
                        "required": ["title", "items"],
                    }
                },
            }
        },
    ]
}


def build_visual_render_params(
    tool_input: dict[str, Any],
    room_context: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Thin Visual Edit Skill: turn high-level intent into clean Stability params."""
    raw_prompt = str(tool_input.get("edit_instruction") or "").strip()
    mode = str(tool_input.get("mode") or "redesign").strip().lower()
    if mode not in ("replace", "redesign"):
        mode = "redesign"
    change_scope = str(tool_input.get("change_scope") or "furniture_replacement").strip().lower()
    if change_scope not in ("furniture_replacement", "light_refresh", "full_remodel"):
        change_scope = "furniture_replacement"
    target_object = str(tool_input.get("target_object") or "").strip()
    preserve_structure = bool(tool_input.get("preserve_structure", True))

    # Ground scale subtly if room dimensions are known
    ctx = room_context or {}
    if ctx.get("length_ft") and ctx.get("width_ft"):
        scale_hint = (
            f"scaled realistically for a {ctx['length_ft']}x{ctx['width_ft']} ft room"
        )
        if scale_hint not in raw_prompt.lower():
            raw_prompt = f"{raw_prompt}, {scale_hint}"

    # Sweet-spot calibrated visually on real room photos:
    # - 0.84 locks old furniture silhouettes (only repaints/beautifies old items).
    # - 0.56 hallucinates (turns pooja unit into desk & tiles into carpet).
    # - 0.67 preserves walls/tiles/poster/zone while allowing brand-new furniture shapes.
    if change_scope == "full_remodel":
        control_strength = 0.50
    elif change_scope == "furniture_replacement":
        control_strength = 0.67
    else:
        control_strength = 0.74

    if change_scope == "furniture_replacement" and "brand-new" not in raw_prompt.lower():
        raw_prompt = (
            f"realistic interior photograph showing brand-new replacement furniture: {raw_prompt}, "
            "keeping the exact same white wall corner, floor tiles, and bright even indoor white ceiling LED lighting"
        )

    # Keep untouched elements explicit via negative prompt only (never pollute positive)
    neg_parts: list[str] = []
    if preserve_structure:
        neg_parts.append(
            "new windows, changed room layout, altered camera angle, different flooring, "
            "unrequested potted plants, warm yellow editorial filter, dim moody lighting, "
            "cartoon, 3d render, watermark, text"
        )
    if change_scope == "furniture_replacement":
        neg_parts.append(
            "keeping old furniture unchanged, tablecloth covering desk, flimsy folding metal legs, "
            "plastic chair, cluttered cables, water bottle on top of cabinet"
        )
    locked = ctx.get("locked_elements") or []
    if isinstance(locked, list) and locked:
        neg_parts.append("removed " + ", removed ".join(str(x) for x in locked[:4]))

    design_prompt, negative_prompt = sanitize_diffusion_prompts(
        raw_prompt,
        ", ".join(neg_parts),
        preserve_structure=preserve_structure,
    )
    return {
        "should_generate_designs": True,
        "preserve_structure": preserve_structure,
        "change_scope": change_scope,
        "design_prompt": design_prompt,
        "image_edit_mode": mode,
        "search_prompt": target_object if mode == "replace" else "",
        "negative_prompt": negative_prompt,
        "control_strength": control_strength,
    }


def run_search_catalog(
    tool_input: dict[str, Any],
    catalog_products: list[dict[str, Any]],
    room_context: dict[str, Any] | None,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Thin Catalog & Fit Skill: honest PostgreSQL filter with room-fit checks."""
    cat = str(tool_input.get("category") or "").strip().lower()
    q = str(tool_input.get("query") or "").strip().lower()

    if not catalog_products:
        return (
            {
                "count": 0,
                "products": [],
                "honest_note": (
                    "The Chaukath marketplace currently has 0 verified seller listings "
                    "in this pilot database. Tell the user honestly — do NOT promise to "
                    "show product options or invent seller/product names."
                ),
            },
            [],
        )

    matched: list[dict[str, Any]] = []
    skipped: list[str] = []
    for p in catalog_products:
        p_cat = str(p.get("category") or "").lower()
        hay = f"{p.get('name','')} {p.get('description','')} {p.get('category','')} {p.get('brand','')}".lower()
        if cat and cat not in p_cat and p_cat not in cat:
            continue
        if q and not any(tok in hay for tok in q.split() if len(tok) >= 2):
            continue
        fit = evaluate_product_fit(p, room_context)
        if fit["status"] == "oversized":
            skipped.append(f"{p.get('name')} ({fit['note']})")
            continue
        enriched = dict(p)
        enriched["fit_check"] = fit
        matched.append(enriched)

    summary_rows = [
        {
            "id": p["id"],
            "name": p["name"],
            "category": p["category"],
            "price_inr": p["price"],
            "dimensions": p.get("dimensions"),
            "fit": p.get("fit_check", {}).get("note"),
        }
        for p in matched[:6]
    ]
    return (
        {
            "count": len(matched),
            "products": summary_rows,
            "skipped_oversized": skipped,
            "honest_note": (
                ""
                if matched
                else "0 matching verified listings found right now — inform the user honestly."
            ),
        },
        matched[:6],
    )


def run_find_professionals(
    tool_input: dict[str, Any],
    catalog_professionals: list[dict[str, Any]],
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Thin Professionals Skill: honest DB lookup."""
    cat = str(tool_input.get("category") or "").strip().lower()
    city = str(tool_input.get("city") or "").strip().lower()

    if not catalog_professionals:
        return (
            {
                "count": 0,
                "professionals": [],
                "honest_note": "No verified professionals are onboarded in this pilot database yet.",
            },
            [],
        )

    matched = [
        pro
        for pro in catalog_professionals
        if (not cat or cat in str(pro.get("category", "")).lower())
        and (not city or city in str(pro.get("service_location", "")).lower())
    ]
    return (
        {
            "count": len(matched),
            "professionals": [
                {
                    "id": p["id"],
                    "name": p["full_name"],
                    "category": p["category"],
                    "city": p["service_location"],
                }
                for p in matched[:5]
            ],
        },
        matched[:5],
    )


def run_estimate_budget(tool_input: dict[str, Any]) -> dict[str, Any] | None:
    return validate_cost_breakdown(tool_input)
