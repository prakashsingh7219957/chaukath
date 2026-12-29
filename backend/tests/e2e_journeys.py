"""End-to-end production user-journey suite for Chaukath (zero extra deps).

Tests REAL FastAPI + PostgreSQL + Local Signed Storage + AWS Bedrock Qwen3,
enforces zero cross-user IDOR leaks, verifies Furniture/Carpet/Paint onboarding
+ room dimension fit guardrails + prompt sanitization, and cleans up 100% of
synthetic test records on exit.
"""

from __future__ import annotations

import io
import json
import os
import sys
import urllib.error
import urllib.request
import uuid

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.models import (
    Design,
    Order,
    OtpCode,
    Professional,
    Quotation,
    Seller,
    User,
)
from app.services.room_math import (
    evaluate_product_fit,
    extract_user_dimensions,
    merge_room_context,
    sanitize_diffusion_prompts,
    validate_cost_breakdown,
)
from app.services.storage import storage_service

BASE = "http://127.0.0.1:8000/api/v1"


def _req(
    method: str,
    url: str,
    headers: dict[str, str] | None = None,
    json_body: dict | None = None,
    raw_body: bytes | None = None,
    content_type: str | None = None,
) -> tuple[int, dict | list | bytes]:
    hdrs = dict(headers or {})
    data = raw_body
    if json_body is not None:
        data = json.dumps(json_body).encode("utf-8")
        hdrs["Content-Type"] = "application/json"
    elif content_type:
        hdrs["Content-Type"] = content_type
    req = urllib.request.Request(url, data=data, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, timeout=90) as resp:
            body = resp.read()
            ctype = resp.headers.get("content-type", "")
            if "application/json" in ctype:
                return resp.status, json.loads(body.decode("utf-8"))
            return resp.status, body
    except urllib.error.HTTPError as err:
        body = err.read()
        try:
            return err.code, json.loads(body.decode("utf-8"))
        except Exception:
            return err.code, body


def _multipart_file(filename: str, content: bytes, mime: str) -> tuple[bytes, str]:
    boundary = f"----ChaukathBoundary{uuid.uuid4().hex}"
    parts = [
        f"--{boundary}\r\n".encode(),
        f'Content-Disposition: form-data; name="file"; filename="{filename}"\r\n'.encode(),
        f"Content-Type: {mime}\r\n\r\n".encode(),
        content,
        f"\r\n--{boundary}--\r\n".encode(),
    ]
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def make_jpeg_bytes(w: int = 256, h: int = 256, color=(220, 212, 200)) -> bytes:
    from PIL import Image

    buf = io.BytesIO()
    Image.new("RGB", (w, h), color).save(buf, format="JPEG")
    return buf.getvalue()


def otp_login(phone: str) -> tuple[dict[str, str], dict]:
    st, sdata = _req("POST", f"{BASE}/auth/otp/send", json_body={"phone": phone})
    assert st == 200, f"otp send failed ({st}): {sdata}"
    otp = sdata["dev_otp"]
    assert otp, "dev_otp missing (expected OTP_MODE=dev)"
    st, vdata = _req("POST", f"{BASE}/auth/otp/verify", json_body={"phone": phone, "otp": otp})
    assert st == 200, f"otp verify failed ({st}): {vdata}"
    return {"Authorization": f"Bearer {vdata['access_token']}"}, vdata["user"]


def run_room_math_unit_checks() -> None:
    print("[Journey 3] Deterministic room math, fit checks & prompt sanitization...")
    pos, neg = sanitize_diffusion_prompts(
        "compact oak desk under warm white LED, do not add windows, without plants, no dark wood floor",
        "cartoon",
        preserve_structure=True,
    )
    assert "do not" not in pos.lower() and "without" not in pos.lower() and "window" not in pos.lower(), pos
    assert "windows" in neg.lower() and "plants" in neg.lower() and "dark wood floor" in neg.lower(), neg

    dims = extract_user_dimensions("My room is 10x9 ft with 9.5 ft ceiling")
    assert dims["length_ft"] == 10.0 and dims["width_ft"] == 9.0 and dims["height_ft"] == 9.5
    merged = merge_room_context(dims, {"length_ft": 14.0, "dimensions_source": "photo_estimated"})
    assert merged["length_ft"] == 10.0, "User-confirmed dims must NEVER be overwritten by AI estimate!"
    assert merged["paintable_wall_sqft"] > 250

    oversized = evaluate_product_fit(
        {"category": "Furniture", "width_cm": 340, "depth_cm": 220, "height_cm": 85},
        merged,
    )
    assert oversized["status"] == "oversized", oversized

    desk_fit = evaluate_product_fit(
        {"category": "Furniture", "width_cm": 100, "depth_cm": 50, "height_cm": 75},
        merged,
    )
    assert desk_fit["status"] == "fits", desk_fit

    rug_fit = evaluate_product_fit(
        {"category": "Carpets", "width_cm": 180, "depth_cm": 120},
        merged,
    )
    assert rug_fit["status"] == "fits", rug_fit

    paint_fit = evaluate_product_fit(
        {"category": "Paints", "coverage_sqft": 120, "price": 1850, "unit_label": "4L bucket"},
        merged,
    )
    assert paint_fit["status"] == "quantity_computed" and paint_fit["recommended_qty"] >= 5, paint_fit

    cb = validate_cost_breakdown(
        {
            "title": "Test",
            "total_min": 999999,
            "total_max": 1,
            "items": [
                {"category": "Paint", "description": "6 buckets", "amount_min": 10000, "amount_max": 12000},
                {"category": "Desk", "description": "Oak desk", "amount_min": 8000, "amount_max": 10000},
            ],
        }
    )
    assert cb is not None and cb["total_min"] == 18000 and cb["total_max"] == 22000, cb
    print("  OK: prompt sanitizer, room math, paint qty, fit guardrail & cost totals verified.")


def main() -> None:
    created_users: list[str] = []
    created_phones: list[str] = []
    created_sellers: list[str] = []
    created_pros: list[str] = []
    created_designs: list[str] = []
    uploaded_keys: list[str] = []

    try:
        run_room_math_unit_checks()

        phone_a = "+919000011122"
        phone_b = "+919000033344"
        created_phones.extend([phone_a, phone_b])

        # Journey 1: Auth + upload magic-byte security + signed URL enforcement
        print("[Journey 1] Auth, magic-byte validation & signed upload access...")
        hdr_a, user_a = otp_login(phone_a)
        hdr_b, user_b = otp_login(phone_b)
        created_users.extend([user_a["id"], user_b["id"]])

        bad_body, bad_ct = _multipart_file("evil.jpg", b"not-a-real-image-payload", "image/jpeg")
        st, bdata = _req("POST", f"{BASE}/uploads", headers=hdr_a, raw_body=bad_body, content_type=bad_ct)
        assert st == 400, f"Spoofed image should 400, got {st}: {bdata}"

        ok_body, ok_ct = _multipart_file("room.jpg", make_jpeg_bytes(256, 256), "image/jpeg")
        st, up_data = _req("POST", f"{BASE}/uploads", headers=hdr_a, raw_body=ok_body, content_type=ok_ct)
        assert st == 201, f"Valid upload failed ({st}): {up_data}"
        key = up_data["storage_key"]
        uploaded_keys.append(key)
        signed_path = up_data["url"]
        assert "sig=" in signed_path and "exp=" in signed_path, signed_path

        st, _ = _req("GET", f"{BASE}/uploads/{key}")
        assert st == 403, f"Unsigned upload must 403, got {st}"
        st, _ = _req("GET", f"{BASE}/uploads/{key}?exp=9999999999&sig=deadbeef")
        assert st == 403, f"Bad sig must 403, got {st}"
        st, _ = _req("GET", f"http://127.0.0.1:8000{signed_path}")
        assert st == 200, f"Signed URL failed ({st})"
        st, _ = _req("GET", f"{BASE}/uploads/{key}", headers=hdr_a)
        assert st == 200, f"Bearer upload access failed ({st})"
        print("  OK: magic-byte check, signed URLs, Bearer access & 403 blocking verified.")

        # Journey 2: Provider Onboarding (Furniture, Carpets, Paints, Pro)
        print("[Journey 2] Onboarding Furniture, Carpet, Paint & Painter providers...")
        st, s_furn = _req(
            "POST",
            f"{BASE}/providers/sellers",
            headers=hdr_a,
            json_body={
                "business_name": "E2E Oak Workshop",
                "provider_type": "Furniture",
                "city": "Bengaluru",
                "contact_email": "oak@e2e.chaukath.in",
                "phone": "9876543210",
                "service_areas": ["Bengaluru", "Mysuru"],
            },
        )
        assert st == 201, s_furn
        furn_id = s_furn["id"]
        assert s_furn["onboarding_status"] == "pending_review"
        assert s_furn["is_verified"] is False
        created_sellers.append(furn_id)

        st, s_carpet = _req(
            "POST",
            f"{BASE}/providers/sellers",
            headers=hdr_a,
            json_body={
                "business_name": "E2E Loom Carpets",
                "provider_type": "Carpets",
                "city": "Jaipur",
                "contact_email": "loom@e2e.chaukath.in",
                "phone": "9876543211",
            },
        )
        assert st == 201, s_carpet
        carpet_id = s_carpet["id"]
        created_sellers.append(carpet_id)

        st, s_paint = _req(
            "POST",
            f"{BASE}/providers/sellers",
            headers=hdr_a,
            json_body={
                "business_name": "E2E TrueCoat Paints",
                "provider_type": "Paints",
                "city": "Mumbai",
                "contact_email": "paint@e2e.chaukath.in",
                "phone": "9876543212",
            },
        )
        assert st == 201, s_paint
        paint_id = s_paint["id"]
        created_sellers.append(paint_id)

        # Negative validation: Furniture missing dimensions -> 400
        st, _ = _req(
            "POST",
            f"{BASE}/providers/sellers/{furn_id}/products",
            headers=hdr_a,
            json_body={
                "name": "No-Dim Table",
                "category": "Furniture",
                "price": 9000,
                "description": "Missing dims should fail validation.",
            },
        )
        assert st == 400, f"Expected 400 for missing furniture dims, got {st}"

        # Negative validation: Paint missing coverage_sqft -> 400
        st, _ = _req(
            "POST",
            f"{BASE}/providers/sellers/{paint_id}/products",
            headers=hdr_a,
            json_body={
                "name": "No-Coverage Paint",
                "category": "Paints",
                "price": 1800,
                "description": "Missing coverage should fail validation.",
            },
        )
        assert st == 400, f"Expected 400 for missing paint coverage, got {st}"

        # Valid products
        st, p_desk = _req(
            "POST",
            f"{BASE}/providers/sellers/{furn_id}/products",
            headers=hdr_a,
            json_body={
                "name": "Compact Oak Study Desk",
                "category": "Furniture",
                "brand": "E2E Oak",
                "price": 11500,
                "unit_label": "piece",
                "width_cm": 100,
                "depth_cm": 50,
                "height_cm": 75,
                "color_finish": "Natural Matte Oak",
                "description": "Compact wall-hugging solid oak desk.",
                "image_storage_key": key,
            },
        )
        assert st == 201, p_desk
        desk_id = p_desk["id"]
        assert p_desk["image_url"] and "sig=" in p_desk["image_url"]

        st, p_mega = _req(
            "POST",
            f"{BASE}/providers/sellers/{furn_id}/products",
            headers=hdr_a,
            json_body={
                "name": "Grand Sectional Sofa",
                "category": "Furniture",
                "price": 95000,
                "unit_label": "piece",
                "width_cm": 340,
                "depth_cm": 220,
                "height_cm": 85,
                "description": "Oversized sectional for testing room-fit guardrail.",
            },
        )
        assert st == 201, p_mega

        st, p_rug = _req(
            "POST",
            f"{BASE}/providers/sellers/{carpet_id}/products",
            headers=hdr_a,
            json_body={
                "name": "Handwoven Cotton Dhurrie Rug",
                "category": "Carpets",
                "price": 4800,
                "unit_label": "piece",
                "width_cm": 180,
                "depth_cm": 120,
                "description": "Breathable flatweave neutral rug.",
            },
        )
        assert st == 201, p_rug

        st, p_paint = _req(
            "POST",
            f"{BASE}/providers/sellers/{paint_id}/products",
            headers=hdr_a,
            json_body={
                "name": "TrueCoat Matte Warm White Emulsion",
                "category": "Paints",
                "brand": "E2E TrueCoat",
                "price": 1850,
                "unit_label": "4L bucket",
                "coverage_sqft": 120,
                "color_finish": "Matte Off-White",
                "description": "Low-VOC interior wall emulsion.",
            },
        )
        assert st == 201, p_paint
        paint_prod_id = p_paint["id"]

        st, pro = _req(
            "POST",
            f"{BASE}/providers/professionals",
            headers=hdr_a,
            json_body={
                "full_name": "E2E Painter Studio",
                "category": "Painters",
                "specialization": "Interior matte & limewash",
                "phone": "9876543213",
                "service_location": "Bengaluru",
                "experience_years": 7,
                "consultation_charge": 500,
            },
        )
        assert st == 201, pro
        pro_id = pro["id"]
        created_pros.append(pro_id)

        st, paints_list = _req("GET", f"{BASE}/products?category=Paints")
        assert st == 200 and any(p["id"] == paint_prod_id for p in paints_list)
        st, narrow_list = _req("GET", f"{BASE}/products?max_width_cm=150")
        assert st == 200 and not any(p["name"] == "Grand Sectional Sofa" for p in narrow_list)
        print("  OK: 3 seller types + pro onboarded, dimension/coverage rules enforced.")

        # Journey 4: Live Bedrock multi-turn conversation w/ room dimensions & fit guardrail
        print("[Journey 4] Live Bedrock conversation with room dimensions & fit guardrail...")
        st, conv = _req(
            "POST",
            f"{BASE}/conversations",
            headers=hdr_a,
            json_body={"title": "E2E Study Room 10x9"},
        )
        assert st == 201, conv
        conv_id = conv["id"]

        st, m1 = _req(
            "POST",
            f"{BASE}/conversations/{conv_id}/messages",
            headers=hdr_a,
            json_body={
                "content": (
                    "My room is 10x9 ft with 9.5 ft ceiling. Please recommend "
                    "items from the catalog that physically fit (desk, rug, paint) "
                    "and give an estimated cost breakdown. Do NOT generate an image yet."
                ),
                "model_profile_key": "standard",
                "enabled_plugins": ["room_designer", "product_search", "cost_estimator"],
            },
        )
        assert st == 200, f"send_message failed ({st}): {m1}"
        meta = m1.get("metadata_json") or {}
        assert meta.get("room_context", {}).get("length_ft") == 10.0, meta.get("room_context")
        assert meta.get("room_context", {}).get("width_ft") == 9.0, meta.get("room_context")
        assert meta.get("room_context", {}).get("paintable_wall_sqft", 0) > 250
        rec_names = [p["name"] for p in (meta.get("products") or [])]
        assert "Grand Sectional Sofa" not in rec_names, f"Oversized sofa leaked! {rec_names}"
        assert not meta.get("designs"), "Should NOT generate an image without a room photo!"
        if meta.get("cost_breakdown"):
            cb = meta["cost_breakdown"]
            s_min = sum(i["amount_min"] for i in cb["items"])
            s_max = sum(i["amount_max"] for i in cb["items"])
            assert cb["total_min"] == s_min and cb["total_max"] == s_max, cb

        # Verify room_context persisted on DB conversation
        st, reloaded = _req("GET", f"{BASE}/conversations/{conv_id}", headers=hdr_a)
        assert st == 200 and reloaded["conversation"]["room_context_json"]["length_ft"] == 10.0
        print(f"  OK: room_context persisted, wall={meta['room_context']['paintable_wall_sqft']} sqft, recommended={rec_names}.")

        # Journey 5: Cross-user IDOR blocking on designs & provider stores
        print("[Journey 5] Cross-user IDOR isolation checks...")
        db = SessionLocal()
        priv_design = Design(
            user_id=uuid.UUID(user_a["id"]),
            title="Private Room",
            style_tag="Redesign",
            short_description="Owner A private design",
            image_storage_key=key,
            source_storage_key=key,
            budget_min=10000,
            budget_max=20000,
            is_ai_mock=False,
        )
        db.add(priv_design)
        db.commit()
        db.refresh(priv_design)
        design_id = str(priv_design.id)
        created_designs.append(design_id)
        db.close()

        assert _req("GET", f"{BASE}/designs/{design_id}", headers=hdr_b)[0] == 403
        assert _req("PATCH", f"{BASE}/designs/{design_id}/save", headers=hdr_b, json_body={"is_saved": True})[0] == 403
        assert _req("POST", f"{BASE}/designs/{design_id}/modify", headers=hdr_b, json_body={"modification_prompt": "steal"})[0] == 403
        assert _req("PATCH", f"{BASE}/providers/sellers/{furn_id}", headers=hdr_b, json_body={"city": "Hack"})[0] == 404
        assert _req(
            "POST",
            f"{BASE}/providers/sellers/{furn_id}/products",
            headers=hdr_b,
            json_body={
                "name": "Fake Product",
                "category": "Furniture",
                "price": 100,
                "width_cm": 50,
                "depth_cm": 50,
                "description": "Unauthorized listing attempt",
            },
        )[0] == 404
        assert _req("GET", f"{BASE}/designs/{design_id}", headers=hdr_a)[0] == 200
        print("  OK: User B blocked from User A's designs & seller listings.")

        # Journey 6: Quotations, Orders (authoritative DB pricing) & Deactivation
        print("[Journey 6] Quotations, authoritative orders & inactive-product block...")
        st, proj = _req(
            "POST",
            f"{BASE}/projects",
            headers=hdr_a,
            json_body={"name": "E2E Study Refresh", "budget_target": 35000},
        )
        assert st == 201, proj
        proj_id = proj["id"]

        st, _ = _req(
            "POST",
            f"{BASE}/quotations",
            headers=hdr_a,
            json_body={
                "project_id": proj_id,
                "professional_id": str(uuid.uuid4()),
                "scope": "Invalid pro check",
                "estimated_amount": 5000,
            },
        )
        assert st == 404, st

        st, ok_q = _req(
            "POST",
            f"{BASE}/quotations",
            headers=hdr_a,
            json_body={
                "project_id": proj_id,
                "professional_id": pro_id,
                "scope": "2 coats matte off-white on 10x9 ft room",
                "estimated_amount": 9500,
            },
        )
        assert st == 201 and ok_q["provider_name"] == "E2E Painter Studio", ok_q

        st, odata = _req(
            "POST",
            f"{BASE}/orders",
            headers=hdr_a,
            json_body={
                "project_id": proj_id,
                "items": [
                    {"product_id": desk_id, "quantity": 1},
                    {"product_id": paint_prod_id, "quantity": 6},
                ],
            },
        )
        assert st == 201, odata
        assert odata["total_amount"] == 11500 + (6 * 1850), odata
        assert odata["items"][0]["product_name"] is not None
        assert odata["items"][0]["seller_name"] is not None

        st, deact = _req("PATCH", f"{BASE}/providers/products/{desk_id}", headers=hdr_a, json_body={"is_active": False})
        assert st == 200 and deact["is_active"] is False
        st, _ = _req("POST", f"{BASE}/orders", headers=hdr_a, json_body={"items": [{"product_id": desk_id, "quantity": 1}]})
        assert st == 404, st
        print("  OK: quotation names, authoritative order total & inactive guard verified.")

        print("\nALL 6 END-TO-END PRODUCTION USER JOURNEYS PASSED!")
    finally:
        db = SessionLocal()
        try:
            for did in created_designs:
                d = db.get(Design, uuid.UUID(did))
                if d:
                    db.delete(d)
            for oid in created_users:
                u = db.get(User, uuid.UUID(oid))
                if u:
                    for ord_row in db.query(Order).filter(Order.user_id == u.id).all():
                        db.delete(ord_row)
                    for q_row in db.query(Quotation).filter(Quotation.user_id == u.id).all():
                        db.delete(q_row)
            db.flush()
            for sid in created_sellers:
                s = db.get(Seller, uuid.UUID(sid))
                if s:
                    db.delete(s)
            for pid in created_pros:
                p = db.get(Professional, uuid.UUID(pid))
                if p:
                    db.delete(p)
            db.flush()
            for uid in created_users:
                u = db.get(User, uuid.UUID(uid))
                if u:
                    db.delete(u)
            for ph in created_phones:
                db.query(OtpCode).filter(OtpCode.phone == ph).delete()
            db.commit()
            for ukey in uploaded_keys:
                try:
                    storage_service.resolve_path(ukey).unlink(missing_ok=True)
                except Exception:
                    pass
            print("[Cleanup] All E2E synthetic users, sellers, products, pros, orders, files & OTPs removed.")
        finally:
            db.close()


if __name__ == "__main__":
    main()
