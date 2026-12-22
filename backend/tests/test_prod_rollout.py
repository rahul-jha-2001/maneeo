"""Tests for production rollout scripts and secret rendering."""

from __future__ import annotations

import json
import os
import stat
import subprocess
import sys
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[2]
DEPLOY_PROD_DIR = REPO_ROOT / "deploy" / "prod"
RENDER_ENV = DEPLOY_PROD_DIR / "render_env.py"
ROLLOUT_SH = DEPLOY_PROD_DIR / "rollout.sh"
DB_DUMP_SH = DEPLOY_PROD_DIR / "db-dump.sh"
DB_DUMP_SERVICE = DEPLOY_PROD_DIR / "maneeo-db-dump.service"
DB_DUMP_TIMER = DEPLOY_PROD_DIR / "maneeo-db-dump.timer"


def _run_render(out_dir: Path, payload: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(RENDER_ENV), str(out_dir)],
        input=payload,
        capture_output=True,
        text=True,
    )


def test_renders_allowed_keys_and_prod_hosts(tmp_path: Path) -> None:
    payload = {
        "DATABASE_URL": "postgresql+psycopg://user:pw@db.example:5432/app",
        "FIREBASE_PROJECT_ID": "maneeo-848b2",
        "BOT_ENABLED": "false",
        "PUBLIC_BASE_URL": "https://api.maneeo.shop",
        "META_APP_ID": "111",
        "META_ES_CONFIG_ID": "222",
        "WHATSAPP_OWNER_PAUSE_MINUTES": "27",
        "WHATSAPP_GRAPH_VERSION": "v23.0",
        "WHATSAPP_KEK_CURRENT": "v1",
        "WHATSAPP_KEK_KEYS": '{"v1":"fixture"}',
        "WHATSAPP_APP_SECRET": "app-secret-fixture",
        "WHATSAPP_VERIFY_TOKEN": "verify-token-fixture",
        "BOT_INBOUND_TOKEN": "inbound-token-fixture",
        "SARVAM_API_KEY": "sarvam-key-fixture",
    }

    result = _run_render(tmp_path, json.dumps(payload))
    assert result.returncode == 0, result.stderr

    backend_env = tmp_path / "backend.env"
    compose_env = tmp_path / "compose.env"

    assert backend_env.read_text(encoding="utf-8").splitlines() == [
        "ENVIRONMENT=production",
        "CORS_ORIGINS=[]",
        "DATABASE_URL=postgresql+psycopg://user:pw@db.example:5432/app",
        "FIREBASE_PROJECT_ID=maneeo-848b2",
        "BOT_ENABLED=false",
        "PUBLIC_BASE_URL=https://api.maneeo.shop",
        "META_APP_ID=111",
        "META_ES_CONFIG_ID=222",
        "WHATSAPP_OWNER_PAUSE_MINUTES=27",
        "WHATSAPP_GRAPH_VERSION=v23.0",
        "WHATSAPP_KEK_CURRENT=v1",
        'WHATSAPP_KEK_KEYS={"v1":"fixture"}',
        "WHATSAPP_APP_SECRET=app-secret-fixture",
        "WHATSAPP_VERIFY_TOKEN=verify-token-fixture",
        "BOT_INBOUND_TOKEN=inbound-token-fixture",
        "SARVAM_API_KEY=sarvam-key-fixture",
    ]
    assert compose_env.read_text(encoding="utf-8").splitlines() == [
        "API_HOST=api.maneeo.shop",
        "FRONTEND_HOST=maneeo.shop",
        "PHARMA_HOST=pharma.maneeo.shop",
        "ROBOTS_TAG=",
    ]
    assert stat.S_IMODE(backend_env.stat().st_mode) == 0o600
    assert stat.S_IMODE(compose_env.stat().st_mode) == 0o600


def test_unknown_key_rejected(tmp_path: Path) -> None:
    result = _run_render(
        tmp_path,
        json.dumps({"DATABASE_URL": "x", "FIREBASE_PROJECT_ID": "p", "EVIL": "1"}),
    )
    assert result.returncode == 2
    assert "EVIL" in result.stderr
    assert not (tmp_path / "backend.env").exists()
    assert not (tmp_path / "compose.env").exists()


@pytest.mark.parametrize(
    ("payload", "missing_key"),
    [
        ({"FIREBASE_PROJECT_ID": "p"}, "DATABASE_URL"),
        ({"DATABASE_URL": "postgresql://u@h/d"}, "FIREBASE_PROJECT_ID"),
        ({"DATABASE_URL": "", "FIREBASE_PROJECT_ID": "p"}, "DATABASE_URL"),
        (
            {"DATABASE_URL": "postgresql://u@h/d", "FIREBASE_PROJECT_ID": "   "},
            "FIREBASE_PROJECT_ID",
        ),
    ],
)
def test_missing_required_key_names_it(
    tmp_path: Path, payload: dict[str, str], missing_key: str
) -> None:
    result = _run_render(tmp_path, json.dumps(payload))
    assert result.returncode == 2
    assert missing_key in result.stderr
    assert not (tmp_path / "backend.env").exists()


@pytest.mark.parametrize("bad_value", ["sec\nret", "sec\rret", "sec\0ret"])
def test_multiline_value_rejected_without_echo(tmp_path: Path, bad_value: str) -> None:
    result = _run_render(
        tmp_path,
        json.dumps(
            {
                "DATABASE_URL": "postgresql://u@h/d",
                "FIREBASE_PROJECT_ID": "p",
                "SARVAM_API_KEY": bad_value,
            }
        ),
    )
    assert result.returncode == 2
    assert "SARVAM_API_KEY" in result.stderr
    assert "sec" not in result.stderr
    assert "ret" not in result.stderr
    assert not (tmp_path / "backend.env").exists()


@pytest.mark.parametrize("payload", ["[]", "not json at all", '"just a string"', "42"])
def test_not_json_object(tmp_path: Path, payload: str) -> None:
    result = _run_render(tmp_path, payload)
    assert result.returncode == 2
    assert "JSON" in result.stderr
    assert not (tmp_path / "backend.env").exists()


def test_bool_bot_enabled_written_as_text(tmp_path: Path) -> None:
    result = _run_render(
        tmp_path,
        json.dumps(
            {
                "DATABASE_URL": "postgresql://u@h/d",
                "FIREBASE_PROJECT_ID": "p",
                "BOT_ENABLED": True,
            }
        ),
    )
    assert result.returncode == 0, result.stderr
    assert "BOT_ENABLED=true" in (tmp_path / "backend.env").read_text(encoding="utf-8").splitlines()


def test_dump_url_not_in_backend_env(tmp_path: Path) -> None:
    result = _run_render(
        tmp_path,
        json.dumps(
            {
                "DATABASE_URL": "postgresql://u@h:6543/d",
                "FIREBASE_PROJECT_ID": "p",
                "DUMP_DATABASE_URL": "postgresql://u@h:5432/d",
            }
        ),
    )
    assert result.returncode == 0, result.stderr
    backend_text = (tmp_path / "backend.env").read_text(encoding="utf-8")
    assert "DUMP_DATABASE_URL" not in backend_text
    assert "5432" not in backend_text


def test_rollout_uses_prod_override_and_ar() -> None:
    script = ROLLOUT_SH.read_text(encoding="utf-8")
    assert "-f compose.prod.yml" in script
    assert "asia-south1-docker.pkg.dev" in script
    assert "maneeo-prod-runtime" in script
    assert "flock" in script
    assert "set -euo pipefail" in script
    assert "/opt/maneeo/deploy" in script
    assert "ghcr.io" not in script
    assert "$HOME" not in script


def test_rollout_installs_db_dump_job() -> None:
    script = ROLLOUT_SH.read_text(encoding="utf-8")
    health_check_pos = script.index("http://localhost:8080/health/ready")
    install_script = "install -D -m 0755 db-dump.sh /opt/maneeo/db-dump.sh"
    install_units = (
        "install -m 0644 maneeo-db-dump.service maneeo-db-dump.timer /etc/systemd/system/"
    )
    reload_cmd = "systemctl daemon-reload"
    enable_cmd = "systemctl enable --now maneeo-db-dump.timer"
    for cmd in (install_script, install_units, reload_cmd, enable_cmd):
        pos = script.index(cmd)
        assert pos > health_check_pos, f"{cmd!r} must run after health checks pass"


def _write_executable(path: Path, body: str) -> None:
    path.write_text(f"#!/usr/bin/env bash\n{body}\n", encoding="utf-8")
    path.chmod(0o755)


def _fake_bin_env(
    tmp_path: Path, gcloud_body: str, docker_body: str
) -> tuple[dict[str, str], Path]:
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    log_file = tmp_path / "logger.out"
    _write_executable(bin_dir / "logger", f'printf "%s\\n" "$*" >> "{log_file}"')
    _write_executable(bin_dir / "gcloud", gcloud_body)
    _write_executable(bin_dir / "docker", docker_body)
    env = os.environ.copy()
    env["PATH"] = f"{bin_dir}:{env['PATH']}"
    return env, log_file


@pytest.mark.parametrize(
    ("raw_url", "expected"),
    [
        (
            "postgresql+psycopg://u:p@h:5432/d",
            "postgresql://u:p@h:5432/d",
        ),
        (
            "postgresql+asyncpg://u:p@h:6543/d?sslmode=require",
            "postgresql://u:p@h:6543/d?sslmode=require",
        ),
        (
            "postgresql://u:p@h:5432/d",
            "postgresql://u:p@h:5432/d",
        ),
        (
            "postgres://u:p@h:5432/d",
            "postgres://u:p@h:5432/d",
        ),
    ],
)
def test_dump_url_prefix_rewrite(raw_url: str, expected: str) -> None:
    result = subprocess.run(
        ["bash", "-c", 'source "$1" && normalise_url "$2"', "_", str(DB_DUMP_SH), raw_url],
        capture_output=True,
        text=True,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == expected


def test_dump_logs_failure_line(tmp_path: Path) -> None:
    env, log_file = _fake_bin_env(
        tmp_path,
        gcloud_body="exit 1",
        docker_body="exit 0",
    )
    result = subprocess.run(
        ["bash", str(DB_DUMP_SH), "test-bucket"],
        env=env,
        capture_output=True,
        text=True,
    )
    assert result.returncode != 0
    lines = log_file.read_text(encoding="utf-8").splitlines()
    assert len(lines) == 1
    assert '"status":"failure"' in lines[0]
    assert '"stage":"secret"' in lines[0]
    assert "-t maneeo-db-dump " in lines[0]


def test_dump_logs_dump_failure_without_secret(tmp_path: Path) -> None:
    secret_pw = "super-secret-db-password-123"
    payload = json.dumps(
        {
            "DATABASE_URL": f"postgresql+psycopg://u:{secret_pw}@db.example:6543/app",
            "DUMP_DATABASE_URL": f"postgresql+psycopg://u:{secret_pw}@db.example:5432/app",
        }
    )
    env, log_file = _fake_bin_env(
        tmp_path,
        gcloud_body=f"printf '%s' '{payload}'",
        docker_body="exit 1",
    )
    result = subprocess.run(
        ["bash", str(DB_DUMP_SH), "test-bucket"],
        env=env,
        capture_output=True,
        text=True,
    )
    assert result.returncode != 0
    log_text = log_file.read_text(encoding="utf-8")
    assert '"status":"failure"' in log_text
    assert '"stage":"dump"' in log_text
    assert secret_pw not in log_text
    assert secret_pw not in result.stdout
    assert secret_pw not in result.stderr


def test_timer_schedule() -> None:
    timer_text = DB_DUMP_TIMER.read_text(encoding="utf-8")
    assert "OnCalendar=*-*-* 21:30:00 UTC" in timer_text
    assert "Persistent=true" in timer_text
    assert "RandomizedDelaySec=300" in timer_text
    assert "WantedBy=timers.target" in timer_text

    service_text = DB_DUMP_SERVICE.read_text(encoding="utf-8")
    assert "Type=oneshot" in service_text
    assert "ExecStart=/usr/bin/bash /opt/maneeo/db-dump.sh maneeo-848b2-db-dumps" in service_text
    assert "User=root" in service_text
    assert "TimeoutStartSec=30min" in service_text
    assert "network-online.target" in service_text
    assert "docker.service" in service_text
