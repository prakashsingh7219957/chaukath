"""Comprehensive live end-to-end verification suite for Chaukath.

Tests:
1. Health & browser 204 handlers
2. Auth JWT security (401 guards, register, 409 dup, 401 bad pw, login, /me, PATCH /me, refresh)
3. Addresses CRUD (create, list, delete)
4. Local disk image uploads (real room JPEG, serve bytes, invalid MIME 400, path traversal 404/400)
5. Projects & Milestones CRUD + details aggregation
6. Public PostgreSQL catalog (products, product detail, professionals, plugins, models)
7. Wishlist CRUD
8. Quotations CRUD
9. Orders creation with authoritative DB pricing
10. Conversations + LIVE AWS Bedrock Qwen3 structured JSON response (real Postgres UUIDs + cost breakdown!)
11. LIVE AWS Bedrock Qwen3-VL multimodal room photo understanding
12. LIVE AWS Bedrock Stability Control Structure room redesign image generation (saved locally, NO S3!)
13. Clean teardown of all synthetic test records & uploaded test files.
"""

from __future__ import annotations

import json
from pathlib import Path
import urllib.error
import urllib.request
import uuid

from app.core.database import SessionLocal
from app.models import Design, User
from app.services.storage import storage_service

BASE = "http://localhost:8000/api/v1"


def req(method: str, url: str, data=None, headers: dict[str, str] | None = None):
    body = json.dumps(data).encode() if isinstance(data, dict) else data
    hdrs = dict(headers or {})
    if isinstance(data, dict):
        hdrs["Content-Type"] = "application/json"
    r = urllib.request.Request(url, data=body, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(r, timeout=90) as resp:
            raw = resp.read()
            ctype = resp.headers.get("Content-Type", "")
            return resp.status, (json.loads(raw) if raw and "json" in ctype else raw)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, raw


def build_multipart(field: str, filename: str, content_type: str, content: bytes):
    boundary = f"----ChaukathE2E{uuid.uuid4().hex}"
    body = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="{field}"; filename="{filename}"\r\n'
        f"Content-Type: {content_type}\r\n\r\n"
    ).encode() + content + f"\r\n--{boundary}--\r\n".encode()
    return body, f"multipart/form-data; boundary={boundary}"


def main() -> None:
    room_img_path = Path("/tmp/e2e_room.jpg")
    created_keys: list[str] = []
    created_design_ids: list[str] = []
    email = f"e2e_{uuid.uuid4().hex[:8]}@chaukath.in"
    pw = "SuperStrong!2026"

    try:
        # 1. Health & browser favicon
        st, h = req("GET", f"{BASE}/health")
        assert st == 200 and h["status"] == "ok" and h["bedrock_configured"] is True, (st, h)
        st, _ = req("GET", "http://localhost:8000/favicon.ico")
        assert st == 204
        print("PASS 01: Health (bedrock_configured=true) & favicon 204")

        # 2. Unauth guards
        for ep in ("/auth/me", "/conversations", "/projects", "/quotations", "/orders", "/wishlist", "/addresses"):
            st, _ = req("GET", f"{BASE}{ep}")
            assert st == 401, f"{ep} returned {st}"
        print("PASS 02: All 7 protected endpoints reject missing JWT with 401")

        # 3. Register / dup / bad login / login / /me / PATCH /me / refresh
        st, reg = req("POST", f"{BASE}/auth/register", {"full_name": "E2E User", "email": email, "password": pw, "city": "Mumbai"})
        assert st == 201 and reg["access_token"] and reg["refresh_token"], (st, reg)
        refresh = reg["refresh_token"]
        st, _ = req("POST", f"{BASE}/auth/register", {"full_name": "Dup", "email": email, "password": pw})
        assert st == 409
        st, _ = req("POST", f"{BASE}/auth/login", {"email": email, "password": "wrong"})
        assert st == 401
        st, login = req("POST", f"{BASE}/auth/login", {"email": email, "password": pw})
        assert st == 200
        hdr = {"Authorization": f"Bearer {login['access_token']}"}
        st, me = req("GET", f"{BASE}/auth/me", headers=hdr)
        assert st == 200 and me["city"] == "Mumbai"
        st, me2 = req("PATCH", f"{BASE}/auth/me", {"city": "Bengaluru", "phone": "+91 90000 00001"}, headers=hdr)
        assert st == 200 and me2["city"] == "Bengaluru"
        st, rf = req("POST", f"{BASE}/auth/refresh", {"refresh_token": refresh})
        assert st == 200 and rf["access_token"]
        print("PASS 03: JWT auth full lifecycle (register/409/401/login/me/patch/refresh)")

        # 4. Addresses CRUD
        st, addr = req("POST", f"{BASE}/addresses", {"label": "Home", "line1": "12 MG Road", "city": "Bengaluru", "state": "KA", "postal_code": "560001", "is_default": True}, headers=hdr)
        assert st == 201
        st, addrs = req("GET", f"{BASE}/addresses", headers=hdr)
        assert st == 200 and len(addrs) == 1
        st, _ = req("DELETE", f"{BASE}/addresses/{addr['id']}", headers=hdr)
        assert st == 204
        print("PASS 04: Addresses CRUD")

        # 5. Uploads (valid JPEG + invalid MIME + path traversal)
        raw_jpg = room_img_path.read_bytes()
        mp, ctype = build_multipart("file", "living.jpg", "image/jpeg", raw_jpg)
        st, up = req("POST", f"{BASE}/uploads", data=mp, headers={**hdr, "Content-Type": ctype})
        assert st == 201
        room_key = up["storage_key"]
        created_keys.append(room_key)
        st, served = req("GET", f"{BASE}/uploads/{room_key}")
        assert st == 200 and served == raw_jpg
        bad_mp, bad_ct = build_multipart("file", "evil.txt", "text/plain", b"hello")
        st, _ = req("POST", f"{BASE}/uploads", data=bad_mp, headers={**hdr, "Content-Type": bad_ct})
        assert st == 400
        st, _ = req("GET", f"{BASE}/uploads/..%2F..%2Fetc%2Fpasswd")
        assert st in (400, 404)
        print("PASS 05: Local JPEG upload/serve, MIME reject 400 & path traversal blocked")

        # 6. Public catalog
        st, products = req("GET", f"{BASE}/products")
        assert st == 200 and len(products) >= 5
        st, pdet = req("GET", f"{BASE}/products/{products[0]['id']}")
        assert st == 200 and pdet["seller"]["business_name"]
        st, pros = req("GET", f"{BASE}/professionals")
        assert st == 200 and len(pros) >= 5
        st, plugins = req("GET", f"{BASE}/plugins")
        assert st == 200 and len(plugins) >= 6
        st, models = req("GET", f"{BASE}/models")
        assert st == 200 and len(models) == 3
        print(f"PASS 06: Catalog live ({len(products)} products, {len(pros)} pros, {len(plugins)} plugins, 3 models)")

        # 7. Wishlist CRUD
        pid0 = products[0]["id"]
        st, _ = req("POST", f"{BASE}/wishlist/{pid0}", headers=hdr)
        assert st == 201
        st, wl = req("GET", f"{BASE}/wishlist", headers=hdr)
        assert st == 200 and any(p["id"] == pid0 for p in wl)
        st, _ = req("DELETE", f"{BASE}/wishlist/{pid0}", headers=hdr)
        assert st == 204
        print("PASS 07: Wishlist CRUD")

        # 8. Projects & Milestones CRUD
        st, proj = req("POST", f"{BASE}/projects", {"name": "E2E Living Room", "property_type": "3 BHK", "budget_target": 150000}, headers=hdr)
        assert st == 201
        proj_id = proj["id"]
        st, pdetails = req("GET", f"{BASE}/projects/{proj_id}/details", headers=hdr)
        assert st == 200 and len(pdetails["milestones"]) == 4
        mid = pdetails["milestones"][1]["id"]
        st, mup = req("PATCH", f"{BASE}/projects/{proj_id}/milestones/{mid}", {"is_completed": True}, headers=hdr)
        assert st == 200 and mup["is_completed"] is True
        print("PASS 08: Projects + default milestones + milestone update")

        # 9. Quotations CRUD
        st, quo = req("POST", f"{BASE}/quotations", {"project_id": proj_id, "professional_id": pros[0]["id"], "scope": "TV wall fluted walnut paneling", "estimated_amount": 48000}, headers=hdr)
        assert st == 201
        st, quos = req("GET", f"{BASE}/quotations", headers=hdr)
        assert st == 200 and len(quos) == 1
        print("PASS 09: Quotations CRUD")

        # 10. Orders (authoritative DB pricing)
        expected_total = float(products[0]["price"]) * 2
        st, order = req("POST", f"{BASE}/orders", {"project_id": proj_id, "items": [{"product_id": pid0, "quantity": 2}]}, headers=hdr)
        assert st == 201 and abs(float(order["total_amount"]) - expected_total) < 0.01, (order, expected_total)
        st, orders = req("GET", f"{BASE}/orders", headers=hdr)
        assert st == 200 and len(orders) == 1
        print(f"PASS 10: Orders authoritative pricing (INR {expected_total:.0f})")

        # 11. Live Bedrock Qwen3 structured JSON + conversation persistence
        st, conv = req("POST", f"{BASE}/conversations", {"title": "E2E Chat", "project_id": proj_id}, headers=hdr)
        assert st == 201
        cid = conv["id"]
        st, msg = req("POST", f"{BASE}/conversations/{cid}/messages", {
            "content": "Recommend warm living room furniture and estimate the renovation budget for 280 sq ft.",
            "model_profile_key": "standard",
            "enabled_plugins": ["product_search", "cost_estimator"],
        }, headers=hdr)
        assert st == 200 and msg["metadata_json"]["provider"] == "bedrock", (st, msg)
        assert len(msg["metadata_json"].get("products", [])) >= 1 or msg["metadata_json"].get("cost_breakdown") is not None
        print(f"PASS 11: Live Qwen3 structured JSON (type={msg['content_type']}, prods={len(msg['metadata_json'].get('products', []))}, has_cost={bool(msg['metadata_json'].get('cost_breakdown'))})")

        # 12. Live Bedrock Qwen3-VL multimodal room photo understanding
        st, vmsg = req("POST", f"{BASE}/conversations/{cid}/messages", {
            "content": "Briefly describe this room photo and what flooring and wall colors you see.",
            "model_profile_key": "standard",
            "enabled_plugins": ["room_designer"],
            "attachments": [{"storage_key": room_key, "original_filename": "living.jpg", "mime_type": "image/jpeg", "size_bytes": len(raw_jpg)}],
        }, headers=hdr)
        assert st == 200 and vmsg["metadata_json"]["model_id"] == "qwen.qwen3-vl-235b-a22b", (st, vmsg)
        print("PASS 12: Live Qwen3-VL auto-routed multimodal room-photo understanding")

        # 13. Conversation reload preserves messages + attachments
        st, loaded = req("GET", f"{BASE}/conversations/{cid}", headers=hdr)
        assert st == 200 and len(loaded["messages"]) == 4
        assert len(loaded["messages"][2]["attachments"]) == 1
        print("PASS 13: Conversation reload restores all 4 messages & attachment ref")

        # 14. Live Bedrock Stability Control Structure room redesign image gen
        st, designs = req("POST", f"{BASE}/designs/generate", {
            "prompt": "Warm modern minimalist living room with beige linen sofa and oak coffee table",
            "room_type": "Living Room",
            "project_id": proj_id,
            "style_hint": "Modern Minimalist",
            "reference_storage_key": room_key,
        }, headers=hdr)
        assert st == 201 and len(designs) == 1 and designs[0]["is_ai_mock"] is False, (st, designs)
        gen_key = designs[0]["image_storage_key"]
        created_keys.append(gen_key)
        created_design_ids.append(designs[0]["id"])
        st, gen_bytes = req("GET", f"{BASE}/uploads/{gen_key}")
        assert st == 200 and len(gen_bytes) > 10000
        st, saved = req("PATCH", f"{BASE}/designs/{designs[0]['id']}/save", {"is_saved": True}, headers=hdr)
        assert st == 200 and saved["is_saved"] is True
        print(f"PASS 14: Live Bedrock room redesign image gen ({len(gen_bytes)} bytes) + save toggle")

        print("\n=== ALL 14 END-TO-END LIVE CHECKS PASSED ===")
    finally:
        db = SessionLocal()
        try:
            for did in created_design_ids:
                d = db.get(Design, uuid.UUID(did))
                if d:
                    db.delete(d)
            u = db.query(User).filter(User.email == email).first()
            if u:
                db.delete(u)
            db.commit()
        finally:
            db.close()
        for k in created_keys:
            try:
                storage_service.resolve_path(k).unlink(missing_ok=True)
            except Exception:
                pass


if __name__ == "__main__":
    main()
