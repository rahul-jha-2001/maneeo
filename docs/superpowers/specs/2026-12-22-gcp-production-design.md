# Production on Google Cloud, test on the VPS

Date: 2026-12-22. Status: draft for approval.

## Why

Production runs today on one VPS (187.55.162.155; not hosted by Hostinger, which only holds the domain and its DNS), deployed by GitHub Actions on every push to `main`. On 19 Dec 2026 the VPS lost its network mid-deploy and the sites were down until a panel restart. The owner wants production on Google Cloud for reliability, Cloud Build for production deploys, and Google's monitoring (Cloud Logging, Cloud Trace, Cloud Monitoring), while keeping the VPS as a separate test environment.

Success: production serves maneeo.shop, api.maneeo.shop and pharma.maneeo.shop from Google Cloud in Mumbai; every change lands on the test VPS first (via the `test` branch) and reaches production only when `test` is merged into `main`; logs and traces of production are visible in the Google Cloud console.

## Decisions already made (by the owner)

- **Option A hosting:** one e2-small VM (2 vCPU shared, 2 GB) in asia-south1 (Mumbai) running the existing Docker Compose stack. Not Cloud Run, not one VM per service.
- **Production database stays on Supabase** (free plan, project in Mumbai, ~16 MB today). Nothing moves out of Supabase.
- **Branch flow (owner, 2026-12-22, replaces the earlier tag decision):** one long-lived `test` branch. Work is merged into `test`, which deploys the test site; once checked there, `test` is merged into `main`, which deploys production.
- **Production deploys by Cloud Build** on every push to `main`.
- **Test environment = the existing VPS**, deployed by **GitHub Actions** on every push to `test`.
- **`main` is protected:** changes reach it only through a pull request from `test`, with the checks passing; no direct pushes.
- **Test uses its own Postgres** in a container on the VPS, never the Supabase database.
- **Test domains:** test.maneeo.shop, api.test.maneeo.shop, pharma.test.maneeo.shop. Production keeps maneeo.shop, api.maneeo.shop, pharma.maneeo.shop. DNS is the owner's to change.

## Goals

1. A production VM on Google Cloud serving the three production domains with HTTPS.
2. A Cloud Build pipeline, started by a push to `main`, that tests, builds the three images into Artifact Registry and rolls them out on the VM, with the same health checks as today.
3. Production logs in Cloud Logging and traces in Cloud Trace, replacing Jaeger and Dozzle on production.
4. The VPS turned into the test environment: test domains, its own Postgres, GitHub Actions deploying it on push to `test`.
5. A nightly copy of the production database that does not depend on Supabase's free-plan backups.
6. A budget alert on the billing account.
7. The owner is emailed when production goes down: when any production site stops answering, when the nightly database copy fails, or when spending passes the budget (decided by the owner, 2026-12-22).

## Non-goals

- No change to application behaviour, APIs or the Android app's code (only its build-time API URL for test builds).
- No Cloud Run, Kubernetes, load balancer, or managed certificates.
- No database move (no Cloud SQL).
- No high availability: one production VM is accepted.
- No staging data sync from production to test.

## Anti-goals (would make this a failure even if it works)

- Test ever reading or writing the production database.
- Two environments both acting on the same WhatsApp numbers (double replies to real customers).
- A production deploy of code that has not passed the tests.
- Secrets stored in the repository, in images, or in Cloud Build logs.
- SSH to the production VM open to the internet.
- Monthly spend well above the estimate (~$21 + 18% GST) without an alert.
- A production site down for more than ~10 minutes without the owner being emailed.
- The owner's email address written into the repo (it is public). It is entered once when the notification channel is created, never committed.

## Constraints and facts about today

- Deploy pipeline: `.github/workflows/deploy.yml`. Jobs `test`, `test-pharma`, `test-frontend` → `build-and-push` (GHCR images `maneeo-api`, `maneeo-pharma-api`, `maneeo-frontend`, tagged by commit SHA) → `deploy` (environment `prod`). The deploy job builds a bundle (`backend.env`, `compose.override.json`, `compose.env`, `firebase-admin.json`, `compose.yml`, `rollout.sh`) from GitHub secrets/vars and runs `rollout.sh` over SSH. `rollout.sh` pulls, `up -d --wait`, recreates nginx, health-checks api and pharma-api on `/health/ready`, and keeps the last three release folders.
- Compose: `store/backend/compose.yml`, project name `maneeo`. Services: migrate, api, pharma-migrate, pharma-api, resolver (CoreDNS), frontend, nginx (inline template, ports 80/443, hosts from `API_HOST`/`FRONTEND_HOST`/`PHARMA_HOST`), certbot (webroot renewals, volumes `certs` and `acme`), dozzle, jaeger. api exports traces over OTLP gRPC to `OTEL_EXPORTER_OTLP_ENDPOINT` (today `http://jaeger:4317`); logs are JSON and already carry `logging.googleapis.com/trace` fields.
- The main backend runs background tasks inside the API process when `BOT_ENABLED` is true (WhatsApp outbox delivery and onboarding cleanup, `store/backend/src/main.py` ~line 48).
- Firebase project `maneeo-848b2` (Blaze, billing enabled) is shared by the Android app and the pharmacy site. Authorized sign-in domains include pharma.maneeo.shop.
- The app's Firebase Admin init uses `FIREBASE_CREDENTIALS_PATH` when set, otherwise default credentials with `FIREBASE_PROJECT_ID`.
- Pharmacy site and backend use same-origin `/api/...` on the pharmacy host; nginx routes them.

## Approaches considered

1. **Cloud Build for production, GitHub Actions for test (chosen).** Each environment has one pipeline in its own system. Cloud Build authenticates to Google natively, so production needs no long-lived Google keys anywhere.
2. **GitHub Actions for both**, deploying to Google with Workload Identity Federation. One pipeline format, but the owner wants Cloud Build for production.
3. **Running the GitHub Actions workflow on Cloud Build.** Not possible: Cloud Build runs its own `cloudbuild.yaml`, not Actions workflows.

Release trigger: **merge of `test` into `main` (chosen by the owner).** Release tags were the first choice, but with every change passing through `test` first, a tag adds a manual step without adding safety. The risk this choice carries, a direct push to `main` skipping test, is closed by branch protection and a check that a pull request into `main` comes from `test`.

## Design

### Google Cloud resources (project `maneeo-848b2`, region asia-south1)

- **Memory fit (measured 2026-12-22 on the VPS):** api 140 MB, pharma-api 91 MB, certbot 27 MB, resolver 15 MB, nginx 7 MB, frontend 5 MB, about 285 MB together. Adding the collector and Ops Agent (roughly 100 to 200 MB each) still leaves over 1 GB free on 2 GB. *Builder's call (decided in review):* if steady memory use goes over about 75%, move to e2-medium (about +$15/month) rather than trimming the stack, and note it to the owner.
- **VM** `maneeo-prod`: e2-small, Debian 12, 20 GB balanced disk, zone asia-south1-a (builder may pick another zone in the region). Docker Engine + compose plugin. A dedicated **service account** `maneeo-prod-vm` attached, with only: read Artifact Registry, read the production secrets in Secret Manager, write logs, write metrics, write traces, and the Firebase rights the backends use today: verify sign-in tokens, Firebase Auth admin (`auth.delete_user` in `store/backend/src/identity/firebase.py`) and sending FCM pushes (`store/backend/src/devices/push.py`). No key file: the attached service account provides the credentials.
- **Static external IP** for the VM. Firewall: allow 80 and 443 from anywhere; SSH (22) only from Google's IAP range (35.235.240.0/20). No other inbound.
- **Artifact Registry** Docker repository `maneeo` in asia-south1, with a cleanup policy keeping the last ~10 versions per image.
- **Secret Manager** secrets holding what the `prod` GitHub environment holds today (DATABASE_URL, WHATSAPP_* , BOT_INBOUND_TOKEN, SARVAM_API_KEY and the non-secret vars). FIREBASE_ADMIN_JSON is not needed on Google: the VM's service account provides credentials.
- **Cloud Storage** bucket for nightly database dumps, in asia-south1, with a lifecycle rule deleting objects older than 30 days.
- **Ops Agent** on the VM to ship Docker container logs (JSON) to Cloud Logging, and **Google's OpenTelemetry Collector** as a compose service (replacing jaeger on production) receiving OTLP from api/pharma-api and exporting traces to Cloud Trace with the VM's credentials.
- **Budget** on the billing account with alerts at 50%, 90% and 100% of a monthly amount (default ₹2,500; owner can change), emailed to the owner.
- **Alerting (Cloud Monitoring)**, all sent to one email notification channel with the owner's address (entered at setup, not stored in the repo):
  - **Uptime checks** on https://maneeo.shop, https://api.maneeo.shop (its health endpoint) and https://pharma.maneeo.shop, every 5 minutes from at least 3 regions. Alert when a check fails from most regions for 10 minutes, and email again when it recovers.
  - **Nightly dump failed:** a log-based alert on the dump job's failure log entry, and also an alert if no success entry appears for 26 hours (catches a job that never ran).
  - **VM memory high** (over 85% for 15 minutes), so the e2-medium decision below is made from data rather than a crash.
  - *Builder's call (decided in review):* cost is expected to be within the free allowance or a few cents; the builder checks Google's current Cloud Monitoring alerting prices and tells the owner if it would exceed $2/month.

Why the same project as Firebase: billing is already enabled there and the VM's service account can verify Firebase sign-in tokens without a key file. (Builder's call to revisit only if IAM gets awkward.)

### Production pipeline (Cloud Build)

- A Cloud Build GitHub connection to the repository and a trigger on pushes to branch `^main$`.
- `cloudbuild.yaml` at the repo root (builder may place it under `deploy/`):
  1. **Test**: run the same checks as GitHub's `test`, `test-pharma` and `test-frontend` jobs, using a throwaway Postgres container inside the build. A failing test stops the release.
  2. **Build and push** the three images to Artifact Registry, tagged with the commit SHA.
  3. **Roll out**: connect to the VM through IAP and run the same rollout logic as today's `rollout.sh` (pull, migrate, up with wait, recreate nginx, health-check api and pharma-api), with images from Artifact Registry.
- Secrets never pass through Cloud Build. The rollout script on the VM reads them from Secret Manager with the VM's service account and writes `backend.env` into a private release folder, as today.
- Production hosts are fixed in the pipeline: maneeo.shop, api.maneeo.shop, pharma.maneeo.shop. `BOT_ENABLED` is whatever the production secret/var says (true once the bot is live).
- Rollback: re-run the build of the previous good commit from the Cloud Build history (images are kept in Artifact Registry), then revert the bad change on `test` and merge it forward.
- Two merges close together: the rollout on the VM takes a lock, so two rollouts never run at once. *Builder's call (decided in review).*

### Production compose differences

Production uses the same `store/backend/compose.yml` with a production override (or Compose profiles) that: removes dozzle and jaeger, adds the OpenTelemetry Collector and points `OTEL_EXPORTER_OTLP_ENDPOINT` at it, and drops the `firebase-admin.json` mount. nginx and certbot stay as today (Let's Encrypt via webroot).

### Test environment (VPS, GitHub Actions)

- The existing `deploy` job becomes the test deploy: environment renamed from `prod` to `test` (a new GitHub environment with test values), hosts test.maneeo.shop / api.test.maneeo.shop / pharma.test.maneeo.shop.
- A **Postgres container** (same major version as Supabase: 17) added for test, with a named volume. Test's DATABASE_URL points at it. Migrations (`migrate`, `pharma-migrate`) run against it as today, so the schema comes from the code.
- **`BOT_ENABLED=false` on test**, always, so test never sends WhatsApp messages or processes the production webhook. (Meta's webhook stays pointed at production.)
- Test keeps dozzle and jaeger (useful for debugging, free on the VPS).
- Firebase: the same project, test numbers work as today; add test.maneeo.shop and pharma.test.maneeo.shop to authorized domains. Real SMS on test costs the same as production.
- Android test builds use `--dart-define=API_BASE_URL=https://api.test.maneeo.shop`.
- **The test sites are built with test URLs** (decided in review): today `frontend/Dockerfile` bakes `SITE_URL=https://maneeo.shop` and `frontend/site.config.json` fixes `pharma.siteUrl` to `https://pharma.maneeo.shop`, which the pharmacy site uses for shop links and QR signs. The GitHub test job builds the frontend image with `SITE_URL=https://test.maneeo.shop` and a pharmacy site URL of `https://pharma.test.maneeo.shop` (a small build-script change to allow overriding `pharma.siteUrl`). Test and production therefore run different frontend images. Test pages are marked `noindex` so search engines skip them.
- **No `www` on test** (decided in review): the nginx template's `www.${FRONTEND_HOST}` server block becomes optional (on for production, off for test), so test needs no `www.test.maneeo.shop` record or certificate.

### Nightly database copy

A daily job on the production VM (systemd timer or cron) runs `pg_dump` of the Supabase database (custom format) and uploads it to the Cloud Storage bucket. It logs a structured success or failure entry to Cloud Logging, which the alerts above watch.

### Cutover (one-time)

1. Create the Google resources, secrets and pipeline; copy the certificates (step 3) first, then run the `main` trigger once by hand to deploy to the new VM while DNS still points at the VPS. Verify with HTTPS requests that resolve the production names to the VM's IP (for example `curl --resolve`).
2. Lower DNS TTL for the three production names a day before.
3. Before the switch, **copy the current Let's Encrypt certificates (the `certs` volume, including `www.maneeo.shop`) from the VPS to the VM**, because nginx will not start without them; this also lets the VM be checked over HTTPS with the Host header before DNS moves. Then switch the production names, **including `www.maneeo.shop`**, to the VM's static IP. certbot on the VM renews them from then on.
4. Point the three test names at the VPS; switch the GitHub deploy to test settings; issue test certificates on the VPS.
5. Keep the VPS's production configuration untouched for one week as a fallback (DNS switch back), then remove it.

During cutover both environments must not run with `BOT_ENABLED=true` against Supabase at the same time.

## Left to the builder

- Exact file layout (`cloudbuild.yaml` location, override file names, script names).
- Whether production differences use a compose override file or Compose profiles.
- VM zone within asia-south1, Debian minor version, Docker install method.
- How the rollout script is delivered to the VM (copied each release or kept in the image/repo).
- Collector configuration details (Google's `otelcol-google` distribution or the contrib collector with the Google Cloud exporter).
- Cloud Build machine type, caching, and timeouts.
- Whether Cloud Build reuses GitHub's test steps by calling the same commands or a shared script.

## Cost (from Google's price list, asia-south1, before 18% GST)

VM e2-small $14.69, 20 GB balanced disk $2.40, static IP in use $3.65 → ~$21/month (~₹1,900). Cloud Build, Artifact Registry (with cleanup), Cloud Logging, Trace, Monitoring and the dump bucket are within free allowances at current volume (a few dollars at most). Supabase stays free. The VPS keeps its current cost.
