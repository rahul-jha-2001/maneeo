"""Vendor third-party browser libraries for the Maneeo Pharmacy frontend.

Downloads pinned Firebase JS SDK modular builds from gstatic (rewriting the
cross-file import in firebase-auth.js to a local relative import) and
qrcode-generator from npm via `npm pack`, then records sha256 hashes in
frontend/pharma/VENDOR.lock.json.

Usage:
  python -I frontend/scripts/vendor_pharma.py          # fetch and write lock
  python -I frontend/scripts/vendor_pharma.py --check  # verify sha256 hashes
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
from pathlib import Path

SITE = Path(__file__).resolve().parents[1]
PHARMA = SITE / "pharma"
PHARMA_SRC = PHARMA / "src"
VENDOR_DIR = PHARMA_SRC / "vendor"
LOCK_FILE = PHARMA / "VENDOR.lock.json"

FIREBASE_VERSION = "12.19.0"
FIREBASE_BASE = f"https://www.gstatic.com/firebasejs/{FIREBASE_VERSION}"
QRCODE_VERSION = "2.0.4"
QRCODE_NPM_URL = f"https://registry.npmjs.org/qrcode-generator/-/qrcode-generator-{QRCODE_VERSION}.tgz"


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    return sha256_bytes(path.read_bytes())


def fetch_url(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "maneeo-pharma-vendor/1.0"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        if resp.status != 200:
            raise RuntimeError(f"GET {url} returned HTTP {resp.status}")
        return resp.read()


def vendor_all() -> None:
    if VENDOR_DIR.exists():
        shutil.rmtree(VENDOR_DIR)
    VENDOR_DIR.mkdir(parents=True, exist_ok=True)

    entries: list[dict[str, str]] = []

    # 1. Firebase modular SDK (app + auth)
    fb_dir = VENDOR_DIR / f"firebase-{FIREBASE_VERSION}"
    fb_dir.mkdir(parents=True, exist_ok=True)

    app_url = f"{FIREBASE_BASE}/firebase-app.js"
    app_bytes = fetch_url(app_url)
    app_path = fb_dir / "firebase-app.js"
    app_path.write_bytes(app_bytes)
    entries.append(
        {
            "path": app_path.relative_to(PHARMA_SRC).as_posix(),
            "package": "firebase",
            "version": FIREBASE_VERSION,
            "url": app_url,
            "sha256": sha256_bytes(app_bytes),
        }
    )

    auth_url = f"{FIREBASE_BASE}/firebase-auth.js"
    auth_text = fetch_url(auth_url).decode("utf-8")
    rewritten_text = auth_text.replace(app_url, "./firebase-app.js")
    if rewritten_text == auth_text:
        raise RuntimeError(f"Expected {app_url} import in firebase-auth.js, but did not find it")
    if "gstatic.com/firebasejs" in rewritten_text:
        raise RuntimeError("Unexpected remaining gstatic.com/firebasejs URL in firebase-auth.js")
    auth_bytes = rewritten_text.encode("utf-8")
    auth_path = fb_dir / "firebase-auth.js"
    auth_path.write_bytes(auth_bytes)
    entries.append(
        {
            "path": auth_path.relative_to(PHARMA_SRC).as_posix(),
            "package": "firebase",
            "version": FIREBASE_VERSION,
            "url": auth_url,
            "sha256": sha256_bytes(auth_bytes),
        }
    )

    # 2. qrcode-generator via `npm pack`
    qr_dir = VENDOR_DIR / f"qrcode-generator-{QRCODE_VERSION}"
    qr_dir.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        proc = subprocess.run(
            ["npm", "pack", f"qrcode-generator@{QRCODE_VERSION}", "--quiet"],
            cwd=str(tmp_path),
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"npm pack failed: {proc.stderr.strip()}")
        tarballs = list(tmp_path.glob("qrcode-generator-*.tgz"))
        if len(tarballs) != 1:
            raise RuntimeError(f"Expected 1 tarball from npm pack, found {tarballs}")
        with tarfile.open(tarballs[0], "r:gz") as tf:
            for member_name, out_name in (
                ("package/dist/qrcode.js", "qrcode.js"),
                # Versioned, .js names: vendor files are cached for a year, so a
                # changed file needs a new URL, and .js is served as JavaScript
                # by every server (nginx did not know .mjs).
                ("package/dist/qrcode.mjs", "qrcode.esm.js"),
            ):
                extracted = tf.extractfile(member_name)
                if extracted is None:
                    raise RuntimeError(f"Missing {member_name} in {tarballs[0].name}")
                data = extracted.read()
                if b"MIT license" not in data:
                    raise RuntimeError(f"Expected MIT license header in {member_name}")
                out_path = qr_dir / out_name
                out_path.write_bytes(data)
                entries.append(
                    {
                        "path": out_path.relative_to(PHARMA_SRC).as_posix(),
                        "package": "qrcode-generator",
                        "version": QRCODE_VERSION,
                        "url": QRCODE_NPM_URL,
                        "sha256": sha256_bytes(data),
                    }
                )

    # 3. Tiny ESM wrapper for qrcode
    wrapper_path = VENDOR_DIR / f"qrcode-{QRCODE_VERSION}.js"
    wrapper_text = (
        "// ESM wrapper around vendored qrcode-generator (MIT).\n"
        f"import qrcode from './qrcode-generator-{QRCODE_VERSION}/qrcode.esm.js';\n"
        "export { qrcode };\n"
        "export default qrcode;\n"
    )
    wrapper_bytes = wrapper_text.encode("utf-8")
    wrapper_path.write_bytes(wrapper_bytes)
    entries.append(
        {
            "path": wrapper_path.relative_to(PHARMA_SRC).as_posix(),
            "package": "qrcode-generator-wrapper",
            "version": QRCODE_VERSION,
            "url": "local",
            "sha256": sha256_bytes(wrapper_bytes),
        }
    )

    lock = {
        "firebaseVersion": FIREBASE_VERSION,
        "qrcodeVersion": QRCODE_VERSION,
        "files": entries,
    }
    LOCK_FILE.write_text(json.dumps(lock, indent=2) + "\n", encoding="utf-8")
    print(f"vendored {len(entries)} files into {VENDOR_DIR.relative_to(SITE.parent)}")


def check_vendor() -> int:
    if not LOCK_FILE.is_file():
        print(f"vendor check failed: missing {LOCK_FILE}", file=sys.stderr)
        return 1
    lock = json.loads(LOCK_FILE.read_text(encoding="utf-8"))
    files = lock.get("files", [])
    if not files:
        print("vendor check failed: VENDOR.lock.json has no files", file=sys.stderr)
        return 1

    ok = True
    for entry in files:
        rel = entry["path"]
        expected = entry["sha256"]
        target = PHARMA_SRC / rel
        if not target.is_file():
            print(f"vendor check failed: missing {target}", file=sys.stderr)
            ok = False
            continue
        actual = sha256_file(target)
        if actual != expected:
            print(
                f"vendor check failed: sha256 mismatch for {rel} "
                f"(expected {expected}, got {actual})",
                file=sys.stderr,
            )
            ok = False

    if ok:
        print(f"vendor check ok ({len(files)} files verified)")
        return 0
    return 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Vendor or verify pharma frontend libraries.")
    parser.add_argument("--check", action="store_true", help="verify vendored files against VENDOR.lock.json")
    args = parser.parse_args()
    if args.check:
        return check_vendor()
    vendor_all()
    return check_vendor()


if __name__ == "__main__":
    sys.exit(main())
