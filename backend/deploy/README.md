# Cloud Run deployment

The API runs as one Cloud Run service. A Cloud Run job runs Alembic migrations
from the **same image** before each service rollout. Cloud SQL for PostgreSQL is
the database, and Secret Manager holds the SQLAlchemy connection URL. The image
also contains the migration files. The WhatsApp ordering bot runs inside the API
service (see [WhatsApp bot](#4-whatsapp-bot)); the migration job never gets its
configuration.

## 1. Prerequisites

- A Google Cloud project with billing enabled, and a logged-in `gcloud` CLI.
- Permission to enable APIs, create Cloud SQL, Artifact Registry, Secret Manager,
  service accounts, Cloud Build images, Cloud Run jobs and services, and edit IAM.
- A Firebase project with phone authentication and the FCM API enabled. Cloud
  Run's runtime service account uses Application Default Credentials for Firebase
  Admin. Bootstrap grants it Firebase Authentication Admin (revocation checks
  and account deletion) and Firebase Cloud Messaging Admin in that project. If
  the Firebase project differs from the Cloud Run project, you need IAM grant
  permission in both projects.
- A decision about the web CORS origins. Native Android does not use CORS, but
  production configuration forbids a wildcard. Use `[]` if there is no web
  client; use an explicit JSON list if one exists.

Set `PROJECT_ID`, `REGION`, and `FIREBASE_PROJECT_ID` in your shell. Optional
names are `SQL_INSTANCE`, `DATABASE_NAME`, `AR_REPOSITORY`, `RUNTIME_ACCOUNT`,
`DB_SECRET`, `SERVICE`, and `MIGRATION_JOB`. The defaults are in the scripts.

## 2. Create long-lived resources

Review `bootstrap.sh` before running it: Cloud SQL incurs charges while it
exists. It creates a PostgreSQL 17 instance with automated backups, point-in-time
recovery, and deletion protection; a database; a Docker Artifact Registry
repository; a runtime service account; an empty Secret Manager secret for the
database URL; and empty secrets for the WhatsApp bot (see section 4).

```bash
export PROJECT_ID=your-gcp-project
export REGION=asia-south1
export FIREBASE_PROJECT_ID=your-firebase-project
./backend/deploy/bootstrap.sh
```

Create a dedicated `maneeo_api` Cloud SQL password user in the Cloud SQL console.
Connect to the `maneeo` database as `postgres` in Cloud SQL Studio and run:

```sql
GRANT ALL PRIVILEGES ON DATABASE maneeo TO maneeo_api;
GRANT USAGE, CREATE ON SCHEMA public TO maneeo_api;
```

The bootstrap script deliberately does not place a database password in a
command argument or Terraform state. If you choose different database or user
names, adjust these grants. Ensure that the Cloud Build service account can
write to the `maneeo` Artifact Registry repository; the account selected by
Cloud Build depends on the project's configuration.

Build a connection URL using the Cloud SQL Unix socket. URL-encode special
characters in the password. Example shape:

```text
postgresql+psycopg://maneeo_api:ENCODED_PASSWORD@/maneeo?host=/cloudsql/PROJECT_ID:REGION:SQL_INSTANCE
```

Place the complete URL in a local file outside the repository, then add it as
a Secret Manager version without printing it:

```bash
gcloud secrets versions add maneeo-database-url \
  --project="$PROJECT_ID" --data-file=/private/path/maneeo-database-url.txt
```

The runtime service account is granted access only to that database secret and
Cloud SQL. Do not commit the local URL file, an `.env` file, or service-account
keys. The image and Cloud Build upload both exclude `.env` files.

## 3. Release

First run the repository gate against the dedicated local test database:

```bash
cd backend
./scripts/run_tests.sh
cd ..
```

Commit the backend deployment files and application changes first. The release
script requires a clean backend tree so the image can be traced to the commit.
Then build remotely, migrate, deploy, and check database readiness:

```bash
export CORS_ORIGINS='[]'
./backend/deploy/release.sh
```

`release.sh` uses Cloud Build, so the laptop does not build the large Python
image. It stops if the migration job fails; in that case it does not deploy the
new API revision. Migrations must remain compatible with the currently serving
revision because Cloud Run may keep old instances alive during rollout.

The command prints the service HTTPS URL. Build the Android release with
`--dart-define=API_BASE_URL=<that URL>`. The local USB URL
`http://127.0.0.1:8000` is only for debug builds.

The API uses Firebase bearer tokens for application authorization. Cloud Run
allows unauthenticated HTTP invocation so mobile clients can reach login and
send their tokens; endpoint authorization remains in the FastAPI app. Restrict
admin access with Google Cloud IAM, not by exposing database credentials.

## 4. WhatsApp bot

`release.sh` deploys the service with the bot on (`BOT_ENABLED=true`) unless you
export `BOT_ENABLED=false`. With the bot on it also:

- passes `WHATSAPP_NUMBERS` (required: comma-separated `phone_number_id:store_uuid`
  pairs; every store must exist or the service fails to start);
- mounts these secrets, each pinned to its latest version, and stops before building
  if one has no version: `maneeo-whatsapp-access-token`, `maneeo-whatsapp-app-secret`,
  `maneeo-whatsapp-verify-token`, `maneeo-bot-inbound-token`, `maneeo-sarvam-api-key`,
  plus `maneeo-anthropic-api-key` when it has a version;
- keeps one instance warm with CPU always allocated (`--min-instances=1
  --no-cpu-throttling`), because the outbox poller and the WhatsApp sender run in
  the background between requests. This instance is billed all the time.

Bootstrap creates the secrets empty. Add each value from a private file, never on
the command line:

```bash
gcloud secrets versions add maneeo-whatsapp-access-token \
  --project="$PROJECT_ID" --data-file=/private/path/whatsapp-access-token.txt
# repeat for the other secrets
export WHATSAPP_NUMBERS='META_PHONE_NUMBER_ID:STORE_UUID'
./backend/deploy/release.sh
```

**Memory.** Measured locally on 2026-11-21 with the backend venv (Python 3.13, one
Uvicorn worker, bot on, plain parser): 160 MiB at idle and 162 MiB after five
`/bot/messages` turns. This is the app without the container layer and without an
LLM client, so treat it as an approximation; it is far below the 800 MiB line at
which `--memory=1Gi` would need raising.

**Database connections.** Each instance can open up to 20 SQLAlchemy connections
(`DB_POOL_SIZE` 10 + `DB_MAX_OVERFLOW` 10) and up to 5 for conversation memory
(`BOT_MAX_CONCURRENT_TURNS` + 1). Three instances can therefore reach 75, plus the
migration job. Check the Cloud SQL instance's `max_connections` before raising
`--max-instances` or the pool settings.

**End-to-end check** after the first release with the bot on:

1. In the Meta app's WhatsApp webhook settings, set the callback URL to
   `https://<service URL>/whatsapp/webhook`, enter the value of
   `maneeo-whatsapp-verify-token`, and subscribe to the `messages` field.
2. From a test phone added as a recipient in Meta, send `hi` to the store's number.
   The bot asks for the customer's name on a first conversation.
3. Order a few items and confirm. The store's cashier and owner devices get the
   new-order push.
4. Accept the order in the app. The customer gets the status message on WhatsApp.
5. Return the order from the app. The customer gets the returned-order message, and
   the next message reloads the cart from that order.

Status messages outside Meta's 24-hour customer service window are marked failed:
delivering them needs an approved template, which is not wired yet.

## Operations

- `GET /health/live` reports process liveness. `GET /health/ready` verifies a
  database connection and returns 503 when it fails.
- Cloud SQL backups and point-in-time recovery are enabled by bootstrap. Test
  restoration before relying on them for production data.
- The service is capped at three instances and one Uvicorn worker per instance
  initially, with one instance always warm while the bot is on. Revisit these
  limits and database pool usage after measuring load. Several instances may poll
  the bot outbox at once; each event is still delivered to the customer once.
- Product-image bytes are stored in PostgreSQL, so Cloud SQL backup covers them.
- Visual matching is optional. If it is required, provide and package the ONNX
  model and set `EMBEDDING_MODEL_PATH`; without it, matching returns 503 while
  normal ordering and billing continue to work.
- Rollback the Cloud Run service to an earlier revision if needed. Database
  migrations are forward-only unless a specific migration was designed to undo.

Official references: [Cloud Run / Cloud SQL socket connections](https://docs.cloud.google.com/sql/docs/postgres/connect-run),
[Cloud Run secrets](https://docs.cloud.google.com/run/docs/configuring/services/secrets),
and [Cloud Run jobs](https://docs.cloud.google.com/run/docs/execute/jobs).
