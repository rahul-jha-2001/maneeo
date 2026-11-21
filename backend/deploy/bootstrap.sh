#!/usr/bin/env bash
set -euo pipefail

# Creates long-lived Google Cloud resources. Run only after reviewing the cost.
: "${PROJECT_ID:?Set PROJECT_ID}"
: "${REGION:?Set REGION}"
: "${FIREBASE_PROJECT_ID:?Set FIREBASE_PROJECT_ID}"

SQL_INSTANCE="${SQL_INSTANCE:-maneeo-postgres}"
DATABASE_NAME="${DATABASE_NAME:-maneeo}"
AR_REPOSITORY="${AR_REPOSITORY:-maneeo}"
RUNTIME_ACCOUNT="${RUNTIME_ACCOUNT:-maneeo-api}"
DB_SECRET="${DB_SECRET:-maneeo-database-url}"

gcloud services enable \
  run.googleapis.com sqladmin.googleapis.com secretmanager.googleapis.com \
  artifactregistry.googleapis.com cloudbuild.googleapis.com \
  --project "$PROJECT_ID"

if ! gcloud artifacts repositories describe "$AR_REPOSITORY" \
  --location "$REGION" --project "$PROJECT_ID" >/dev/null 2>&1; then
  gcloud artifacts repositories create "$AR_REPOSITORY" \
    --repository-format=docker --location="$REGION" --project="$PROJECT_ID"
fi

if ! gcloud sql instances describe "$SQL_INSTANCE" --project "$PROJECT_ID" >/dev/null 2>&1; then
  gcloud sql instances create "$SQL_INSTANCE" \
    --project="$PROJECT_ID" --region="$REGION" \
    --database-version=POSTGRES_17 --edition=ENTERPRISE \
    --tier=db-custom-1-3840 --storage-size=20 --storage-auto-increase \
    --availability-type=ZONAL --backup-start-time=02:00 \
    --enable-point-in-time-recovery --deletion-protection
fi

if ! gcloud sql databases describe "$DATABASE_NAME" \
  --instance "$SQL_INSTANCE" --project "$PROJECT_ID" >/dev/null 2>&1; then
  gcloud sql databases create "$DATABASE_NAME" \
    --instance="$SQL_INSTANCE" --project="$PROJECT_ID"
fi

if ! gcloud iam service-accounts describe \
  "$RUNTIME_ACCOUNT@$PROJECT_ID.iam.gserviceaccount.com" \
  --project "$PROJECT_ID" >/dev/null 2>&1; then
  gcloud iam service-accounts create "$RUNTIME_ACCOUNT" \
    --display-name="Maneeo API runtime" --project="$PROJECT_ID"
fi

RUNTIME_EMAIL="$RUNTIME_ACCOUNT@$PROJECT_ID.iam.gserviceaccount.com"
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:$RUNTIME_EMAIL" --role=roles/cloudsql.client \
  --condition=None --quiet >/dev/null
gcloud projects add-iam-policy-binding "$FIREBASE_PROJECT_ID" \
  --member="serviceAccount:$RUNTIME_EMAIL" --role=roles/firebaseauth.admin \
  --condition=None --quiet >/dev/null
gcloud projects add-iam-policy-binding "$FIREBASE_PROJECT_ID" \
  --member="serviceAccount:$RUNTIME_EMAIL" \
  --role=roles/firebasecloudmessaging.admin \
  --condition=None --quiet >/dev/null

if ! gcloud secrets describe "$DB_SECRET" --project "$PROJECT_ID" >/dev/null 2>&1; then
  gcloud secrets create "$DB_SECRET" --replication-policy=automatic \
    --project="$PROJECT_ID"
fi
gcloud secrets add-iam-policy-binding "$DB_SECRET" \
  --member="serviceAccount:$RUNTIME_EMAIL" \
  --role=roles/secretmanager.secretAccessor --project="$PROJECT_ID" \
  --quiet >/dev/null

# WhatsApp bot secrets: created empty; add a version to each by hand (never in a
# script or shell history), e.g. `gcloud secrets versions add NAME --data-file=-`.
# maneeo-anthropic-api-key is optional and only used with AGENT_LLM_PROVIDER=anthropic.
for secret in maneeo-whatsapp-access-token maneeo-whatsapp-app-secret \
  maneeo-whatsapp-verify-token maneeo-bot-inbound-token maneeo-sarvam-api-key \
  maneeo-anthropic-api-key; do
  if ! gcloud secrets describe "$secret" --project "$PROJECT_ID" >/dev/null 2>&1; then
    gcloud secrets create "$secret" --replication-policy=automatic \
      --project="$PROJECT_ID"
  fi
  gcloud secrets add-iam-policy-binding "$secret" \
    --member="serviceAccount:$RUNTIME_EMAIL" \
    --role=roles/secretmanager.secretAccessor --project="$PROJECT_ID" \
    --quiet >/dev/null
done

echo "Resources created. Add a DATABASE_URL secret version before deploying,"
echo "and a version for each WhatsApp bot secret (or release with BOT_ENABLED=false)."
echo "Cloud SQL connection: $PROJECT_ID:$REGION:$SQL_INSTANCE"
