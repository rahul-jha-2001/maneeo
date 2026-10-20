# Extracting screens for translation

Rules for moving hard-coded English out of Flutter screens into ARB messages.
Applies to English plus Hindi (`hi`) and Odia (`or`) today; more languages follow.

## Workflow

1. Sources live in `unknown/l10n_src/<area>.<locale>.json`. One area per file set:
   `<area>.en.json` holds messages plus `@key` descriptions; `<area>.hi.json` and
   `<area>.or.json` hold plain `key: translation`.
2. Every key in an area starts with that area's prefix (`billing`, `inventory`,
   `auth`, ...). Never reuse another area's key, even for "Cancel" or "Save".
3. Run `python3 tool/build_arb.py` (from `unknown/`), then `flutter gen-l10n`.
   Never edit `lib/l10n/app_*.arb` or the generated Dart by hand.
4. In widgets use `context.l10n.<key>` (`import 'package:unknown/core/l10n/l10n_context.dart'`).
   Code without a `BuildContext` receives an `AppLocalizations` or the finished string
   from its caller; do not store `BuildContext`.

## Message rules

- English text stays exactly as it is today unless it is wrong. Existing tests find
  English text and must keep passing.
- One complete sentence per message. Never join fragments in code.
- Values go in named placeholders (`{name}`, `{count}`), with a `placeholders` entry in
  the `@key` metadata. Hindi and Odia may reorder them.
- Counts use ICU `plural`: `{count, plural, =1{1 item} other{{count} items}}`.
  Always include `other`.
- Every `@key` has a `description` telling a translator where the text appears and
  what it means. Mention any term from `glossary.md`.
- Leave `₹`, number and date formatting, barcodes, product names and user data
  outside the message; pass them in as placeholders.
- Do not translate: brand/product names, "UPI", log text, test keys, `Semantics`
  identifiers that are not read aloud. Do translate `tooltip`, `semanticsLabel`,
  `hintText`, `labelText`, `helperText`, dialog titles and button text.

## Translation rules (Hindi and Odia)

- Follow `glossary.md`: bill, stock, barcode and UPI are transliterated; store, staff,
  owner, inactive are translated. One concept, one word, everywhere.
- Plain spoken register a shopkeeper uses. Use "आप" (Hindi) and "ଆପଣ" (Odia).
- Buttons are short imperatives. Errors say what happened and what to do next.
- Keep sentence endings: Hindi and Odia use "।".
- Use typographic apostrophes (’) inside Odia text; ASCII `'` can break ICU parsing.
