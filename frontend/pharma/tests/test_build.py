"""Build tests for the Maneeo Pharmacy frontend (frontend/dist-pharma)."""

from __future__ import annotations

import json
import re
import subprocess
import sys
import unittest
from html.parser import HTMLParser
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
FRONTEND = REPO / "frontend"
BUILD_SCRIPT = FRONTEND / "scripts" / "build.py"
DIST_PHARMA = FRONTEND / "dist-pharma"
VENDOR_LOCK = FRONTEND / "pharma" / "VENDOR.lock.json"


class _InlineAuditParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.inline_scripts: list[dict[str, str | None]] = []
        self.inline_styles: list[tuple[str, str]] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        attr_map = dict(attrs)
        if tag.lower() == "script":
            has_src = "src" in attr_map and bool(attr_map["src"])
            script_type = (attr_map.get("type") or "").strip().lower()
            if not has_src and script_type != "application/json":
                self.inline_scripts.append(attr_map)
        if "style" in attr_map:
            self.inline_styles.append((tag, attr_map.get("style") or ""))


class PharmaBuildTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        proc = subprocess.run(
            [sys.executable, "-I", str(BUILD_SCRIPT), "--only", "pharma"],
            cwd=str(REPO),
            capture_output=True,
            text=True,
        )
        cls.build_proc = proc

    def test_outputs_exist(self) -> None:
        self.assertEqual(
            self.build_proc.returncode,
            0,
            f"build.py --only pharma failed:\nstdout:\n{self.build_proc.stdout}\nstderr:\n{self.build_proc.stderr}",
        )
        required = [
            DIST_PHARMA / "index.html",
            DIST_PHARMA / "app" / "index.html",
            DIST_PHARMA / "p" / "index.html",
            DIST_PHARMA / "404.html",
            DIST_PHARMA / "fonts" / "fonts.css",
        ]
        for path in required:
            self.assertTrue(path.is_file(), f"missing built file: {path}")

        self.assertTrue(VENDOR_LOCK.is_file(), f"missing vendor lock: {VENDOR_LOCK}")
        lock = json.loads(VENDOR_LOCK.read_text(encoding="utf-8"))
        firebase_files = [
            entry["path"]
            for entry in lock.get("files", [])
            if "firebase-app.js" in entry["path"] or "firebase-auth.js" in entry["path"]
        ]
        self.assertEqual(
            len(firebase_files),
            2,
            f"expected firebase-app.js and firebase-auth.js in VENDOR.lock.json, got {firebase_files}",
        )
        for rel in firebase_files:
            # rel is relative to frontend/pharma/src/
            built = DIST_PHARMA / rel
            self.assertTrue(built.is_file(), f"missing vendored Firebase file in dist: {built}")

    def test_no_tokens_left(self) -> None:
        self.assertEqual(self.build_proc.returncode, 0, self.build_proc.stderr)
        html_files = list(DIST_PHARMA.rglob("*.html"))
        self.assertGreaterEqual(len(html_files), 4)
        for path in html_files:
            text = path.read_text(encoding="utf-8")
            self.assertNotIn("{{", text, f"unfilled token left in {path}")

    def test_landing_and_public_do_not_load_firebase(self) -> None:
        self.assertEqual(self.build_proc.returncode, 0, self.build_proc.stderr)
        for rel in ("index.html", "p/index.html"):
            text = (DIST_PHARMA / rel).read_text(encoding="utf-8").lower()
            self.assertNotIn("firebase", text, f"unexpected firebase reference in {rel}")

    def test_no_inline_script_or_style(self) -> None:
        self.assertEqual(self.build_proc.returncode, 0, self.build_proc.stderr)
        for path in DIST_PHARMA.rglob("*.html"):
            text = path.read_text(encoding="utf-8")
            parser = _InlineAuditParser()
            parser.feed(text)
            self.assertEqual(
                parser.inline_scripts,
                [],
                f"inline executable <script> found in {path}: {parser.inline_scripts}",
            )
            self.assertEqual(
                parser.inline_styles,
                [],
                f"inline style attribute found in {path}: {parser.inline_styles}",
            )
            self.assertIsNone(
                re.search(r"""\sstyle\s*=""", text, re.IGNORECASE),
                f"raw style= attribute found in {path}",
            )


if __name__ == "__main__":
    unittest.main()


class PharmaFontsTest(unittest.TestCase):
    """The rupee sign must not pull a ~100 KB Devanagari font onto English pages."""

    @classmethod
    def setUpClass(cls) -> None:
        subprocess.run(
            [sys.executable, "-I", str(FRONTEND / "scripts" / "build.py"), "--only", "pharma"],
            check=True,
            capture_output=True,
        )

    def test_rupee_sign_is_not_in_the_devanagari_subset(self) -> None:
        css = (DIST_PHARMA / "fonts" / "fonts.css").read_text(encoding="utf-8")
        faces = re.findall(r"@font-face\{[^}]*\}", css)
        devanagari = [f for f in faces if "devanagari" in f]
        self.assertTrue(devanagari)
        for face in devanagari:
            self.assertNotIn("U+20B9", face)
            self.assertIn("U+0900-097F", face)

    def test_shop_site_fonts_are_untouched(self) -> None:
        shop = (FRONTEND / "src" / "fonts" / "fonts.css").read_text(encoding="utf-8")
        self.assertIn("U+20B9", shop)
