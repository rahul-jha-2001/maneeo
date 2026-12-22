"""Tests for production rollout scripts and secret rendering."""

from __future__ import annotations

import json
import stat
import subprocess
import sys
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[2]
DEPLOY_PROD_DIR = REPO_ROOT / "deploy" / "prod"
RENDER_ENV = DEPLOY_PROD_DIR / "render_env.py"
ROLLOUT_SH = DEPLOY_PROD_DIR / "rollout.sh"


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
