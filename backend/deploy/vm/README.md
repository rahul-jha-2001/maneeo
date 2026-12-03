# VM deployment (Docker Compose + Supabase)

The API runs on one small Compute Engine VM in Mumbai with Docker Compose:

- `migrate` runs `alembic upgrade head` once, and `api` starts only if it
  succeeds.
- `api` is the FastAPI app, with the WhatsApp bot when it's turned on.
- `nginx` handles HTTPS on ports 80 and 443 and passes requests to `api`.
- `certbot` renews the Let's Encrypt certificate. Nginx reloads every 6 hours to
  pick up a renewed one.

The database is Supabase Postgres. The Cloud Run + Cloud SQL scripts in
[`../`](../README.md) are an alternative for later.

```
Phone app / Meta webhook ──HTTPS──▶ nginx :443 ──▶ api :8080 ──▶ Supabase (Mumbai)
```

## Cost

Prices are for `asia-south1`, on demand, before GST, from Google's price list
on 2026-11-26:

| Item | Per month |
|---|---|
| e2-small VM (0.5 vCPU bursting to 2, 2 GB RAM) | about ₹1,400 |
| 20 GB balanced disk | about ₹230 |
| Public IPv4 address | about ₹330 |
| Supabase Free / Pro | ₹0 / about ₹2,200 ($25) |

Supabase Free has a 500 MB database and pauses after a week with no activity.
Product photos are stored in Postgres, so move to Pro before real shops use the
app.

## One-time setup

### 1. Supabase

1. Create a project in the **Mumbai (`ap-south-1`)** region.
2. Open **Connect** and copy the **Session pooler** string (port 5432). Don't
   use:
   - the direct connection, which is IPv6-only;
   - the transaction pooler, which breaks the app's prepared statements.
3. Use it as `DATABASE_URL` in this form:
   `postgresql+psycopg://postgres.<ref>:<url-encoded password>@<pooler host>:5432/postgres?sslmode=require`

### 2. The VM

You need billing on `maneeo-848b2`. Run these once from a logged-in `gcloud`:

```bash
P=--project=maneeo-848b2
gcloud services enable compute.googleapis.com $P

# The VM's identity. Firebase Admin uses it through the metadata server, so no key file.
gcloud iam service-accounts create maneeo-vm --display-name="Maneeo API VM" $P
for role in roles/firebaseauth.admin roles/firebasecloudmessaging.admin; do
  gcloud projects add-iam-policy-binding maneeo-848b2 \
    --member=serviceAccount:maneeo-vm@maneeo-848b2.iam.gserviceaccount.com --role=$role $P
done

gcloud compute addresses create maneeo-api-ip --region=asia-south1 $P
gcloud compute firewall-rules create maneeo-allow-web --network=default \
  --allow=tcp:80,tcp:443 --target-tags=maneeo-web $P
gcloud compute instances create maneeo-api --zone=asia-south1-a $P \
  --machine-type=e2-small --image-family=debian-12 --image-project=debian-cloud \
  --boot-disk-size=20GB --boot-disk-type=pd-balanced \
  --address=maneeo-api-ip --tags=maneeo-web \
  --service-account=maneeo-vm@maneeo-848b2.iam.gserviceaccount.com --scopes=cloud-platform
```

Point a DNS `A` record for the API hostname at the VM's IP
(`gcloud compute addresses describe maneeo-api-ip --region=asia-south1 $P`). With
no domain, `<ip-with-dashes>.sslip.io` works for free.

### 3. Docker and the code

Open a shell on the VM with
`gcloud compute ssh maneeo-api --zone=asia-south1-a --project=maneeo-848b2`, then:

```bash
# Docker, with the compose plugin (https://docs.docker.com/engine/install/debian/)
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER   # log out and back in after this

# 2 GB swap, because the image build needs more than e2-small's 2 GB
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile
sudo swapon /swapfile && echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab

# The repository is private: add a read-only deploy key.
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub   # GitHub > repo > Settings > Deploy keys > Add (read-only)
sudo mkdir -p /opt/maneeo && sudo chown $USER /opt/maneeo
git clone git@github.com:rahul-jha-2001/some-shit.git /opt/maneeo
```

### 4. Settings

```bash
cd /opt/maneeo/backend/deploy/vm
cp .env.example .env && chmod 600 .env
nano .env   # API_HOST, DATABASE_URL; keep BOT_ENABLED=false for the first start
```

### 5. First certificate, then start

Nginx can't start on port 443 without a certificate. So for the first one,
Certbot answers the challenge itself on port 80:

```bash
cd /opt/maneeo/backend/deploy/vm
docker compose run --rm -p 80:80 --entrypoint certbot certbot \
  certonly --standalone -d <API_HOST> --agree-tos -m <email> --non-interactive
docker compose up -d --build
curl https://<API_HOST>/health/ready
```

From then on, the `certbot` container renews the certificate through Nginx.

## Deploying an update

```bash
cd /opt/maneeo && git pull && cd backend/deploy/vm && docker compose up -d --build
```

Compose rebuilds the image and runs the migrations. If they succeed, it
replaces the API container. If a migration fails, the API isn't started, so
check with `docker compose logs migrate`. Migrations are forward-only.

## Admin commands

These run inside the API container, so only someone with SSH access to the VM
can use them:

```bash
docker compose exec api python -m src.admin seed-demo <firebase uid>   # Demo Shop for a signed-in user
```

See [demo-shop-runbook.md](../../../docs/compliance/demo-shop-runbook.md) for the
Play reviewer procedure.

## Turning on the WhatsApp bot

1. Create the store: sign in from the app built with
   `--dart-define=API_BASE_URL=https://<API_HOST>`.
2. In `.env`, set `BOT_ENABLED=true`, `WHATSAPP_NUMBERS` and the bot secrets.
   Then run `docker compose up -d`.
3. In the Meta app, set the webhook callback to
   `https://<API_HOST>/whatsapp/webhook`, with the same verify token, and
   subscribe to `messages`.

## Operations

- **Logs:** `docker compose logs -f api`. Each service keeps 5 × 10 MB.
- **Certificate:**
  - `docker compose run --rm --entrypoint certbot certbot certificates` shows
    its expiry date.
  - `docker compose run --rm --entrypoint certbot certbot renew --dry-run --webroot -w /var/www/certbot`
    checks that renewal works. Run it while Nginx is up.
- **Reboots:** every service restarts on its own (`restart: unless-stopped`).
- **Database connections:**
  - Supabase Free's session pooler allows about 15.
  - `.env.example` keeps the app at 14: a pool of 6, overflow of 4, and 3 bot
    turns plus 1 for bot memory.

## GitHub deployment to Sydney

The Deploy Sydney development API workflow builds the backend on GitHub, publishes
`ghcr.io/rahul-jha-2001/maneeo-api:<commit>`, then uses SSH to pull and run that
image on the development VM. It runs for backend changes on main or manually
from Actions on main.

One-time setup:

1. On the VM, create `~/maneeo/backend/deploy/vm/.env` from this directory's
   `.env.example`. Set the Supabase URL, API hostname and Firebase settings.
   Run `chmod 600 .env` in that directory. The deploy user needs passwordless
   sudo for Docker. The workflow copies the Compose files and leaves the env file on the VM.
2. Authorize a dedicated SSH public key for `ubuntu` on the VM. In repository
   Settings → Secrets and variables → Actions, set the private key as secret
   `SYDNEY_SSH_KEY`. From a trusted VM shell, run
   `cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub` and set that output as
   repository variable `SYDNEY_SSH_HOST_KEY`.
3. Allow the **deploy runner** to reach TCP 22. A laptop-only inbound rule
   blocks standard GitHub-hosted runners. To keep IP-restricted SSH, use a
   runner with a known outbound IP, allow that IP in the EC2 security group,
   and set `SYDNEY_DEPLOY_RUNNER` to its Actions runner label. The build still
   runs on GitHub. The deploy runner needs Bash, Git, OpenSSH and network access
   to the VM. The VM needs outbound HTTPS to GHCR.
4. For public HTTPS, follow the first-certificate procedure above and start
   Nginx and Certbot after the first successful API deployment with
   `sudo docker compose up -d --no-deps nginx certbot`.
   Each deployment checks database readiness inside the API container.

The repository workflow token handles GHCR push and pull. If the package
already exists, grant this repository Actions access to the package. Application
or database credentials belong in the VM runtime configuration.
