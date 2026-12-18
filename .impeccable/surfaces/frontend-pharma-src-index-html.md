---
version: 1
slug: "frontend-pharma-src-index-html"
primary_target: "frontend/pharma/src/index.html"
related_targets: ["frontend/pharma/src/app/index.html","frontend/pharma/src/p/index.html"]
---

Surface: Maneeo Pharmacy landing page at pharma.maneeo.shop/ (frontend/pharma/src/index.html). Mode: Persuade.
Audience: UP neighbourhood chemists on Android, often from a WhatsApp forward; hospital pharmacies second.
Action: "Make this page — free" (phone sign-up, carrying the typed shop name and district); WhatsApp us as the fallback.
Full brief: docs/superpowers/specs/2026-12-18-maneeo-pharmacy-frontend-brief.md. Sibling surfaces in the same world: /app/ (dashboard), /p/<slug> (public page), the printed counter sign.

## Direction contract
THESIS: The visitor's own pharmacy website appears while they type their shop's name. The page refuses the compliance-vendor default of a scare headline, a feature grid and a pricing table.
OWN-WORLD:
- Maneeo family, in a calmer clinical tone. The hero is a committed field of Maneeo green #246B45, the colour of every Indian chemist's green cross.
- Previews sit on white #FFFFFF paper. Hairlines are #D8D2C6. Turmeric #D8892B is reserved for "stale" and "missing".
- Type: Baloo 2 800 for headlines only, Mukta for everything else, with tabular figures in tables.
- Round controls (999px) and 20px cards.
- The counter sign is drawn as a real printed object: a white card with a thick green border and a QR code.
STORY: I type my shop's name and see my real page and counter sign. Licence, pharmacist and weekly stock are all that's left. It's free, so I sign up.
FIRST VIEWPORT:
- The headline and the "Your shop's name" field with a district picker sit left, on green.
- A phone showing the live public page sits right, with the counter sign tucked under it, both on white.
- The four-item checklist sits below the phone.
- The primary button is directly under the field. On mobile the order is field, button, phone, then sign.
FORM: Live preview (type your shop name), user-pinned over the dealt "inspector's checklist"; candidate 4 of 7; seed key ba4acc3f.
FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
