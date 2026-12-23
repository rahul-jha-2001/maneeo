"""Idempotent dev seed and end-to-end smoke test for Maneeo Pharmacy.

Uses only the Python standard library. Talks ONLY to the local Firebase Auth
emulator (demo-maneeo-pharma) and the local pharma API.

Usage:
  python3 -I frontend/scripts/pharma_dev_seed.py \
    --api http://127.0.0.1:8091 \
    --emulator http://127.0.0.1:9099
"""

from __future__ import annotations

import argparse
import csv
import io
import json
import struct
import sys
import urllib.error
import urllib.request
import uuid
import zlib
from typing import Any

PROJECT_ID = "demo-maneeo-pharma"
DEFAULT_PHONE = "+919999900001"
DEFAULT_NAME = "Sharma Medical Store"
DEFAULT_OWNER_NAME = "Rajesh Sharma"
DEFAULT_DISTRICT = "Lucknow"


def make_png(width: int = 96, height: int = 96, rgb: tuple[int, int, int] = (36, 107, 69)) -> bytes:
    """Generate a valid solid-colour RGB PNG with a subtle lighter inner disc (stdlib only)."""
    cx, cy = width / 2, height / 2
    r2 = (min(width, height) * 0.32) ** 2
    raw = bytearray()
    for y in range(height):
        raw.append(0)  # filter type 0
        for x in range(width):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r2:
                raw.extend((247, 243, 233))
            else:
                raw.extend(rgb)

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
        + chunk(b"IEND", b"")
    )


def http_json(
    method: str,
    url: str,
    *,
    body: Any = None,
    headers: dict[str, str] | None = None,
    expected: tuple[int, ...] = (200,),
) -> Any:
    hdrs = dict(headers or {})
    data: bytes | None = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        hdrs.setdefault("Content-Type", "application/json")
    req = urllib.request.Request(url, data=data, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            status = resp.status
            raw = resp.read()
    except urllib.error.HTTPError as err:
        err_body = err.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"{method} {url} -> HTTP {err.code}: {err_body}") from None
    if status not in expected:
        raise RuntimeError(f"{method} {url} -> unexpected HTTP {status} (expected {expected})")
    if not raw:
        return None
    return json.loads(raw.decode("utf-8"))


def http_multipart(
    url: str,
    *,
    fields: dict[str, str],
    file_field: str,
    filename: str,
    content_type: str,
    file_bytes: bytes,
    headers: dict[str, str],
    expected: tuple[int, ...] = (200, 201),
) -> Any:
    boundary = f"----ManeeoSeed{uuid.uuid4().hex}"
    parts: list[bytes] = []
    for k, v in fields.items():
        parts.append(
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"\r\n\r\n{v}\r\n".encode("utf-8")
        )
    parts.append(
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="{file_field}"; filename="{filename}"\r\n'
            f"Content-Type: {content_type}\r\n\r\n"
        ).encode("utf-8")
        + file_bytes
        + b"\r\n"
    )
    parts.append(f"--{boundary}--\r\n".encode("utf-8"))
    payload = b"".join(parts)

    hdrs = dict(headers)
    hdrs["Content-Type"] = f"multipart/form-data; boundary={boundary}"
    req = urllib.request.Request(url, data=payload, headers=hdrs, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            status = resp.status
            raw = resp.read()
    except urllib.error.HTTPError as err:
        err_body = err.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"POST {url} -> HTTP {err.code}: {err_body}") from None
    if status not in expected:
        raise RuntimeError(f"POST {url} -> unexpected HTTP {status}")
    return json.loads(raw.decode("utf-8"))


def sign_in_emulator(emulator: str, phone: str) -> str:
    emu = emulator.rstrip("/")
    send_res = http_json(
        "POST",
        f"{emu}/identitytoolkit.googleapis.com/v1/accounts:sendVerificationCode?key=demo-key",
        body={"phoneNumber": phone, "recaptchaToken": "fake-recaptcha"},
        expected=(200,),
    )
    session_info = send_res["sessionInfo"]

    codes_res = http_json(
        "GET",
        f"{emu}/emulator/v1/projects/{PROJECT_ID}/verificationCodes",
        expected=(200,),
    )
    code = None
    for entry in reversed(codes_res.get("verificationCodes", [])):
        if entry.get("sessionInfo") == session_info or entry.get("phoneNumber") == phone:
            code = entry.get("code")
            break
    if not code:
        raise RuntimeError(f"No verification code found in emulator for {phone}")

    signin_res = http_json(
        "POST",
        f"{emu}/identitytoolkit.googleapis.com/v1/accounts:signInWithPhoneNumber?key=demo-key",
        body={"sessionInfo": session_info, "code": code},
        expected=(200,),
    )
    token = signin_res.get("idToken")
    if not token:
        raise RuntimeError("Emulator sign-in returned no idToken")
    return str(token)


def generate_medicines_csv(count: int = 60) -> bytes:
    base_meds = [
        ("Paracetamol", "Acetaminophen", "500mg", "Tablet", "Cipla", "10 tabs", "strip", 140, 3200),
        ("Dolo", "Paracetamol", "650mg", "Tablet", "Micro Labs", "15 tabs", "strip", 180, 3400),
        ("Amoxicillin", "Amoxicillin", "500mg", "Capsule", "Alkem", "10 caps", "strip", 65, 9800),
        ("Augmentin Duo", "Amoxicillin + Clavulanic Acid", "625mg", "Tablet", "GSK", "10 tabs", "strip", 42, 22300),
        ("Azithral", "Azithromycin", "500mg", "Tablet", "Alembic", "5 tabs", "strip", 55, 13200),
        ("Metformin", "Metformin HCl", "500mg", "Tablet", "USV", "20 tabs", "strip", 210, 4600),
        ("Pan 40", "Pantoprazole", "40mg", "Tablet", "Alkem", "15 tabs", "strip", 95, 15500),
        ("Omez", "Omeprazole", "20mg", "Capsule", "Dr. Reddy's", "20 caps", "strip", 90, 6200),
        ("Cetirizine", "Cetirizine HCl", "10mg", "Tablet", "Cipla", "10 tabs", "strip", 120, 2100),
        ("Montair LC", "Montelukast + Levocetirizine", "10mg/5mg", "Tablet", "Cipla", "15 tabs", "strip", 48, 21500),
        ("Telma 40", "Telmisartan", "40mg", "Tablet", "Glenmark", "15 tabs", "strip", 72, 22400),
        ("Amlokind 5", "Amlodipine", "5mg", "Tablet", "Mankind", "10 tabs", "strip", 110, 2900),
        ("Ecosprin 75", "Aspirin", "75mg", "Tablet", "USV", "14 tabs", "strip", 160, 500),
        ("Shelcal 500", "Calcium + Vitamin D3", "500mg", "Tablet", "Torrent", "15 tabs", "strip", 84, 14400),
        ("Becosules", "Vitamin B Complex", "Standard", "Capsule", "Pfizer", "20 caps", "strip", 130, 5400),
        ("Combiflam", "Ibuprofen + Paracetamol", "400mg/325mg", "Tablet", "Sanofi", "20 tabs", "strip", 150, 4500),
        ("Calpol Syrup", "Paracetamol", "250mg/5ml", "Syrup", "GSK", "60ml", "bottle", 36, 4800),
        ("Benadryl", "Diphenhydramine", "14mg/5ml", "Syrup", "JNTL", "150ml", "bottle", 28, 13800),
        ("ORS Electral", "Oral Rehydration Salts", "21.8g", "Powder", "FDC", "1 sachet", "sachet", 200, 2200),
        ("Betadine", "Povidone Iodine", "5%", "Ointment", "Win-Medicare", "20g", "tube", 40, 12500),
    ]
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        ["brand_name", "generic_name", "strength", "dosage_form", "manufacturer", "pack_size", "unit", "quantity", "mrp"]
    )
    for idx in range(count):
        b = base_meds[idx % len(base_meds)]
        variant = idx // len(base_meds)
        brand = b[0] if variant == 0 else f"{b[0]} Pack {variant + 1}"
        mrp_rs = f"{b[8] / 100:.2f}"
        writer.writerow([brand, b[1], b[2], b[3], b[4], b[5], b[6], b[7] + idx, mrp_rs])
    return buf.getvalue().encode("utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Seed local Maneeo Pharmacy dev environment.")
    parser.add_argument("--api", default="http://127.0.0.1:8091", help="Pharma API base URL")
    parser.add_argument("--emulator", default="http://127.0.0.1:9099", help="Firebase Auth emulator URL")
    parser.add_argument("--frontend-url", default="http://127.0.0.1:8095", help="Frontend dev server URL")
    parser.add_argument("--phone", default=DEFAULT_PHONE, help="Owner phone (+91...)")
    parser.add_argument("--name", default=DEFAULT_NAME, help="Pharmacy name")
    parser.add_argument("--owner-name", default=DEFAULT_OWNER_NAME, help="Owner / proprietor name")
    parser.add_argument("--district", default=DEFAULT_DISTRICT, help="District name")
    args = parser.parse_args()

    api = args.api.rstrip("/")
    token = sign_in_emulator(args.emulator, args.phone)
    auth = {"Authorization": f"Bearer {token}"}

    session = http_json("POST", f"{api}/api/auth/session", body={}, headers=auth, expected=(200,))
    premises_list = session.get("premises", [])

    if premises_list:
        pid = premises_list[0]["id"]
        premises = http_json("GET", f"{api}/api/premises/{pid}", headers=auth, expected=(200,))
        if (
            premises["name"] != args.name
            or premises.get("owner_name") != args.owner_name
            or premises.get("district") != args.district
        ):
            premises = http_json(
                "PATCH",
                f"{api}/api/premises/{pid}",
                body={
                    "name": args.name,
                    "owner_name": args.owner_name,
                    "district": args.district,
                },
                headers=auth,
                expected=(200,),
            )
    else:
        premises = http_json(
            "POST",
            f"{api}/api/premises",
            body={
                "name": args.name,
                "owner_name": args.owner_name,
                "address_line1": "12 Hazratganj Main Road",
                "city": args.district,
                "district": args.district,
                "pincode": "226001",
                "jurisdiction": "IN-UP",
                "pharmacy_type": "retail",
                "contact_phone": args.phone,
            },
            headers=auth,
            expected=(201,),
        )
        pid = premises["id"]

    # 1. Ensure Form 20 licence exists
    licences = http_json("GET", f"{api}/api/premises/{pid}/licences", headers=auth, expected=(200,))
    if not licences.get("items"):
        http_json(
            "POST",
            f"{api}/api/premises/{pid}/licences",
            body={
                "licence_type": "form_20",
                "number": "UP-LKO-20-1042",
                "holder_name": "Rajesh Sharma",
                "issued_on": "2024-04-01",
                "valid_until": "2029-03-31",
                "status": "active",
            },
            headers=auth,
            expected=(201,),
        )

    # 2. Ensure active consented pharmacist with photo exists
    pharmacists = http_json("GET", f"{api}/api/premises/{pid}/pharmacists", headers=auth, expected=(200,))
    if not pharmacists.get("items"):
        photo = http_multipart(
            f"{api}/api/premises/{pid}/files",
            fields={"purpose": "pharmacist_photo"},
            file_field="file",
            filename="pharmacist.png",
            content_type="image/png",
            file_bytes=make_png(),
            headers=auth,
            expected=(201,),
        )
        http_json(
            "POST",
            f"{api}/api/premises/{pid}/pharmacists",
            body={
                "name": "Rakesh Kumar Verma",
                "registration_number": "UPPC-54821",
                "council": "UP Pharmacy Council",
                "photo_file_id": photo["id"],
                "status": "active",
                "publish_consent": True,
            },
            headers=auth,
            expected=(201,),
        )

    # 3. Ensure 60 imported medicines + 1 unknown-stock medicine exist
    meds = http_json("GET", f"{api}/api/premises/{pid}/medicines?limit=1", headers=auth, expected=(200,))
    if meds.get("total", 0) < 60:
        csv_bytes = generate_medicines_csv(60)
        preview = http_multipart(
            f"{api}/api/premises/{pid}/imports",
            fields={"mode": "full_replace"},
            file_field="file",
            filename="seed-stock.csv",
            content_type="text/csv",
            file_bytes=csv_bytes,
            headers=auth,
            expected=(201,),
        )
        if preview.get("error_count", 0) != 0:
            raise RuntimeError(f"Seed CSV had unexpected errors: {preview.get('errors')}")
        http_json(
            "POST",
            f"{api}/api/premises/{pid}/imports/{preview['job_id']}/confirm",
            body={"zero_unlisted": True, "allow_duplicate": True},
            headers=auth,
            expected=(200,),
        )
        # Add one medicine with unknown (null) stock quantity
        try:
            http_json(
                "POST",
                f"{api}/api/premises/{pid}/medicines",
                body={
                    "brand_name": "Vitamin C Chewable",
                    "generic_name": "Ascorbic Acid",
                    "strength": "500mg",
                    "dosage_form": "Tablet",
                    "manufacturer": "Abbott",
                    "pack_size": "15 tabs",
                    "unit": "strip",
                },
                headers=auth,
                expected=(201,),
            )
        except RuntimeError as err:
            if "medicine_exists" not in str(err):
                raise

    # 4. Confirm stock and publish
    http_json("POST", f"{api}/api/premises/{pid}/stock/confirm", body={}, headers=auth, expected=(200,))
    pub_headers = {**auth, "Idempotency-Key": str(uuid.uuid4())}
    http_json("POST", f"{api}/api/premises/{pid}/publication", body={}, headers=pub_headers, expected=(201,))

    slug = premises["slug"]
    public_url = f"{args.frontend_url.rstrip('/')}/p/{slug}"
    print(f"OWNER_PHONE={args.phone}")
    print(f"PREMISES_ID={pid}")
    print(f"SLUG={slug}")
    print(f"PUBLIC_URL={public_url}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
