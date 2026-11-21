#!/usr/bin/env bash
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID}"
: "${REGION:?Set REGION}"
: "${FIREBASE_PROJECT_ID:?Set FIREBASE_PROJECT_ID}"
: "${CORS_ORIGINS:?Set CORS_ORIGINS as a JSON array}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -n "$(git -C "$ROOT" status --porcelain -- .)" ]]; then
  echo "Commit backend changes before releasing so the image has a reviewable source revision." >&2
  exit 1
fi
SQL_INSTANCE="${SQL_INSTANCE:-maneeo-postgres}"
AR_REPOSITORY="${AR_REPOSITORY:-maneeo}"
RUNTIME_ACCOUNT="${RUNTIME_ACCOUNT:-maneeo-api}"
DB_SECRET="${DB_SECRET:-maneeo-database-url}"
SERVICE="${SERVICE:-maneeo-api}"
MIGRATION_JOB="${MIGRATION_JOB:-maneeo-migrate}"
BOT_ENABLED="${BOT_ENABLED:-true}"
CONNECTION="$PROJECT_ID:$REGION:$SQL_INSTANCE"
RUNTIME_EMAIL="$RUNTIME_ACCOUNT@$PROJECT_ID.iam.gserviceaccount.com"
TAG="$(date -u +%Y%m%d%H%M%S)-$(git -C "$ROOT" rev-parse --short HEAD)"
IMAGE="$REGION-docker.pkg.dev/$PROJECT_ID/$AR_REPOSITORY/api:$TAG"

# Fail before building if the infrastructure or secret value is missing.
gcloud sql instances describe "$SQL_INSTANCE" --project "$PROJECT_ID" >/dev/null
SECRET_VERSION_NAME="$(gcloud secrets versions describe latest \
  --secret="$DB_SECRET" --project="$PROJECT_ID" --format='value(name)')"
SECRET_VERSION="${SECRET_VERSION_NAME##*/}"
[[ "$SECRET_VERSION" =~ ^[0-9]+$ ]] || { echo "Database secret has no enabled version" >&2; exit 1; }

latest_version() {
  local name
  name="$(gcloud secrets versions describe latest --secret="$1" --project="$PROJECT_ID" \
    --format='value(name)' 2>/dev/null || true)"
  [[ "${name##*/}" =~ ^[0-9]+$ ]] && echo "${name##*/}"
}

# The WhatsApp bot runs in the API service (never in the migration job). Each secret
# is pinned to its current version so a release is reproducible.
SERVICE_SECRETS="DATABASE_URL=$DB_SECRET:$SECRET_VERSION"
SERVICE_ENV="ENVIRONMENT=production|FIREBASE_PROJECT_ID=$FIREBASE_PROJECT_ID|CORS_ORIGINS=$CORS_ORIGINS|LOG_REQUEST_BODIES=false|OTEL_ENABLED=false"
BOT_FLAGS=()
if [[ "$BOT_ENABLED" == "true" ]]; then
  : "${WHATSAPP_NUMBERS:?Set WHATSAPP_NUMBERS as phone_number_id:store_uuid pairs, or BOT_ENABLED=false}"
  for pair in \
    WHATSAPP_ACCESS_TOKEN=maneeo-whatsapp-access-token \
    WHATSAPP_APP_SECRET=maneeo-whatsapp-app-secret \
    WHATSAPP_VERIFY_TOKEN=maneeo-whatsapp-verify-token \
    BOT_INBOUND_TOKEN=maneeo-bot-inbound-token \
    SARVAM_API_KEY=maneeo-sarvam-api-key; do
    version="$(latest_version "${pair#*=}")" \
      || { echo "Secret ${pair#*=} has no enabled version" >&2; exit 1; }
    SERVICE_SECRETS+=",${pair%%=*}=${pair#*=}:$version"
  done
  # Optional: only when AGENT_LLM_PROVIDER=anthropic is wanted.
  if version="$(latest_version maneeo-anthropic-api-key)"; then
    SERVICE_SECRETS+=",ANTHROPIC_API_KEY=maneeo-anthropic-api-key:$version"
  fi
  SERVICE_ENV+="|BOT_ENABLED=true|WHATSAPP_NUMBERS=$WHATSAPP_NUMBERS"
  # The poller and WhatsApp sender run in the background: keep one instance warm and
  # give it CPU outside requests, or they stall between webhooks.
  BOT_FLAGS=(--min-instances=1 --no-cpu-throttling)
fi

gcloud builds submit "$ROOT" --tag="$IMAGE" --project="$PROJECT_ID"

gcloud run jobs deploy "$MIGRATION_JOB" \
  --project="$PROJECT_ID" --region="$REGION" --image="$IMAGE" \
  --service-account="$RUNTIME_EMAIL" \
  --set-cloudsql-instances="$CONNECTION" \
  --set-secrets="DATABASE_URL=$DB_SECRET:$SECRET_VERSION" \
  --set-env-vars="^|^ENVIRONMENT=production|FIREBASE_PROJECT_ID=$FIREBASE_PROJECT_ID|CORS_ORIGINS=$CORS_ORIGINS|LOG_REQUEST_BODIES=false|OTEL_ENABLED=false" \
  --command=alembic --args=upgrade,head \
  --tasks=1 --max-retries=0 --task-timeout=10m \
  --execute-now --wait

gcloud run deploy "$SERVICE" \
  --project="$PROJECT_ID" --region="$REGION" --image="$IMAGE" \
  --service-account="$RUNTIME_EMAIL" \
  --set-cloudsql-instances="$CONNECTION" \
  --set-secrets="$SERVICE_SECRETS" \
  --set-env-vars="^|^$SERVICE_ENV" \
  --execution-environment=gen2 --port=8080 \
  --cpu=1 --memory=1Gi --concurrency=16 --max-instances=3 \
  "${BOT_FLAGS[@]}" \
  --allow-unauthenticated

URL="$(gcloud run services describe "$SERVICE" \
  --project="$PROJECT_ID" --region="$REGION" \
  --format='value(status.url)')"
curl --fail --silent --show-error --retry 5 --retry-delay 2 "$URL/health/ready"
echo
echo "API ready: $URL"
