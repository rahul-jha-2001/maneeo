"""Fills a local API with a demo society and walks through a visitor and a request.

Start the API with DEV_LOGIN=1 (see README), then:
    .venv/bin/python scripts/demo_flow.py [http://localhost:8082]
Every run makes a new builder and society. It only talks to this computer.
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


BUILDER, ADMIN, PLUMBER, OWNER, TENANT = (phone(n) for n in range(1, 6))

organization = subprocess.run(
    [sys.executable, "-m", "src.admin.cli", "create-organization"]
    + ["--name", f"Demo Builder {RUN}", "--owner-phone", BUILDER],
    check=True,
    capture_output=True,
    text=True,
    env=os.environ | {"PYTHONPATH": "."},
).stdout.split()[-1]
call("POST", "/api/auth/session", BUILDER)
society = call(
    "POST",
    f"/api/organizations/{organization}/societies",
    BUILDER,
    json={"name": f"Green Park {RUN}", "address": "Sector 1"},
)
S = f"/api/societies/{society['id']}"
call("POST", f"{S}/memberships", BUILDER, json={"name": "Asha", "phone": ADMIN, "role": "admin"})
call("POST", "/api/auth/session", ADMIN)

block = call("POST", f"{S}/blocks", ADMIN, json={"name": "A"})
flats = [
    call("POST", f"{S}/flats", ADMIN, json={"block_id": block["id"], "number": number})
    for number in ("101", "102")
]
for flat, name, number, relation in (
    (flats[0], "Meera", OWNER, "owner"),
    (flats[1], "Ravi", TENANT, "tenant"),
):
    call(
        "POST",
        f"{S}/occupancies",
        ADMIN,
        json={"flat_id": flat["id"], "name": name, "phone": number, "relation": relation},
    )
    call("POST", "/api/auth/session", number)
plumber = call(
    "POST", f"{S}/memberships", ADMIN, json={"name": "Suresh", "phone": PLUMBER, "role": "worker"}
)
call("POST", "/api/auth/session", PLUMBER)
guard = call(
    "POST", f"{S}/memberships", ADMIN, json={"name": "Balwan", "role": "guard", "pin": "482915"}
)
print("1. Society, two flats, residents and staff added")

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
    json={"id": shift, "membership_id": guard["id"], "pin": "482915", "started_at": now()},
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
    json={"version": request["version"], "membership_id": plumber["id"]},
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

print(f"\nSign in locally with: builder {BUILDER}, admin {ADMIN}, plumber {PLUMBER},")
print(f"owner {OWNER}, tenant {TENANT}. Guard PIN 482915.")
