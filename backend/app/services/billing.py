"""Per-model credit wallets, subscriptions, 20% markup math & performance taxonomy.

PRODUCT RULES:
- Never expose real underlying model names (Qwen, Sonnet, Opus, Stability, Bedrock)
  in Flutter or public API payloads.
- Taxonomy communicates PERFORMANCE & OUTPUT QUALITY:
    * `standard` -> Core  (Good output · Fast · 500 free credits on signup)
    * `pro`      -> Pro   (Better output · High Accuracy · dedicated Pro wallet)
    * `apex`     -> Max   (Best output · Peak Intelligence · dedicated Max wallet)
- Model-wise subscriptions:
    * Every model has its own balance row in `model_credit_wallets`.
    * `Core` starts with 500 free credits. `Pro` & `Max` start at 0 until purchased.
    * When a user's `Core` credits finish, they can recharge `Core`, `Pro`, or `Max`.
    * `BEDROCK_MARKUP_MULTIPLIER = 1.20` -> ₹2,000 Bedrock cost = ₹2,400 charged to user.
"""

from __future__ import annotations

from decimal import Decimal
import math
from typing import Any

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models import CreditTransaction, ModelCreditWallet, Subscription, User

# --- Non-vendor performance taxonomy (backend-only model mapping lives in config.py) ---
MODEL_TAXONOMY: list[dict[str, Any]] = [
    {
        "key": "standard",
        "name": "Core",
        "tier_label": "Good Output",
        "badge": "Fast · Free Trial",
        "description": (
            "Fast, reliable everyday planning, room ideas & INR estimates. "
            "Includes 500 free starter credits."
        ),
        "credits_per_message": 1,
        "free_starter_credits": 500,
        "free_credit_eligible": True,
        "performance_score": 3,
        "speed_label": "Fastest",
        "reasoning_label": "Good",
        "vision_label": "Standard",
        "min_pack_inr": 100,
        "is_default": True,
    },
    {
        "key": "pro",
        "name": "Pro",
        "tier_label": "Better Output",
        "badge": "High Accuracy",
        "description": (
            "Sharper design judgment, tighter room math, cleaner quotes & stronger "
            "photo understanding. Higher output quality."
        ),
        "credits_per_message": 5,
        "free_starter_credits": 0,
        "free_credit_eligible": False,
        "performance_score": 4,
        "speed_label": "Fast",
        "reasoning_label": "Strong",
        "vision_label": "Sharp HD",
        "min_pack_inr": 200,
        "is_default": False,
    },
    {
        "key": "apex",
        "name": "Max",
        "tier_label": "Best Output",
        "badge": "Peak Quality",
        "description": (
            "Our highest-end intelligence for complex full-home layouts, luxury styling, "
            "multi-room trade-offs & precision planning."
        ),
        "credits_per_message": 12,
        "free_starter_credits": 0,
        "free_credit_eligible": False,
        "performance_score": 5,
        "speed_label": "Thorough",
        "reasoning_label": "Best",
        "vision_label": "Ultra HD",
        "min_pack_inr": 500,
        "is_default": False,
    },
]

_KEY_ALIASES = {
    "standard": "standard",
    "core": "standard",
    "advanced": "pro",
    "pro": "pro",
    "creative": "apex",
    "apex": "apex",
    "max": "apex",
}

_TAXONOMY_BY_KEY: dict[str, dict[str, Any]] = {m["key"]: m for m in MODEL_TAXONOMY}

# --- Model-wise Credit Packs (every pack = ₹1.00 / credit, 1.20x markup over Bedrock) ---
MODEL_PLANS: dict[str, list[dict[str, Any]]] = {
    "standard": [
        {
            "plan_key": "core_100",
            "model_tier_key": "standard",
            "name": "Core 100",
            "amount_inr": 100,
            "credits": 100,
            "tagline": "Quick recharge for everyday design chats",
            "badge": "Starts at ₹100",
            "is_popular": False,
        },
        {
            "plan_key": "core_500",
            "model_tier_key": "standard",
            "name": "Core 500",
            "amount_inr": 500,
            "credits": 500,
            "tagline": "Full room planning & product discovery",
            "badge": "Popular",
            "is_popular": True,
        },
        {
            "plan_key": "core_1000",
            "model_tier_key": "standard",
            "name": "Core 1,000",
            "amount_inr": 1000,
            "credits": 1000,
            "tagline": "Entire home planning & ongoing edits",
            "badge": "Best Value",
            "is_popular": False,
        },
    ],
    "pro": [
        {
            "plan_key": "pro_200",
            "model_tier_key": "pro",
            "name": "Pro 200",
            "amount_inr": 200,
            "credits": 200,
            "tagline": "Try better accuracy on 1–2 rooms",
            "badge": "Starts at ₹200",
            "is_popular": False,
        },
        {
            "plan_key": "pro_500",
            "model_tier_key": "pro",
            "name": "Pro 500",
            "amount_inr": 500,
            "credits": 500,
            "tagline": "High-accuracy redesigns & contractor scopes",
            "badge": "Most Popular",
            "is_popular": True,
        },
        {
            "plan_key": "pro_1200",
            "model_tier_key": "pro",
            "name": "Pro 1,200",
            "amount_inr": 1200,
            "credits": 1200,
            "tagline": "2–3 BHK full planning with concept renders",
            "badge": "Homeowner",
            "is_popular": False,
        },
        {
            "plan_key": "pro_2400",
            "model_tier_key": "pro",
            "name": "Pro 2,400",
            "amount_inr": 2400,
            "credits": 2400,
            "tagline": "Heavy multi-room & repeat project usage",
            "badge": "Studio Pack",
            "is_popular": False,
        },
    ],
    "apex": [
        {
            "plan_key": "max_500",
            "model_tier_key": "apex",
            "name": "Max 500",
            "amount_inr": 500,
            "credits": 500,
            "tagline": "Peak output quality on your hero room",
            "badge": "Starts at ₹500",
            "is_popular": False,
        },
        {
            "plan_key": "max_1200",
            "model_tier_key": "apex",
            "name": "Max 1,200",
            "amount_inr": 1200,
            "credits": 1200,
            "tagline": "Full apartment layout, fit checks & styling",
            "badge": "Most Popular",
            "is_popular": True,
        },
        {
            "plan_key": "max_2400",
            "model_tier_key": "apex",
            "name": "Max 2,400",
            "amount_inr": 2400,
            "credits": 2400,
            "tagline": "End-to-end luxury renovation intelligence",
            "badge": "Flagship Pack",
            "is_popular": False,
        },
        {
            "plan_key": "max_5000",
            "model_tier_key": "apex",
            "name": "Max 5,000",
            "amount_inr": 5000,
            "credits": 5000,
            "tagline": "Large villas, duplexes & power planners",
            "badge": "Power Users",
            "is_popular": False,
        },
    ],
}

_PLANS_BY_KEY: dict[str, dict[str, Any]] = {
    p["plan_key"]: p for group in MODEL_PLANS.values() for p in group
}


def normalize_tier_key(raw_key: str | None) -> str:
    return _KEY_ALIASES.get((raw_key or "").strip().lower(), "standard")


def get_taxonomy_entry(profile_key: str | None) -> dict[str, Any]:
    return _TAXONOMY_BY_KEY[normalize_tier_key(profile_key)]


def list_public_model_profiles() -> list[dict[str, Any]]:
    """Customer-facing model taxonomy with ZERO vendor model IDs."""
    return [
        {
            "key": m["key"],
            "name": m["name"],
            "tier_label": m["tier_label"],
            "badge": m["badge"],
            "description": m["description"],
            "credits_per_message": m["credits_per_message"],
            "free_credit_eligible": m["free_credit_eligible"],
            "requires_paid_credits": not m["free_credit_eligible"],
            "performance_score": m["performance_score"],
            "speed_label": m["speed_label"],
            "reasoning_label": m["reasoning_label"],
            "vision_label": m["vision_label"],
            "min_pack_inr": m["min_pack_inr"],
            "is_default": m["is_default"],
        }
        for m in MODEL_TAXONOMY
    ]


def list_public_plans() -> list[dict[str, Any]]:
    """All model-wise packs (customer-facing; hides internal backend cost)."""
    out: list[dict[str, Any]] = []
    for m in MODEL_TAXONOMY:
        for p in MODEL_PLANS.get(m["key"], []):
            out.append({**p, "inr_per_credit": float(settings.inr_per_credit)})
    return out


def list_public_plans_by_model() -> dict[str, list[dict[str, Any]]]:
    return {
        m["key"]: [
            {**p, "inr_per_credit": float(settings.inr_per_credit)}
            for p in MODEL_PLANS.get(m["key"], [])
        ]
        for m in MODEL_TAXONOMY
    }


def compute_plan_margin(amount_inr: float) -> tuple[float, float]:
    """Return (estimated_bedrock_budget_inr, expected_margin_inr) at 1.20x markup.

    Example: amount_inr=2400 -> bedrock_budget=2000.00, margin=400.00.
    """
    mult = float(settings.bedrock_markup_multiplier or 1.20)
    bedrock_budget = round(float(amount_inr) / mult, 2)
    margin = round(float(amount_inr) - bedrock_budget, 2)
    return bedrock_budget, margin


def _token_rates_usd(tier_key: str) -> tuple[float, float]:
    if tier_key == "apex":
        return (
            float(settings.apex_input_usd_per_1k),
            float(settings.apex_output_usd_per_1k),
        )
    if tier_key == "pro":
        return (
            float(settings.pro_input_usd_per_1k),
            float(settings.pro_output_usd_per_1k),
        )
    return (
        float(settings.standard_input_usd_per_1k),
        float(settings.standard_output_usd_per_1k),
    )


def calculate_chat_charge(
    profile_key: str,
    usage: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Compute exact token cost * 1.20 markup (`20%`) and credits for that model."""
    entry = get_taxonomy_entry(profile_key)
    in_tok = int((usage or {}).get("inputTokens") or 0)
    out_tok = int((usage or {}).get("outputTokens") or 0)
    in_rate, out_rate = _token_rates_usd(entry["key"])
    cost_usd = (in_tok / 1000.0) * in_rate + (out_tok / 1000.0) * out_rate
    bedrock_cost_inr = cost_usd * float(settings.usd_to_inr)
    mult = float(settings.bedrock_markup_multiplier)
    marked_up_inr = bedrock_cost_inr * mult
    inr_per_cr = max(0.01, float(settings.inr_per_credit))
    token_credits = math.ceil(marked_up_inr / inr_per_cr) if marked_up_inr > 0 else 0
    credits_to_charge = max(int(entry["credits_per_message"]), token_credits)
    charged_inr = max(marked_up_inr, credits_to_charge * inr_per_cr)
    return {
        "profile_key": entry["key"],
        "free_eligible": bool(entry["free_credit_eligible"]),
        "credits": credits_to_charge,
        "input_tokens": in_tok,
        "output_tokens": out_tok,
        "bedrock_cost_inr": round(bedrock_cost_inr, 4),
        "charged_inr": round(charged_inr, 4),
        "markup_multiplier": round(mult, 3),
    }


def calculate_image_charge() -> dict[str, Any]:
    """Compute render cost * 1.20 markup (`20%`) and integer credits for 1 render."""
    provider = (settings.image_gen_provider or "bedrock").strip().lower()
    usd_rate = (
        float(settings.gemini_image_usd_per_render)
        if provider == "gemini"
        else float(settings.image_gen_usd_per_render)
    )
    bedrock_cost_inr = usd_rate * float(settings.usd_to_inr)
    mult = float(settings.bedrock_markup_multiplier)
    marked_up_inr = bedrock_cost_inr * mult
    inr_per_cr = max(0.01, float(settings.inr_per_credit))
    credits_to_charge = max(1, math.ceil(marked_up_inr / inr_per_cr))
    return {
        "profile_key": "image_render",
        "free_eligible": False,
        "credits": credits_to_charge,
        "input_tokens": 0,
        "output_tokens": 0,
        "bedrock_cost_inr": round(bedrock_cost_inr, 4),
        "charged_inr": round(credits_to_charge * inr_per_cr, 4),
        "markup_multiplier": round(mult, 3),
    }


def ensure_user_wallets(db: Session, user: User) -> dict[str, ModelCreditWallet]:
    """Idempotently ensure Core (500 free), Pro (0), and Max (0) wallets exist."""
    existing = list(
        db.scalars(
            select(ModelCreditWallet).where(ModelCreditWallet.user_id == user.id)
        ).all()
    )
    by_key = {w.model_tier_key: w for w in existing}
    created_any = False

    for m in MODEL_TAXONOMY:
        key = m["key"]
        if key not in by_key:
            # Seed Core from legacy user.free_credits_balance if already migrated
            free_init = (
                int(user.free_credits_balance if user.free_credits_balance is not None else settings.free_starter_credits)
                if key == "standard"
                else 0
            )
            paid_init = int(user.paid_credits_balance or 0) if key == "standard" else 0
            wallet = ModelCreditWallet(
                user_id=user.id,
                model_tier_key=key,
                free_credits=free_init,
                paid_credits=paid_init,
            )
            db.add(wallet)
            by_key[key] = wallet
            created_any = True

    if created_any:
        db.flush()
    return by_key


def _sync_legacy_user_totals(user: User, wallets: dict[str, ModelCreditWallet]) -> None:
    user.free_credits_balance = sum(int(w.free_credits or 0) for w in wallets.values())
    user.paid_credits_balance = sum(int(w.paid_credits or 0) for w in wallets.values())


def check_wallet_affordability(
    wallets: dict[str, ModelCreditWallet],
    tier_key: str,
    required_credits: int,
) -> None:
    """Strictly check THAT model's wallet balance (Core free credits cannot pay for Pro/Max!)."""
    entry = get_taxonomy_entry(tier_key)
    norm = entry["key"]
    w = wallets.get(norm)
    free_bal = int(w.free_credits or 0) if (w and entry["free_credit_eligible"]) else 0
    paid_bal = int(w.paid_credits or 0) if w else 0
    avail = free_bal + paid_bal
    if avail < required_credits:
        raise HTTPException(
            status_code=status.HTTP_402_PAYMENT_REQUIRED,
            detail={
                "error_code": "model_credits_required",
                "model_tier_key": norm,
                "model_name": entry["name"],
                "required_credits": required_credits,
                "available_credits": avail,
                "message": (
                    f"{entry['name']} needs {required_credits} {entry['name']} credit(s), "
                    f"but your {entry['name']} balance is {avail}. "
                    f"Buy {entry['name']} credits starting at ₹{entry['min_pack_inr']}."
                ),
            },
        )


def find_paid_wallet_for_render(
    wallets: dict[str, ModelCreditWallet],
    preferred_tier_key: str,
    required_credits: int,
    allow_core_free: bool = True,
) -> ModelCreditWallet | None:
    """Find a wallet for a visual render: paid credits first, then Core free starter credits."""
    pref = normalize_tier_key(preferred_tier_key)
    order = [pref] + [k for k in ("apex", "pro", "standard") if k != pref]
    for key in order:
        w = wallets.get(key)
        if w and int(w.paid_credits or 0) >= required_credits:
            return w
    if allow_core_free:
        core_w = wallets.get("standard")
        if core_w and (int(core_w.paid_credits or 0) + int(core_w.free_credits or 0)) >= required_credits:
            return core_w
    return None


def charge_model_wallet(
    db: Session,
    user: User,
    wallets: dict[str, ModelCreditWallet],
    *,
    wallet_key: str,
    tx_type: str,
    charge: dict[str, Any],
    note: str,
    reference_id: str | None = None,
) -> CreditTransaction:
    """Deduct strictly from `wallet_key` (free first only if eligible, then paid)."""
    norm = normalize_tier_key(wallet_key)
    w = wallets[norm]
    needed = int(charge["credits"])
    free_ok = bool(charge.get("free_eligible", False))
    free_bal = int(w.free_credits or 0)
    paid_bal = int(w.paid_credits or 0)

    free_used = min(free_bal, needed) if free_ok else 0
    paid_used = min(paid_bal, needed - free_used)

    w.free_credits = max(0, free_bal - free_used)
    w.paid_credits = max(0, paid_bal - paid_used)
    _sync_legacy_user_totals(user, wallets)

    tx = CreditTransaction(
        user_id=user.id,
        tx_type=tx_type,
        model_profile_key=str(charge.get("profile_key") or norm),
        credits_delta=-(free_used + paid_used),
        free_delta=-free_used,
        paid_delta=-paid_used,
        bedrock_cost_inr=Decimal(str(charge.get("bedrock_cost_inr", 0))),
        charged_inr=Decimal(str(charge.get("charged_inr", 0))),
        markup_multiplier=Decimal(
            str(charge.get("markup_multiplier", settings.bedrock_markup_multiplier))
        ),
        input_tokens=int(charge.get("input_tokens", 0)),
        output_tokens=int(charge.get("output_tokens", 0)),
        note=note[:255],
        reference_id=reference_id,
    )
    db.add(tx)
    return tx


def grant_signup_bonus_if_missing(db: Session, user: User) -> dict[str, ModelCreditWallet]:
    """Ensure every user has Core (500 free), Pro (0), Max (0) + audit bonus log."""
    wallets = ensure_user_wallets(db, user)
    existing = db.scalar(
        select(CreditTransaction.id).where(
            CreditTransaction.user_id == user.id,
            CreditTransaction.tx_type == "signup_bonus",
        )
    )
    if not existing:
        bonus = int(settings.free_starter_credits or 500)
        db.add(
            CreditTransaction(
                user_id=user.id,
                tx_type="signup_bonus",
                model_profile_key="standard",
                credits_delta=bonus,
                free_delta=bonus,
                paid_delta=0,
                bedrock_cost_inr=Decimal("0"),
                charged_inr=Decimal("0"),
                markup_multiplier=Decimal(str(settings.bedrock_markup_multiplier)),
                note=f"Welcome bonus: {bonus} free Core credits",
            )
        )
    _sync_legacy_user_totals(user, wallets)
    return wallets


def resolve_plan_or_custom(
    model_tier_key: str | None,
    plan_key: str | None,
    custom_amount_inr: int | None,
) -> dict[str, Any]:
    """Validate selected model pack or custom top-up for a specific model wallet."""
    if plan_key and plan_key in _PLANS_BY_KEY:
        p = _PLANS_BY_KEY[plan_key]
        return {
            "model_tier_key": p["model_tier_key"],
            "plan_key": p["plan_key"],
            "name": p["name"],
            "amount_inr": int(p["amount_inr"]),
            "credits": int(p["credits"]),
        }

    norm = normalize_tier_key(model_tier_key)
    entry = get_taxonomy_entry(norm)
    min_inr = int(entry["min_pack_inr"])
    if custom_amount_inr is not None:
        if custom_amount_inr < min_inr or custom_amount_inr > 50000:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"{entry['name']} top-up must be between ₹{min_inr} and ₹50,000.",
            )
        if custom_amount_inr % 100 != 0:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Top-up amount must be in multiples of ₹100.",
            )
        credits = int(custom_amount_inr / max(0.01, float(settings.inr_per_credit)))
        return {
            "model_tier_key": norm,
            "plan_key": f"{norm}_custom_{custom_amount_inr}",
            "name": f"{entry['name']} {credits:,}",
            "amount_inr": int(custom_amount_inr),
            "credits": credits,
        }
    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail="Select a valid model pack or enter custom_amount_inr in multiples of ₹100.",
    )


def activate_subscription(
    db: Session,
    user: User,
    plan_info: dict[str, Any],
) -> tuple[Subscription, CreditTransaction, dict[str, ModelCreditWallet]]:
    """Credit ONLY the purchased model wallet (pilot mode only without PG)."""
    mode = (settings.payment_mode or "pilot").strip().lower()
    if mode != "pilot":
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Live payment gateway (Razorpay/Cashfree) webhook required in production.",
        )
    tier_key = normalize_tier_key(plan_info["model_tier_key"])
    entry = get_taxonomy_entry(tier_key)
    amount = float(plan_info["amount_inr"])
    credits = int(plan_info["credits"])
    bedrock_budget, expected_margin = compute_plan_margin(amount)

    wallets = ensure_user_wallets(db, user)
    w = wallets[tier_key]

    sub = Subscription(
        user_id=user.id,
        model_tier_key=tier_key,
        plan_key=plan_info["plan_key"],
        plan_name=plan_info["name"],
        amount_inr=Decimal(str(amount)),
        credits_granted=credits,
        estimated_bedrock_budget_inr=Decimal(str(bedrock_budget)),
        expected_margin_inr=Decimal(str(expected_margin)),
        status="pilot_active",
        payment_mode="pilot",
    )
    db.add(sub)
    db.flush()

    w.paid_credits = int(w.paid_credits or 0) + credits
    _sync_legacy_user_totals(user, wallets)
    user.subscription_tier = tier_key if tier_key == "apex" or user.subscription_tier != "apex" else user.subscription_tier
    user.subscription_status = "pilot_active"

    tx = CreditTransaction(
        user_id=user.id,
        tx_type="subscription_grant",
        model_profile_key=tier_key,
        credits_delta=credits,
        free_delta=0,
        paid_delta=credits,
        bedrock_cost_inr=Decimal("0"),
        charged_inr=Decimal(str(amount)),
        markup_multiplier=Decimal(str(settings.bedrock_markup_multiplier)),
        plan_key=plan_info["plan_key"],
        payment_mode="pilot",
        note=f"{entry['name']} pack (+{credits} paid credits · pilot mode)",
        reference_id=str(sub.id),
    )
    db.add(tx)
    return sub, tx, wallets


def serialize_billing_summary(
    user: User,
    wallets: dict[str, ModelCreditWallet],
) -> dict[str, Any]:
    wallet_rows = []
    total_free = 0
    total_paid = 0
    for m in MODEL_TAXONOMY:
        k = m["key"]
        w = wallets.get(k)
        fc = int(w.free_credits or 0) if w else 0
        pc = int(w.paid_credits or 0) if w else 0
        total_free += fc
        total_paid += pc
        wallet_rows.append(
            {
                "model_tier_key": k,
                "name": m["name"],
                "tier_label": m["tier_label"],
                "badge": m["badge"],
                "free_credits": fc,
                "paid_credits": pc,
                "total_credits": fc + pc,
                "credits_per_message": m["credits_per_message"],
                "min_pack_inr": m["min_pack_inr"],
                "free_credit_eligible": m["free_credit_eligible"],
            }
        )
    img_charge = calculate_image_charge()
    return {
        "free_credits_balance": total_free,
        "paid_credits_balance": total_paid,
        "total_credits_balance": total_free + total_paid,
        "wallets": wallet_rows,
        "subscription_tier": user.subscription_tier or "free",
        "subscription_status": user.subscription_status or "active",
        "inr_per_credit": float(settings.inr_per_credit),
        "image_render_credits": int(img_charge["credits"]),
        "paint_preview_credits": 0,
        "payment_mode": (settings.payment_mode or "pilot").strip().lower(),
    }


def sanitize_public_metadata(meta: dict[str, Any] | None) -> dict[str, Any] | None:
    """Strip internal vendor/model IDs before returning messages to the app."""
    if not isinstance(meta, dict):
        return meta
    cleaned = dict(meta)
    cleaned.pop("model_id", None)
    cleaned.pop("provider", None)
    key = cleaned.get("model_profile_key")
    if key:
        entry = get_taxonomy_entry(str(key))
        cleaned["assistant_tier_name"] = entry["name"]
    return cleaned
