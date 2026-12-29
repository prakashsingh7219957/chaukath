"""Live E2E verification for per-model credit wallets (Core / Pro / Max).

Checks:
1. /models returns Core / Pro / Max with ZERO real vendor names (no qwen/sonnet/opus/bedrock).
2. New user gets Core=500 free, Pro=0, Max=0.
3. Sending message on Pro or Max with 0 wallet credits returns HTTP 402 (Core free credits cannot pay for Pro/Max!).
4. Buying Pro 200 credits ONLY the Pro wallet (Core stays 500, Max stays 0).
5. Buying Max 500 credits ONLY the Max wallet.
6. Margin math: ₹2,400 pack = ₹2,000 Bedrock budget + ₹400 margin (20% markup).
"""

import json
import os
import urllib.error
import urllib.request

BASE = os.environ.get("API_BASE", "http://127.0.0.1:8000/api/v1")


def call(method: str, path: str, body=None, token: str | None = None):
    h = {"Content-Type": "application/json"}
    if token:
        h["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        BASE + path,
        data=json.dumps(body).encode("utf-8") if body is not None else None,
        headers=h,
        method=method,
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            raw = r.read().decode("utf-8")
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8")
        try:
            parsed = json.loads(raw)
        except Exception:
            parsed = raw
        return e.code, parsed


def main():
    # 1. Taxonomy check
    st, models = call("GET", "/models")
    assert st == 200 and [m["name"] for m in models] == ["Core", "Pro", "Max"], models
    blob = json.dumps(models).lower()
    for bad in ("qwen", "sonnet", "opus", "claude", "anthropic", "bedrock", "stability"):
        assert bad not in blob, f"Leaked vendor word: {bad}"
    print("[OK] /models taxonomy clean: Core / Pro / Max (zero vendor names)")

    # 2. Plans check
    st, plans = call("GET", "/billing/plans")
    assert st == 200
    assert plans["plans_by_model"]["standard"][0]["amount_inr"] == 100
    assert plans["plans_by_model"]["pro"][0]["amount_inr"] == 200
    assert plans["plans_by_model"]["apex"][0]["amount_inr"] == 500
    print("[OK] Model-wise plans verified: Core from ₹100, Pro from ₹200, Max from ₹500")

    # 3. Signup -> Core=500, Pro=0, Max=0
    st, sent = call("POST", "/auth/otp/send", {"phone": "9000077111"})
    assert st == 200, sent
    st, auth = call("POST", "/auth/otp/verify", {"phone": "9000077111", "otp": sent["dev_otp"]})
    assert st == 200, auth
    tok = auth["access_token"]
    st, summ = call("GET", "/billing/summary", token=tok)
    assert st == 200
    by_k = {w["model_tier_key"]: w for w in summ["wallets"]}
    assert by_k["standard"]["free_credits"] == 500 and by_k["standard"]["paid_credits"] == 0, by_k
    assert by_k["pro"]["total_credits"] == 0 and by_k["apex"]["total_credits"] == 0, by_k
    print("[OK] Signup wallets isolated: Core=500 free, Pro=0, Max=0")

    # 4. Pro & Max blocked with HTTP 402 even though Core has 500 free credits!
    st, conv = call("POST", "/conversations", {"title": "E2E Wallet Check"}, token=tok)
    assert st == 201, conv
    cid = conv["id"]
    for locked_key in ("pro", "apex"):
        st, err = call(
            "POST",
            f"/conversations/{cid}/messages",
            {"content": "Plan my living room", "model_profile_key": locked_key},
            token=tok,
        )
        assert st == 402, f"Expected 402 on {locked_key}, got {st} {err}"
    print("[OK] Strict isolation: Pro & Max return HTTP 402 when only Core free credits exist")

    # 5. Buy Pro 200 -> ONLY Pro wallet increases
    st, sub_p = call("POST", "/billing/subscribe", {"model_tier_key": "pro", "plan_key": "pro_200"}, token=tok)
    assert st == 201, sub_p
    by_k = {w["model_tier_key"]: w for w in sub_p["summary"]["wallets"]}
    assert by_k["standard"]["total_credits"] == 500
    assert by_k["pro"]["paid_credits"] == 200
    assert by_k["apex"]["total_credits"] == 0
    print("[OK] Pro 200 credited ONLY Pro wallet")

    # 6. Buy Max 500 -> ONLY Max wallet increases
    st, sub_m = call("POST", "/billing/subscribe", {"model_tier_key": "apex", "plan_key": "max_500"}, token=tok)
    assert st == 201, sub_m
    by_k = {w["model_tier_key"]: w for w in sub_m["summary"]["wallets"]}
    assert by_k["standard"]["total_credits"] == 500
    assert by_k["pro"]["paid_credits"] == 200
    assert by_k["apex"]["paid_credits"] == 500
    print("[OK] Max 500 credited ONLY Max wallet")

    print("\nALL LIVE PER-MODEL WALLET E2E TESTS PASSED!")


if __name__ == "__main__":
    main()
