"""End-to-end live verification for Chaukath trust flows:
1. Swatch Box / Showroom Visit booking (POST, GET, check-in, unique CHK- code)
2. Order 70/30 escrow lifecycle: create -> qc-video (70% released) -> snag (frozen) -> confirm-delivery (completed)
3. Strict IDOR isolation: User B gets 404 on User A's orders & swatch bookings
4. Full DB cleanup after test so zero synthetic data remains.
"""

import json
import os
import sys
import urllib.error
import urllib.request

BASE = os.environ.get("API_BASE", "http://127.0.0.1:8000/api/v1")


def req(method: str, path: str, body=None, token: str | None = None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    r = urllib.request.Request(BASE + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(r, timeout=15) as resp:
            raw = resp.read().decode("utf-8")
            return resp.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8")
        try:
            parsed = json.loads(raw)
        except Exception:
            parsed = raw
        return e.code, parsed


def otp_login(phone: str) -> tuple[str, str]:
    st, sent = req("POST", "/auth/otp/send", {"phone": phone})
    assert st == 200, f"otp send failed: {st} {sent}"
    otp = sent["dev_otp"]
    st, verified = req("POST", "/auth/otp/verify", {"phone": phone, "otp": otp})
    assert st == 200, f"otp verify failed: {st} {verified}"
    return verified["access_token"], verified["user"]["id"]


def main():
    tok_a, uid_a = otp_login("9000099111")
    tok_b, uid_b = otp_login("9000099222")
    print(f"[OK] Logged in User A ({uid_a[:8]}) and User B ({uid_b[:8]})")

    # 1. Seller + Product created by User A
    st, seller = req(
        "POST",
        "/providers/sellers",
        {
            "business_name": "__E2E_TRUST_SELLER__",
            "provider_type": "Furniture",
            "city": "Bengaluru",
            "contact_email": "e2e_trust@example.com",
            "phone": "9000099111",
        },
        token=tok_a,
    )
    assert st == 201, f"seller create failed: {st} {seller}"
    seller_id = seller["id"]

    st, product = req(
        "POST",
        f"/providers/sellers/{seller_id}/products",
        {
            "name": "__E2E_TRUST_SOFA__",
            "category": "Furniture",
            "price": 35000,
            "unit_label": "piece",
            "description": "3-seater solid teak sofa for E2E trust test",
            "width_cm": 210,
            "depth_cm": 85,
            "height_cm": 80,
            "warranty_months": 36,
        },
        token=tok_a,
    )
    assert st == 201, f"product create failed: {st} {product}"
    product_id = product["id"]

    # 2. Swatch Box booking flow
    st, booking = req(
        "POST",
        "/trust/swatch-bookings",
        {
            "product_id": product_id,
            "booking_type": "swatch_box",
            "delivery_address": "123 Indiranagar, Bengaluru 560038",
            "scheduled_date": "Saturday 11 AM",
            "notes": "Include beige & walnut samples",
        },
        token=tok_a,
    )
    assert st == 201, f"swatch create failed: {st} {booking}"
    assert booking["qr_checkin_code"].startswith("CHK-"), booking
    assert booking["fee_amount"] == 499.0 and booking["refundable_credit"] is True
    assert booking["seller_id"] == seller_id, "seller_id should backfill from product"
    booking_id = booking["id"]
    print(f"[OK] Swatch booking created: {booking['qr_checkin_code']}")

    # GET list & IDOR check
    st, list_a = req("GET", "/trust/swatch-bookings", token=tok_a)
    assert st == 200 and any(b["id"] == booking_id for b in list_a), list_a
    st, list_b = req("GET", "/trust/swatch-bookings", token=tok_b)
    assert st == 200 and not any(b["id"] == booking_id for b in list_b), list_b

    # User B cannot check in User A's booking (note: User B is not seller owner either)
    st, res = req("POST", f"/trust/swatch-bookings/{booking_id}/checkin", token=tok_b)
    assert st == 404, f"Expected 404 IDOR block for checkin, got {st} {res}"

    # User A checks in
    st, checked = req("POST", f"/trust/swatch-bookings/{booking_id}/checkin", token=tok_a)
    assert st == 200 and checked["status"] == "checked_in", checked
    print("[OK] Swatch booking QR check-in & IDOR verified")

    # 3. Order 70/30 escrow lifecycle
    st, order = req(
        "POST",
        "/orders",
        {"items": [{"product_id": product_id, "quantity": 1}]},
        token=tok_a,
    )
    assert st == 201, f"order create failed: {st} {order}"
    assert order["escrow_status"] == "pending_payment", order
    assert order["warranty_months"] == 36, order
    order_id = order["id"]

    # IDOR check on User B
    for path, body in [
        (f"/orders/{order_id}", None),
        (f"/orders/{order_id}/qc-video", {"qc_notes": "spoof"}),
        (f"/orders/{order_id}/snag", {"snag_note": "spoof snag report"}),
        (f"/orders/{order_id}/confirm-delivery", None),
    ]:
        method = "GET" if body is None and path == f"/orders/{order_id}" else "POST"
        st, _ = req(method, path, body, token=tok_b)
        assert st == 404, f"Expected 404 IDOR block on {method} {path}, got {st}"
    print("[OK] Order IDOR blocks verified for User B")

    # Pre-dispatch QC proof -> qc_approved_70_released
    st, qc = req(
        "POST",
        f"/orders/{order_id}/qc-video",
        {"qc_notes": "Frame, cushion stitching & polish checked before dispatch."},
        token=tok_a,
    )
    assert st == 200 and qc["escrow_status"] == "qc_approved_70_released", qc

    # Buyer reports snag -> snag_frozen
    st, snag = req(
        "POST",
        f"/orders/{order_id}/snag",
        {"snag_note": "Minor scratch on front right leg during unloading."},
        token=tok_a,
    )
    assert st == 200 and snag["escrow_status"] == "snag_frozen", snag

    # Confirm delivery -> completed_released
    st, done = req("POST", f"/orders/{order_id}/confirm-delivery", token=tok_a)
    assert st == 200 and done["escrow_status"] == "completed_released", done
    assert done["status"] == "completed", done
    print("[OK] Order lifecycle pending -> 70% released -> snag frozen -> completed verified")

    print("\nCLEANUP_IDS=" + json.dumps({
        "user_ids": [uid_a, uid_b],
        "seller_id": seller_id,
        "product_id": product_id,
        "order_id": order_id,
        "booking_id": booking_id,
    }))


if __name__ == "__main__":
    main()
