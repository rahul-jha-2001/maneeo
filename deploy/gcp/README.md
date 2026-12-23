# Google Cloud Production Setup (`maneeo-848b2`)

This directory bootstraps the Google Cloud infrastructure for Maneeo production in `asia-south1` (Mumbai).

## What `bootstrap.sh` creates

Running [`bootstrap.sh`](./bootstrap.sh) idempotently provisions:

1. **APIs:** Compute Engine, Artifact Registry, Secret Manager, Cloud Build, IAP, Cloud Monitoring, Cloud Logging, Cloud Trace, Cloud Storage, and Cloud Billing Budgets.
2. **Service account `maneeo-prod-vm`:** attached to the VM (no key file).
   - Project roles: `logging.logWriter`, `monitoring.metricWriter`, `cloudtrace.agent`, `firebaseauth.admin`, `firebasecloudmessaging.admin`.
   - Narrow resource roles: `artifactregistry.reader` on repo `maneeo`, `secretmanager.secretAccessor` on secret `maneeo-prod-runtime`, `storage.objectCreator` on bucket `maneeo-848b2-db-dumps`.
3. **Service account `maneeo-build`:** runs Cloud Build.
   - Project roles: `logging.logWriter`, `compute.osAdminLogin`, `compute.viewer`, `iap.tunnelResourceAccessor`.
   - Narrow resource roles: `artifactregistry.writer` on repo `maneeo`, `iam.serviceAccountUser` on `maneeo-prod-vm`.
4. **Artifact Registry repo `maneeo`:** Docker repo in `asia-south1` with a cleanup policy keeping the 10 most recent versions per image and deleting older versions after 1 day.
5. **Secret `maneeo-prod-runtime`:** created empty (automatic replication); loaded manually from a local file.
6. **Networking:** dedicated custom-mode VPC `maneeo-net` (subnet `maneeo-asia-south1`, `10.10.0.0/24` in `asia-south1`) and regional static IP `maneeo-prod-ip`. Google's `default` network is **not** used because it ships with `default-allow-ssh` (`tcp:22` from `0.0.0.0/0`), RDP, and ICMP rules. Firewall rules on `maneeo-net`:
   - `maneeo-allow-web`: `tcp:80,tcp:443` from `0.0.0.0/0` (target tag `maneeo-prod`).
   - `maneeo-allow-iap-ssh`: `tcp:22` from `35.235.240.0/20` (IAP only, target tag `maneeo-prod`).
   - `maneeo-deny-all-ingress`: priority `65534`, denies `all` from `0.0.0.0/0`.
7. **VM `maneeo-prod`:** `e2-small`, Debian 12, 20 GB `pd-balanced`, zone `asia-south1-a`, attached to `maneeo-net` / `maneeo-asia-south1`, Shielded VM enabled, OS Login enabled (`enable-oslogin=TRUE`), static IP `maneeo-prod-ip`, startup script [`vm-startup.sh`](./vm-startup.sh), and Ops Agent config [`../prod/ops-agent.yaml`](../prod/ops-agent.yaml).
   - `vm-startup.sh` installs Docker Engine + Compose plugin, creates a 1 GB `/swapfile` (persisted in `/etc/fstab`), installs the Ops Agent, syncs `/etc/google-cloud-ops-agent/config.yaml` from instance metadata (restarting on change), creates `/opt/maneeo/deploy` (`0700`), and enables `maneeo-db-dump.timer` once `rollout.sh` has installed it.
8. **Dump bucket `maneeo-848b2-db-dumps`:** `asia-south1`, uniform bucket-level access, public access prevention enforced, lifecycle rule deleting objects older than 30 days.
9. **Monitoring & alerts:**
   - Email notification channel (address supplied via `ALERT_EMAIL`, never committed).
   - Uptime checks (HTTPS port 443, every 5 min, 3 regions: `usa-iowa`, `europe`, `asia-pacific`):
     - `https://maneeo.shop/`
     - `https://api.maneeo.shop/health/ready`
     - `https://pharma.maneeo.shop/`
   - Log-based counter metric `maneeo_db_dump_success` matching syslog `maneeo-db-dump` entries with `"status":"success"`.
   - Alert policies from [`policies/`](./policies/):
     - `uptime-down.json`: fails from at least 2 of 3 regions for 10 min; notifies on open and recovery (`CLOSED`).
     - `dump-failed.json`: matches syslog `maneeo-db-dump` entries with `"status":"failure"` (rate-limited to 5 min).
     - `dump-missing.json`: no `maneeo_db_dump_success` entry for 26 hours (uses a 25 h `alignmentPeriod` + 1 h `duration` with `EVALUATION_MISSING_DATA_ACTIVE` because Cloud Monitoring caps `conditionAbsent` at 23.5 h).
     - `memory-high.json`: `agent.googleapis.com/memory/percent_used` (`state="used"`) above 85% for 15 min.
10. **Billing budget:** monthly budget on billing account `01CB05-6918CD-C3EECF`, scoped to project `maneeo-848b2`, alerting at 50%, 90%, and 100% of `BUDGET_INR` (default `2500` INR).

## What exists after bootstrap

| Resource | Name | Why |
|---|---|---|
| Service account | `maneeo-prod-vm` | VM identity for pulling images, reading secrets, writing logs/metrics/traces, Firebase Admin/FCM, and uploading DB dumps (no key file) |
| Service account | `maneeo-build` | Cloud Build identity for pushing images, writing build logs, and rolling out via IAP + OS Login |
| Artifact Registry repo | `maneeo` (`asia-south1`) | Stores production Docker images tagged by commit SHA (keeps 10 most recent versions per image) |
| Secret Manager secret | `maneeo-prod-runtime` | Holds production runtime env JSON (read on the VM during rollout; never passes through Cloud Build) |
| VPC network | `maneeo-net` (custom mode) | Isolates production from Google's `default` network (which allows SSH/RDP/ICMP from `0.0.0.0/0`) |
| Subnet | `maneeo-asia-south1` (`10.10.0.0/24`) | Regional subnet in `asia-south1` for `maneeo-prod` |
| Static external IP | `maneeo-prod-ip` | Stable IPv4 address for production DNS records |
| Firewall rules | `maneeo-allow-web`, `maneeo-allow-iap-ssh`, `maneeo-deny-all-ingress` | Only `80`/`443` from the internet and `22` from IAP (`35.235.240.0/20`); explicit deny-all at priority `65534` |
| Compute Engine VM | `maneeo-prod` (`e2-small`, `asia-south1-a`) | Runs the Docker Compose production stack, Ops Agent, 1 GB swap, and nightly dump timer |
| Cloud Storage bucket | `maneeo-848b2-db-dumps` | Stores nightly `pg_dump` backups for 30 days (uniform access, public access prevented) |
| Monitoring channel | `Maneeo production alerts` | Email destination for uptime, dump, memory, and budget alerts |
| Uptime checks | `maneeo-shop`, `maneeo-api`, `maneeo-pharma` | HTTPS checks every 5 min from 3 regions |
| Log-based metric | `maneeo_db_dump_success` | Counts successful `maneeo-db-dump` syslog entries for the 26 h absence alert |
| Alert policies | `uptime-down`, `dump-failed`, `dump-missing`, `memory-high` | Emails owner on outage (+ recovery), dump failure, missing dump, or sustained high memory |
| Billing budget | `Maneeo monthly budget` | Alerts at 50%, 90%, and 100% of `BUDGET_INR` (default `2500` INR) |

## Estimated monthly cost

From the spec (`asia-south1`, before 18% GST):

| Resource | Estimate |
|---|---|
| `e2-small` VM | $14.69 |
| 20 GB `pd-balanced` disk | $2.40 |
| Static external IP (in use) | $3.65 |
| Cloud Build, Artifact Registry (with cleanup), Logging, Trace, Monitoring, dump bucket | Within free allowances at current volume (a few dollars at most) |
| **Total** | **~$21/month (~₹1,900 + GST)** |

Supabase remains on the free plan. The VPS keeps its existing cost as the test environment.

## How to run `bootstrap.sh`

```bash
ALERT_EMAIL="<owner-email>" bash deploy/gcp/bootstrap.sh
```

Optionally override the budget amount (in INR):

```bash
ALERT_EMAIL="<owner-email>" BUDGET_INR=3000 bash deploy/gcp/bootstrap.sh
```

Verify key resources after running:

```bash
gcloud compute instances describe maneeo-prod --zone asia-south1-a --project maneeo-848b2
gcloud artifacts repositories describe maneeo --location asia-south1 --project maneeo-848b2
gcloud monitoring uptime list-configs --project maneeo-848b2
```

Check your inbox and confirm the Cloud Monitoring email channel verification message if Google sends one.

## Manual steps after bootstrap (Plan Task 8, Steps 4 & 5)

### Console setup (Step 4)

1. Connect GitHub to **Cloud Build (2nd gen)** in region `asia-south1`.
2. Create trigger **`maneeo-prod`**:
   - Event: push to branch `^main$`
   - Configuration: `cloudbuild.yaml`
   - Service account: `maneeo-build@maneeo-848b2.iam.gserviceaccount.com`
3. Load the runtime secret from a local file (see next section).
4. In **Firebase Console → Authentication → Settings → Authorized domains**, add:
   - `test.maneeo.shop`
   - `pharma.test.maneeo.shop`

### Branch & protection setup (Step 5)

1. Create the `test` branch from `main` and push it.
2. Protect `main` via `gh api`:
   - Require a pull request before merging.
   - Require status checks `source-is-test` and the Cloud Build trigger check to pass.
   - Disallow force pushes and branch deletions.
   - Enforce rules for administrators (owner included).
3. Verify with `gh api repos/:owner/:repo/branches/main/protection`.

## Runtime secret (`maneeo-prod-runtime`)

> **Supabase IPv4/IPv6 note:** Supabase's direct connection host (`db.<ref>.supabase.co`) is IPv6-only, and Compute Engine VMs are IPv4-only by default. So `DUMP_DATABASE_URL` must be the Supavisor *session* pooler URL (port `5432` on the pooler host), **not** the direct host and **not** the transaction pooler (port `6543`).

Create a local file `secret.json` matching the keys allowed by [`../prod/render_env.py`](../prod/render_env.py) (all values below are fake placeholders — replace with real values locally, never commit or paste them into chat):

```json
{
  "DATABASE_URL": "postgresql+psycopg://postgres.<project-ref>:<password>@<supavisor-pooler-host>:6543/postgres",
  "DUMP_DATABASE_URL": "postgresql://postgres.<project-ref>:<password>@<supavisor-pooler-host>:5432/postgres",
  "FIREBASE_PROJECT_ID": "maneeo-848b2",
  "BOT_ENABLED": "false",
  "PUBLIC_BASE_URL": "https://api.maneeo.shop",
  "META_APP_ID": "000000000000000",
  "META_ES_CONFIG_ID": "000000000000000",
  "WHATSAPP_OWNER_PAUSE_MINUTES": "30",
  "WHATSAPP_GRAPH_VERSION": "v21.0",
  "WHATSAPP_KEK_CURRENT": "v1",
  "WHATSAPP_KEK_KEYS": "{\"v1\":\"FAKE_BASE64_KEY\"}",
  "WHATSAPP_APP_SECRET": "FAKE_META_APP_SECRET",
  "WHATSAPP_VERIFY_TOKEN": "FAKE_VERIFY_TOKEN",
  "BOT_INBOUND_TOKEN": "FAKE_INBOUND_TOKEN",
  "SARVAM_API_KEY": "FAKE_SARVAM_API_KEY"
}
```

Load it into Secret Manager and delete the local file immediately:

```bash
gcloud secrets versions add maneeo-prod-runtime \
  --project maneeo-848b2 \
  --data-file=secret.json
rm -f secret.json
```

Notes:
- `DATABASE_URL` and `FIREBASE_PROJECT_ID` are required; all other keys are optional when unused.
- `render_env.py` rejects unknown keys and multiline/null values.
- `DUMP_DATABASE_URL` is used only by `deploy/prod/db-dump.sh` and is never written into `backend.env`.
- Keep `BOT_ENABLED` set to `"false"` during cutover until the VPS stack's bot is confirmed off.

## Cutover runbook

Follow these steps in order (from Plan Task 9):

- [ ] **Step 1 (T-1 day, owner):** Lower the DNS TTL of `maneeo.shop`, `www.maneeo.shop`, `api.maneeo.shop`, and `pharma.maneeo.shop` to `300` seconds.
- [ ] **Step 2 (owner's go):** Copy the VPS `certs` volume (including `www.maneeo.shop`) to the VM's `maneeo_certs` volume using `tar` over the two SSH sessions (IAP SSH for the VM).
  - Note: Any copied certificate whose `/etc/letsencrypt/renewal/<name>.conf` says `authenticator = standalone` must be switched to `authenticator = webroot`, `webroot_path = /var/www/certbot`, and a `[[webroot_map]]` entry `<name> = /var/www/certbot`, because nginx holds port 80 on the VM; then check with `certbot renew --dry-run` inside the certbot container.
- [ ] **Step 3 (owner's go):** Confirm `BOT_ENABLED` is `"false"` in `maneeo-prod-runtime` for the first deploy. Run the trigger manually:
  ```bash
  gcloud builds triggers run maneeo-prod --region asia-south1 --branch main --project maneeo-848b2
  ```
  Watch Cloud Build and verify all checks and rollout health checks pass.
- [ ] **Step 4:** Verify over HTTPS before changing DNS:
  ```bash
  curl --resolve maneeo.shop:443:<STATIC_IP> https://maneeo.shop/
  curl --resolve api.maneeo.shop:443:<STATIC_IP> https://api.maneeo.shop/health/ready
  curl --resolve pharma.maneeo.shop:443:<STATIC_IP> https://pharma.maneeo.shop/
  ```
  Expect HTTP 200 with valid TLS certificates.
- [ ] **Step 5 (owner):** Switch DNS for `maneeo.shop`, `www.maneeo.shop`, `api.maneeo.shop`, and `pharma.maneeo.shop` to `maneeo-prod-ip`. Recheck with plain `curl` and from the Android app. Confirm the VPS stack's bot is stopped/off, then update `BOT_ENABLED` in `maneeo-prod-runtime` to the production value and re-run the trigger.
- [ ] **Step 6:** Verify logs appear in Cloud Logging with severity and trace links, traces appear in Cloud Trace, uptime checks are green, and the first nightly dump object exists in `gs://maneeo-848b2-db-dumps` the next morning.
- [ ] **Step 7 (after 7 stable days):** Move the VPS to its test role (while waiting, pushes to `test` run checks only because `TEST_ENV_READY` is not `'true'`):
  - Point `test.maneeo.shop`, `api.test.maneeo.shop`, and `pharma.test.maneeo.shop` at the VPS (owner).
  - Stop the old production stack on the VPS and issue test certificates with `certbot certonly --standalone` for the three test names.
  - Create the GitHub `test` environment with `TEST_POSTGRES_PASSWORD`, `FIREBASE_ADMIN_JSON`, SSH settings, and vars.
  - Set `TEST_ENV_READY=true` and re-run the GitHub deploy workflow. Confirm test sites respond with `X-Robots-Tag: noindex, nofollow` and no bot activity.
- [ ] **Step 8 (owner confirms):** Remove the old production release folders from the VPS and delete the `prod` GitHub environment.

## Rollback

Images remain tagged by commit SHA in Artifact Registry (10 most recent versions per image kept):

1. Open **Cloud Build → History** and re-run the build of the previous known-good commit.
2. Revert the bad change on `test` and merge `test` → `main` forward so git history and production stay aligned.
