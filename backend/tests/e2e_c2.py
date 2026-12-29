import json, os, sys, urllib.error, urllib.request, uuid

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from app.core.database import SessionLocal
from app.models import OtpCode, User

BASE = "http://127.0.0.1:8000/api/v1"


def req(m, u, h=None, b=None):
    hdr = dict(h or {})
    d = json.dumps(b).encode() if b is not None else None
    if d:
        hdr["Content-Type"] = "application/json"
    r = urllib.request.Request(u, data=d, headers=hdr, method=m)
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, json.loads(resp.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read())


ph = "+919000099900"
st, s = req("POST", f"{BASE}/auth/otp/send", b={"phone": ph})
assert st == 200, s
st, v = req("POST", f"{BASE}/auth/otp/verify", b={"phone": ph, "otp": s["dev_otp"]})
assert st == 200, v
h = {"Authorization": "Bearer " + v["access_token"]}
uid = v["user"]["id"]
try:
    st, c = req("POST", f"{BASE}/conversations", h=h, b={"title": "C2 Scan + Furniture"})
    assert st == 201, c
    cid = c["id"]
    st, res = req(
        "POST",
        f"{BASE}/conversations/{cid}/room-scan",
        h=h,
        b={
            "room_type": "Study",
            "sensor_type": "arcore_depth",
            "length_ft": 12,
            "width_ft": 10,
            "height_ft": 9.5,
            "walls": [
                {"label": "North", "length_ft": 12, "confirmed": True, "openings": []},
                {"label": "East", "length_ft": 10, "confirmed": True, "openings": []},
                {"label": "South", "length_ft": 12, "confirmed": False, "openings": []},
                {"label": "West", "length_ft": 10, "confirmed": False, "openings": []},
            ],
            "placed_furniture": [
                {
                    "name": "Oak Desk",
                    "width_ft": 3.3,
                    "depth_ft": 1.6,
                    "height_ft": 2.5,
                    "x_ft": 0.5,
                    "z_ft": 0.5,
                    "color_hex": "#9C724A",
                    "rotated": False,
                }
            ],
        },
    )
    assert st == 200 and len(res["room_context"]["placed_furniture"]) == 1, res
    assert res["room_context"]["scan_sensor"] == "arcore_depth"
    print("OK C2 room-scan + placed_furniture persisted")
finally:
    db = SessionLocal()
    u = db.get(User, uuid.UUID(uid))
    if u:
        db.delete(u)
    db.query(OtpCode).filter(OtpCode.phone == ph).delete()
    db.commit()
    db.close()
    print("CLEANUP_OK")
