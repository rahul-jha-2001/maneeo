"""Run only the local configuration builder with synthetic deployment inputs."""

import subprocess
import sys
from pathlib import Path
from textwrap import dedent


def test_whatsapp_runtime_bundle(tmp_path: Path) -> None:
    workflow = (Path(__file__).resolve().parents[2] / ".github/workflows/deploy.yml").read_text()
    generator = dedent(workflow.split("python3 - <<'PY'\n", 1)[1].split("\n          PY\n", 1)[0])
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
    inputs = dict.fromkeys(
        [
            "VPS_HOST",
            "VPS_USER",
            "VPS_HOST_PUBLIC_KEY",
            "VPS_SSH_KEY",
            "API_HOST",
            "FRONTEND_HOST",
            "FIREBASE_PROJECT_ID",
            "DATABASE_URL",
            "WHATSAPP_NUMBERS",
            "WHATSAPP_ACCESS_TOKEN",
        ],
        "unused",
    )
    subprocess.run(
        [sys.executable, "-c", generator],
        cwd=tmp_path,
        check=True,
        env={**inputs, **values, "BUNDLE": str(tmp_path), "BOT_ENABLED": "true"},
    )
    runtime = dict(
        line.split("=", 1) for line in (tmp_path / "backend.env").read_text().splitlines()
    )
    assert values.items() <= runtime.items()
    assert "WHATSAPP_NUMBERS" not in runtime and "WHATSAPP_ACCESS_TOKEN" not in runtime
