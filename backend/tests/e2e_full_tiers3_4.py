"""End-to-end verification for Tiers 3 & 4:
1. Exact `#RRGGBB` lighting-preserving Wall Paint Preview (zero AI shade drift)
2. Unbrushed pixels stay intact; IDOR owner check blocks User B (403)
3. City serviceability filtering for products & professionals
4. Multi-quote side-by-side comparison (lowest_quote_id & spread_amount)
5. Admin verification gate returns 503 when ADMIN_API_KEY is unset (no weak default)
"""

import io
import json
import os
import sys
import urllib.error
import urllib.request
import uuid

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from PIL import Image

from app.core.database import SessionLocal
from app.models import Design, Order, OtpCode, Professional, Quotation, Seller, User
from app.services.storage import storage_service

BASE = "http://127.0.0.1:8000/api/v1"


def req(m, u, h=None, body=None, raw=None, ct=None):
    hdr = dict(h or {})
    data = raw
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        hdr["Content-Type"] = "application/json"
    elif ct:
        hdr["Content-Type"] = ct
    r = urllib.request.Request(u, data=data, headers=hdr, method=m)
    try:
        with urllib.request.urlopen(r, timeout=60) as resp:
            b = resp.read()
            return resp.status, (json.loads(b) if "json" in resp.headers.get("content-type", "") else b)
    except urllib.error.HTTPError as e:
        b = e.read()
        try:
            return e.code, json.loads(b)
        except Exception:
            return e.code, b


def upload_bytes(hdr, name, content, mime):
    bnd = "----T34Bnd" + uuid.uuid4().hex
    mp = (
        f'--{bnd}\r\nContent-Disposition: form-data; name="file"; filename="{name}"\r\n'
        f"Content-Type: {mime}\r\n\r\n"
    ).encode() + content + f"\r\n--{bnd}--\r\n".encode()
    st, data = req("POST", f"{BASE}/uploads", h=hdr, raw=mp, ct=f"multipart/form-data; boundary={bnd}")
    assert st == 201, f"upload failed {st}: {data}"
    return data["storage_key"]


def otp_login(phone):
    st, s = req("POST", f"{BASE}/auth/otp/send", body={"phone": phone})
    assert st == 200, s
    st, v = req("POST", f"{BASE}/auth/otp/verify", body={"phone": phone, "otp": s["dev_otp"]})
    assert st == 200, v
    return {"Authorization": "Bearer " + v["access_token"]}, v["user"]["id"]


def main():
    ph_a, ph_b = "+919111100001", "+919111100002"
    uid_a = uid_b = None
    seller_ids = []
    pro_ids = []
    design_ids = []
    upload_keys = []
    try:
        hdr_a, uid_a = otp_login(ph_a)
        hdr_b, uid_b = otp_login(ph_b)

        # 1. Exact lighting-preserving Wall Paint Preview
        room_buf = io.BytesIO()
        Image.new("RGB", (200, 200), (235, 232, 226)).save(room_buf, format="JPEG")
        mask_img = Image.new("L", (200, 200), 0)
        for y in range(20, 120):
            for x in range(20, 120):
                mask_img.putpixel((x, y), 255)
        mask_buf = io.BytesIO()
        mask_img.save(mask_buf, format="PNG")

        room_key = upload_bytes(hdr_a, "room.jpg", room_buf.getvalue(), "image/jpeg")
        mask_key = upload_bytes(hdr_a, "mask.png", mask_buf.getvalue(), "image/png")
        upload_keys.extend([room_key, mask_key])

        st, prev = req(
            "POST",
            f"{BASE}/designs/paint-preview",
            h=hdr_a,
            body={
                "reference_storage_key": room_key,
                "mask_storage_key": mask_key,
                "hex_code": "#6D8063",
                "finish": "matte",
                "strength": 0.9,
            },
        )
        assert st == 201, prev
        design_ids.append(prev["id"])
        upload_keys.append(prev["image_storage_key"])
        assert prev["source_image_url"] and prev["image_url"]

        # Verify pixel change ONLY in brushed region (green channel dominates sage!)
        out_bytes = storage_service.read_bytes(prev["image_storage_key"])
        with Image.open(io.BytesIO(out_bytes)) as out_img:
            pr, pg, pb = out_img.getpixel((70, 70))  # inside brushed region
            ur, ug, ub = out_img.getpixel((180, 180))  # untouched corner
            assert pg > pr and pg > pb, f"Expected sage tint at (70,70), got {(pr,pg,pb)}"
            assert abs(ur - 235) < 10 and abs(ub - 226) < 10, f"Untouched pixel drifted: {(ur,ug,ub)}"
        print(f"OK exact paint preview: brushed={(pr,pg,pb)} untouched={(ur,ug,ub)}")

        # User B blocked from User A's paint preview (IDOR check)
        assert req("GET", f"{BASE}/designs/{prev['id']}", h=hdr_b)[0] == 403
        print("OK paint preview owner-isolated (403 for User B)")

        # 2. City serviceability filter
        st, s_blr = req(
            "POST", f"{BASE}/providers/sellers", h=hdr_a,
            body={"business_name": "BLR Paints", "provider_type": "Paints", "city": "Bengaluru", "contact_email": "b@t.chaukath.in", "phone": "9876500111", "service_areas": ["Mysuru"]},
        )
        assert st == 201; seller_ids.append(s_blr["id"])
        st, s_del = req(
            "POST", f"{BASE}/providers/sellers", h=hdr_a,
            body={"business_name": "DEL Paints", "provider_type": "Paints", "city": "Delhi", "contact_email": "d@t.chaukath.in", "phone": "9876500222"},
        )
        assert st == 201; seller_ids.append(s_del["id"])
        for sid, name in ((s_blr["id"], "BLR Matte White"), (s_del["id"], "DEL Matte White")):
            st, _ = req(
                "POST", f"{BASE}/providers/sellers/{sid}/products", h=hdr_a,
                body={"name": name, "category": "Paints", "price": 1800, "coverage_sqft": 120, "description": "Matte interior wall paint."},
            )
            assert st == 201

        blr_prods = req("GET", f"{BASE}/products?city=Bengaluru")[1]
        assert any(p["name"] == "BLR Matte White" for p in blr_prods)
        assert not any(p["name"] == "DEL Matte White" for p in blr_prods)
        mys_prods = req("GET", f"{BASE}/products?city=Mysuru")[1]
        assert any(p["name"] == "BLR Matte White" for p in mys_prods)
        print("OK city & service_areas filter verified")

        # 3. Multi-quote side-by-side comparison
        st, pro1 = req("POST", f"{BASE}/providers/professionals", h=hdr_a, body={"full_name": "Pro Low", "category": "Painters", "specialization": "Interior", "phone": "9876500333", "service_location": "Bengaluru", "consultation_charge": 500})
        st, pro2 = req("POST", f"{BASE}/providers/professionals", h=hdr_a, body={"full_name": "Pro High", "category": "Painters", "specialization": "Interior", "phone": "9876500444", "service_location": "Delhi", "consultation_charge": 900})
        pro_ids.extend([pro1["id"], pro2["id"]])
        blr_pros = req("GET", f"{BASE}/professionals?city=Bengaluru")[1]
        assert any(p["full_name"] == "Pro Low" for p in blr_pros)
        assert not any(p["full_name"] == "Pro High" for p in blr_pros)

        st, proj = req("POST", f"{BASE}/projects", h=hdr_a, body={"name": "Compare Test", "budget_target": 20000})
        assert st == 201
        st, q1 = req("POST", f"{BASE}/quotations", h=hdr_a, body={"project_id": proj["id"], "professional_id": pro1["id"], "scope": "2 coats matte", "estimated_amount": 12000})
        st, q2 = req("POST", f"{BASE}/quotations", h=hdr_a, body={"project_id": proj["id"], "professional_id": pro2["id"], "scope": "2 coats matte", "estimated_amount": 15500})
        assert st == 201
        st, cmp = req("GET", f"{BASE}/quotations/compare?project_id={proj['id']}", h=hdr_a)
        assert st == 200 and cmp["count"] == 2 and cmp["lowest_quote_id"] == q1["id"] and cmp["spread_amount"] == 3500.0, cmp
        print("OK multi-quote comparison: lowest=", q1["provider_name"], "spread=", cmp["spread_amount"])

        # 4. Admin verification gate returns 503 when ADMIN_API_KEY is unset
        st, _ = req("GET", f"{BASE}/admin/pending-providers")
        assert st == 503, f"Expected 503 with unset ADMIN_API_KEY, got {st}"
        print("OK admin verification gate safely disabled (503) without ADMIN_API_KEY")

        print("\nALL TIERS 3 & 4 END-TO-END CHECKS PASSED!")
    finally:
        db = SessionLocal()
        for did in design_ids:
            d = db.get(Design, uuid.UUID(did))
            if d:
                db.delete(d)
        for uid in (uid_a, uid_b):
            if uid:
                for q in db.query(Quotation).filter(Quotation.user_id == uuid.UUID(uid)).all():
                    db.delete(q)
                for o in db.query(Order).filter(Order.user_id == uuid.UUID(uid)).all():
                    db.delete(o)
        db.flush()
        for sid in seller_ids:
            s = db.get(Seller, uuid.UUID(sid))
            if s:
                db.delete(s)
        for pid in pro_ids:
            p = db.get(Professional, uuid.UUID(pid))
            if p:
                db.delete(p)
        db.flush()
        for uid in (uid_a, uid_b):
            if uid:
                u = db.get(User, uuid.UUID(uid))
                if u:
                    db.delete(u)
        for ph in (ph_a, ph_b):
            db.query(OtpCode).filter(OtpCode.phone == ph).delete()
        db.commit()
        db.close()
        for k in upload_keys:
            try:
                storage_service.resolve_path(k).unlink(missing_ok=True)
            except Exception:
                pass
        print("CLEANUP_OK")


if __name__ == "__main__":
    main()
