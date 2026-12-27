"""Fills a local API with a demo society and walks through a visitor and a request.

Start the API with DEV_LOGIN=1 (see README), then:
    .venv/bin/python scripts/demo_flow.py [http://localhost:8082]
Every run makes a new society. It only talks to this computer.
"""

import io
import os
import subprocess
import sys
import time
from datetime import UTC, datetime
from typing import Any
from urllib.parse import urlsplit
from uuid import uuid4
from zoneinfo import ZoneInfo

import httpx
from PIL import Image

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8082"
if urlsplit(BASE).hostname not in ("localhost", "127.0.0.1"):
    sys.exit("This script is only for an API on this computer")
http = httpx.Client(base_url=BASE, timeout=10)
RUN = f"{int(time.time()) % 1_000_000:06d}"


def call(method: str, path: str, who: str | None = None, **kwargs: Any) -> Any:
    headers = kwargs.pop("headers", {})
    if who:
        headers["Authorization"] = f"Bearer fake-token:{who.removeprefix('+')}:{who}"
    response = http.request(method, path, headers=headers, **kwargs)
    if response.is_error:
        sys.exit(f"{method} {path} -> {response.status_code} {response.text}")
    is_json = "json" in response.headers.get("content-type", "")
    return response.json() if is_json else response.content


def phone(n: int) -> str:
    return f"+919{RUN}{n:03d}"


def now() -> str:
    return datetime.now(UTC).isoformat()


def photo() -> dict[str, tuple[str, bytes, str]]:
    out = io.BytesIO()
    Image.new("RGB", (320, 240), (90, 140, 110)).save(out, format="JPEG")
    return {"file": ("photo.jpg", out.getvalue(), "image/jpeg")}


ADMIN, MANAGER, ACCOUNTANT, SECRETARY, PLUMBER, OWNER, LANDLORD, TENANT = (
    phone(n) for n in range(1, 9)
)

society = subprocess.run(
    [sys.executable, "-m", "src.admin.cli", "create-society", "--name", f"Green Park {RUN}"]
    + ["--admin-name", "Asha", "--admin-phone", ADMIN],
    check=True,
    capture_output=True,
    text=True,
    env=os.environ | {"PYTHONPATH": "."},
).stdout.split()[-1]
S = f"/api/societies/{society}"
call("POST", "/api/auth/session", ADMIN)

blocks = [call("POST", f"{S}/blocks", ADMIN, json={"name": name}) for name in ("A", "B")]
flats = [
    call(
        "POST",
        f"{S}/flats",
        ADMIN,
        json={"block_id": block["id"], "number": number, "area_sqft": 900},
    )
    for block in blocks
    for number in ("101", "102")
]


def staff(name: str, number: str | None, role: str, **extra: Any) -> Any:
    body = {"name": name, "phone": number, "role": role, **extra}
    added = call("POST", f"{S}/society-roles", ADMIN, json=body)
    if number:
        call("POST", "/api/auth/session", number)
    return added


staff("Mohan", MANAGER, "manager")
staff("Vikram", ACCOUNTANT, "accountant")
staff("Sunita", SECRETARY, "secretary", block_id=blocks[0]["id"])
plumber = staff("Suresh", PLUMBER, "worker")
guard = staff("Balwan", None, "guard", pin="482915")
for flat, name, number, relation, lives_here in (
    (flats[0], "Meera", OWNER, "owner", True),
    (flats[1], "Lata", LANDLORD, "owner", False),
    (flats[1], "Ravi", TENANT, "tenant", True),
):
    body = {"flat_id": flat["id"], "name": name, "phone": number, "relation": relation}
    call("POST", f"{S}/flat-users", ADMIN, json=body | {"lives_here": lives_here})
    call("POST", "/api/auth/session", number)
maid = call(
    "POST",
    f"{S}/daily-help",
    ADMIN,
    json={"name": "Meena", "relation": "maid", "flat_ids": [f["id"] for f in flats[:2]]},
)
print("1. Society with two blocks, residents, staff and a maid added")

gate = call("GET", f"{S}/gates", ADMIN)[0]  # every society starts with one
device = call(
    "POST", f"{S}/gate-devices", ADMIN, json={"gate_id": gate["id"], "label": "Gate phone"}
)
token = call("POST", "/api/gate/enrol", json={"enrol_code": device["enrol_code"]})["token"]
G = {"X-Gate-Token": token}
shift = str(uuid4())
call(
    "POST",
    "/api/gate/shifts",
    headers=G.copy(),
    json={"id": shift, "role_id": guard["id"], "pin": "482915", "started_at": now()},
)
visit, sequence = str(uuid4()), 0


def sync(kind: str, **extra: Any) -> None:
    global sequence
    sequence += 1
    event = {"id": str(uuid4()), "device_seq": sequence, "shift_id": shift, "visit_id": visit}
    event |= {"kind": kind, "occurred_at": now(), **extra}
    (result,) = call("POST", "/api/gate/sync", headers=G.copy(), json={"events": [event]})[
        "results"
    ]
    if result["status"] != "saved":
        sys.exit(f"gate event {kind}: {result}")


sync("arrived", visit={"kind": "guest", "flat_ids": [flats[0]["id"]], "visitor_name": "Amit"})
call("POST", f"/api/gate/visits/{visit}/photo", headers=G.copy(), files=photo())
alert = call("GET", "/api/me/notifications", OWNER)["items"][0]
assert alert["kind"] == "visitor_waiting", alert
seen = call("GET", f"{S}/visits/{visit}", OWNER)
assert call("GET", seen["photo"]["url"].removeprefix(BASE))[:2] == b"\xff\xd8"
call(
    "POST",
    f"{S}/visits/{visit}/decision",
    OWNER,
    json={"flat_id": flats[0]["id"], "decision": "approved"},
)
sync("entered")
sync("left")
row = call("GET", f"{S}/register/{visit}", ADMIN)
assert (row["status"], row["guard_name"]) == ("left", "Balwan"), row
print("2. Visitor photographed, approved by the resident, entered and left:")
print("   ", " > ".join(f"{e['kind']} ({e['by']})" for e in row["events"]))

category = call("GET", f"{S}/categories", TENANT)[0]
picture = call("POST", f"{S}/files", TENANT, params={"purpose": "request"}, files=photo())
request = call(
    "POST",
    f"{S}/requests",
    TENANT,
    json={
        "id": str(uuid4()),
        "flat_id": flats[1]["id"],
        "category_id": category["id"],
        "title": "Kitchen tap is leaking",
        "photo_ids": [picture["id"]],
    },
)
R = f"{S}/requests/{request['id']}"
request = call(
    "POST",
    f"{R}/assign",
    ADMIN,
    json={"version": request["version"], "role_id": plumber["id"]},
)
for who, body in (
    (PLUMBER, {"status": "visited"}),
    (PLUMBER, {"status": "waiting", "waiting_for": "part"}),
    (PLUMBER, {"status": "done"}),
    (TENANT, {"status": "closed"}),
):
    version = call("GET", R, who)["version"]
    request = call("POST", f"{R}/status", who, json={"version": version, **body})
request = call("PUT", f"{R}/rating", TENANT, json={"rating": 5})
assert (request["status"], request["rating"]) == ("closed", 5), request
print("3. Request raised with a photo, assigned, visited, waited for a part, done and closed")

for number, kind, flat in (
    ("P1", "car", flats[0]),
    ("P2", "car", None),
    ("T1", "two_wheeler", None),
):
    body = {"number": number, "kind": kind, "flat_id": flat["id"] if flat else None}
    call("POST", f"{S}/parking-slots", ADMIN, json=body)
today = datetime.now(ZoneInfo("Asia/Kolkata")).date()
for worker in (plumber, guard):
    call("PUT", f"{S}/attendance/{worker['id']}/{today}", ADMIN, json={"came_at": now()})
print("4. Parking slots added (P1 is A-101's), plumber and guard marked present")

print("\nSign in locally with:")
for who, number in (
    ("main admin Asha", ADMIN),
    ("manager Mohan", MANAGER),
    ("accountant Vikram", ACCOUNTANT),
    ("block A secretary Sunita", SECRETARY),
    ("plumber Suresh", PLUMBER),
    ("owner Meera, A-101", OWNER),
    ("landlord Lata, A-102", LANDLORD),
    ("tenant Ravi, A-102", TENANT),
):
    print(f"  {number.removeprefix('+91')}  {who}")
print(f"Guard Balwan's PIN is 482915. Maid Meena's gate code is {maid['code']}.")
