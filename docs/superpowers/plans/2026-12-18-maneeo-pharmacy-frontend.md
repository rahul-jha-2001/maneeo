# Maneeo Pharmacy Frontend Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The whole pharma.maneeo.shop frontend, served from the existing `frontend/` image by its own nginx server block. It has four surfaces:
- a landing page with the live "type your shop name" preview
- the owner dashboard at `/app/`
- the public pharmacy page at `/p/<slug>`
- a printable counter sign

**Architecture:**
- **Source and build:** static HTML and CSS with vanilla ES modules, in a new source folder, `frontend/pharma/src/`. `frontend/scripts/build.py` builds it into `frontend/dist-pharma/`, reusing the shop site's self-hosted fonts.
- **Serving:** the frontend container serves `dist-pharma/` under `server_name pharma.maneeo.shop`, with shell fallbacks for `/app/*` and `/p/*`. Outer nginx sends `/api/` to `pharma-api` and everything else to `frontend:80`.
- **What loads where:** the dashboard talks to the existing pharma API with a Firebase phone-auth ID token. The landing and public pages never load Firebase.

**Tech Stack:**
- HTML5, CSS (custom properties, no framework), vanilla JS ES modules
- the Firebase JS SDK (modular, vendored from gstatic) and qrcode-generator (MIT, vendored)
- Python 3.12 stdlib, plus Pillow for the existing build
- node 22 `node --test` for the pure JS modules
- the Firebase Auth emulator, through `npx firebase-tools`, for local sign-in
- headless `google-chrome` for screenshots

**Spec:**
- **Brief:** `docs/superpowers/specs/2026-12-18-maneeo-pharmacy-frontend-brief.md`. Read it first.
- **Landing direction:** the direction contract is in `.impeccable/surfaces/frontend-pharma-src-index-html.md`, which is the landing page's surface brief.
- **API:** `docs/superpowers/specs/2026-12-18-maneeo-pharmacy-mvp-design.md` and the code in `pharma/backend/src/` are the API truth. Read the routers and schemas before calling an endpoint. Never guess a field name.

## Global Constraints

### Branch, commits and folders
- Work on branch `pharma-mvp` only.
- Never push, merge, rebase or `reset --hard`. Never switch to or modify `main`.
- Commit after each task. Do not add a `Co-Authored-By: Claude` line.
- Touch only:
  - `frontend/`
  - `store/backend/compose.yml` (only if a task says so)
  - `.github/workflows/deploy.yml`
  - `docs/superpowers/plans/2026-12-18-maneeo-pharmacy-backend.md`
  - `pharma/backend/README.md`
  - `pharma/backend/scripts/`, for dev-only scripts
- Do not change the shop site in `frontend/src/`, except where Task 1 says.
- Do not change pharma backend code under `pharma/backend/src/`. If an endpoint the dashboard needs is missing or wrong, stop that screen and write it down in the final report.

### Safety
- Never connect to a remote or production database, never ssh, and never run a deploy script.
- Use only the local Postgres on `localhost:5434`, with databases `pharma_db_dev` and `pharma_db_test`.
- For local sign-in, use the Firebase Auth emulator with project id `demo-maneeo-pharma`. Never use the real Firebase project from scripts.
- Memory on this machine is tight. Run one heavy process at a time: a Docker build, Chrome or the test suite. Close Chrome after each screenshot batch.

### Libraries and network
- No CDNs and no third-party requests at runtime, except Firebase Auth and reCAPTCHA, on `/app/` only.
- No npm build step and no bundler. No new Python dependencies in the build beyond Pillow.

### Look
Same family as Maneeo, in its own calmer tone:
- **Colours:** Maneeo green `#246B45`, green-deep, green-night `#143D28`, ivory `#F7F3E9` and paper white `#FFFFFF`, with hairlines `#D8D2C6`.
- **Turmeric:** `#D8892B` and turmeric-soft `#F8E5C7` are reserved for the states "stale" and "missing".
- **Fonts:** Baloo 2 800 for headlines only, and Mukta for everything else. Use tabular figures (`font-variant-numeric: tabular-nums`) in tables and quantities.
- **Shapes:** 999px radius on buttons and inputs, and 20px on cards.
- **No:** gradient text, glassmorphism, neon, or emoji used as icons.

### Copy
- Status is called **readiness**. Never write "compliant", "certified", "approved" or "guaranteed".
- No fear marketing. No invented counts, testimonials or competitor names. Never name an AI or LLM vendor.
- No pricing beyond "Free".
- The legal entity is **Rahul Enterprise**.
- The regulatory note is exactly: "Based on UP FSDA circular FSDA/OC/2026-27/3208 as reported. Confirm details with your drug inspector."
- Every user-visible string goes through the strings table, in English and Hindi. Hindi is a draft, and the top of `strings.js` says so in a comment.

### Data display
- Money is integer paise from the API, shown as `₹1,234.50`. Never do float maths on money; format from integers.
- Quantities are integers.
- Unknown stock shows `—`, never `0`.
- Stock is "stale" when `stock_verified_at` is more than **7 days** ago, or missing.

### Security
- Pharmacy data is rendered with `textContent` or attribute setters, never `innerHTML` with data.
- No `eval`, and no inline `<script>` or `style=""`. The CSP forbids them.

### Accessibility
- Target WCAG 2.2 AA.
- 44px minimum touch targets, a visible `:focus-visible` ring, labels on every input, and `prefers-reduced-motion` respected.
- The stale banner carries text and an icon, not colour alone.

### Before UI work
Read these two files before writing any HTML or CSS:
- `/home/rahul/.claude/skills/impeccable/reference/craft-floor.md`
- `/home/rahul/.claude/plugins/cache/claude-plugins-official/frontend-design/1.1.1/skills/frontend-design/SKILL.md`

Never copy the direction-contract text into shipped files.

## Review Focus

Each item below is pinned by a named test or check in the task that owns it.

1. **Hostile or odd shop names:** long names, Devanagari, or names containing `<script>` and `&`. They must render as plain text that wraps, on the landing preview and the public page. Pinned by `test_render_escapes_markup` in Task 2, plus the screenshot check in Task 9.
2. **The ID token expires mid-session** (after an hour). The client refreshes once on a 401 and retries. If the second try also fails, it returns to sign-in and comes back to the same route. Pinned by `api retries once after refreshing the token` in Task 5.
3. **5,000 medicines on a cheap phone:** only 50 rows render at a time, and search is debounced and runs in the browser. Pinned by `paginate caps at 50` and `filter is case- and diacritic-insensitive` in Task 2.
4. **A staff member opens an owner-only action:** the control is hidden, and a 403 `owner_only` from the API shows a plain message instead of breaking the screen. Pinned by `errorMessage maps owner_only and premises_not_found` in Task 2.
5. **Imports and double-clicks:**
   - Confirming an import with row errors is impossible.
   - Full-replace asks twice before it zeroes unlisted items.
   - A double-clicked Confirm or Publish sends one request, because the button is disabled while in flight.

   Pinned by `oncePending sends once` in Task 2, plus the manual check in Task 7.

---

### Task 1: Pharma build, vendored libraries, nginx, image and CI

**Files:**
- Modify:
  - `frontend/scripts/build.py`
  - `frontend/site.config.json`
  - `frontend/nginx.conf`
  - `frontend/Dockerfile`
  - `frontend/Dockerfile.dockerignore` (if it excludes the new folder)
  - `.github/workflows/deploy.yml`
- Create:
  - `frontend/pharma/src/index.html`, `app/index.html` and `p/index.html`: placeholder shells, filled in later tasks
  - `frontend/pharma/src/404.html`
  - `frontend/pharma/src/css/pharma.css`
  - `frontend/scripts/vendor_pharma.py`
  - `frontend/pharma/src/vendor/` (generated by the script, committed)
  - `frontend/pharma/VENDOR.lock.json`
  - `frontend/scripts/serve_pharma.py`
  - `frontend/pharma/tests/test_build.py`

**Interfaces:**

*Produces the build entry point:*
- `build_pharma(release: bool) -> None` in `build.py`. `main()` calls it after `build()`.
- `--only site|pharma` limits a build to one of the two.
- It builds through the same staging-then-swap pattern into `frontend/dist-pharma/`.

*Produces the config:* `site.config.json` gains a `"pharma"` object:
```json
"pharma": {
  "siteUrl": "https://pharma.maneeo.shop",
  "whatsappNumber": "",
  "firebase": {"apiKey": "", "authDomain": "maneeo-848b2.firebaseapp.com", "projectId": "maneeo-848b2", "appId": ""}
}
```
- An empty `whatsappNumber` hides every WhatsApp link.
- An empty `apiKey` is allowed even in `--release`. The build prints `warning: pharma Firebase web config is empty; sign-in will show the not-ready message`.

*Produces the build tokens:*
- Filled in every pharma HTML file: `{{PHARMA_URL}}`, `{{WHATSAPP_HREF}}` (empty or `https://wa.me/<digits>`) and `{{YEAR}}`.
- `{{FIREBASE_CONFIG_JSON}}` is filled only in `app/index.html`. It goes into a `<script type="application/json" id="firebase-config">`, which the CSP allows because it is not executable.
- A dev override comes from the environment. `PHARMA_DEV=1` writes `{"emulator": "http://127.0.0.1:9099", "projectId": "demo-maneeo-pharma", "apiKey": "demo-key"}` into the config.

*Produces the fonts and vendored libraries:*
- Fonts are copied from `frontend/src/fonts/` into `dist-pharma/fonts/`.
- `vendor/firebase-<ver>/firebase-app.js` and `firebase-auth.js` come from `https://www.gstatic.com/firebasejs/<ver>/`. Pin the newest stable 12.x that resolves. Rewrite the cross-file import URL in `firebase-auth.js` to `./firebase-app.js`.
- `vendor/qrcode-generator-<ver>/qrcode.js` comes from the npm package `qrcode-generator` via `npm pack`, and keeps its MIT licence header. Add a tiny ESM wrapper, `vendor/qrcode.mjs`, that exports the global.
- `VENDOR.lock.json` records each URL, version and sha256.
- `vendor_pharma.py --check` re-hashes the files and exits 1 on a mismatch.

*Produces nginx:* a second `server` block in `frontend/nginx.conf`.
- `server_name pharma.maneeo.shop pharma.localhost;` with root `/usr/share/nginx/pharma`.
- The existing block becomes `listen 80 default_server;`. Its behaviour is otherwise unchanged.
- Routes:
  - `= /` → `/index.html`
  - `= /app` → 301 `/app/`
  - `/app/` → `try_files $uri /app/index.html`
  - `/p/` → `try_files $uri /p/index.html`
  - `/` → `try_files $uri =404`, with `error_page 404 /404.html`
- Cache: `no-cache` for html, css and js, and `public, max-age=31536000, immutable` for `/vendor/` and `/fonts/`.
- The CSP sits on the pharma block only. The `/app/` location adds Firebase and reCAPTCHA (copy this exactly):
  - base: `default-src 'self'; img-src 'self' data: blob:; style-src 'self'; script-src 'self'; font-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'`
  - in `/app/`: `script-src 'self' https://www.google.com/recaptcha/ https://www.gstatic.com/recaptcha/; frame-src https://www.google.com/recaptcha/ https://recaptcha.google.com/recaptcha/ https://maneeo-848b2.firebaseapp.com; connect-src 'self' https://identitytoolkit.googleapis.com https://securetoken.googleapis.com https://www.google.com/recaptcha/`
- Keep the same `X-Content-Type-Options`, `Referrer-Policy`, `X-Frame-Options` and `Permissions-Policy` headers.

*Produces the image:* `Dockerfile` copies `frontend/pharma` and runs the full build. The nginx stage adds `COPY --from=build /workspace/frontend/dist-pharma/ /usr/share/nginx/pharma/`.

*Produces CI:* in `deploy.yml`, the `build-and-push` job's frontend step already rebuilds on `frontend/**`. Add a job, `test-frontend`, which runs on ubuntu with python 3.12 and node 22:
- `python -I frontend/scripts/vendor_pharma.py --check`
- `pip install 'pillow>=11,<13' && python -I frontend/scripts/build.py --release`
- `python -I -m unittest discover -s frontend/pharma/tests -p 'test_*.py'`
- `node --test 'frontend/pharma/tests/*.test.mjs'`

`build-and-push` needs it.

*Produces the dev server:* `serve_pharma.py --port 8095 --api http://127.0.0.1:8091`.
- It serves `dist-pharma/` with the same fallbacks as nginx.
- It proxies `/api/` and `/health/` to the API, and sets the same CSP headers.
- It uses only the Python stdlib.

**Steps:**
- [x] **Step 1: Write the failing build test.** Create `frontend/pharma/tests/test_build.py` (unittest). It runs `build.py --only pharma` into a temp copy, or the real dist, and asserts:
  - `test_outputs_exist`: `dist-pharma/index.html`, `app/index.html`, `p/index.html`, `404.html`, `fonts/fonts.css` and both vendored Firebase files exist.
  - `test_no_tokens_left`: no `{{` remains in any `.html`.
  - `test_landing_and_public_do_not_load_firebase`: `index.html` and `p/index.html` contain no `firebase`.
  - `test_no_inline_script_or_style`: no `<script>` without `src` other than `type="application/json"`, and no `style="` in any html.
- [x] **Step 2: Run it.** `uv run --no-project --with 'pillow>=11,<13' python -I -m unittest discover -s frontend/pharma/tests`. Expected: FAIL, because `--only` is not known.
- [x] **Step 3: Write the vendoring script.** Write `vendor_pharma.py`, run it once, and commit its output and the lock file.
- [x] **Step 4: Implement the build.** Implement `build_pharma`, the `--only` flag and the config. Add placeholder shells containing only the header, the strings and links, `pharma.css` with the tokens, and `@import` of the fonts.
- [x] **Step 5: Run the tests.** Run the unittest again, then `python -I frontend/scripts/build.py --release`. Expected: PASS. Both `dist/` and `dist-pharma/` are built, with the empty-Firebase warning printed.
- [x] **Step 6: Write nginx, the Dockerfile, CI and the dev server.**
  - Validate nginx: `docker run --rm -v $PWD/frontend/nginx.conf:/etc/nginx/conf.d/default.conf:ro nginx:1.27-alpine nginx -t`. Expected: `syntax is ok`.
  - Then `docker build -f frontend/Dockerfile -t maneeo-frontend:pharma-test .`. Run it on port 8097, then check:
    - `curl -s -H 'Host: pharma.localhost' localhost:8097/app/stock` returns the app shell
    - `curl -sI -H 'Host: pharma.localhost' localhost:8097/p/anything` shows 200 and the CSP
    - `curl -s localhost:8097/` still returns the shop site
  - Stop and remove the container afterwards.
  - Validate the workflow YAML with `python -c "import yaml; yaml.safe_load(open('.github/workflows/deploy.yml'))"`.
- [x] **Step 7: Commit** with the message "Build and serve the pharmacy site from the frontend image".

### Task 2: Shared JS core (strings, formatting, districts, readiness, search, errors)

**Files:**
- Create in `frontend/pharma/src/js/`:
  - `strings.js`
  - `i18n.js`
  - `format.js`
  - `districts.js`
  - `readiness.js`
  - `search.js`
  - `errors.js`
  - `dom.js`
- Test, in `frontend/pharma/tests/`:
  - `format.test.mjs`
  - `search.test.mjs`
  - `readiness.test.mjs`
  - `errors.test.mjs`
  - `dom.test.mjs`
  - `i18n.test.mjs`

**Interfaces:** these are pure modules with no `document` at import time, so `node --test` can import them.

*Strings and language:*
- `strings.js`: `export const STRINGS = { en: {...}, hi: {...} }`, with identical key sets. Keys use dotted names such as `landing.headline`, `public.stale` and `app.home.title`.
- `i18n.js`:
  - `t(key: string, vars?: Record<string,string|number>, lang?: 'en'|'hi'): string` fills `{name}` placeholders, and falls back to English and then to the key.
  - `getLang(): 'en'|'hi'` reads `localStorage['maneeo-pharma-lang']`, then `navigator.language` starting with `hi`, then `'en'`.
  - `setLang(lang)` saves the choice, sets `<html lang>`, and re-renders every `[data-i18n]` element via `textContent`. Its `[data-i18n-attr="placeholder:key"]` variant sets attributes instead.
- `districts.js`: `export const UP_DISTRICTS: Array<{en: string, hi: string}>`, all 75 districts of Uttar Pradesh, sorted by English name. It carries a comment marking the Hindi for native review.

*Formatting* (`format.js`):
- `formatPaise(paise: number|null): string`. For example 123450 becomes `₹1,234.50`, null becomes `—`, and 5 becomes `₹0.05`. Use Indian digit grouping via `Intl.NumberFormat('en-IN')`, applied to the rupee part only.
- `formatQty(q: number|null|undefined): string`. null or undefined becomes `—`, and 0 stays `0`.
- `formatDate(iso: string, lang): string` returns, for example, `18 Dec 2026`, or `18 दिस॰ 2026` in Hindi via `Intl`.
- `daysSince(iso: string|null, now?: Date): number|null`.
- `isStale(iso: string|null, now?: Date, days = 7): boolean` is true when the value is null or the age is over 7 days.

*Search* (`search.js`):
- `normalize(s): string` lowercases, applies NFKD, strips combining marks, and collapses whitespace.
- `filterMedicines(items, query): items` matches name, strength, form and manufacturer.
- `paginate(items, page, size = 50): {rows, hasMore}`.
- `debounce(fn, ms)`.

*Readiness* (`readiness.js`):
- `toChecklist(readiness): Array<{key: 'licence'|'pharmacist'|'stock'|'qr', done: boolean, detail: string|null, href: string}>`.
- It maps the backend `GET /api/premises/{id}/readiness` response (read `pharma/backend/src/publishing/` for its exact shape) onto the four rows, in the order licence, pharmacist, stock, QR.
- The QR row is done only when a publication exists.
- `readyCount(list): number`.

*Errors* (`errors.js`): `errorMessage(err: {status: number, code?: string}): string` returns a string key's text.
- Required codes:
  - `owner_only` → "Only the shop owner can do this."
  - `premises_not_found` → "This shop isn't available to you."
  - 413 → file too large
  - 415 → file type not allowed
  - network failure (status 0) → "No connection. Check your internet and try again."
  - anything else → a generic message
- Any other backend codes found in the routers get specific messages.

*DOM helpers* (`dom.js`):
- `el(tag, props?, ...children): HTMLElement`. String children become text nodes, so it never parses HTML.
- `oncePending(button, asyncFn): () => Promise`. It disables the button and sets `aria-busy` while in flight, and ignores re-entry.
- For node tests, `dom.js` takes the document as a parameter (`el.call({document})`), or the test supplies a minimal fake document. Pick one and keep it consistent.

**Steps:**
- [x] **Step 1: Write the failing tests.** Exact cases:
  - `formatPaise(123450) === '₹1,234.50'`, `formatPaise(10000000) === '₹1,00,000.00'`, `formatPaise(null) === '—'`
  - `formatQty(0) === '0'`, `formatQty(null) === '—'`
  - `isStale('2026-12-10T00:00:00Z', new Date('2026-12-18T00:00:01Z')) === true`, `isStale('2026-12-12T00:00:00Z', new Date('2026-12-18T00:00:00Z')) === false`, `isStale(null) === true`
  - `paginate caps at 50`: 120 items give page 0 with 50 rows and `hasMore` true, and page 2 with 20 rows and `hasMore` false
  - `filter is case- and diacritic-insensitive`: `'PARACET'` matches `Paracetamol`, and `'crocin'` matches the manufacturer or name field
  - `errorMessage maps owner_only and premises_not_found`, and status 0 maps to the no-connection text
  - `oncePending sends once`: two rapid calls invoke the function once
  - `test_render_escapes_markup`: `el('p', {}, '<script>x</script> & Co')` has `textContent` equal to the input, and no child elements
  - `toChecklist` gives order and done flags for a fixture copied from a real readiness response (from the backend tests or schema)
  - `STRINGS.en` and `STRINGS.hi` have identical keys
- [x] **Step 2: Run** `node --test 'frontend/pharma/tests/*.test.mjs'`. Expected: FAIL, because the modules are missing.
- [x] **Step 3: Implement the modules.**
- [x] **Step 4: Run the tests.** Run `node --test 'frontend/pharma/tests/*.test.mjs'`. Expected: PASS.
- [x] **Step 5: Commit** with the message "Add the pharmacy site's strings, formatting and search helpers".

### Task 3: Landing page with the live preview

**Files:**
- Modify: `frontend/pharma/src/index.html` and `css/pharma.css`
- Create: `frontend/pharma/src/js/landing.js`, `frontend/pharma/src/css/landing.css`, `frontend/pharma/src/js/preview.js`
- Test: `frontend/pharma/tests/preview.test.mjs`

**Interfaces:**
- *Consumes:* `t`, `setLang`, `UP_DISTRICTS`, `el` from Task 2.
- *Produces:*
  - `previewModel(name: string, district: string, lang): {name, district, isExample: boolean, slugHint: string}`. An empty or whitespace name gives `Sharma Medical Store` and `Lucknow` with `isExample: true`. `slugHint` lowercases, turns spaces into `-`, and drops anything other than `[a-z0-9-]`. Pure Devanagari names give `slugHint` `''`, and the preview URL then shows `pharma.maneeo.shop/p/your-shop`.
  - `signupHref(name, district): string` returns `/app/?name=<enc>&district=<enc>`, or `/app/` when the name is empty.

**Content and layout** (all of this is in the surface brief and the frontend brief §1; follow them):
- **First viewport:**
  - Left, on the green field: the headline "Your medical store's website, in one minute. Free.", then the "Your shop's name" input, the district `<select>`, and the primary button "Make this page — free".
  - Right, on white: a phone frame showing the public-page header live (name, district, "Stock updated today"), with the counter-sign card tucked under it (thick green border, a real QR made with the vendored lib, encoding `https://pharma.maneeo.shop/p/<slugHint or your-shop>`, and the name).
  - Below: the four-item checklist. Licence, pharmacist and weekly stock read "Add after sign up", and QR reads "Ready when you publish".
  - On mobile, the order is field, button, phone, then sign.
- **Live behaviour:**
  - Update on `input`, with no network call.
  - Show an "Example" label while the field is empty.
  - Long names wrap, with a max of 2 lines in the sign and full wrapping in the header.
  - Reduced motion means no transitions.
- **Without JS:** the static example HTML is the default content, and the button is a plain link to `/app/`.
- **Below the fold, in order:**
  1. the example page's licence, pharmacist and stock blocks, greyed and labelled "Example"
  2. "Free, and it keeps your stock" (the ledger, plus Marg, Vyapar and Excel import, "Confirm stock weekly")
  3. hospital pharmacies (PTR and PTC per medicine)
  4. the honest note, with the exact text from Global Constraints
  5. the close (sign up, plus WhatsApp only if configured)
  6. the footer: "A product of Rahul Enterprise", with links to `https://maneeo.shop/privacy` and `https://maneeo.shop/data-deletion`, and the EN/हिं toggle
- **QR on the landing page:** load the QR library on the landing page only after the first interaction or idle (`requestIdleCallback`, falling back to `setTimeout`), so first paint stays light. Until then, show a static SVG QR of `https://pharma.maneeo.shop/`.
- **Meta:** `<title>`, meta description, `og:` tags and the canonical `{{PHARMA_URL}}/`.

**Steps:**
- [x] **Step 1: Write the failing tests** in `preview.test.mjs`:
  - `previewModel('', '')` is the example, with `isExample` true
  - `previewModel('  Gupta  Medicos ', 'Kanpur Nagar')` gives the name `Gupta Medicos`, with `slugHint` `gupta-medicos`
  - `previewModel('शर्मा मेडिकल', '')` gives `slugHint` `''`
  - `signupHref('A&B', 'Agra')` is `/app/?name=A%26B&district=Agra`
- [x] **Step 2: Run** `node --test 'frontend/pharma/tests/*.test.mjs'`. Expected: FAIL.
- [x] **Step 3: Implement** `preview.js`, `landing.js`, the HTML and the CSS. Read craft-floor.md and the frontend-design skill first.
- [x] **Step 4: Run the tests and rebuild.** Run `node --test 'frontend/pharma/tests/*.test.mjs'` and `build.py --only pharma`, then serve with `serve_pharma.py`. Take headless screenshots at 1440×900 and 390×844 into `/tmp/pharma-shots/landing-*.png`:
  ```
  google-chrome --headless=new --disable-gpu --hide-scrollbars --window-size=W,H --screenshot=FILE URL
  ```
  Look at them once and fix what is wrong in one batch.
- [x] **Step 5: Commit** with the message "Add the pharmacy landing page with the live shop-name preview".

### Task 4: Public pharmacy page

**Files:**
- Modify: `frontend/pharma/src/p/index.html`
- Create: `frontend/pharma/src/js/public.js`, `frontend/pharma/src/css/public.css`, `frontend/pharma/src/js/snapshot.js`
- Test: `frontend/pharma/tests/snapshot.test.mjs`

**Interfaces:**
- *Consumes:* Task 2 modules. The API is `GET /api/public/p/{slug}`; read `pharma/backend/src/publishing/` for the snapshot JSON shape. Files are at `GET /api/public/files/{id}`.
- *Produces:*
  - `slugFromPath(pathname): string|null`. `/p/sharma-medical` gives `sharma-medical`, and `/p/` or `/p/a/b` give null.
  - `viewModel(snapshot, now): {header, licences[], pharmacists[], medicines[], priceLists[], isHospital, stale: {is: boolean, days: number|null}, publishedAt}`. This is the only place that reads snapshot fields.

**Behaviour:**
- **Order:** the header (name, address, contact as a `tel:` link, "Stock updated <date>"), then drug licence, pharmacist (photo from the files endpoint, `loading="lazy"`, with width and height set), stock, price lists, and the footer ("Website by Maneeo Pharmacy", a link to the landing page, and the publish date).
- **Stock:**
  - The search input comes first, as `type="search"` with a label. Search is debounced at 150 ms.
  - The table columns are medicine, strength, form, maker and quantity. Hospital pages add PTR and PTC via `formatPaise`.
  - The first 50 matches show, with a "Show more" button and the result count read out by an `aria-live="polite"` line.
- **States:**
  - a skeleton that renders the header first
  - 404 "This pharmacy page isn't available"
  - 410 with a plain "This pharmacy page has been taken down" message
  - stale: a turmeric banner with an icon and the text "Stock may be out of date (last updated N days ago)"
  - offline: show the last snapshot saved in `localStorage['maneeo-pharma-p:<slug>']`, with "You're offline — showing the page as last loaded on <date>"
- **Title:** `document.title` is `<pharmacy name> — drug licence, pharmacist and stock`.
- **Load:** no QR library and no Firebase on this page. Total JS for the page stays at or under 30 KB unminified, not counting strings.

**Steps:**
- [x] **Step 1: Write the failing tests:**
  - `slugFromPath` cases as above
  - `viewModel` uses a fixture snapshot built by running the backend test helpers, or copied from a backend test's expected publish output (cite which in a comment). It checks:
    - stale is `{is: true, days: 9}` for a snapshot whose `stock_verified_at` is 9 days before `now`
    - `isHospital` adds PTR and PTC
    - medicines keep their quantity as integers, and null stays null
- [x] **Step 2: Run** `node --test`. Expected: FAIL.
- [x] **Step 3: Implement** the page.
- [x] **Step 4: Run the tests.** Run `node --test 'frontend/pharma/tests/*.test.mjs'` and expect PASS. The visual check of this page with real data happens in Task 5 Step 6, once the seed exists.
- [x] **Step 5: Commit** with the message "Add the public pharmacy page".

### Task 5: Sign-in, API client, app shell, home checklist and shop details, plus the local dev stack

**Files:**
- Modify: `frontend/pharma/src/app/index.html`
- Create in `frontend/pharma/src/js/app/`:
  - `auth.js`
  - `api.js`
  - `router.js`
  - `shell.js`
  - `screens/signin.js`
  - `screens/home.js`
  - `screens/shop.js`
- Create:
  - `frontend/pharma/src/css/app.css`
  - `frontend/pharma/dev/firebase.json`
  - `frontend/pharma/dev/README.md`
  - `frontend/scripts/pharma_dev_seed.py`
- Test: `frontend/pharma/tests/api.test.mjs` and `router.test.mjs`

**Interfaces:**

*Auth* (`auth.js`):
- `initAuth(config): Promise<void>` reads `#firebase-config`.
  - If `apiKey` is empty and there is no `emulator`, the sign-in screen shows "Sign-in is being set up. Message us on WhatsApp." and nothing else.
  - With `emulator`, it calls `connectAuthEmulator`.
- `sendCode(phoneE164, buttonEl): Promise<Confirmation>` uses an invisible `RecaptchaVerifier` bound to the button.
- `confirmCode(confirmation, code): Promise<void>`.
- `getIdToken(force = false): Promise<string|null>`.
- `signOut()`.
- `onUser(cb)`.

*API client* (`api.js`):
- `createApi({getToken, fetchImpl = fetch, onSignedOut}): {get, post, patch, del, upload, download}`.
  - Every call sends `Authorization: Bearer <token>`.
  - On a 401, it calls `getToken(true)` once and retries. If that also fails, it calls `onSignedOut(location)`.
  - Errors are thrown as `ApiError {status, code, message, details}`, using the backend error shape (read `pharma/backend/src/shared/errors.py` and the exception handlers). A network failure is status 0.
  - `upload(path, FormData)` sends multipart.
  - `download(path, filename)` fetches with auth, then saves through a blob URL.

*Router* (`router.js`):
- `match(pathname): {name: string, params: Record<string,string>}` over these routes:
  - `/app/` → `home`
  - `/app/signin` → `signin`
  - `/app/shop` → `shop`
  - `/app/licences` → `licences`
  - `/app/pharmacists` → `pharmacists`
  - `/app/stock` → `stock`
  - `/app/stock/:medicineId` → `medicine`
  - `/app/import` → `import`
  - `/app/import/:jobId` → `importJob`
  - `/app/prices` → `prices`
  - `/app/publish` → `publish`
  - `/app/sign` → `sign`
  - `/app/staff` → `staff`
  - `/app/settings` → `settings`
  - anything else → `notFound`
- `navigate(path)` uses `history.pushState`, intercepts `a[data-link]` clicks, and handles `popstate`.

*Shell* (`shell.js`):
- The bottom bar on phones and the left rail at 900px and wider: Home, Stock, Page (`/app/publish`), More (licences, pharmacists, prices, sign, staff, settings, language, sign out).
- A premises switcher appears when the session lists more than one premises. The current premises id lives in `localStorage['maneeo-pharma-premises']`.
- `role` comes from the session item.
- `isOwner()` is used by every screen to hide Publish, Staff, Export and Close for staff.

*Screen contract:* every screen exports `render(root: HTMLElement, ctx: {api, premises, role, params, navigate}): Promise<void>`.

*First run:*
- After sign-in, `GET /api/auth/session` runs. If `premises` is empty, the app routes to `shop` in create mode.
- `shop` in create mode prefills the name and district from `sessionStorage['maneeo-pharma-prefill']`, which is set by `/app/?name=&district=` before sign-in.
- Fields:
  - name
  - pharmacy_type (retail or hospital, as two big radio cards)
  - address lines (read `PremisesCreate` for the exact fields)
  - city, district (the `UP_DISTRICTS` select), pincode
  - contact_phone, contact_email
- It POSTs to `/api/premises`. Edit mode PATCHes `/api/premises/{id}`.

*Home:*
- "Your page: N of 4 ready", with one row per `toChecklist` item, each with its status and next-action link.
- Above it, for the owner only, Preview and Publish buttons, linking to `/app/publish`.
- Once published: the public link (copy button), "Published on <date>", and a turmeric stale warning when `isStale(premises.stock_verified_at)`.
- The stock row has "Upload this week's stock" (to `/app/import`) and "Stock is correct", which POSTs `/stock/confirm` behind `oncePending` and then re-renders.

*Local dev stack:* `frontend/pharma/dev/README.md` lists these commands, and every command in it must actually work:
1. `cd frontend/pharma/dev && npx -y firebase-tools@14 emulators:start --only auth --project demo-maneeo-pharma`, with `firebase.json` setting `{"emulators": {"auth": {"port": 9099}, "ui": {"enabled": false}}}`.
2. Create `pharma_db_dev` if it is missing, then migrate:
   ```
   DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db_dev uv run alembic upgrade head
   ```
   run in `pharma/backend`.
3. Start the API:
   ```
   FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 FIREBASE_PROJECT_ID=demo-maneeo-pharma DATABASE_URL=... uv run uvicorn src.main:app --port 8091
   ```
   Check the real app module path in `pharma/backend`.
4. `PHARMA_DEV=1 python -I frontend/scripts/build.py --only pharma && python -I frontend/scripts/serve_pharma.py --port 8095 --api http://127.0.0.1:8091`.
5. `python -I frontend/scripts/pharma_dev_seed.py --api http://127.0.0.1:8091 --emulator http://127.0.0.1:9099`.

*The seed script* (`pharma_dev_seed.py`) uses the stdlib only.
- It signs in phone `+919999900001` through the emulator REST API:
  - `accounts:sendVerificationCode` with `key=demo-key`, then reads the code from `/emulator/v1/projects/demo-maneeo-pharma/verificationCodes`, then calls `accounts:signInWithPhoneNumber`.
- Then it builds the example pharmacy:
  - creates the premises "Sharma Medical Store", in Lucknow, retail
  - adds a Form 20 licence and a pharmacist with consent and a small generated PNG photo
  - imports a 60-row CSV, which it generates (include one medicine with null quantity if the API allows it), as full_replace
  - publishes
- It prints the public URL and the owner phone.
- It is idempotent: when the premises exists, it reuses it.
- It doubles as the end-to-end smoke test, so it exits non-zero on any unexpected status.

**Steps:**
- [x] **Step 1: Write the failing tests:**
  - `api retries once after refreshing the token`: a fake fetch returns 401 and then 200. `getToken` is called with `force=true` once, and the result is the 200 body.
  - The double-401 case calls `onSignedOut` and throws an `ApiError` with status 401.
  - A network error becomes status 0.
  - The router matches every route listed above, and `/app/stock/abc` gives `{name: 'medicine', params: {medicineId: 'abc'}}`.
- [x] **Step 2: Run** `node --test`. Expected: FAIL.
- [x] **Step 3: Implement** auth, the API client, the router, the shell, sign-in, home and shop.
  - Sign-in: the phone input has a +91 prefix and `inputmode="tel"`, then a 6-digit `one-time-code` input, a resend with a 30-second timer, and a wrong-code message.
- [x] **Step 4: Run the tests.** Run `node --test 'frontend/pharma/tests/*.test.mjs'`. Expected: PASS.
- [x] **Step 5: Bring up the dev stack.**
  - Start the emulator, the API and the dev server as background processes, and record their PIDs.
  - Run the seed. Expected: it exits 0 and prints `http://127.0.0.1:8095/p/<slug>`.
  - `curl -s localhost:8095/api/public/p/<slug>` returns JSON with the pharmacy name.
- [x] **Step 6: Write the dev screenshot script.** Write `frontend/pharma/dev/shoot.mjs`, a node 22 script using the global `WebSocket` and the Chrome DevTools protocol against `google-chrome --headless=new --remote-debugging-port=9222`. No npm packages.
  - It takes a list of `{url, width, height, file, typeInto?: {selector, text}, signIn?: phone}` steps.
  - `signIn` drives the real `/app/signin` screen, reading the code from the emulator's `verificationCodes` endpoint.
  - It closes Chrome when done.
  - Use it to shoot `/p/<slug>`, `/p/nope`, `/app/` (signed in) and `/` at 1440×900 and 390×844 into `/tmp/pharma-shots/`.
  - Do not add any token back door to the app. If driving sign-in fails after a reasonable try, shoot only the public surfaces and report it.
- [x] **Step 7: Stop the processes you started.** Then commit with the message "Add sign-in, the dashboard shell, the readiness home and shop details".

### Task 6: Licences and pharmacists

**Files:**
- Create: `frontend/pharma/src/js/app/screens/licences.js`, `pharmacists.js`, and `frontend/pharma/src/js/app/upload.js`
- Test: `frontend/pharma/tests/upload.test.mjs`

**Interfaces:**
- *Consumes:* the screen contract and `api.upload` from Task 5. Read `pharma/backend/src/credentials/` and `pharma/backend/src/files/` for the exact endpoints, fields, allowed types and size limit (`MAX_UPLOAD_BYTES` is 5 MiB).
- *Produces:* `checkFile(file: {size, type}, {maxBytes, types}): null | 'too_large' | 'bad_type'`. It checks in the browser before upload, so nothing is uploaded only to be refused.

**Behaviour:**
- **Licences:**
  - A list of cards (form, number, holder, valid to; expired ones show a turmeric "Expired" label with text).
  - Add and edit forms with Form 20 and Form 21 as a segmented control, and a document scan upload with a preview of image files and a filename for PDFs.
  - Delete or retire follows whatever the API supports.
- **Pharmacists:**
  - name, UPPC registration number, council (read the schema)
  - a photo upload, shown as a circle preview
  - consent in plain words: "I agree that my name, registration number and photo are shown on this pharmacy's public page."
  - The publish blocker for a missing consent links here.

**Steps:**
- [x] **Step 1: Write the failing test.** For `checkFile`: 6 MB gives `too_large`, `image/gif` gives `bad_type` when the types are `['image/jpeg','image/png','application/pdf']`, and a 1 MB PNG gives null.
- [x] **Step 2: Run** `node --test`. Expected: FAIL.
- [x] **Step 3: Implement** the screens.
- [x] **Step 4: Run the tests and check by hand.** Run `node --test 'frontend/pharma/tests/*.test.mjs'` and expect PASS. With the dev stack up, add a second licence and a pharmacist through the API client in the browser, or with curl and the seed's token. Check that the public page shows them after a re-publish.
- [x] **Step 5: Commit** with the message "Add licence and pharmacist screens".

### Task 7: Stock list, medicine detail with movements, and import

**Files:**
- Create in `frontend/pharma/src/js/app/screens/`: `stock.js`, `medicine.js`, `import.js`, `importJob.js`
- Test: `frontend/pharma/tests/importflow.test.mjs`

**Interfaces:**
- *Consumes:* Task 2 search and formatting, and Task 5's API client. Read `pharma/backend/src/stock/` and `pharma/backend/src/imports/` for the endpoints, pagination params, movement kinds and the import job states and fields.
- *Produces:* `importActions(job): {canConfirm: boolean, needsSecondConfirm: boolean, reason: string|null}`.
  - `canConfirm` is false when the job has row errors or is not in its previewable state.
  - `needsSecondConfirm` is true when the mode is `full_replace` and the preview reports more than zero unlisted items that would be zeroed. Use the real field name from the backend.

**Behaviour:**
- **Stock list:**
  - server-side pagination of 50 if the API paginates, otherwise in the browser via `paginate`
  - search, then rows of name, strength, form, maker and quantity (`formatQty`, so null shows `—`)
  - an "Add medicine" form
  - the header shows the item count, "Verified N days ago" (turmeric when stale), and the two buttons from home
- **Medicine detail:**
  - fields, with edit
  - the movements list (newest first)
  - "Record receipt", "Issue" and "Count", each a small form with an integer quantity, a reason or note, and the batch and expiry fields the API accepts
  - every submit wrapped in `oncePending`
- **Import:**
  - Pick a CSV or XLSX file and a mode (add-and-update, or full replace, with a plain explanation of each), then upload.
  - The job screen shows the detected column mapping, a preview table of the first rows, and a row error count with a download of `errors.csv` via `api.download`.
  - Confirm is disabled with a reason when `!canConfirm`.
  - With full replace, the first confirm opens a dialog: "N items not in this file will be set to 0. Continue?" The second confirm sends the request. The dialog is a native `<dialog>` with a focus trap and Escape to cancel.
  - Show the result summary, then link back to stock.
  - A duplicate-file response shows a plain message (see the sha256 duplicate detection in the backend).

**Steps:**
- [x] **Step 1: Write the failing tests** for `importActions`, using fixture jobs built from the backend import schema:
  - errors → `canConfirm` false
  - a clean `full_replace` with 3 unlisted → `needsSecondConfirm` true
  - a clean merge → `needsSecondConfirm` false
- [x] **Step 2: Run** `node --test`. Expected: FAIL.
- [x] **Step 3: Implement** the screens.
- [x] **Step 4: Check by hand.** Against the dev stack, import a CSV with one bad row and confirm that Confirm is blocked and `errors.csv` downloads. Then import a clean full_replace with fewer rows and confirm that two confirmations are needed.
- [x] **Step 5: Commit** with the message "Add stock, movements and import screens".

### Task 8: Price lists, preview and publish, counter sign, staff and settings

**Files:**
- Create:
  - `frontend/pharma/src/js/app/screens/prices.js`, `publish.js`, `sign.js`, `staff.js`, `settings.js`
  - `frontend/pharma/src/css/sign.css` (print)
  - `frontend/pharma/src/js/qr.js`
- Test: `frontend/pharma/tests/qr.test.mjs`

**Interfaces:**
- *Consumes:*
  - the vendored `vendor/qrcode.mjs`
  - `viewModel` from Task 4, which the preview reuses so it matches the public page exactly
  - the API for `/price-lists`, `/publication/preview`, `POST` and `DELETE /publication`, `/publications`, `/members`, `/export/*` and `/close` (read the routers)
- *Produces:*
  - `qrSvg(text: string, {margin = 4, ecc = 'M'}): string` returns SVG markup generated by the library. That markup is library output, not user data, so it may be set as `innerHTML` on a dedicated container.
  - `qrPngBlob(text, sizePx = 1024): Promise<Blob>` draws to a canvas.

**Behaviour:**
- **Prices:** upload a manufacturer price-list file with a manufacturer name, list the uploaded files, and delete.
- **Publish** (owner only):
  - `GET /publication/preview` renders the public page view in a framed panel, built from `viewModel`.
  - Blocked items are listed, each linking to its fix screen.
  - Publish uses `oncePending`. After it succeeds, show the public link and a link to the QR sign.
  - Unpublish sits behind a confirm dialog.
  - The publication history is listed.
  - Staff see "Only the shop owner can publish."
- **Sign:**
  - A4 and A5 toggles.
  - The print layout is black on white: the pharmacy name, a large QR code (at least 9 cm on A4 and 6.5 cm on A5), the full URL under it, "Scan to see our drug licence, pharmacist and medicine stock" in English and Hindi, and a small "Maneeo Pharmacy" credit at the foot.
  - `@page { size: A4 }` or `A5`, set by a class on `<html>`. The print CSS hides the app shell.
  - A "Download QR (PNG)" button saves `qr-<slug>.png`.
  - Disabled with a reason until published.
- **Staff** (owner only): invite by phone (+91), list the members with their status, and revoke behind a confirm.
- **Settings:**
  - language
  - shop details (links to `shop`)
  - exports (the four files via `api.download`, owner only)
  - close the premises: owner only, a danger zone with typed confirmation of the slug, sent as `confirm_slug`
  - sign out

**Steps:**
- [x] **Step 1: Write the failing test.** `qrSvg('https://pharma.maneeo.shop/p/x')` returns a string starting with `<svg` and containing `<rect` or `<path`. The same input gives the same output.
- [x] **Step 2: Run** `node --test`. Expected: FAIL.
- [x] **Step 3: Implement** the screens and the print CSS.
- [x] **Step 4: Check against the dev stack.**
  - Unpublish, then re-publish.
  - Print the A4 sign to PDF:
    ```
    google-chrome --headless=new --print-to-pdf=/tmp/pharma-shots/sign-a4.pdf <url>
    ```
    If the sign route needs auth, render the sign markup with a test page under `/tmp` instead. Check that it is one page.
  - Download the PNG. Check that a phone QR scanner, or `zbarimg` if it is installed, decodes it back to the public URL.
- [x] **Step 5: Commit** with the message "Add publishing, the counter sign, staff and settings".

### Task 9: Outer nginx phase 2 in the backend plan, README steps, and the visual pass

**Files:**
- Modify:
  - `docs/superpowers/plans/2026-12-18-maneeo-pharmacy-backend.md`, at the Step 9 `location /` bullet
  - `pharma/backend/README.md`, the manual deploy steps
  - `frontend/README.md`, a short section on the pharma site

**Steps:**
- [x] **Step 1: Update the backend plan's phase 2.** Replace the phase-2 "coming soon" bullet with this `location /`:
  ```
  proxy_pass http://frontend:80; proxy_http_version 1.1; proxy_set_header Host $$host; proxy_set_header X-Forwarded-Proto $$scheme;
  ```
  No cache is needed, since the frontend sets its own Cache-Control. Do not edit `store/backend/compose.yml` for this: phase 2 is applied by the user after the certificate exists.
- [x] **Step 2: Add the manual steps to `pharma/backend/README.md`:**
  - In Firebase, register a web app for project `maneeo-848b2`, and put its `apiKey` and `appId` into `frontend/site.config.json` → `pharma.firebase`.
  - Add `pharma.maneeo.shop` to Auth's authorized domains, and enable the Phone provider if it is not already on.
  - Set `pharma.whatsappNumber` once the number is chosen.
  - A privacy policy covering pharmacist data is needed before real onboarding.
- [x] **Step 3: Do the visual pass**, in one bounded round.
  - With the dev stack and the seed, screenshot at 1440×900 and 390×844, into `/tmp/pharma-shots/`:
    - `/`
    - `/` with the name typed (via `shoot.mjs` `typeInto`)
    - `/p/<slug>`
    - `/p/<slug>` with stale data (temporarily set `stock_verified_at` back 9 days in `pharma_db_dev` with `psql`)
    - `/p/nope`
    - the dashboard screens reachable after sign-in: home, stock, import job, publish and sign
  - Test a shop name of `श्री राम मेडिकल एंड जनरल स्टोर <b>& Co</b>` in the seed (re-run with `--name`). It must show as literal text and wrap.
  - Fix everything seen in one batch, then re-shoot once. Stop there.
- [x] **Step 4: Run every check:**
  - `node --test 'frontend/pharma/tests/*.test.mjs'`
  - the unittest build tests
  - `python -I frontend/scripts/vendor_pharma.py --check`
  - `python -I frontend/scripts/build.py --release`
  - the nginx `-t` check from Task 1

  All must pass.
- [x] **Step 5: Run** `graphify update .` from the repo root, if `graphify` is on PATH.
- [x] **Step 6: Commit** with the message "Route pharma.maneeo.shop to the frontend and document the manual steps".
- [x] **Step 7: Stop everything you started** (the emulator, the API and the dev server). Then write the final report:
  - what was built
  - which checks passed, with their output tails
  - the screenshots' paths
  - any endpoint gaps found
  - anything skipped and why
