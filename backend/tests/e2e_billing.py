"""Unit verification for Chaukath credits, 20% markup math & non-vendor taxonomy."""

import os
import sys
import types

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

# Allow running pure billing unit tests on Windows host without psycopg installed
if "app.models" not in sys.modules:
    try:
        import psycopg  # noqa: F401
    except ModuleNotFoundError:
        fake_models = types.ModuleType("app.models")
        fake_models.CreditTransaction = object
        fake_models.Subscription = object
        fake_models.User = object
        sys.modules["app.models"] = fake_models

from app.services.billing import (  # noqa: E402
    calculate_chat_charge,
    calculate_image_charge,
    check_can_afford,
    compute_plan_margin,
    list_public_model_profiles,
    list_public_plans,
    resolve_plan_or_custom,
    sanitize_public_metadata,
)


class _FakeUser:
    def __init__(self, free_bal: int, paid_bal: int):
        self.free_credits_balance = free_bal
        self.paid_credits_balance = paid_bal


def main():
    # 1. Exact 20% markup rule: if Bedrock costs ₹2,000, user pays ₹2,400!
    bedrock_budget, margin = compute_plan_margin(2400)
    assert bedrock_budget == 2000.0, f"Expected 2000.0, got {bedrock_budget}"
    assert margin == 400.0, f"Expected 400.0, got {margin}"
    print("[OK] Margin math: ₹2,400 user price -> ₹2,000 Bedrock budget + ₹400 margin (20% markup)")

    # 2. Starting plan is ₹100 for 100 credits
    plans = list_public_plans()
    assert plans[0]["amount_inr"] == 100 and plans[0]["credits"] == 100
    custom = resolve_plan_or_custom(None, 300)
    assert custom["amount_inr"] == 300 and custom["credits"] == 300
    print("[OK] Plans & custom top-up verified (₹100 = 100 credits)")

    # 3. Non-vendor taxonomy (ZERO mention of qwen, bedrock, stability)
    models = list_public_model_profiles()
    blob = str(models).lower()
    for forbidden in ("qwen", "bedrock", "stability", "llama", "claude"):
        assert forbidden not in blob, f"Forbidden vendor name leaked: {forbidden}"
    assert [m["name"] for m in models] == [
        "Chaukath Essential",
        "Chaukath Studio",
        "Chaukath Signature",
    ]
    print("[OK] Taxonomy clean — zero vendor model names exposed")

    # 4. Free starter credits work ONLY on Essential (standard), NOT Studio/Signature
    free_only = _FakeUser(free_bal=500, paid_bal=0)
    check_can_afford(free_only, "standard", 1)
    for locked_key in ("advanced", "creative", "image_render"):
        try:
            check_can_afford(free_only, locked_key, 3)
            raise AssertionError(f"Expected 402 for {locked_key} with 0 paid credits")
        except Exception as exc:
            assert getattr(exc, "status_code", None) == 402, exc
    paid_user = _FakeUser(free_bal=0, paid_bal=100)
    check_can_afford(paid_user, "advanced", 3)
    check_can_afford(paid_user, "creative", 5)
    check_can_afford(paid_user, "image_render", 9)
    print("[OK] Free vs paid tier gating verified (HTTP 402 on locked high-performance tiers)")

    # 5. Token charge & image charge apply 1.20x markup
    chat_std = calculate_chat_charge("standard", {"inputTokens": 2000, "outputTokens": 500})
    assert chat_std["markup_multiplier"] == 1.2
    assert chat_std["credits"] >= 1
    img = calculate_image_charge()
    assert img["markup_multiplier"] == 1.2
    assert img["charged_inr"] >= round(img["bedrock_cost_inr"] * 1.2, 2)
    print(
        f"[OK] Image render charge: bedrock=₹{img['bedrock_cost_inr']} "
        f"-> user={img['credits']} credits (₹{img['charged_inr']})"
    )

    # 6. Public metadata scrubber strips model_id & provider
    cleaned = sanitize_public_metadata(
        {
            "model_profile_key": "creative",
            "model_id": "qwen.qwen3-vl-235b-a22b",
            "provider": "bedrock",
            "suggestions": ["Hi"],
        }
    )
    assert "model_id" not in cleaned and "provider" not in cleaned
    assert cleaned["assistant_tier_name"] == "Chaukath Signature"
    print("[OK] Metadata sanitizer removes model_id & provider")


if __name__ == "__main__":
    main()
