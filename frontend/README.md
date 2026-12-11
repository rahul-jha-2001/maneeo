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
  - The policies are built from `app/assets/legal/privacy_policy.md` and `app/assets/legal/data_deletion.md`, the same files the Android app shows.
  - Edit them there, never in `dist/`.
  - The build stops if either file still contains a `[PLACEHOLDER]`.
- **Images:**
  - The page uses the app's own clay illustrations from `app/assets/illustrations/home/` (billing, orders, customers, inventory, staff and the storefront), plus `frontend/assets/illustrations/cta_shopkeeper.png` for the hero avatar.
  - The link-preview image (`og.png`) is built from `frontend/assets/illustrations/hero_counter.png`.
  - Every website-only image has a `.prompt.md` file with its prompt. Images made from a prompt also have the prompt embedded in the PNG.
  - `screen_*.prompt.md` are optional prompts for app-screen pictures. The page currently draws those screens in code, because code-drawn screens can switch to Hindi and animate.
  - `step_*.png` are from the first version of the page and are unused for now.
  - The build turns the images it needs into WebP files in several sizes.
- **Logo and icons:** they come from `app/assets/brand/maneeo/`.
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
```
