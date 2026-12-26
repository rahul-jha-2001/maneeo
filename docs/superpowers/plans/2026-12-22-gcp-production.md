# Production on Google Cloud, test on the VPS: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.
>
> **In this repo:** code tasks (1 to 7) are written by agy on a feature branch and reviewed by Claude. Task 8 (creating Google resources) and Task 9 (cutover) are run by Claude with the owner's confirmation for each live change. agy never touches Google Cloud, the VPS, DNS or production URLs.

**Goal:** Production runs on one Google Cloud VM in Mumbai and is deployed by Cloud Build on every push to `main`. The VPS becomes the test environment, with its own Postgres, deployed by GitHub Actions on every push to the long-lived `test` branch. Work flows feature branch → `test` (test site) → pull request `test` → `main` (production).

**Architecture:** The same `store/backend/compose.yml` runs in both places. Each environment adds a small override file: `compose.test.yml` adds Postgres and turns on the debug tools, and `compose.prod.yml` adds the OpenTelemetry Collector and the `www` site. Production secrets live in one Secret Manager secret. The VM reads it at rollout, so secrets never pass through Cloud Build. Cloud Build reaches the VM over IAP SSH.

**Tech Stack:** Docker Compose, nginx, GitHub Actions, Cloud Build, Artifact Registry, Secret Manager, Compute Engine, Ops Agent, OpenTelemetry Collector (contrib, `googlecloud` exporter), Cloud Monitoring, Cloud Storage, bash, Python 3.13 (tests via the backend venv).

**Spec:** `docs/superpowers/specs/2026-12-22-gcp-production-design.md`

## Global Constraints

- Region `asia-south1`, project `maneeo-848b2`, VM `maneeo-prod` (e2-small, Debian 12, 20 GB balanced disk), service account `maneeo-prod-vm`, Artifact Registry repo `maneeo`.
- Production hosts: `maneeo.shop`, `www.maneeo.shop`, `api.maneeo.shop`, `pharma.maneeo.shop`. Test hosts: `test.maneeo.shop`, `api.test.maneeo.shop`, `pharma.test.maneeo.shop`. There is no `www` on test.
- Test must never use the Supabase `DATABASE_URL`, and must always run with `BOT_ENABLED=false`, whatever the repo vars say.
- Production releases come only from pushes to `main`, and `main` takes changes only through a pull request from `test` (branch protection plus a check). Tests must pass in Cloud Build before anything is pushed or rolled out.
- No secrets in the repo, in images or in Cloud Build logs. **The owner's email address is never committed**: it is passed at run time as `ALERT_EMAIL`.
- SSH to the VM is allowed only from `35.235.240.0/20` (IAP). Only 80 and 443 are open to the internet.
- Pin every image to a version tag (no `latest`), as the repo does today.
- agy guardrails go in every brief: stay on the feature branch; no push, merge, rebase or `reset --hard`; never switch to or change main; no remote DBs, ssh, deploy scripts or production URLs; local Postgres on 5434 only; don't weaken or skip tests; no unrelated refactors; no Co-Authored-By lines.

## Review Focus

1. **The test deploy runs before the move.** Merging this branch must not deploy test settings over today's production on the VPS. The `deploy` job runs only when the repo variable `TEST_ENV_READY == 'true'` (Task 4 test).
2. **Rollout with a missing or bad secret key.** `render_env.py` must stop the rollout before compose starts, naming the key but never printing its value (Task 5 tests).
3. **The `DATABASE_URL` driver prefix in the dump job.** `pg_dump` rejects `postgresql+psycopg://`, so it must be rewritten to `postgresql://` (Task 6 test).
4. **nginx starting without the `www` certificate on test.** The `www` server blocks exist only in the production override (Task 1 test).
5. **A pull request into `main` from a branch other than `test`.** It must fail the `source-is-test` check, so nothing reaches production without passing through the test site (Task 4 test).
6. **The pharmacy host on test.** The frontend container's nginx picks the pharmacy site by `server_name`, so it must accept `pharma.test.maneeo.shop`, or test pharmacy pages would serve the shop site (Task 2 test).

---

### Task 1: Make nginx's `www` site and `noindex` header depend on the environment

**Files:**
- Modify: `store/backend/compose.yml` (nginx `environment`, `configs.nginx_template`, new `configs.nginx_www_template`; `dozzle` and `jaeger` get `profiles: [debug]`)
- Create: `store/backend/compose.prod.yml` (for now, only the nginx `configs` entry that mounts the `www` template; Task 3 extends it)
- Test: `store/backend/tests/test_deploy_config.py` (new)

**Interfaces:**
- Produces: compose config `nginx_www_template`, mounted at `/etc/nginx/templates/www.conf.template` only by `compose.prod.yml`. The nginx env var `ROBOTS_TAG` (default empty) feeds `add_header X-Robots-Tag "$${ROBOTS_TAG}" always;` in each 443 server block of the main template. nginx sends no header when the value is empty. The profile `debug` holds dozzle and jaeger.
- Produces: the test helper `load_compose(*files) -> dict`, which loads with `yaml.safe_load` and merges service maps the same way as `docker compose -f a -f b`, for the keys these tests use (services, configs, environment, depends_on, profiles). Later tasks reuse it.

- [ ] **Step 1: Write failing tests** in `test_deploy_config.py`:
  - `test_base_template_has_no_www_server`: `"www." not in compose["configs"]["nginx_template"]["content"]`.
  - `test_prod_override_mounts_www_template`: in `load_compose("compose.yml","compose.prod.yml")`, the nginx `configs` include `{"source": "nginx_www_template", "target": "/etc/nginx/templates/www.conf.template"}`, and that config's content contains `server_name www.$${FRONTEND_HOST};` and `ssl_certificate     /etc/letsencrypt/live/www.$${FRONTEND_HOST}/fullchain.pem;`.
  - `test_robots_header_defaults_off`: nginx env `ROBOTS_TAG == "${ROBOTS_TAG:-}"`; the template contains `add_header X-Robots-Tag "$${ROBOTS_TAG}" always;` once per `listen 443` block.
  - `test_debug_tools_are_opt_in`: `dozzle` and `jaeger` have `profiles == ["debug"]`.
  - `test_http_redirect_block_has_no_www`: the base port-80 `server_name` line is exactly `server_name $${API_HOST} $${FRONTEND_HOST} $${PHARMA_HOST};`.
- [ ] **Step 2: Run** `cd backend && PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 .venv/bin/pytest -q -p asyncio -p anyio tests/test_deploy_config.py`. Expected: FAIL.
- [ ] **Step 3: Move the two `www` server blocks** (the port 80 one and the 443 one) unchanged from `nginx_template` into a new top-level config `nginx_www_template`. Add `ROBOTS_TAG` and the header. Add the profiles. Create `compose.prod.yml` holding the nginx `configs` list, which is the base entry plus the `www` entry (compose replaces lists, so repeat the base entry). `api`'s `OTEL_EXPORTER_OTLP_ENDPOINT` stays `http://jaeger:4317` in the base file.
- [ ] **Step 4: Run** the same pytest command and `docker compose -f store/backend/compose.yml -f store/backend/compose.prod.yml config -q` with dummy `MANEEO_IMAGE`, `MANEEO_PHARMA_IMAGE`, `MANEEO_FRONTEND_IMAGE` and `MANEEO_ENV_FILE` values. Expected: PASS, and compose exits 0.
- [ ] **Step 5: Commit** "Make nginx's www site and noindex header per environment".

### Task 2: Build the test sites with test URLs

**Files:**
- Modify: `frontend/scripts/build.py` (`load_pharma_config`, `build_pharma`, `main`)
- Modify: `frontend/Dockerfile` (`ARG PHARMA_SITE_URL=https://pharma.maneeo.shop`, passed as `--pharma-site-url "$PHARMA_SITE_URL"`)
- Modify: `frontend/nginx.conf`: the pharmacy `server_name` becomes `pharma.maneeo.shop pharma.test.maneeo.shop pharma.localhost`
- Test: `frontend/pharma/tests/test_build.py`

**Interfaces:**
- Produces: the CLI flag `--pharma-site-url URL`, which overrides `pharma.siteUrl` from `site.config.json` (trailing `/` stripped, must start with `https://` in `--release` mode, otherwise `BuildError`). It also produces `build_pharma(release: bool, site_url: str | None = None)` and the Docker build args `SITE_URL` and `PHARMA_SITE_URL`.

- [ ] **Step 1: Write failing tests:**
  - `test_pharma_site_url_override`: running `build.py --release --only pharma --pharma-site-url https://pharma.test.maneeo.shop/` into a temp copy (or with the existing test harness) gives built HTML containing `https://pharma.test.maneeo.shop` and not `https://pharma.maneeo.shop`.
  - `test_pharma_site_url_rejects_http_in_release`: `http://x` with `--release` exits 1 with `build failed:`.
  - `test_site_nginx_serves_pharma_test_host`: `frontend/nginx.conf` contains `server_name pharma.maneeo.shop pharma.test.maneeo.shop pharma.localhost;`.
- [ ] **Step 2: Run** `python -I -m unittest discover -s frontend/pharma/tests -p 'test_*.py'`. Expected: the new tests FAIL.
- [ ] **Step 3: Implement** the flag, the Dockerfile argument and the `server_name` line.
- [ ] **Step 4: Run** the unittest command, then `node --test 'frontend/pharma/tests/*.test.mjs'` and `python -I frontend/scripts/build.py --release`. Expected: all pass, and the default build still contains `https://pharma.maneeo.shop`.
- [ ] **Step 5: Commit** "Let the site build take a pharmacy site URL for test builds".

### Task 3: Production compose override and telemetry

**Files:**
- Modify: `store/backend/compose.prod.yml`
- Create: `deploy/prod/otel-collector.yaml`
- Create: `deploy/prod/ops-agent.yaml`
- Test: `store/backend/tests/test_deploy_config.py`

**Interfaces:**
- Consumes: `load_compose` from Task 1.
- Produces: the compose service `otel-collector` (image `otel/opentelemetry-collector-contrib:<pinned 0.x release>`, config mounted from `./otel-collector.yaml`, `restart: unless-stopped`, logging `*logs`-equivalent, no published ports). `api` gets `OTEL_EXPORTER_OTLP_ENDPOINT: http://otel-collector:4317` and `depends_on.otel-collector: service_started`.

- [ ] **Step 1: Write failing tests:**
  - `test_prod_points_traces_at_collector`: the merged prod `api.environment.OTEL_EXPORTER_OTLP_ENDPOINT == "http://otel-collector:4317"`.
  - `test_prod_has_no_debug_services_by_default`: dozzle and jaeger in the merged prod config still carry `profiles: ["debug"]`, so they don't start without `COMPOSE_PROFILES=debug`.
  - `test_prod_mounts_no_firebase_key`: no service in the merged prod config has a volume containing `firebase-admin.json` and no `FIREBASE_CREDENTIALS_PATH`.
  - `test_collector_config_exports_to_google`: `otel-collector.yaml` parses; `receivers.otlp.protocols.grpc.endpoint == "0.0.0.0:4317"`; `service.pipelines.traces.exporters == ["googlecloud"]`; it has a `batch` processor and a `memory_limiter` processor with `limit_mib <= 200`.
  - `test_ops_agent_reads_docker_json_logs`: `ops-agent.yaml` has a `files` receiver with `include_paths: ["/var/lib/docker/containers/*/*-json.log"]` and a `parse_json` processor whose pipeline goes to Cloud Logging.
- [ ] **Step 2: Run** the pytest command from Task 1. Expected: FAIL.
- [ ] **Step 3: Implement** the files. The `googlecloud` exporter takes its project from the VM's metadata, so no project id goes in the config. In `ops-agent.yaml`, parse the Docker envelope (`log` field), then the app's JSON line inside it, so `severity` and `logging.googleapis.com/trace` take effect. *Builder's call:* if a two-step parse isn't supported, parse once and say so in the commit.
- [ ] **Step 4: Run** the tests and `docker compose ... -f compose.prod.yml config -q`. Expected: PASS, exit 0.
- [ ] **Step 5: Commit** "Add the production compose override with the OpenTelemetry Collector".

### Task 4: Turn the GitHub deploy into the test deploy

**Files:**
- Create: `store/backend/compose.test.yml`
- Modify: `.github/workflows/deploy.yml`
- Create: `.github/workflows/main-from-test.yml`
- Modify: `store/backend/tests/test_whatsapp_deploy.py`, `store/backend/tests/test_deploy_config.py`

**Interfaces:**
- Produces: the compose service `postgres` (`postgres:17-alpine`, volume `pgdata`, `POSTGRES_DB=maneeo_test`, user `maneeo`, password from `${TEST_POSTGRES_PASSWORD:?}` in `compose.env`, a `pg_isready` healthcheck, no published ports). `migrate` and `pharma-migrate` get `depends_on.postgres: service_healthy`.
- Produces: in the workflow, `on.push.branches: [test]` (the same `paths` list as today), every job's `if` set to `github.ref == 'refs/heads/test'`, `concurrency.group: deploy-test`, `deploy.environment: test`, and `deploy.if: vars.TEST_ENV_READY == 'true'`. The hosts are `api.test.maneeo.shop`, `test.maneeo.shop` and `pharma.test.maneeo.shop`. The frontend image is built with `build-args: SITE_URL=https://test.maneeo.shop` and `PHARMA_SITE_URL=https://pharma.test.maneeo.shop`. The bundle generator writes `BOT_ENABLED=false` unconditionally and `DATABASE_URL=postgresql+psycopg://maneeo:<TEST_POSTGRES_PASSWORD>@postgres:5432/maneeo_test`, and puts `TEST_POSTGRES_PASSWORD`, `ROBOTS_TAG=noindex, nofollow` and `COMPOSE_PROFILES=debug` in `compose.env`. The generator no longer reads `secrets.DATABASE_URL`. `rollout.sh` adds `-f compose.test.yml` to the compose command.
- Produces: `main-from-test.yml`, which runs on `pull_request` into `main` with one job, `source-is-test`. The job fails unless `github.head_ref == 'test'` and the head repo is this repo. Branch protection makes it a required check in Task 8.

- [ ] **Step 1: Write failing tests:**
  - In `test_whatsapp_deploy.py`, add `test_test_bundle_never_enables_the_bot`. Run the generator with `BOT_ENABLED=true` and `DATABASE_URL=postgresql://prod.supabase/x` in the env, plus `TEST_POSTGRES_PASSWORD=pw`. Assert that `runtime["BOT_ENABLED"] == "false"`, that `runtime["DATABASE_URL"] == "postgresql+psycopg://maneeo:pw@postgres:5432/maneeo_test"`, and that `"supabase" not in (tmp_path/"backend.env").read_text()`. Update the existing test's inputs for the new required `TEST_POSTGRES_PASSWORD` and the removed `DATABASE_URL`, keeping its assertions.
  - `test_test_bundle_rejects_unsafe_password`: a password containing `@`, `/`, `:` or a newline exits non-zero. (*Builder's call:* allow only `[A-Za-z0-9_-]{16,}`.)
  - In `test_deploy_config.py`, add `test_workflow_deploys_test_only_when_ready`: the parsed workflow's `jobs.deploy.if == "vars.TEST_ENV_READY == 'true'"`, `environment == "test"`, the hosts are the three test names, and the frontend build step's `build-args` contain both test URLs.
  - `test_workflow_deploys_from_test_branch`: `on.push.branches == ["test"]`, no job's `if` mentions `refs/heads/main`, and the push `paths` still include `backend/**`, `pharma/**` and `frontend/**`.
  - `test_main_only_accepts_test`: `main-from-test.yml` triggers on `pull_request` with `branches: [main]`, and its job `source-is-test` has an `if` or step that fails when `github.head_ref != 'test'`.
  - `test_test_override_adds_private_postgres`: in the merged `compose.yml` + `compose.test.yml`, `postgres` has no `ports`, `migrate` depends on `postgres: service_healthy`, and the image is `postgres:17-alpine`.
- [ ] **Step 2: Run** the backend pytest command on both files. Expected: FAIL.
- [ ] **Step 3: Implement** the changes. Rename the "prod" wording in the workflow comments to "test". Keep `FIREBASE_ADMIN_JSON`, because the VPS has no Google credentials. The `test`, `test-pharma` and `test-frontend` jobs stay as they are.
- [ ] **Step 4: Run** the full backend suite (`ruff format --check`, `ruff check`, `mypy`, pytest) and `actionlint .github/workflows/deploy.yml` if it's installed. Expected: PASS.
- [ ] **Step 5: Commit** "Turn the GitHub deploy into the test environment on the VPS".

### Task 5: Production rollout script on the VM

**Files:**
- Create: `deploy/prod/render_env.py`
- Create: `deploy/prod/rollout.sh`
- Test: `store/backend/tests/test_prod_rollout.py`

**Interfaces:**
- Produces: `render_env.py`, run as `python3 render_env.py <out_dir>` with the Secret Manager JSON on stdin. It writes `<out_dir>/backend.env` (mode 0600, `ENVIRONMENT=production`, `CORS_ORIGINS=[]`, plus the allowed keys that are present) and `<out_dir>/compose.env` (`API_HOST=api.maneeo.shop`, `FRONTEND_HOST=maneeo.shop`, `PHARMA_HOST=pharma.maneeo.shop`, `ROBOTS_TAG=`). Allowed keys: the runtime list of today's workflow (`DATABASE_URL`, `FIREBASE_PROJECT_ID`, `BOT_ENABLED`, `PUBLIC_BASE_URL`, `META_APP_ID`, `META_ES_CONFIG_ID`, `WHATSAPP_OWNER_PAUSE_MINUTES`, `WHATSAPP_GRAPH_VERSION`, `WHATSAPP_KEK_CURRENT`, `WHATSAPP_KEK_KEYS`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN`, `BOT_INBOUND_TOKEN`, `SARVAM_API_KEY`) plus `DUMP_DATABASE_URL`. `DATABASE_URL` and `FIREBASE_PROJECT_ID` are required. On error it exits 2 with a message naming the key, never the value.
- Produces: `rollout.sh <api_image> <frontend_image> <pharma_image>`, run from a fresh private release folder that holds the `deploy/prod/*` files and `store/backend/compose.yml`. Steps: `gcloud secrets versions access latest --secret=maneeo-prod-runtime | python3 render_env.py .`; log Docker in to `asia-south1-docker.pkg.dev` with `gcloud auth print-access-token` (temporary `DOCKER_CONFIG`, as today); then `pull`, `up -d --wait`, recreate nginx, check both `/health/ready`, and keep three release folders, all as today's `rollout.sh`. The whole rollout runs under `flock -w 900 /opt/maneeo/deploy/.lock`, so two merges close together never roll out at once. The compose command is `docker compose -p maneeo --env-file compose.env -f compose.yml -f compose.prod.yml`, with `MANEEO_ENV_FILE="$PWD/backend.env"`.

- [ ] **Step 1: Write failing tests** for `render_env.py` (subprocess, temp dir):
  - `test_renders_allowed_keys_and_prod_hosts`: the output files hold the exact expected lines, and `backend.env` has mode `0o600`.
  - `test_unknown_key_rejected`: `{"DATABASE_URL":"x","FIREBASE_PROJECT_ID":"p","EVIL":"1"}` exits 2, and stderr contains `EVIL`.
  - `test_missing_required_key_names_it`: without `DATABASE_URL` it exits 2, and stderr contains `DATABASE_URL`.
  - `test_multiline_value_rejected_without_echo`: a value `"sec\nret"` exits 2, and stderr does not contain `sec`.
  - `test_not_json_object`: `[]` and garbage both exit 2.
  - `test_rollout_uses_prod_override_and_ar`: `rollout.sh` contains `-f compose.prod.yml`, `asia-south1-docker.pkg.dev`, `maneeo-prod-runtime`, `flock` and `set -euo pipefail`, and has no `ghcr.io`.
- [ ] **Step 2: Run** `PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 .venv/bin/pytest -q -p asyncio -p anyio tests/test_prod_rollout.py`. Expected: FAIL.
- [ ] **Step 3: Implement** both files. `render_env.py` uses only the standard library, because the VM runs it with Debian's `python3`.
- [ ] **Step 4: Run** the tests and `bash -n deploy/prod/rollout.sh` (and `shellcheck` if it's installed). Expected: PASS.
- [ ] **Step 5: Commit** "Add the production rollout script that reads secrets from Secret Manager".

### Task 6: Nightly database copy

**Files:**
- Create: `deploy/prod/db-dump.sh`, `deploy/prod/maneeo-db-dump.service`, `deploy/prod/maneeo-db-dump.timer`
- Test: `store/backend/tests/test_prod_rollout.py`

**Interfaces:**
- Produces: `db-dump.sh <bucket>`. It reads `maneeo-prod-runtime` and uses `DUMP_DATABASE_URL` if set, else `DATABASE_URL`. It rewrites a `postgresql+<driver>://` prefix to `postgresql://`, runs `pg_dump --format=custom` inside `postgres:17-alpine` (no host install), and uploads with `gcloud storage cp` to `gs://<bucket>/maneeo-YYYYMMDDTHHMMSSZ.dump`. Finally it writes one line to syslog with `logger -t maneeo-db-dump`: either `{"event":"db_dump","status":"success","bytes":N,"object":"..."}` or `{"event":"db_dump","status":"failure","stage":"..."}`, exiting non-zero on failure. The URL never appears in arguments visible in `ps` (pass it to the container with `--env-file` on a 0600 temp file, deleted on exit). The timer runs daily at 21:30 UTC (03:00 IST) with `Persistent=true`.

- [ ] **Step 1: Write failing tests:**
  - `test_dump_url_prefix_rewrite`: source a function `normalise_url` from the script (guard the main body with `[[ "${BASH_SOURCE[0]}" == "$0" ]]`) and check `postgresql+psycopg://u:p@h:5432/d` → `postgresql://u:p@h:5432/d`, with `postgresql://…` unchanged.
  - `test_dump_logs_failure_line`: run with a fake `gcloud` on `PATH` that exits 1. The fake `logger` gets a line with `"status":"failure"`, and the script exits non-zero.
  - `test_timer_schedule`: the timer has `OnCalendar=*-*-* 21:30:00 UTC` and `Persistent=true`.
- [ ] **Step 2: Run** the tests. Expected: FAIL.
- [ ] **Step 3: Implement** the files. Note in a comment at the top of the script: Supabase's transaction pooler (port 6543) can't run `pg_dump`, so set `DUMP_DATABASE_URL` to the session pooler or direct URL.
- [ ] **Step 4: Run** the tests and `bash -n`. Expected: PASS.
- [ ] **Step 5: Commit** "Add the nightly database copy to Cloud Storage".

### Task 7: Cloud Build pipeline

**Files:**
- Create: `cloudbuild.yaml` (repo root)
- Create: `deploy/ci/backend_checks.sh`
- Test: `store/backend/tests/test_deploy_config.py`

**Interfaces:**
- Consumes: `deploy/prod/*` (Tasks 3, 5 and 6) and `store/backend/compose.yml` + `compose.prod.yml`.
- Produces: `deploy/ci/backend_checks.sh <project_dir> <db_name>`, run in image `postgres:17-bookworm` as root from `/workspace`. It sets `UV_PROJECT_ENVIRONMENT=/opt/venv` (outside the repo, so host `.venv` folders are never clobbered), starts Postgres on port **5434** in the same container with `POSTGRES_PASSWORD=postgres PGPORT=5434 docker-entrypoint.sh postgres -p 5434 &`, and waits up to 60 s for `pg_isready -h localhost -p 5434 -U postgres`. Then it creates `<db_name>` if missing, installs `curl` and `ca-certificates`, installs uv `0.9.8` from `https://astral.sh/uv/0.9.8/install.sh`, runs `uv sync --locked --python 3.13`, sets `DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/<db_name>`, and runs the GitHub `test` job's commands via `uv run --no-sync`: `alembic upgrade head`, `alembic check`, `ruff format --check src tests`, `ruff check src tests`, `mypy src tests`, and `PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 uv run --no-sync pytest -q -p asyncio -p anyio`.
- Produces: `cloudbuild.yaml` (triggered on pushes to branch `main`; image refs use `$COMMIT_SHA`, no `TAG_NAME`) with substitutions `_REGION=asia-south1`, `_ZONE=asia-south1-a`, `_VM=maneeo-prod`, `_REPO=maneeo`, `serviceAccount: projects/maneeo-848b2/serviceAccounts/maneeo-build@maneeo-848b2.iam.gserviceaccount.com`, `options: {logging: CLOUD_LOGGING_ONLY, machineType: E2_HIGHCPU_8, dynamicSubstitutions: true}`, and `timeout: 3600s`. Steps (with ids):
  1. `checks-backend` and `checks-pharma` (`postgres:17-bookworm`, `waitFor: ['-']`), running `deploy/ci/backend_checks.sh`.
  2. `checks-frontend` (`python:3.12-slim`, `waitFor: ['-']`), running the vendor check, `pip install 'pillow>=11,<13'`, `build.py --release` and the unittest command; then `checks-frontend-js` (`node:22-slim`, `waitFor: ['checks-frontend']`) running `node --test 'frontend/pharma/tests/*.test.mjs'`.
  3. `build-api`, `build-pharma`, and `build-frontend` (`gcr.io/cloud-builders/docker`), each waiting for all four check ids, building contexts `backend`, `pharma/backend`, and `.` (`-f frontend/Dockerfile`, default production args), tagged `${_REGION}-docker.pkg.dev/$PROJECT_ID/${_REPO}/<maneeo-api|maneeo-pharma-api|maneeo-frontend>:$COMMIT_SHA`.
  4. `push-images` (`gcr.io/cloud-builders/docker`, `waitFor: ['build-api', 'build-pharma', 'build-frontend']`), pushing all three images explicitly (no top-level `images:`).
  5. `rollout` (`gcr.io/google.com/cloudsdktool/cloud-sdk:stable`, `waitFor: ['push-images']`). It stages `store/backend/compose.yml`, `store/backend/compose.prod.yml` and `deploy/prod/*` into `/tmp/maneeo-release-$BUILD_ID`, runs `gcloud compute scp --quiet --recurse --tunnel-through-iap --ssh-key-expire-after=1h` to `${_VM}:/tmp/`, then `gcloud compute ssh --quiet --tunnel-through-iap --ssh-key-expire-after=1h` to move the staged folder to `/opt/maneeo/deploy/release.$SHORT_SHA.$BUILD_ID` (mode 700 parent) and run `sudo bash .../rollout.sh <api> <frontend> <pharma>` (all `:$COMMIT_SHA`).

- [ ] **Step 1: Write failing tests:**
  - `test_cloudbuild_checks_gate_push`: every build step's `waitFor` includes all four check step ids (`checks-backend`, `checks-pharma`, `checks-frontend`, `checks-frontend-js`), `push-images` waits for all three builds, and `rollout` waits for `push-images`.
  - `test_cloudbuild_has_no_secrets`: the file never mentions `secretEnv`, `availableSecrets`, `DATABASE_URL` or `SARVAM`.
  - `test_cloudbuild_uses_iap`: every `gcloud compute ssh/scp` call has `--tunnel-through-iap`.
  - `test_cloudbuild_image_refs_use_commit_sha`: no `TAG_NAME` anywhere in `cloudbuild.yaml`, and all three images in the rollout command use `:$COMMIT_SHA`.
  - `test_backend_checks_match_github`: each command in the GitHub `test` job's run steps (migrate, check, format, lint, types, pytest) appears in `backend_checks.sh`. This keeps the two pipelines from drifting apart.
- [ ] **Step 2: Run** the tests. Expected: FAIL.
- [ ] **Step 3: Implement** the files.
- [ ] **Step 4: Run** the tests. Then run `docker run --rm -v "$PWD":/workspace -w /workspace postgres:17-bookworm bash deploy/ci/backend_checks.sh pharma/backend pharma_db_test` locally (this is local Docker only, so it's allowed for agy; check memory headroom first; also run `backend retail_db_test` if memory allows). Expected: tests PASS and the checks finish green.
- [ ] **Step 5: Commit** "Add the Cloud Build production pipeline".

### Task 8: Create the Google Cloud resources (Claude runs this, with the owner's confirmation)

**Files:**
- Create (agy): `deploy/gcp/bootstrap.sh`, an idempotent script (each `create` guarded by a `describe`) that takes `ALERT_EMAIL` and `BUDGET_INR` (default 2500) from the environment and refuses to run without `ALERT_EMAIL`
- Create (agy): `deploy/gcp/README.md`, covering what the script creates, the manual console steps, and how to load the runtime secret
- Test: `store/backend/tests/test_deploy_config.py`: `test_bootstrap_has_no_email` (no `@` followed by a domain in the script except service-account addresses ending in `.iam.gserviceaccount.com`) and `test_bootstrap_ssh_only_from_iap` (the only port-22 rule has source `35.235.240.0/20`)

The script creates, in order:
1. APIs: compute, artifactregistry, secretmanager, cloudbuild, iap, monitoring, logging, cloudtrace, storage, billingbudgets.
2. Service account `maneeo-prod-vm` with these roles: `artifactregistry.reader` on repo `maneeo`; `secretmanager.secretAccessor` on secret `maneeo-prod-runtime`; `logging.logWriter`, `monitoring.metricWriter`, `cloudtrace.agent`, `firebaseauth.admin` and `firebasecloudmessaging.admin` on the project; `storage.objectCreator` on the dump bucket.
3. Service account `maneeo-build` with these roles: `artifactregistry.writer` on the repo; `logging.logWriter`; `compute.osAdminLogin` and `compute.viewer` on the project; `iap.tunnelResourceAccessor`; and `iam.serviceAccountUser` on `maneeo-prod-vm`.
4. Artifact Registry repo `maneeo` (docker, asia-south1), with a cleanup policy keeping the 10 most recent versions per image.
5. Secret `maneeo-prod-runtime`, created with no versions. The owner loads its value from a local file with `gcloud secrets versions add maneeo-prod-runtime --data-file=-`, never pasted into chat.
6. Static IP `maneeo-prod-ip`. Firewall rules allow tcp:80,443 from `0.0.0.0/0` and tcp:22 from `35.235.240.0/20`, both on the `maneeo-prod` network tag.
7. VM `maneeo-prod`, with `enable-oslogin=TRUE` and a startup script that installs Docker Engine + the compose plugin from Docker's apt repo and the Ops Agent with `deploy/prod/ops-agent.yaml`, and enables the dump timer.
8. Bucket `maneeo-848b2-db-dumps` (asia-south1, uniform access, public access prevention, delete after 30 days).
9. The email notification channel (`ALERT_EMAIL`), and uptime checks every 5 min from 3 regions on `https://maneeo.shop/`, `https://api.maneeo.shop/health/ready` and `https://pharma.maneeo.shop/`. Alert policies: an uptime failure lasting 10 min, sent with a recovery email; the log-based alert `jsonPayload.status="failure"` on the `maneeo-db-dump` syslog tag; no success line for 26 h (log-based metric + absence condition); and VM memory above 85% for 15 min.
10. A budget on billing account `01CB05-6918CD-C3EECF` scoped to the project, alerting at 50/90/100% of `BUDGET_INR`.

- [ ] **Step 1 (agy):** Write the two tests, see them fail, write the script and README, see the tests pass, then commit "Add the Google Cloud bootstrap script".
- [ ] **Step 2 (Claude):** Review the script, then check Google's current Cloud Monitoring alerting prices. If the alerts would cost more than $2/month, tell the owner.
- [ ] **Step 3 (Claude, owner confirms):** Run `ALERT_EMAIL=… bash deploy/gcp/bootstrap.sh`. Check with `gcloud compute instances describe maneeo-prod`, `gcloud artifacts repositories describe maneeo --location asia-south1` and `gcloud monitoring uptime list-configs`. Expected: the resources exist, and the owner gets the channel's verification email if Google sends one.
- [ ] **Step 4 (owner, console):** Connect GitHub to Cloud Build (2nd gen, region asia-south1) and create the trigger `maneeo-prod`: push to branch `^main$`, config `cloudbuild.yaml`, service account `maneeo-build`. Load the runtime secret from a local file. Add `test.maneeo.shop` and `pharma.test.maneeo.shop` to Firebase's authorized domains.
- [ ] **Step 5 (Claude, owner confirms):** Create the `test` branch from `main` and push it. Protect `main` with `gh api` (require a pull request, require the `source-is-test` check and the Cloud Build check to pass, no force pushes, no deletions, and the owner included). Verify with `gh api repos/:owner/:repo/branches/main/protection`.

### Task 9: Cutover (Claude and the owner, using `deploy/gcp/README.md`'s runbook section, which agy writes in Task 8)

- [ ] **Step 1:** A day ahead, lower the TTL of `maneeo.shop`, `www`, `api` and `pharma` to 300 s (owner).
- [ ] **Step 2:** Copy the VPS `certs` volume (including `www.maneeo.shop`) to the VM's `maneeo_certs` volume, using a tar over the two SSH sessions, with Claude on the owner's go.
- [ ] **Step 3:** Make sure `BOT_ENABLED` is false in the runtime secret for the first deploy. Run the trigger by hand: `gcloud builds triggers run maneeo-prod --region asia-south1 --branch main` (Claude, owner's go). Watch Cloud Build. Expected: checks pass and the rollout's health checks pass.
- [ ] **Step 4:** Verify before moving DNS: `curl --resolve maneeo.shop:443:<IP> https://maneeo.shop/`, and the same for `api` (`/health/ready`) and `pharma`. Expected: 200, with valid certificates.
- [ ] **Step 5:** Switch DNS for the four production names to the static IP (owner). Recheck with plain `curl`, and from the phone app. Then set `BOT_ENABLED` back to the production value in the secret, and re-run the trigger only after confirming the VPS stack's bot is off.
- [ ] **Step 6:** Check that logs show in Cloud Logging with severity and trace links, that traces show in Cloud Trace, that the uptime checks are green, and that the first nightly dump object exists the next morning.
- [ ] **Step 7:** After 7 stable days, the VPS leaves its fallback role. (During that week pushes to `test` run the checks but deploy nowhere, because `TEST_ENV_READY` is still off.)
  - Point the three test names at the VPS (owner).
  - Stop the old stack and issue test certificates with `certbot certonly --standalone` for the three test names.
  - Create the GitHub `test` environment with `TEST_POSTGRES_PASSWORD`, `FIREBASE_ADMIN_JSON`, the SSH settings and the vars.
  - Set `TEST_ENV_READY=true` and re-run the deploy workflow. Expected: the test sites answer, with `X-Robots-Tag: noindex, nofollow` and no bot activity.
- [ ] **Step 8:** Remove the old production release folders from the VPS. Delete the `prod` GitHub environment (owner confirms).
