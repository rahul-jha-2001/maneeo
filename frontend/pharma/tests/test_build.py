"""Build tests for the Maneeo Pharmacy frontend (frontend/dist-pharma)."""

from __future__ import annotations

import json
import os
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

# These tests rebuild frontend/dist-pharma in production mode. On a developer
# machine that folder is usually the PHARMA_DEV=1 build the local site serves,
# wired to the Auth emulator; overwriting it silently sends local sign-in to the
# real Firebase project. Note which build was there and put a dev build back.
_HAD_DEV_BUILD = False


def _is_dev_build() -> bool:
    app_html = DIST_PHARMA / "app" / "index.html"
    return app_html.is_file() and '"emulator"' in app_html.read_text(encoding="utf-8")


def setUpModule() -> None:
    global _HAD_DEV_BUILD
    _HAD_DEV_BUILD = _is_dev_build()


def tearDownModule() -> None:
    if _HAD_DEV_BUILD:
        subprocess.run(
            [sys.executable, "-I", str(BUILD_SCRIPT), "--only", "pharma"],
            cwd=str(REPO),
            check=True,
            capture_output=True,
            env={**os.environ, "PHARMA_DEV": "1"},
        )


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


class _BalanceParser(HTMLParser):
    VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"}

    def __init__(self) -> None:
        super().__init__()
        self.stack: list[tuple[str, int]] = []
        self.errors: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag not in self.VOID:
            self.stack.append((tag, self.getpos()[0]))

    def handle_startendtag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        pass

    def handle_endtag(self, tag: str) -> None:
        if tag in self.VOID:
            return
        if not self.stack or self.stack[-1][0] != tag:
            opened = self.stack[-1] if self.stack else None
            self.errors.append(f"line {self.getpos()[0]}: </{tag}> closes {opened}")
            return
        self.stack.pop()


class PharmaHtmlBalanceTest(unittest.TestCase):
    """A stray closing tag silently reflows the page; catch it at build time."""

    def test_source_pages_have_balanced_tags(self) -> None:
        for page in sorted((FRONTEND / "pharma" / "src").rglob("*.html")):
            parser = _BalanceParser()
            parser.feed(page.read_text(encoding="utf-8"))
            self.assertEqual(parser.errors, [], page.name)
            self.assertEqual(parser.stack, [], f"{page.name}: unclosed {parser.stack}")


class PharmaSiteUrlTest(unittest.TestCase):
    """Test builds must be able to override the pharmacy site URL safely."""

    def test_pharma_site_url_override(self) -> None:
        proc = subprocess.run(
            [
                sys.executable,
                "-I",
                str(BUILD_SCRIPT),
                "--release",
                "--only",
                "pharma",
                "--pharma-site-url",
                "https://pharma.test.maneeo.shop/",
            ],
            cwd=str(REPO),
            capture_output=True,
            text=True,
        )
        try:
            self.assertEqual(
                proc.returncode,
                0,
                f"build.py failed:\nstdout:\n{proc.stdout}\nstderr:\n{proc.stderr}",
            )
            html_files = sorted(DIST_PHARMA.rglob("*.html"))
            self.assertGreaterEqual(len(html_files), 4)
            for path in html_files:
                text = path.read_text(encoding="utf-8")
                self.assertIn("https://pharma.test.maneeo.shop", text, path.name)
                self.assertNotIn("https://pharma.test.maneeo.shop//", text, path.name)
                self.assertNotIn("https://pharma.maneeo.shop", text, path.name)
        finally:
            if proc.returncode == 0:
                subprocess.run(
                    [sys.executable, "-I", str(BUILD_SCRIPT), "--only", "pharma"],
                    cwd=str(REPO),
                    check=True,
                    capture_output=True,
                )

    def test_pharma_site_url_rejects_http_in_release(self) -> None:
        proc = subprocess.run(
            [
                sys.executable,
                "-I",
                str(BUILD_SCRIPT),
                "--release",
                "--only",
                "pharma",
                "--pharma-site-url",
                "http://x",
            ],
            cwd=str(REPO),
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 1, f"stdout:\n{proc.stdout}\nstderr:\n{proc.stderr}")
        self.assertIn("build failed:", proc.stderr)

    def test_site_nginx_serves_pharma_test_host(self) -> None:
        nginx_conf = (FRONTEND / "nginx.conf").read_text(encoding="utf-8")
        self.assertIn(
            "server_name pharma.maneeo.shop pharma.test.maneeo.shop pharma.localhost;",
            nginx_conf,
        )
