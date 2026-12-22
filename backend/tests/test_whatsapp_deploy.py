"""Run only the local configuration builder with synthetic deployment inputs."""

import subprocess
import sys
from pathlib import Path
from textwrap import dedent

import pytest

VALID_TEST_PASSWORD = "valid_test_password_1"


def _extract_generator() -> str:
    workflow = (Path(__file__).resolve().parents[2] / ".github/workflows/deploy.yml").read_text()
    return dedent(workflow.split("python3 - <<'PY'\n", 1)[1].split("\n          PY\n", 1)[0])


def _base_inputs() -> dict[str, str]:
    return dict.fromkeys(
        [
            "VPS_HOST",
            "VPS_USER",
            "VPS_HOST_PUBLIC_KEY",
            "VPS_SSH_KEY",
            "API_HOST",
            "FRONTEND_HOST",
            "PHARMA_HOST",
            "FIREBASE_PROJECT_ID",
            "WHATSAPP_NUMBERS",
            "WHATSAPP_ACCESS_TOKEN",
        ],
        "unused",
    )


def _read_env_file(path: Path) -> dict[str, str]:
    return dict(line.split("=", 1) for line in path.read_text(encoding="utf-8").splitlines())


def test_whatsapp_runtime_bundle(tmp_path: Path) -> None:
    generator = _extract_generator()
    values = {
        "PUBLIC_BASE_URL": "https://shop.test",
        "META_APP_ID": "111",
        "META_ES_CONFIG_ID": "222",
        "WHATSAPP_KEK_KEYS": '{"v1":"fixture"}',
        "WHATSAPP_KEK_CURRENT": "v1",
        "WHATSAPP_OWNER_PAUSE_MINUTES": "27",
        "WHATSAPP_GRAPH_VERSION": "v23.0",
        "WHATSAPP_APP_SECRET": "fake",
        "WHATSAPP_VERIFY_TOKEN": "test",
    }
    subprocess.run(
        [sys.executable, "-c", generator],
        cwd=tmp_path,
        check=True,
        env={
            **_base_inputs(),
            **values,
            "BUNDLE": str(tmp_path),
            "BOT_ENABLED": "true",
            "TEST_POSTGRES_PASSWORD": VALID_TEST_PASSWORD,
        },
    )
    runtime = _read_env_file(tmp_path / "backend.env")
    assert values.items() <= runtime.items()
    assert "WHATSAPP_NUMBERS" not in runtime and "WHATSAPP_ACCESS_TOKEN" not in runtime


def test_test_bundle_never_enables_the_bot(tmp_path: Path) -> None:
    generator = _extract_generator()
    subprocess.run(
        [sys.executable, "-c", generator],
        cwd=tmp_path,
        check=True,
        env={
            **_base_inputs(),
            "BUNDLE": str(tmp_path),
            "BOT_ENABLED": "true",
            "DATABASE_URL": "postgresql://prod.supabase/x",
            "TEST_POSTGRES_PASSWORD": VALID_TEST_PASSWORD,
        },
    )
    backend_env_text = (tmp_path / "backend.env").read_text(encoding="utf-8")
    runtime = _read_env_file(tmp_path / "backend.env")
    assert runtime["BOT_ENABLED"] == "false"
    assert (
        runtime["DATABASE_URL"]
        == f"postgresql+psycopg://maneeo:{VALID_TEST_PASSWORD}@postgres:5432/maneeo_test"
    )
    assert runtime["ENVIRONMENT"] == "test"
    assert "supabase" not in backend_env_text

    compose_env = _read_env_file(tmp_path / "compose.env")
    assert compose_env["TEST_POSTGRES_PASSWORD"] == VALID_TEST_PASSWORD
    assert compose_env["ROBOTS_TAG"] == "noindex, nofollow"
    assert compose_env["COMPOSE_PROFILES"] == "debug"


@pytest.mark.parametrize(
    "bad_password",
    [
        "short_pw",
        "abcdefghijklmnop@1234",
        "abcdefghijklmnop/1234",
        "abcdefghijklmnop:1234",
        "abcdefghijklmnop\n1234",
    ],
)
def test_test_bundle_rejects_unsafe_password(tmp_path: Path, bad_password: str) -> None:
    generator = _extract_generator()
    result = subprocess.run(
        [sys.executable, "-c", generator],
        cwd=tmp_path,
        capture_output=True,
        text=True,
        env={
            **_base_inputs(),
            "BUNDLE": str(tmp_path),
            "TEST_POSTGRES_PASSWORD": bad_password,
        },
    )
    assert result.returncode != 0
    assert bad_password not in result.stdout
    assert bad_password not in result.stderr
