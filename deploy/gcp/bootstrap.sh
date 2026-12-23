#!/usr/bin/env bash
# Idempotent Google Cloud bootstrap script for Maneeo production.
# Run locally by the operator with:
#   ALERT_EMAIL="<owner-email>" bash deploy/gcp/bootstrap.sh
#
# Never commit or echo ALERT_EMAIL.
set -euo pipefail

PROJECT="maneeo-848b2"
REGION="asia-south1"
ZONE="asia-south1-a"
VM="maneeo-prod"
BILLING_ACCOUNT="01CB05-6918CD-C3EECF"
BUCKET="maneeo-848b2-db-dumps"

REPO="maneeo"
SECRET="maneeo-prod-runtime"
STATIC_IP="maneeo-prod-ip"
VM_SA_NAME="maneeo-prod-vm"
VM_SA="${VM_SA_NAME}@${PROJECT}.iam.gserviceaccount.com"
BUILD_SA_NAME="maneeo-build"
BUILD_SA="${BUILD_SA_NAME}@${PROJECT}.iam.gserviceaccount.com"
CHANNEL_DISPLAY_NAME="Maneeo production alerts"
BUDGET_DISPLAY_NAME="Maneeo monthly budget"
DUMP_SUCCESS_METRIC="maneeo_db_dump_success"
NETWORK_TAG="maneeo-prod"
BUDGET_INR="${BUDGET_INR:-2500}"

# Validate required environment variables before making any gcloud call.
if [[ -z "${ALERT_EMAIL:-}" ]]; then
  echo "Error: ALERT_EMAIL environment variable is required." >&2
  exit 2
fi
email_re='^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
if [[ ! "$ALERT_EMAIL" =~ $email_re ]]; then
  echo "Error: ALERT_EMAIL does not look like a valid email address." >&2
  exit 2
fi
if [[ ! "$BUDGET_INR" =~ ^[1-9][0-9]*$ ]]; then
  echo "Error: BUDGET_INR must be a positive integer." >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
POLICIES_DIR="$SCRIPT_DIR/policies"

TMPDIR_WORK="$(mktemp -d)"
trap 'rm -rf -- "$TMPDIR_WORK"' EXIT

# ---------------------------------------------------------------------------
# 1. Enable required APIs
# ---------------------------------------------------------------------------
echo "==> Step 1: Enabling APIs"
APIS=(
  compute.googleapis.com
  artifactregistry.googleapis.com
  secretmanager.googleapis.com
  cloudbuild.googleapis.com
  iap.googleapis.com
  monitoring.googleapis.com
  logging.googleapis.com
  cloudtrace.googleapis.com
  storage.googleapis.com
  billingbudgets.googleapis.com
)
enabled_apis="$(gcloud services list --enabled --project "$PROJECT" --format="value(config.name)")"
apis_to_enable=()
for api in "${APIS[@]}"; do
  if printf '%s\n' "$enabled_apis" | grep -Fxq "$api"; then
    echo "exists: $api"
  else
    apis_to_enable+=("$api")
  fi
done
if (( ${#apis_to_enable[@]} > 0 )); then
  gcloud services enable "${apis_to_enable[@]}" --project "$PROJECT"
fi

# ---------------------------------------------------------------------------
# 2. Service account maneeo-prod-vm (project-level roles; resource roles in 4, 5, 8)
# ---------------------------------------------------------------------------
echo "==> Step 2: Service account $VM_SA_NAME"
if gcloud iam service-accounts describe "$VM_SA" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $VM_SA"
else
  gcloud iam service-accounts create "$VM_SA_NAME" \
    --project "$PROJECT" \
    --display-name="Maneeo production VM"
fi
for role in \
  roles/logging.logWriter \
  roles/monitoring.metricWriter \
  roles/cloudtrace.agent \
  roles/firebaseauth.admin \
  roles/firebasecloudmessaging.admin; do
  gcloud projects add-iam-policy-binding "$PROJECT" \
    --member="serviceAccount:$VM_SA" \
    --role="$role" \
    --condition=None \
    --quiet >/dev/null
done

# ---------------------------------------------------------------------------
# 3. Service account maneeo-build (project-level roles + SA impersonation; repo role in 4)
# ---------------------------------------------------------------------------
echo "==> Step 3: Service account $BUILD_SA_NAME"
if gcloud iam service-accounts describe "$BUILD_SA" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $BUILD_SA"
else
  gcloud iam service-accounts create "$BUILD_SA_NAME" \
    --project "$PROJECT" \
    --display-name="Maneeo Cloud Build"
fi
for role in \
  roles/logging.logWriter \
  roles/compute.osAdminLogin \
  roles/compute.viewer \
  roles/iap.tunnelResourceAccessor; do
  gcloud projects add-iam-policy-binding "$PROJECT" \
    --member="serviceAccount:$BUILD_SA" \
    --role="$role" \
    --condition=None \
    --quiet >/dev/null
done
gcloud iam service-accounts add-iam-policy-binding "$VM_SA" \
  --project "$PROJECT" \
  --member="serviceAccount:$BUILD_SA" \
  --role="roles/iam.serviceAccountUser" \
  --quiet >/dev/null

# ---------------------------------------------------------------------------
# 4. Artifact Registry repository maneeo + cleanup policy + repo-level IAM
# ---------------------------------------------------------------------------
echo "==> Step 4: Artifact Registry repository $REPO"
if gcloud artifacts repositories describe "$REPO" --location="$REGION" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $REPO"
else
  gcloud artifacts repositories create "$REPO" \
    --project "$PROJECT" \
    --repository-format=docker \
    --location="$REGION" \
    --description="Maneeo production container images"
fi

cleanup_policy_file="$TMPDIR_WORK/ar-cleanup.json"
cat > "$cleanup_policy_file" <<'EOF'
[
  {
    "name": "keep-10-most-recent",
    "action": {
      "type": "Keep"
    },
    "mostRecentVersions": {
      "keepCount": 10
    }
  },
  {
    "name": "delete-older-versions",
    "action": {
      "type": "Delete"
    },
    "condition": {
      "tagState": "ANY",
      "olderThan": "86400s"
    }
  }
]
EOF
gcloud artifacts repositories set-cleanup-policies "$REPO" \
  --project "$PROJECT" \
  --location="$REGION" \
  --policy="$cleanup_policy_file" \
  --no-dry-run \
  --quiet >/dev/null

gcloud artifacts repositories add-iam-policy-binding "$REPO" \
  --project "$PROJECT" \
  --location="$REGION" \
  --member="serviceAccount:$VM_SA" \
  --role="roles/artifactregistry.reader" \
  --quiet >/dev/null
gcloud artifacts repositories add-iam-policy-binding "$REPO" \
  --project "$PROJECT" \
  --location="$REGION" \
  --member="serviceAccount:$BUILD_SA" \
  --role="roles/artifactregistry.writer" \
  --quiet >/dev/null

# ---------------------------------------------------------------------------
# 5. Secret Manager secret maneeo-prod-runtime (empty; secret-level IAM)
# ---------------------------------------------------------------------------
echo "==> Step 5: Secret $SECRET"
if gcloud secrets describe "$SECRET" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $SECRET"
else
  gcloud secrets create "$SECRET" \
    --project "$PROJECT" \
    --replication-policy=automatic
fi
gcloud secrets add-iam-policy-binding "$SECRET" \
  --project "$PROJECT" \
  --member="serviceAccount:$VM_SA" \
  --role="roles/secretmanager.secretAccessor" \
  --quiet >/dev/null

# ---------------------------------------------------------------------------
# 6. Dedicated VPC network, static external IP + firewall rules
# ---------------------------------------------------------------------------
echo "==> Step 6: Network maneeo-net, static IP, and firewall rules"
if gcloud compute networks describe maneeo-net --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: maneeo-net"
else
  gcloud compute networks create maneeo-net \
    --project "$PROJECT" \
    --subnet-mode=custom \
    --description="Dedicated VPC for Maneeo production (default network is not used)"
fi

if gcloud compute networks subnets describe maneeo-asia-south1 --region="$REGION" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: maneeo-asia-south1"
else
  gcloud compute networks subnets create maneeo-asia-south1 \
    --project "$PROJECT" \
    --network=maneeo-net \
    --region="$REGION" \
    --range=10.10.0.0/24
fi

if gcloud compute addresses describe "$STATIC_IP" --region="$REGION" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $STATIC_IP"
else
  gcloud compute addresses create "$STATIC_IP" \
    --project "$PROJECT" \
    --region="$REGION"
fi

if gcloud compute firewall-rules describe maneeo-allow-web --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: maneeo-allow-web"
else
  gcloud compute firewall-rules create maneeo-allow-web \
    --project "$PROJECT" \
    --network=maneeo-net \
    --direction=INGRESS \
    --action=ALLOW \
    --rules=tcp:80,tcp:443 \
    --source-ranges=0.0.0.0/0 \
    --target-tags="$NETWORK_TAG"
fi

if gcloud compute firewall-rules describe maneeo-allow-iap-ssh --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: maneeo-allow-iap-ssh"
else
  gcloud compute firewall-rules create maneeo-allow-iap-ssh \
    --project "$PROJECT" \
    --network=maneeo-net \
    --direction=INGRESS \
    --action=ALLOW \
    --rules=tcp:22 \
    --source-ranges=35.235.240.0/20 \
    --target-tags="$NETWORK_TAG"
fi

if gcloud compute firewall-rules describe maneeo-deny-all-ingress --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: maneeo-deny-all-ingress"
else
  gcloud compute firewall-rules create maneeo-deny-all-ingress \
    --project "$PROJECT" \
    --network=maneeo-net \
    --direction=INGRESS \
    --priority=65534 \
    --action=DENY \
    --rules=all \
    --source-ranges=0.0.0.0/0
fi

# ---------------------------------------------------------------------------
# 7. Compute Engine VM maneeo-prod
# ---------------------------------------------------------------------------
echo "==> Step 7: VM $VM"
if gcloud compute instances describe "$VM" --zone="$ZONE" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $VM"
else
  gcloud compute instances create "$VM" \
    --project "$PROJECT" \
    --zone="$ZONE" \
    --machine-type=e2-small \
    --image-family=debian-12 \
    --image-project=debian-cloud \
    --boot-disk-size=20GB \
    --boot-disk-type=pd-balanced \
    --network=maneeo-net \
    --subnet=maneeo-asia-south1 \
    --address="$STATIC_IP" \
    --tags="$NETWORK_TAG" \
    --service-account="$VM_SA" \
    --scopes=cloud-platform \
    --metadata=enable-oslogin=TRUE \
    --metadata-from-file="startup-script=$SCRIPT_DIR/vm-startup.sh,ops-agent-config=$REPO_ROOT/deploy/prod/ops-agent.yaml" \
    --shielded-secure-boot \
    --shielded-vtpm \
    --shielded-integrity-monitoring
fi

# ---------------------------------------------------------------------------
# 8. Cloud Storage dump bucket + lifecycle rule + bucket-level IAM
# ---------------------------------------------------------------------------
echo "==> Step 8: Storage bucket $BUCKET"
if gcloud storage buckets describe "gs://$BUCKET" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $BUCKET"
else
  gcloud storage buckets create "gs://$BUCKET" \
    --project "$PROJECT" \
    --location="$REGION" \
    --uniform-bucket-level-access \
    --public-access-prevention
fi

lifecycle_file="$TMPDIR_WORK/bucket-lifecycle.json"
cat > "$lifecycle_file" <<'EOF'
{
  "rule": [
    {
      "action": {
        "type": "Delete"
      },
      "condition": {
        "age": 30
      }
    }
  ]
}
EOF
gcloud storage buckets update "gs://$BUCKET" \
  --project "$PROJECT" \
  --lifecycle-file="$lifecycle_file" \
  --quiet >/dev/null

gcloud storage buckets add-iam-policy-binding "gs://$BUCKET" \
  --project "$PROJECT" \
  --member="serviceAccount:$VM_SA" \
  --role="roles/storage.objectCreator" \
  --quiet >/dev/null
# gcloud storage cp needs storage.objects.get; viewer cannot delete, and the VM already holds the database credentials.
gcloud storage buckets add-iam-policy-binding "gs://$BUCKET" \
  --project "$PROJECT" \
  --member="serviceAccount:$VM_SA" \
  --role="roles/storage.objectViewer" \
  --quiet >/dev/null

# ---------------------------------------------------------------------------
# 9. Monitoring: email channel, uptime checks, log metric, alert policies
# ---------------------------------------------------------------------------
echo "==> Step 9: Cloud Monitoring"
channel_name="$(gcloud beta monitoring channels list \
  --project "$PROJECT" \
  --filter="displayName=\"$CHANNEL_DISPLAY_NAME\"" \
  --format="value(name)" \
  --limit=1)"
if [[ -n "$channel_name" ]]; then
  echo "exists: $CHANNEL_DISPLAY_NAME"
else
  channel_name="$(gcloud beta monitoring channels create \
    --project "$PROJECT" \
    --display-name="$CHANNEL_DISPLAY_NAME" \
    --type=email \
    --channel-labels="email_address=$ALERT_EMAIL" \
    --format="value(name)")"
  echo "created: $channel_name"
fi

ensure_uptime_check() {
  local display_name="$1"
  local host="$2"
  local path="$3"
  local check_name
  check_name="$(gcloud monitoring uptime list-configs \
    --project "$PROJECT" \
    --filter="displayName=\"$display_name\"" \
    --format="value(name)" \
    --limit=1)"
  if [[ -n "$check_name" ]]; then
    echo "exists: $display_name" >&2
  else
    check_name="$(gcloud monitoring uptime create "$display_name" \
      --project "$PROJECT" \
      --resource-type=uptime-url \
      --resource-labels="host=$host,project_id=$PROJECT" \
      --protocol=https \
      --port=443 \
      --path="$path" \
      --period=5 \
      --regions=usa-iowa,europe,asia-pacific \
      --format="value(name)")"
  fi
  if [[ -z "$check_name" ]]; then
    echo "Error: failed to resolve uptime check ID for $display_name" >&2
    exit 1
  fi
  printf '%s\n' "${check_name##*/}"
}

check_id_shop="$(ensure_uptime_check "maneeo-shop" "maneeo.shop" "/")"
check_id_api="$(ensure_uptime_check "maneeo-api" "api.maneeo.shop" "/health/ready")"
check_id_pharma="$(ensure_uptime_check "maneeo-pharma" "pharma.maneeo.shop" "/")"

if gcloud logging metrics describe "$DUMP_SUCCESS_METRIC" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists: $DUMP_SUCCESS_METRIC"
else
  gcloud logging metrics create "$DUMP_SUCCESS_METRIC" \
    --project "$PROJECT" \
    --description="Count of successful nightly database dumps" \
    --log-filter="logName=\"projects/${PROJECT}/logs/syslog\" AND textPayload:\"maneeo-db-dump\" AND textPayload:\"\\\"status\\\":\\\"success\\\"\""
fi

existing_policies="$(gcloud alpha monitoring policies list \
  --project "$PROJECT" \
  --format="value(displayName)")"

for policy_name in uptime-down.json dump-failed.json dump-missing.json memory-high.json; do
  src_policy="$POLICIES_DIR/$policy_name"
  rendered_policy="$TMPDIR_WORK/$policy_name"
  display_name="$(PROJECT="$PROJECT" \
    CHANNEL="$channel_name" \
    CHECK_ID_SHOP="$check_id_shop" \
    CHECK_ID_API="$check_id_api" \
    CHECK_ID_PHARMA="$check_id_pharma" \
    python3 - "$src_policy" "$rendered_policy" <<'PY'
import json
import os
import sys

src, dst = sys.argv[1], sys.argv[2]
text = open(src, encoding="utf-8").read()
replacements = {
    "__PROJECT__": os.environ["PROJECT"],
    "__NOTIFICATION_CHANNEL__": os.environ["CHANNEL"],
    "__CHECK_ID_SHOP__": os.environ["CHECK_ID_SHOP"],
    "__CHECK_ID_API__": os.environ["CHECK_ID_API"],
    "__CHECK_ID_PHARMA__": os.environ["CHECK_ID_PHARMA"],
}
for token, value in replacements.items():
    text = text.replace(token, value)
data = json.loads(text)
with open(dst, "w", encoding="utf-8") as handle:
    json.dump(data, handle)
print(data["displayName"])
PY
)"
  if printf '%s\n' "$existing_policies" | grep -Fxq "$display_name"; then
    echo "exists: $display_name"
  else
    gcloud alpha monitoring policies create \
      --project "$PROJECT" \
      --policy-from-file="$rendered_policy" \
      --quiet >/dev/null
    echo "created: $display_name"
  fi
done

# ---------------------------------------------------------------------------
# 10. Monthly billing budget
# ---------------------------------------------------------------------------
echo "==> Step 10: Billing budget"
existing_budget="$(gcloud billing budgets list \
  --billing-account="$BILLING_ACCOUNT" \
  --project "$PROJECT" \
  --filter="displayName=\"$BUDGET_DISPLAY_NAME\"" \
  --format="value(name)" \
  --limit=1)"
if [[ -n "$existing_budget" ]]; then
  echo "exists: $BUDGET_DISPLAY_NAME"
else
  gcloud billing budgets create \
    --billing-account="$BILLING_ACCOUNT" \
    --project "$PROJECT" \
    --display-name="$BUDGET_DISPLAY_NAME" \
    --budget-amount="${BUDGET_INR}INR" \
    --filter-projects="projects/$PROJECT" \
    --threshold-rule=percent=0.5 \
    --threshold-rule=percent=0.9 \
    --threshold-rule=percent=1.0 \
    --notifications-rule-monitoring-notification-channels="$channel_name" \
    --quiet >/dev/null
  echo "created: $BUDGET_DISPLAY_NAME"
fi

# ---------------------------------------------------------------------------
# Manual follow-up steps
# ---------------------------------------------------------------------------
cat <<EOF

Bootstrap complete. Next manual steps (see deploy/gcp/README.md):
  1. Connect GitHub to Cloud Build (2nd gen, region $REGION) in the console.
  2. Create trigger 'maneeo-prod': push to ^main\$, config cloudbuild.yaml,
     service account $BUILD_SA.
  3. Load secret '$SECRET' from a local JSON file (never paste secrets in chat):
       gcloud secrets versions add $SECRET --project $PROJECT --data-file=secret.json
     Then delete secret.json.
     Important: DUMP_DATABASE_URL must use the Supavisor session pooler (port 5432),
     not the IPv6-only direct host or the transaction pooler (port 6543).
  4. Add test.maneeo.shop and pharma.test.maneeo.shop to Firebase authorized domains.
  5. Create the 'test' branch from 'main', push it, and protect 'main' (require PR,
     source-is-test check, Cloud Build check, no force pushes/deletions, admins included).
  6. Follow the Cutover runbook in deploy/gcp/README.md.
EOF
