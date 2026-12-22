"""Build the Maneeo website into frontend/dist.

Run through scripts/build.sh, which supplies Pillow. Steps:
  * copy src/ (minus _partials and _templates) into dist/
  * render /privacy and /data-deletion from app/assets/legal/*.md, the same
    files the Android app ships, so the website and the app never disagree
  * resize the illustrations into WebP sizes
  * write the browser icons, the link-preview image, robots.txt and sitemap.xml
  * fill {{TOKENS}} from site.config.json

--release refuses placeholder config values, so a deploy cannot ship them.
"""

from __future__ import annotations

import argparse
import datetime as dt
import html
import json
import os
import re
import shutil
import sys
from pathlib import Path

SITE = Path(__file__).resolve().parents[1]
REPO = SITE.parent
SRC = SITE / "src"
DIST = SITE / "dist"
PHARMA_SRC = SITE / "pharma" / "src"
DIST_PHARMA = SITE / "dist-pharma"
LEGAL = REPO / "app" / "assets" / "legal"
APP_ART = REPO / "app" / "assets" / "illustrations" / "home"
SITE_ART = SITE / "assets" / "illustrations"
BRAND = REPO / "app" / "assets" / "brand" / "maneeo"

IVORY = (247, 243, 233)

# (source file, output name, widths)
IMAGES = [
    (SITE_ART / "cta_shopkeeper.png", "cta_shopkeeper", (480, 800)),
    (APP_ART / "home_orders_green.png", "home_orders_green", (480, 800)),
    (APP_ART / "home_billing.png", "home_billing", (480, 800)),
    (APP_ART / "home_inventory.png", "home_inventory", (480, 800)),
    (APP_ART / "home_customers.png", "home_customers", (480, 800)),
    (APP_ART / "home_staff.png", "home_staff", (480, 800)),
    (APP_ART / "home_store_background.png", "home_store_background", (800, 1200)),
]

LEGAL_PAGES = [
    {
        "source": LEGAL / "privacy_policy.md",
        "path": "/privacy",
        "out": "privacy/index.html",
        "title": "Privacy Policy",
        "description": "How Maneeo, a product of Rahul Enterprise, collects, uses and protects personal data.",
        "other": '<a href="/data-deletion">How to delete your data</a>',
        "links": {"Data Deletion Policy": "/data-deletion"},
    },
    {
        "source": LEGAL / "data_deletion.md",
        "path": "/data-deletion",
        "out": "data-deletion/index.html",
        "title": "Data Deletion Policy",
        "description": "How to ask Maneeo to delete your personal data, and what is kept.",
        "other": '<a href="/privacy">Read the privacy policy</a>',
        "links": {"Privacy Policy": "/privacy"},
    },
]

PLACEHOLDER = re.compile(r"X{4,}|\[[A-Z][A-Z0-9 _/-]*\]")
EMAIL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")


class BuildError(Exception):
    pass


def load_config(release: bool) -> dict[str, str]:
    config = json.loads((SITE / "site.config.json").read_text(encoding="utf-8"))
    for key in ("siteUrl", "whatsappNumber", "contactEmail"):
        if not str(config.get(key, "")).strip():
            raise BuildError(f"site.config.json: {key} is empty")
    config["siteUrl"] = config["siteUrl"].rstrip("/")
    number = re.sub(r"\D", "", config["whatsappNumber"])
    if PLACEHOLDER.search(config["whatsappNumber"]) or not 10 <= len(number) <= 15:
        if release:
            raise BuildError(
                "site.config.json: whatsappNumber is still a placeholder. Set the real number "
                "with country code, e.g. 919876543210, before a release deploy."
            )
        print("warning: whatsappNumber is a placeholder; WhatsApp buttons will link to #contact")
        number = ""
    config["whatsappNumberDigits"] = number
    return config


def render_legal_markdown(source: str, links: dict[str, str]) -> str:
    """Render the subset the app's parser supports: #, ##, '- ' bullets, paragraphs."""
    blocks: list[str] = []
    paragraph: list[str] = []
    bullets: list[str] = []

    def inline(text: str) -> str:
        out = html.escape(text, quote=False)
        out = EMAIL.sub(lambda m: f'<a href="mailto:{m.group(0)}">{m.group(0)}</a>', out)
        for phrase, href in links.items():
            out = out.replace(phrase, f'<a href="{href}">{phrase}</a>')
        return out

    def flush() -> None:
        if paragraph:
            text = " ".join(paragraph)
            css = ' class="updated"' if text.startswith("Last updated:") else ""
            blocks.append(f"<p{css}>{inline(text)}</p>")
            paragraph.clear()
        if bullets:
            items = "".join(f"<li>{inline(b)}</li>" for b in bullets)
            blocks.append(f"<ul>{items}</ul>")
            bullets.clear()

    for raw in source.splitlines():
        line = raw.strip()
        if not line:
            flush()
        elif line.startswith("## "):
            flush()
            blocks.append(f"<h2>{html.escape(line[3:].strip())}</h2>")
        elif line.startswith("# "):
            flush()
            blocks.append(f"<h1>{html.escape(line[2:].strip())}</h1>")
        elif line.startswith("- "):
            if paragraph:
                flush()
            bullets.append(line[2:].strip())
        else:
            if bullets:
                flush()
            paragraph.append(line)
    flush()
    return "\n".join(blocks)


def fill(template: str, tokens: dict[str, str]) -> str:
    for key, value in tokens.items():
        template = template.replace("{{" + key + "}}", value)
    left = re.findall(r"\{\{[A-Z_]+\}\}", template)
    if left:
        raise BuildError(f"unfilled template tokens: {sorted(set(left))}")
    return template


def build_images() -> None:
    from PIL import Image

    out = DIST / "img"
    out.mkdir(parents=True, exist_ok=True)
    for source, name, widths in IMAGES:
        if not source.exists():
            raise BuildError(f"missing illustration: {source.relative_to(REPO)}")
        with Image.open(source) as im:
            im = im.convert("RGBA")
            for width in widths:
                w = min(width, im.width)
                h = round(im.height * w / im.width)
                im.resize((w, h), Image.Resampling.LANCZOS).save(
                    out / f"{name}-{width}.webp", "WEBP", quality=82, method=6
                )


def build_icons_and_preview() -> None:
    from PIL import Image

    shutil.copyfile(BRAND / "exact" / "maneeo-mark-exact.svg", DIST / "icon.svg")
    (DIST / "brand").mkdir(exist_ok=True)
    shutil.copyfile(BRAND / "exact" / "maneeo-lockup-exact.svg", DIST / "brand" / "maneeo-lockup.svg")
    with Image.open(BRAND / "store" / "maneeo-play-store-512.png") as icon:
        icon = icon.convert("RGB")
        icon.resize((180, 180), Image.Resampling.LANCZOS).save(DIST / "apple-touch-icon.png")
        icon.resize((32, 32), Image.Resampling.LANCZOS).save(DIST / "favicon.ico")

        # Link preview for WhatsApp and social shares: the mark beside the counter.
        card = Image.new("RGB", (1200, 630), IVORY)
        with Image.open(SITE_ART / "hero_counter.png") as counter:
            counter = counter.convert("RGBA")
            ch = 560
            cw = round(counter.width * ch / counter.height)
            counter = counter.resize((cw, ch), Image.Resampling.LANCZOS)
            card.paste(counter, (1200 - cw + 60, 630 - ch - 20), counter)
        mark = icon.resize((300, 300), Image.Resampling.LANCZOS)
        card.paste(mark, (40, 165))
        card.save(DIST / "og.png", optimize=True)


def build(release: bool, site_url: str | None = None) -> None:
    """Build into a staging folder, then swap it in, so an interrupted build
    never leaves a half-written dist/ behind."""
    global DIST
    final = DIST
    staging = SITE / ".dist-staging"
    if staging.exists():
        shutil.rmtree(staging)
    DIST = staging
    try:
        _build(release, site_url)
    finally:
        DIST = final
    if final.exists():
        shutil.rmtree(final)
    staging.rename(final)
    size = sum(p.stat().st_size for p in final.rglob("*") if p.is_file())
    print(f"built {final.relative_to(REPO)} ({size / 1024:.0f} KB)")


def _build(release: bool, site_url: str | None) -> None:
    config = load_config(release)
    if site_url:
        config["siteUrl"] = site_url.rstrip("/")
    shutil.copytree(SRC, DIST, ignore=shutil.ignore_patterns("_partials", "_templates"))

    tokens = {
        "SITE_URL": config["siteUrl"],
        "CONTACT_EMAIL": html.escape(config["contactEmail"]),
        "WHATSAPP_NUMBER": config["whatsappNumberDigits"],
        "YEAR": str(dt.date.today().year),
    }
    tokens["FOOTER"] = fill((SRC / "_partials" / "footer.html").read_text(encoding="utf-8"), tokens)

    for name in ("index.html", "404.html"):
        page = DIST / name
        page.write_text(fill(page.read_text(encoding="utf-8"), tokens), encoding="utf-8")

    template = (SRC / "_templates" / "legal.html").read_text(encoding="utf-8")
    for spec in LEGAL_PAGES:
        source = spec["source"].read_text(encoding="utf-8")
        if PLACEHOLDER.search(source):
            raise BuildError(f"{spec['source'].relative_to(REPO)} still contains placeholders")
        page_tokens = dict(tokens)
        page_tokens.update(
            TITLE=spec["title"],
            DESCRIPTION=spec["description"],
            PATH=spec["path"],
            BODY=render_legal_markdown(source, spec["links"]),
            OTHER=spec["other"],
        )
        out = DIST / spec["out"]
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(fill(template, page_tokens), encoding="utf-8")

    build_images()
    build_icons_and_preview()

    today = dt.date.today().isoformat()
    urls = ["/", "/privacy", "/data-deletion"]
    sitemap = "".join(
        f"<url><loc>{config['siteUrl']}{u}</loc><lastmod>{today}</lastmod></url>" for u in urls
    )
    (DIST / "sitemap.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{sitemap}</urlset>\n',
        encoding="utf-8",
    )
    (DIST / "robots.txt").write_text(
        f"User-agent: *\nAllow: /\nSitemap: {config['siteUrl']}/sitemap.xml\n", encoding="utf-8"
    )


def load_pharma_config(release: bool, site_url: str | None = None) -> dict[str, object]:
    raw = json.loads((SITE / "site.config.json").read_text(encoding="utf-8"))
    pharma = raw.get("pharma")
    if not isinstance(pharma, dict):
        raise BuildError("site.config.json: missing pharma object")

    if site_url is not None:
        resolved_site_url = site_url.strip().rstrip("/")
        if not resolved_site_url:
            raise BuildError("--pharma-site-url is empty")
    else:
        resolved_site_url = str(pharma.get("siteUrl", "")).strip().rstrip("/")
        if not resolved_site_url:
            raise BuildError("site.config.json: pharma.siteUrl is empty")
    if release and not resolved_site_url.startswith("https://"):
        raise BuildError(
            f"pharma siteUrl must start with https:// in --release mode: {resolved_site_url}"
        )

    wa_raw = str(pharma.get("whatsappNumber", "")).strip()
    wa_digits = re.sub(r"\D", "", wa_raw)
    if wa_raw and (PLACEHOLDER.search(wa_raw) or not 10 <= len(wa_digits) <= 15):
        if release:
            raise BuildError(
                "site.config.json: pharma.whatsappNumber is invalid; leave it empty or set 10-15 digits"
            )
        wa_digits = ""
    wa_href = f"https://wa.me/{wa_digits}" if wa_digits else ""

    if os.environ.get("PHARMA_DEV") == "1":
        fb_config: dict[str, str] = {
            "emulator": "http://127.0.0.1:9099",
            "projectId": "demo-maneeo-pharma",
            "apiKey": "demo-key",
        }
    else:
        fb_raw = pharma.get("firebase")
        if not isinstance(fb_raw, dict):
            fb_raw = {}
        fb_config = {
            "apiKey": str(fb_raw.get("apiKey", "")).strip(),
            "authDomain": str(fb_raw.get("authDomain", "")).strip(),
            "projectId": str(fb_raw.get("projectId", "")).strip(),
            "appId": str(fb_raw.get("appId", "")).strip(),
        }
        if not fb_config["apiKey"]:
            print("warning: pharma Firebase web config is empty; sign-in will show the not-ready message")

    return {
        "siteUrl": resolved_site_url,
        "whatsappHref": wa_href,
        "firebase": fb_config,
    }


def build_pharma(release: bool, site_url: str | None = None) -> None:
    """Build the Maneeo Pharmacy site into frontend/dist-pharma via staging-then-swap."""
    final = DIST_PHARMA
    staging = SITE / ".dist-pharma-staging"
    if staging.exists():
        shutil.rmtree(staging)
    try:
        _build_pharma(staging, release, site_url)
    except Exception:
        if staging.exists():
            shutil.rmtree(staging)
        raise
    if final.exists():
        shutil.rmtree(final)
    staging.rename(final)
    size = sum(p.stat().st_size for p in final.rglob("*") if p.is_file())
    print(f"built {final.relative_to(REPO)} ({size / 1024:.0f} KB)")


def _build_pharma(out: Path, release: bool, site_url: str | None = None) -> None:
    config = load_pharma_config(release, site_url)
    shutil.copytree(PHARMA_SRC, out)

    fonts_src = SRC / "fonts"
    if not fonts_src.is_dir():
        raise BuildError(f"missing fonts directory: {fonts_src.relative_to(REPO)}")
    shutil.copytree(fonts_src, out / "fonts", dirs_exist_ok=True)
    # The Devanagari subsets also claim the rupee sign (U+20B9), so any price
    # on an English pharmacy page downloaded a ~100 KB Hindi font for one
    # glyph. Drop it from those ranges in the pharmacy copy only; the phone's
    # own font draws the sign. The shop site's fonts.css is left as it is.
    fonts_css = out / "fonts" / "fonts.css"
    fonts_css.write_text(
        re.sub(r",\s*U\+20B9(?=[,;}\s])", "", fonts_css.read_text(encoding="utf-8")),
        encoding="utf-8",
    )

    mark_svg = BRAND / "exact" / "maneeo-mark-exact.svg"
    if mark_svg.is_file():
        shutil.copyfile(mark_svg, out / "icon.svg")
    lockup_svg = BRAND / "exact" / "maneeo-lockup-exact.svg"
    if lockup_svg.is_file():
        (out / "brand").mkdir(exist_ok=True)
        shutil.copyfile(lockup_svg, out / "brand" / "maneeo-lockup.svg")

    base_tokens = {
        "PHARMA_URL": str(config["siteUrl"]),
        "WHATSAPP_HREF": str(config["whatsappHref"]),
        "YEAR": str(dt.date.today().year),
    }
    firebase_json = json.dumps(config["firebase"], separators=(",", ":")).replace("<", "\\u003c")

    for html_file in sorted(out.rglob("*.html")):
        rel = html_file.relative_to(out).as_posix()
        tokens = dict(base_tokens)
        if rel == "app/index.html":
            tokens["FIREBASE_CONFIG_JSON"] = firebase_json
        text = html_file.read_text(encoding="utf-8")
        html_file.write_text(fill(text, tokens), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--release", action="store_true", help="refuse placeholder config values")
    parser.add_argument("--site-url", help="override the canonical site URL")
    parser.add_argument("--pharma-site-url", help="override the canonical pharmacy site URL")
    parser.add_argument(
        "--only",
        choices=("site", "pharma"),
        help="build only the shop site or only the pharmacy site",
    )
    args = parser.parse_args()
    try:
        if args.only in (None, "site"):
            build(args.release, args.site_url)
        if args.only in (None, "pharma"):
            build_pharma(args.release, args.pharma_site_url)
    except BuildError as error:
        print(f"build failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
