#!/usr/bin/env python3
"""Builds lib/l10n/app_<locale>.arb from the per-area sources in l10n_src/.

Sources are l10n_src/<area>.<locale>.json. English sources hold the messages
plus their @metadata; hi and or hold plain key -> translation. Keeping each area
in its own file lets several people extract screens at once without merge
conflicts. Run `flutter gen-l10n` afterwards.

Usage: python3 tool/build_arb.py [--check]
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "l10n_src"
OUT = ROOT / "lib" / "l10n"
LOCALES = ["en", "hi", "or"]
PLACEHOLDER = re.compile(r"\{(\w+)\}")


def load(area: str, locale: str) -> dict:
    path = SRC / f"{area}.{locale}.json"
    if not path.exists():
        sys.exit(f"missing {path.name}")
    return json.loads(path.read_text(encoding="utf-8"))


def main() -> None:
    areas = sorted({p.name.split(".")[0] for p in SRC.glob("*.en.json")})
    merged = {loc: {} for loc in LOCALES}
    errors = []
    seen = {}
    for area in areas:
        en = load(area, "en")
        keys = [k for k in en if not k.startswith("@")]
        for key in keys:
            if key in seen:
                errors.append(f"duplicate key {key!r} in {area} and {seen[key]}")
            seen[key] = area
            if "@" + key not in en:
                errors.append(f"{area}: {key} has no @{key} description")
        for loc in LOCALES:
            data = en if loc == "en" else load(area, loc)
            if loc != "en":
                missing = [k for k in keys if k not in data]
                extra = [k for k in data if k not in keys]
                if missing:
                    errors.append(f"{area}.{loc} missing {missing}")
                if extra:
                    errors.append(f"{area}.{loc} has unknown keys {extra}")
                for k in keys:
                    if k in data and set(PLACEHOLDER.findall(data[k])) != set(
                        PLACEHOLDER.findall(en[k])
                    ):
                        errors.append(f"{area}.{loc}: placeholders differ in {k}")
                    if k in data and not str(data[k]).strip():
                        errors.append(f"{area}.{loc}: {k} is empty")
            merged[loc].update(data)
    if errors:
        sys.exit("\n".join(errors))
    for loc in LOCALES:
        out = {"@@locale": loc}
        out.update(merged[loc])
        text = json.dumps(out, indent=2, ensure_ascii=False) + "\n"
        path = OUT / f"app_{loc}.arb"
        if "--check" in sys.argv:
            if path.read_text(encoding="utf-8") != text:
                sys.exit(f"{path.name} is stale; run tool/build_arb.py")
        else:
            path.write_text(text, encoding="utf-8")
    print(f"{len(seen)} messages from {len(areas)} areas")


if __name__ == "__main__":
    main()
