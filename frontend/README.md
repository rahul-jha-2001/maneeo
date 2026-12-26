# Maneeo website

This is the public website for Maneeo (a product of Rahul Enterprise). It has:
- a landing page in English and Hindi, with "Message us on WhatsApp" as the main action;
- `/privacy` and `/data-deletion`, the two pages the Meta and Google Play reviewers need.

The site uses plain HTML, CSS, and vanilla JavaScript. A Python build generates the static files. In production, Nginx serves them at `https://maneeo.shop` through the VPS deployment workflow. The Firebase Hosting commands are also available for previews.

## Commands

You need [uv](https://docs.astral.sh/uv/) for the local build. It fetches Pillow on its own. Run these from the `frontend/` folder:

| Command | What it does |
|---|---|
| `sh scripts/build.sh` | Builds the site into `dist/`. Placeholder settings are allowed, with a warning. It builds into a staging folder first, so a stopped build never leaves a half-written `dist/`. |
| `sh scripts/serve.sh` | Builds, then serves the site at <http://127.0.0.1:8080>. |
| `sh scripts/deploy.sh --preview` | Builds and deploys to a temporary Firebase preview URL that expires in 7 days. The live site is not touched. |
| `sh scripts/deploy.sh` | Release build, then deploys to the live site. Refuses to run while settings are placeholders. |

Deploying needs a one-time Firebase login: `npx firebase-tools login`.

To build and run the production image locally, run these commands from the repository root. The root build context lets the image build reuse the app's legal text and artwork.

```sh
docker build -f frontend/Dockerfile -t maneeo-frontend .
docker run --rm -p 8080:80 maneeo-frontend
```

## Settings: `site.config.json`

| Key | Meaning |
|---|---|
| `siteUrl` | The canonical URL for local and Firebase builds. The Docker build defaults to `https://maneeo.shop` and accepts a `SITE_URL` build argument. |
| `whatsappNumber` | The number the "Message us" buttons open, with the country code and digits only, e.g. `919876543210`. While it is a placeholder, the buttons scroll to the contact section instead. |
| `contactEmail` | Shown in the footer and contact section. Keep it the same as the email in the privacy policy. |

## Where things come from

- **Policies:**
  - The policies are built from `frontend/assets/legal/privacy_policy.md` and `frontend/assets/legal/data_deletion.md`, copies of the policies the Android app shows (`store/app/assets/legal/`). When a policy changes, update both.
  - Edit them there, never in `dist/`.
  - The build stops if either file still contains a `[PLACEHOLDER]`.
- **Images:**
  - The page uses copies of the app's clay illustrations in `frontend/assets/illustrations/home/` (billing, orders, customers, inventory, staff and the storefront), plus `frontend/assets/illustrations/cta_shopkeeper.png` for the hero avatar.
  - The link-preview image (`og.png`) is built from `frontend/assets/illustrations/hero_counter.png`.
  - Every website-only image has a `.prompt.md` file with its prompt. Images made from a prompt also have the prompt embedded in the PNG.
  - `screen_*.prompt.md` are optional prompts for app-screen pictures. The page currently draws those screens in code, because code-drawn screens can switch to Hindi and animate.
  - `step_*.png` are from the first version of the page and are unused for now.
  - The build turns the images it needs into WebP files in several sizes.
- **Logo and icons:** copies of the app's brand files, in `frontend/assets/brand/`.
- **Fonts:**
  - Baloo 2 (headings) and Mukta (body text) are hosted with the site from `src/fonts/`.
  - Only the Latin and Devanagari character sets are included.
  - Both fonts are under the SIL Open Font License.
- **Hindi text:**
  - The Hindi text lives in the `HI` dictionary in `src/js/site.js`, and the English text is the HTML itself.
  - When you add text to the page, give the element a `data-i18n` key and add the Hindi version to that dictionary.

## Layout

```
frontend/
  site.config.json      settings (see above)
  firebase.json         hosting config: clean URLs, security headers, caching
  src/                  the page source: index.html, 404.html, css/, js/, fonts/
    _partials/          footer shared by every page
    _templates/         template for the legal pages
  assets/illustrations/ website-only illustrations and their prompts
  scripts/              build.sh, build.py, serve.sh, deploy.sh
  dist/                 build output (not committed)
  pharma/               Maneeo Pharmacy site (pharma.maneeo.shop)
  dist-pharma/          pharmacy build output (not committed)
```

## Maneeo Pharmacy (`pharma.maneeo.shop`)

The same `frontend/` image also serves the pharmacy site from `frontend/dist-pharma/` under a dedicated `server_name pharma.maneeo.shop` block in `frontend/nginx.conf`. It includes the landing page with a live shop-name preview (`/`), the public pharmacy disclosure page (`/p/<slug>`), the owner dashboard (`/app/*`), and the printable counter QR sign (`/app/sign`).

- **Build:** `python -I frontend/scripts/build.py` builds both `dist/` and `dist-pharma/`. Pass `--only pharma` (or `--only site`) to build one, and `PHARMA_DEV=1` to point `/app/` at the local Firebase Auth emulator.
- **Vendored libraries:** Firebase JS SDK and `qrcode-generator` live in `frontend/pharma/src/vendor/` with sha256 checksums in `frontend/pharma/VENDOR.lock.json`. Verify them with `python -I frontend/scripts/vendor_pharma.py --check`.
- **Tests:**
  - `python -I -m unittest discover -s frontend/pharma/tests -p 'test_*.py'`
  - `node --test 'frontend/pharma/tests/*.test.mjs'`
- **Local dev stack:** see `frontend/pharma/dev/README.md` for running the local Auth emulator, API, `serve_pharma.py`, and `pharma_dev_seed.py`.
