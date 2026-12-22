#!/usr/bin/env bash
# Idempotent startup script for the maneeo-prod Debian 12 VM.
# Runs on every boot via Compute Engine startup-script metadata.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

# 1. Create a 1 GB swap file once and persist it in /etc/fstab.
if [[ ! -f /swapfile ]]; then
  if ! fallocate -l 1G /swapfile 2>/dev/null; then
    dd if=/dev/zero of=/swapfile bs=1M count=1024 status=none
  fi
  chmod 600 /swapfile
  mkswap /swapfile
fi
if ! swapon --show=NAME --noheadings | grep -Fxq /swapfile; then
  swapon /swapfile
fi
if ! grep -Eq '^[[:space:]]*/swapfile[[:space:]]' /etc/fstab; then
  printf '/swapfile none swap sw 0 0\n' >> /etc/fstab
fi

# 2. Install Docker Engine and the Compose plugin from Docker's official apt repo.
if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
  apt-get update -y
  apt-get install -y --no-install-recommends ca-certificates curl
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  . /etc/os-release
  printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian %s stable\n' \
    "$(dpkg --print-architecture)" "$VERSION_CODENAME" > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y --no-install-recommends docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker

# 3. Install Google Cloud Ops Agent once.
if ! dpkg -s google-cloud-ops-agent >/dev/null 2>&1; then
  tmp_agent_script="$(mktemp)"
  trap 'rm -f "$tmp_agent_script"' EXIT
  curl -fsSL https://dl.google.com/cloudagents/add-google-cloud-ops-agent-repo.sh -o "$tmp_agent_script"
  bash "$tmp_agent_script" --also-install
  rm -f "$tmp_agent_script"
  trap - EXIT
fi

# 4. Sync Ops Agent config from instance metadata and restart only if changed.
tmp_ops_cfg="$(mktemp)"
trap 'rm -f "$tmp_ops_cfg"' EXIT
if curl -fsSL -H 'Metadata-Flavor: Google' \
  'http://metadata.google.internal/computeMetadata/v1/instance/attributes/ops-agent-config' \
  -o "$tmp_ops_cfg"; then
  install -d -m 0755 /etc/google-cloud-ops-agent
  if [[ ! -f /etc/google-cloud-ops-agent/config.yaml ]] || ! cmp -s "$tmp_ops_cfg" /etc/google-cloud-ops-agent/config.yaml; then
    install -m 0644 "$tmp_ops_cfg" /etc/google-cloud-ops-agent/config.yaml
    systemctl restart google-cloud-ops-agent
  else
    systemctl enable --now google-cloud-ops-agent
  fi
fi
rm -f "$tmp_ops_cfg"
trap - EXIT

# 5. Prepare private deploy directory used by Cloud Build rollouts.
install -d -m 700 /opt/maneeo/deploy

# 6. Keep the nightly dump timer active once rollout.sh has installed it.
if [[ -f /etc/systemd/system/maneeo-db-dump.timer ]]; then
  systemctl enable --now maneeo-db-dump.timer
fi
