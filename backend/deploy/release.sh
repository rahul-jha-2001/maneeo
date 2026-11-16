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
  --set-secrets="DATABASE_URL=$DB_SECRET:$SECRET_VERSION" \
  --set-env-vars="^|^ENVIRONMENT=production|FIREBASE_PROJECT_ID=$FIREBASE_PROJECT_ID|CORS_ORIGINS=$CORS_ORIGINS|LOG_REQUEST_BODIES=false|OTEL_ENABLED=false" \
  --execution-environment=gen2 --port=8080 \
  --cpu=1 --memory=1Gi --concurrency=16 --max-instances=3 \
  --allow-unauthenticated

URL="$(gcloud run services describe "$SERVICE" \
  --project="$PROJECT_ID" --region="$REGION" \
  --format='value(status.url)')"
curl --fail --silent --show-error --retry 5 --retry-delay 2 "$URL/health/ready"
echo
echo "API ready: $URL"
