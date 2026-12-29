"""Live verification for Tier 1 (exact Room Spec + door/window deduction)
and Tier 2 (hex swatches, stock, warranty, MOQ, CSV template & bulk CSV import)."""

import json
import os
import sys
import urllib.error
import urllib.request
import uuid

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.models import OtpCode, Seller, User
from app.services.room_math import compute_room_areas

BASE = "http://127.0.0.1:8000/api/v1"


def req(method, url, headers=None, body=None, raw=None, ct=None):
    hdr = dict(headers or {})
    data = raw
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        hdr["Content-Type"] = "application/json"
    elif ct:
        hdr["Content-Type"] = ct
    r = urllib.request.Request(url, data=data, headers=hdr, method=method)
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            b = resp.read()
            ctype = resp.headers.get("content-type", "")
            return resp.status, (json.loads(b) if "json" in ctype else b.decode("utf-8"))
    except urllib.error.HTTPError as e:
        b = e.read()
        try:
            return e.code, json.loads(b)
        except Exception:
            return e.code, b.decode("utf-8")


def main():
    # 1. Exact door/window deduction math
    ctx = compute_room_areas(
        {"length_ft": 12, "width_ft": 10, "height_ft": 10, "door_count": 2, "window_count": 2}
    )
    assert ctx["gross_wall_area_sqft"] == 440.0
    assert ctx["opening_deduction_sqft"] == 74.0  # 2*21 + 2*16
    assert ctx["paintable_wall_sqft"] == 366.0
    assert ctx["opening_deduction_mode"] == "from_counts"
    print("OK room_math exact deduction:", ctx["paintable_wall_sqft"], "sqft")

    phone = "+919000055566"
    st, s = req("POST", f"{BASE}/auth/otp/send", body={"phone": phone})
    assert st == 200, s
    st, v = req("POST", f"{BASE}/auth/otp/verify", body={"phone": phone, "otp": s["dev_otp"]})
    assert st == 200, v
    hdr = {"Authorization": "Bearer " + v["access_token"]}
    uid = v["user"]["id"]
    sid = None
    try:
        # 2. PATCH /conversations/{id}/room-context
        st, c = req("POST", f"{BASE}/conversations", headers=hdr, body={"title": "Spec Test"})
        assert st == 201, c
        cid = c["id"]
        st, uc = req(
            "PATCH",
            f"{BASE}/conversations/{cid}/room-context",
            headers=hdr,
            body={
                "room_type": "Bedroom",
                "length_ft": 12,
                "width_ft": 10,
                "height_ft": 10,
                "door_count": 2,
                "window_count": 2,
            },
        )
        assert st == 200 and uc["room_context_json"]["paintable_wall_sqft"] == 366.0, uc
        assert uc["active_room_type"] == "Bedroom"
        print("OK PATCH /room-context persisted:", uc["room_context_json"]["paintable_wall_sqft"], "sqft")

        # 3. Seller + CSV template + hex validation
        st, sel = req(
            "POST",
            f"{BASE}/providers/sellers",
            headers=hdr,
            body={
                "business_name": "CSV Test Store",
                "provider_type": "Paints",
                "city": "Pune",
                "contact_email": "csv@t.chaukath.in",
                "phone": "9876500000",
            },
        )
        assert st == 201, sel
        sid = sel["id"]

        st, tpl = req("GET", f"{BASE}/providers/sellers/{sid}/products/csv-template")
        assert st == 200 and "hex_code" in tpl and "coverage_sqft" in tpl
        print("OK CSV template endpoint")

        st, _ = req(
            "POST",
            f"{BASE}/providers/sellers/{sid}/products",
            headers=hdr,
            body={
                "name": "Bad Hex Paint",
                "category": "Paints",
                "price": 1500,
                "coverage_sqft": 110,
                "hex_code": "not-a-hex",
                "description": "Should reject invalid hex code.",
            },
        )
        assert st == 422, f"Expected 422 for bad hex, got {st}"
        print("OK invalid hex_code rejected (422)")

        # 4. Bulk CSV import (2 valid, 2 invalid rows)
        csv_text = (
            "name,category,brand,sku,price,unit_label,description,width_cm,depth_cm,height_cm,"
            "coverage_sqft,hex_code,color_finish,material,stock_qty,warranty_months,moq,delivery_estimate\n"
            "Sage Calm Matte,Paints,ColorCo,P-1,1950,4L bucket,Matte interior emulsion,,,,125,#6D8063,Matte,Acrylic,30,36,1,2-3 days\n"
            "Walnut Side Table,Furniture,WoodCo,F-1,6400,piece,Compact bedside table,45,40,55,,,Walnut,Wood,8,24,1,4-6 days\n"
            "Missing Coverage Paint,Paints,ColorCo,P-2,1200,4L bucket,Should fail coverage,,,,,#FFFFFF,Matte,Acrylic,10,12,1,2 days\n"
            "Invalid Hex Carpet,Carpets,RugCo,C-1,4500,piece,Should fail hex,180,120,,,#ZZZZZZ,Flatweave,Wool,5,12,1,5 days\n"
        ).encode("utf-8")
        bnd = "----CsvBnd" + uuid.uuid4().hex
        mp = (
            f'--{bnd}\r\nContent-Disposition: form-data; name="file"; filename="cat.csv"\r\n'
            f"Content-Type: text/csv\r\n\r\n"
        ).encode("utf-8") + csv_text + f"\r\n--{bnd}--\r\n".encode("utf-8")
        st, imp = req(
            "POST",
            f"{BASE}/providers/sellers/{sid}/products/import-csv",
            headers=hdr,
            raw=mp,
            ct=f"multipart/form-data; boundary={bnd}",
        )
        assert st == 201 and imp["created_count"] == 2 and imp["skipped_count"] == 2, imp
        p0 = imp["products"][0]
        assert p0["hex_code"] == "#6D8063" and p0["stock_qty"] == 30 and p0["warranty_months"] == 36
        print("OK CSV bulk import: created=2, skipped=2, error_rows=", [e["row"] for e in imp["errors"]])

        print("\nALL TIER 1 & TIER 2 BACKEND CHECKS PASSED!")
    finally:
        db = SessionLocal()
        if sid:
            s_row = db.get(Seller, uuid.UUID(sid))
            if s_row:
                db.delete(s_row)
        u_row = db.get(User, uuid.UUID(uid))
        if u_row:
            db.delete(u_row)
        db.query(OtpCode).filter(OtpCode.phone == phone).delete()
        db.commit()
        db.close()
        print("CLEANUP_OK")


if __name__ == "__main__":
    main()
