"""Tests for Docker Compose deployment configuration and nginx templates."""

from __future__ import annotations

import copy
import json
import os
import re
import subprocess
from pathlib import Path
from typing import Any

import yaml

BACKEND_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = BACKEND_DIR.parents[1]
DEPLOY_PROD_DIR = REPO_ROOT / "deploy" / "prod"
DEPLOY_CI_DIR = REPO_ROOT / "deploy" / "ci"
DEPLOY_GCP_DIR = REPO_ROOT / "deploy" / "gcp"
DEPLOY_GCP_POLICIES_DIR = DEPLOY_GCP_DIR / "policies"
CLOUDBUILD_PATH = REPO_ROOT / "cloudbuild.yaml"
CLOUDBUILD_PR_PATH = REPO_ROOT / "cloudbuild-pr.yaml"
WORKFLOWS_DIR = REPO_ROOT / ".github" / "workflows"
ROBOTS_HEADER_LINE = 'add_header X-Robots-Tag "$${ROBOTS_TAG}" always;'


def _merge_compose(base: dict[str, Any], override: dict[str, Any]) -> dict[str, Any]:
    """Merge two compose mappings: dicts merge recursively, lists and scalars replace."""
    merged = copy.deepcopy(base)
    for key, value in override.items():
        existing = merged.get(key)
        if isinstance(existing, dict) and isinstance(value, dict):
            merged[key] = _merge_compose(existing, value)
        else:
            merged[key] = copy.deepcopy(value)
    return merged


def load_compose(*files: str | Path) -> dict[str, Any]:
    """Load and merge compose YAML files the same way as ``docker compose -f a -f b``.

    Relative paths are resolved against ``store/backend/``.
    """
    if not files:
        raise ValueError("load_compose requires at least one file")
    merged: dict[str, Any] = {}
    for file in files:
        path = Path(file)
        if not path.is_absolute():
            path = BACKEND_DIR / path
        data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
        if not isinstance(data, dict):
            raise TypeError(f"Expected a mapping at the root of {path}")
        merged = _merge_compose(merged, data)
    return merged


_VAR_BRACES_RE = re.compile(r"\$+\{[^{}]*\}")


def _strip_nginx_comments(text: str) -> str:
    return "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("#"))


def _iter_blocks(text: str, header_pattern: str) -> list[tuple[str, str]]:
    """Return ``(header, body)`` for each top-level nginx block matching ``header_pattern``."""
    blocks: list[tuple[str, str]] = []
    pos = 0
    pattern = re.compile(header_pattern, re.MULTILINE)
    while match := pattern.search(text, pos):
        brace_start = text.find("{", match.end() - 1)
        if brace_start == -1:
            break
        depth = 0
        idx = brace_start
        while idx < len(text):
            var_match = _VAR_BRACES_RE.match(text, idx)
            if var_match:
                idx = var_match.end()
                continue
            ch = text[idx]
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    header = text[match.start() : brace_start].strip()
                    body = text[brace_start + 1 : idx]
                    blocks.append((header, body))
                    pos = idx + 1
                    break
            idx += 1
        else:
            break
    return blocks


def _direct_lines(block_body: str) -> list[str]:
    """Return stripped non-empty lines directly inside a block (excluding nested ``{...}``)."""
    lines: list[str] = []
    depth = 0
    for raw_line in block_body.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        bare = _VAR_BRACES_RE.sub("", line)
        opens = bare.count("{")
        closes = bare.count("}")
        if depth == 0 and opens == 0 and closes == 0:
            lines.append(line)
        depth += opens - closes
    return lines


def test_base_template_has_no_www_server() -> None:
    compose = load_compose("compose.yml")
    assert "www." not in compose["configs"]["nginx_template"]["content"]


def test_prod_override_mounts_www_template() -> None:
    compose = load_compose("compose.yml", "compose.prod.yml")
    nginx_configs = compose["services"]["nginx"]["configs"]
    assert {
        "source": "nginx_template",
        "target": "/etc/nginx/templates/default.conf.template",
    } in nginx_configs
    assert {
        "source": "nginx_www_template",
        "target": "/etc/nginx/templates/www.conf.template",
    } in nginx_configs
    www_content = compose["configs"]["nginx_www_template"]["content"]
    assert "server_name www.$${FRONTEND_HOST};" in www_content
    assert "ssl_certificate     /etc/letsencrypt/live/www.$${FRONTEND_HOST}/fullchain.pem;" in (
        www_content
    )


def test_prod_reads_env_file_raw() -> None:
    compose = load_compose("compose.yml", "compose.prod.yml")
    expected_path = "${MANEEO_ENV_FILE:?Set MANEEO_ENV_FILE to the runtime file path}"
    for service_name in ("api", "migrate", "pharma-api", "pharma-migrate"):
        env_file = compose["services"][service_name]["env_file"]
        assert isinstance(env_file, list) and env_file, (
            f"{service_name} env_file should be a non-empty list of raw entries"
        )
        for entry in env_file:
            assert isinstance(entry, dict)
            assert entry["format"] == "raw"
            assert entry["path"] == expected_path


def test_robots_header_defaults_off() -> None:
    compose = load_compose("compose.yml")
    assert compose["services"]["nginx"]["environment"]["ROBOTS_TAG"] == "${ROBOTS_TAG:-}"
    template = _strip_nginx_comments(compose["configs"]["nginx_template"]["content"])
    server_blocks = _iter_blocks(template, r"^\s*server\s*\{")
    tls_blocks = [
        body
        for _, body in server_blocks
        if any(line.startswith("listen 443") for line in _direct_lines(body))
    ]
    assert len(tls_blocks) == 3
    for body in tls_blocks:
        assert _direct_lines(body).count(ROBOTS_HEADER_LINE) == 1


def test_robots_header_not_shadowed_by_location_add_header() -> None:
    """In nginx, add_header inside a location replaces all server-level add_header directives."""
    compose = load_compose("compose.yml")
    template = _strip_nginx_comments(compose["configs"]["nginx_template"]["content"])
    server_blocks = _iter_blocks(template, r"^\s*server\s*\{")
    tls_blocks = [
        body
        for _, body in server_blocks
        if any(line.startswith("listen 443") for line in _direct_lines(body))
    ]
    assert len(tls_blocks) == 3

    locations_with_add_header: list[str] = []
    for server_body in tls_blocks:
        for header, loc_body in _iter_blocks(server_body, r"^\s*location\s+[^{]+\{"):
            loc_lines = _direct_lines(loc_body)
            if any(line.startswith("add_header ") for line in loc_lines):
                locations_with_add_header.append(header)
                assert ROBOTS_HEADER_LINE in loc_lines, (
                    f"{header} defines add_header without repeating {ROBOTS_HEADER_LINE}"
                )
    assert any("/api/public/" in header for header in locations_with_add_header)


def test_site_host_sends_shop_pages_to_the_api() -> None:
    compose = load_compose("compose.yml")
    template = _strip_nginx_comments(compose["configs"]["nginx_template"]["content"])
    (site,) = [
        body
        for _, body in _iter_blocks(template, r"^\s*server\s*\{")
        if "server_name $${FRONTEND_HOST};" in _direct_lines(body)
    ]
    targets = {
        header: [line for line in _direct_lines(body) if line.startswith("proxy_pass ")]
        for header, body in _iter_blocks(site, r"^\s*location\s+[^{]+\{")
    }
    assert targets == {
        "location /s/": ["proxy_pass http://api:8080;"],
        "location /": ["proxy_pass http://frontend:80;"],
    }


def test_debug_tools_are_opt_in() -> None:
    compose = load_compose("compose.yml")
    assert compose["services"]["dozzle"]["profiles"] == ["debug"]
    assert compose["services"]["jaeger"]["profiles"] == ["debug"]


def test_http_redirect_block_has_no_www() -> None:
    compose = load_compose("compose.yml")
    template = _strip_nginx_comments(compose["configs"]["nginx_template"]["content"])
    server_blocks = _iter_blocks(template, r"^\s*server\s*\{")
    http_blocks = [
        body
        for _, body in server_blocks
        if any(line == "listen 80;" for line in _direct_lines(body))
    ]
    assert len(http_blocks) == 1
    server_name_lines = [
        line for line in _direct_lines(http_blocks[0]) if line.startswith("server_name ")
    ]
    assert server_name_lines == ["server_name $${API_HOST} $${FRONTEND_HOST} $${PHARMA_HOST};"]


def test_prod_points_traces_at_collector() -> None:
    compose = load_compose("compose.yml", "compose.prod.yml")
    services = compose["services"]
    api = services["api"]
    assert api["environment"]["OTEL_EXPORTER_OTLP_ENDPOINT"] == "http://otel-collector:4317"
    assert api["depends_on"]["otel-collector"] == {"condition": "service_started"}
    assert "OTEL_EXPORTER_OTLP_ENDPOINT" not in services["pharma-api"].get("environment", {})

    collector = services["otel-collector"]
    assert re.fullmatch(r"otel/opentelemetry-collector-contrib:0\.\d+\.\d+", collector["image"])
    assert collector["restart"] == "unless-stopped"
    assert not collector.get("ports")
    assert collector["logging"] == api["logging"]
    assert collector["mem_limit"] == "256m"
    assert "./otel-collector.yaml:/etc/otelcol-contrib/config.yaml:ro" in collector["volumes"]


def test_prod_has_no_debug_services_by_default() -> None:
    compose = load_compose("compose.yml", "compose.prod.yml")
    assert compose["services"]["dozzle"]["profiles"] == ["debug"]
    assert compose["services"]["jaeger"]["profiles"] == ["debug"]


def test_prod_mounts_no_firebase_key() -> None:
    compose = load_compose("compose.yml", "compose.prod.yml")
    for name, service in compose["services"].items():
        for volume in service.get("volumes", []):
            volume_text = volume if isinstance(volume, str) else yaml.safe_dump(volume)
            assert "firebase-admin.json" not in volume_text, f"{name} mounts firebase-admin.json"
        env = service.get("environment", {})
        if isinstance(env, dict):
            assert "FIREBASE_CREDENTIALS_PATH" not in env, f"{name} sets FIREBASE_CREDENTIALS_PATH"
        else:
            assert all("FIREBASE_CREDENTIALS_PATH" not in item for item in env), (
                f"{name} sets FIREBASE_CREDENTIALS_PATH"
            )


def test_prod_services_resolve_metadata_server() -> None:
    compose = load_compose("compose.yml", "compose.prod.yml")
    services = compose["services"]
    expected = "metadata.google.internal:169.254.169.254"
    for service_name in ("migrate", "api", "pharma-migrate", "pharma-api"):
        assert expected in services[service_name].get("extra_hosts", []), (
            f"{service_name} is missing {expected} in extra_hosts"
        )
    for service_name, service in services.items():
        if service.get("dns"):
            assert expected in service.get("extra_hosts", []), (
                f"{service_name} sets dns without {expected} in extra_hosts"
            )


def test_base_compose_has_no_metadata_host() -> None:
    compose = load_compose("compose.yml")
    for service_name, service in compose["services"].items():
        extra_hosts = service.get("extra_hosts", [])
        entries = (
            extra_hosts
            if isinstance(extra_hosts, list)
            else [f"{host}:{ip}" for host, ip in extra_hosts.items()]
        )
        assert all("metadata.google.internal" not in str(entry) for entry in entries), (
            f"{service_name} in compose.yml must not define metadata.google.internal"
        )


def test_collector_config_exports_to_google() -> None:
    config = yaml.safe_load((DEPLOY_PROD_DIR / "otel-collector.yaml").read_text(encoding="utf-8"))
    assert config["receivers"]["otlp"]["protocols"]["grpc"]["endpoint"] == "0.0.0.0:4317"

    processors = config["processors"]
    assert "batch" in processors
    assert processors["memory_limiter"]["limit_mib"] <= 200

    traces_pipeline = config["service"]["pipelines"]["traces"]
    assert traces_pipeline["exporters"] == ["googlecloud"]
    assert "otlp" in traces_pipeline["receivers"]
    assert "memory_limiter" in traces_pipeline["processors"]
    assert "batch" in traces_pipeline["processors"]

    gc_exporter = config["exporters"]["googlecloud"] or {}
    assert "project" not in gc_exporter


def test_ops_agent_reads_docker_json_logs() -> None:
    config = yaml.safe_load((DEPLOY_PROD_DIR / "ops-agent.yaml").read_text(encoding="utf-8"))
    logging_cfg = config["logging"]
    receivers = logging_cfg["receivers"]
    processors = logging_cfg["processors"]
    pipelines = logging_cfg["service"]["pipelines"]

    docker_receivers = [
        name
        for name, cfg in receivers.items()
        if cfg.get("type") == "files"
        and cfg.get("include_paths") == ["/var/lib/docker/containers/*/*-json.log"]
    ]
    assert docker_receivers, "expected a files receiver tailing Docker json-file logs"

    json_processors = {name for name, cfg in processors.items() if cfg.get("type") == "parse_json"}
    assert json_processors, "expected at least one parse_json processor"

    matching_pipelines = [
        pipeline
        for pipeline in pipelines.values()
        if any(r in docker_receivers for r in pipeline.get("receivers", []))
        and any(p in json_processors for p in pipeline.get("processors", []))
    ]
    assert matching_pipelines, "expected a Cloud Logging pipeline linking receiver and parse_json"
    # Second-stage parse reads the Docker envelope's `log` field; modify_fields promotes severity.
    pipeline_processors = matching_pipelines[0]["processors"]
    assert any(
        processors[p].get("type") == "parse_json" and processors[p].get("field") == "log"
        for p in pipeline_processors
    )
    assert any(
        processors[p].get("type") == "modify_fields"
        and processors[p].get("fields", {}).get("severity", {}).get("move_from")
        == "jsonPayload.severity"
        for p in pipeline_processors
    )


def _load_workflow(name: str) -> dict[Any, Any]:
    data = yaml.safe_load((WORKFLOWS_DIR / name).read_text(encoding="utf-8"))
    assert isinstance(data, dict)
    return data


def test_workflow_deploys_test_only_when_ready() -> None:
    workflow = _load_workflow("deploy.yml")
    assert workflow["concurrency"]["group"] == "deploy-test"

    build_steps = workflow["jobs"]["build-and-push"]["steps"]
    frontend_step = next(s for s in build_steps if s.get("name") == "Build and push frontend")
    build_args = frontend_step["with"]["build-args"]
    assert "SITE_URL=https://test.maneeo.shop" in build_args
    assert "PHARMA_SITE_URL=https://pharma.test.maneeo.shop" in build_args

    for step_name in (
        "Build and push backend",
        "Build and push pharma backend",
        "Build and push frontend",
    ):
        step = next(s for s in build_steps if s.get("name") == step_name)
        tags = step["with"]["tags"]
        assert ":test" in tags
        assert ":latest" not in tags
        assert ":${{ github.sha }}" in tags

    deploy = workflow["jobs"]["deploy"]
    assert deploy["needs"] == "build-and-push"
    assert deploy["if"] == "vars.TEST_ENV_READY == 'true'"
    assert deploy["environment"] == "test"

    deploy_step = next(
        s
        for s in deploy["steps"]
        if s.get("name") == "Send runtime configuration and deploy over SSH"
    )
    step_env = deploy_step["env"]
    assert step_env["API_HOST"] == "api.test.maneeo.shop"
    assert step_env["FRONTEND_HOST"] == "test.maneeo.shop"
    assert step_env["PHARMA_HOST"] == "pharma.test.maneeo.shop"
    assert "DATABASE_URL" not in step_env
    assert "BOT_ENABLED" not in step_env
    assert step_env["TEST_POSTGRES_PASSWORD"] == "${{ secrets.TEST_POSTGRES_PASSWORD }}"

    run_script = deploy_step["run"]
    assert 'cp store/backend/compose.test.yml "$BUNDLE/compose.test.yml"' in run_script
    assert "-f compose.yml -f compose.test.yml -f compose.override.json" in run_script


def test_workflow_deploys_from_test_branch() -> None:
    workflow = _load_workflow("deploy.yml")
    triggers = workflow[True]
    assert triggers["push"]["branches"] == ["test"]
    push_paths = triggers["push"]["paths"]
    for required in ("store/backend/**", "pharma/**", "frontend/**"):
        assert required in push_paths
    assert "workflow_dispatch" in triggers

    jobs = workflow["jobs"]
    for job_name, job in jobs.items():
        job_if = job.get("if", "")
        assert "refs/heads/main" not in job_if, f"{job_name} still references refs/heads/main"
    for job_name in ("test", "test-pharma", "test-frontend", "build-and-push"):
        assert jobs[job_name]["if"] == "github.ref == 'refs/heads/test'"


def test_main_only_accepts_test() -> None:
    workflow = _load_workflow("main-from-test.yml")
    triggers = workflow[True]
    assert triggers["pull_request"]["branches"] == ["main"]

    job = workflow["jobs"]["source-is-test"]
    assert job["permissions"] == {"contents": "read"}
    step = job["steps"][0]
    step_env = step["env"]
    assert step_env["HEAD_REF"] == "${{ github.head_ref }}"
    assert step_env["HEAD_REPO"] == "${{ github.event.pull_request.head.repo.full_name }}"
    assert step_env["REPO"] == "${{ github.repository }}"
    assert "${{" not in step["run"]

    ok = subprocess.run(
        ["bash", "-euo", "pipefail", "-c", step["run"]],
        env={"HEAD_REF": "test", "HEAD_REPO": "org/repo", "REPO": "org/repo"},
        capture_output=True,
        text=True,
    )
    assert ok.returncode == 0

    wrong_branch = subprocess.run(
        ["bash", "-euo", "pipefail", "-c", step["run"]],
        env={"HEAD_REF": "feature", "HEAD_REPO": "org/repo", "REPO": "org/repo"},
        capture_output=True,
        text=True,
    )
    assert wrong_branch.returncode != 0

    wrong_repo = subprocess.run(
        ["bash", "-euo", "pipefail", "-c", step["run"]],
        env={"HEAD_REF": "test", "HEAD_REPO": "fork/repo", "REPO": "org/repo"},
        capture_output=True,
        text=True,
    )
    assert wrong_repo.returncode != 0


def test_test_override_adds_private_postgres() -> None:
    compose = load_compose("compose.yml", "compose.test.yml")
    services = compose["services"]
    pg = services["postgres"]
    assert pg["image"] == "postgres:17-alpine"
    assert not pg.get("ports")
    assert pg["restart"] == "unless-stopped"
    assert pg["logging"] == services["api"]["logging"]
    assert pg["environment"]["POSTGRES_USER"] == "maneeo"
    assert pg["environment"]["POSTGRES_DB"] == "maneeo_test"
    assert pg["environment"]["POSTGRES_PASSWORD"] == (
        "${TEST_POSTGRES_PASSWORD:?Set TEST_POSTGRES_PASSWORD}"
    )
    assert "pgdata:/var/lib/postgresql/data" in pg["volumes"]
    assert "pgdata" in compose["volumes"]
    health_cmd = pg["healthcheck"]["test"]
    assert "pg_isready" in (health_cmd if isinstance(health_cmd, str) else " ".join(health_cmd))

    for service_name in ("migrate", "pharma-migrate"):
        depends = services[service_name]["depends_on"]
        assert depends["resolver"] == {"condition": "service_started"}
        assert depends["postgres"] == {"condition": "service_healthy"}


def _load_cloudbuild(path: Path = CLOUDBUILD_PATH) -> tuple[str, dict[Any, Any]]:
    raw = path.read_text(encoding="utf-8")
    data = yaml.safe_load(raw)
    assert isinstance(data, dict)
    return raw, data


def _load_cloudbuild_pr() -> tuple[str, dict[Any, Any]]:
    return _load_cloudbuild(CLOUDBUILD_PR_PATH)


def test_cloudbuild_checks_gate_push() -> None:
    _, config = _load_cloudbuild()
    steps = {step["id"]: step for step in config["steps"]}

    check_ids = {"checks-backend", "checks-pharma", "checks-frontend", "checks-frontend-js"}
    assert check_ids <= set(steps)
    for check_id in ("checks-backend", "checks-pharma", "checks-frontend"):
        assert steps[check_id]["waitFor"] == ["-"]
    assert steps["checks-frontend-js"]["waitFor"] == ["checks-frontend"]

    build_ids = {"build-api", "build-pharma", "build-frontend"}
    assert build_ids <= set(steps)
    for build_id in build_ids:
        assert steps[build_id]["waitFor"] == ["-"], f"{build_id} must run alongside the checks"

    assert (check_ids | build_ids) <= set(steps["push-images"]["waitFor"])
    assert "push-images" in steps["rollout"]["waitFor"]
    assert "images" not in config


def test_cloudbuild_has_no_secrets() -> None:
    raw, _ = _load_cloudbuild()
    for forbidden in ("secretEnv", "availableSecrets", "DATABASE_URL", "SARVAM"):
        assert forbidden not in raw, f"cloudbuild.yaml must not mention {forbidden}"


def test_cloudbuild_uses_default_machine() -> None:
    _, config = _load_cloudbuild()
    assert "machineType" not in config.get("options", {})
    assert "machineType" not in config


def test_cloudbuild_uses_iap() -> None:
    _, config = _load_cloudbuild()
    found_calls = 0
    for step in config["steps"]:
        script = " ".join(str(arg) for arg in step.get("args", []))
        for match in re.finditer(r"gcloud\s+compute\s+(?:ssh|scp)\b[^\n]*", script):
            found_calls += 1
            call = match.group(0)
            assert "--tunnel-through-iap" in call, f"missing --tunnel-through-iap in: {call}"
    assert found_calls >= 2, "expected both gcloud compute scp and gcloud compute ssh calls"


def test_cloudbuild_image_refs_use_commit_sha() -> None:
    raw, config = _load_cloudbuild()
    assert "TAG_NAME" not in raw

    rollout = next(step for step in config["steps"] if step["id"] == "rollout")
    script = " ".join(str(arg) for arg in rollout["args"])
    for image_name in ("maneeo-api", "maneeo-frontend", "maneeo-pharma-api"):
        expected = f"${{_REGION}}-docker.pkg.dev/$PROJECT_ID/${{_REPO}}/{image_name}:$COMMIT_SHA"
        assert expected in script, f"rollout must pass {expected}"


def test_cloudbuild_rollout_installs_ssh_client() -> None:
    _, config = _load_cloudbuild()
    rollout = next(step for step in config["steps"] if step["id"] == "rollout")
    assert rollout["args"][:3] == ["-euo", "pipefail", "-c"]
    script = rollout["args"][3]
    install_match = re.search(r"\bapt-get\s+install\b[^\n]*\bopenssh-client\b", script)
    assert install_match is not None, "rollout step must install openssh-client"
    scp_match = re.search(r"\bgcloud\s+compute\s+scp\b", script)
    assert scp_match is not None, "rollout step must run gcloud compute scp"
    assert install_match.start() < scp_match.start(), (
        "openssh-client install must come before the first gcloud compute scp"
    )


_PR_CLOUDBUILD_STEP_IDS = [
    "checks-backend",
    "checks-pharma",
    "checks-frontend",
    "checks-frontend-js",
    "build-api",
    "build-pharma",
    "build-frontend",
]


def test_pr_cloudbuild_steps_match_prod() -> None:
    _, prod = _load_cloudbuild()
    _, pr = _load_cloudbuild_pr()

    prod_steps = {step["id"]: step for step in prod["steps"]}
    pr_steps = pr["steps"]

    assert [step["id"] for step in pr_steps] == _PR_CLOUDBUILD_STEP_IDS
    for step in pr_steps:
        assert step == prod_steps[step["id"]], f"PR step {step['id']} differs from cloudbuild.yaml"


def test_pr_cloudbuild_never_pushes_or_deploys() -> None:
    raw, pr = _load_cloudbuild_pr()

    step_ids = {step["id"] for step in pr["steps"]}
    assert "push-images" not in step_ids
    assert "rollout" not in step_ids
    assert "images" not in pr
    assert "availableSecrets" not in pr

    for forbidden in (
        "docker push",
        "gcloud compute",
        "ssh",
        "scp",
        "secretmanager",
        "secrets versions",
        "maneeo-build@",
    ):
        assert forbidden not in raw, f"cloudbuild-pr.yaml must not contain {forbidden!r}"


def test_pr_cloudbuild_uses_log_only_account() -> None:
    _, pr = _load_cloudbuild_pr()

    assert pr["serviceAccount"].endswith("/maneeo-pr-checks@maneeo-848b2.iam.gserviceaccount.com")
    options = pr.get("options", {})
    assert "machineType" not in options
    assert options.get("logging") == "CLOUD_LOGGING_ONLY"


def test_pr_cloudbuild_builds_run_with_checks() -> None:
    _, pr = _load_cloudbuild_pr()
    steps = {step["id"]: step for step in pr["steps"]}
    for build_id in ("build-api", "build-pharma", "build-frontend"):
        assert steps[build_id]["waitFor"] == ["-"]


def test_backend_checks_match_github() -> None:
    workflow = _load_workflow("deploy.yml")
    test_job = workflow["jobs"]["test"]
    script = (DEPLOY_CI_DIR / "backend_checks.sh").read_text(encoding="utf-8")

    commands: list[str] = []
    for step in test_job["steps"]:
        run = step.get("run")
        if not run:
            continue
        for line in run.splitlines():
            stripped = line.strip()
            if stripped:
                commands.append(stripped)

    assert commands, "expected run commands in GitHub test job"
    for cmd in commands:
        assert cmd in script, f"backend_checks.sh is missing GitHub test command: {cmd}"
    assert "PYTEST_DISABLE_PLUGIN_AUTOLOAD=1" in script
    assert "UV_PROJECT_ENVIRONMENT=/opt/venv" in script


_EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
_EXPECTED_POLICY_FILES = (
    "uptime-down.json",
    "dump-failed.json",
    "dump-missing.json",
    "memory-high.json",
)


def test_bootstrap_has_no_email() -> None:
    assert DEPLOY_GCP_DIR.is_dir(), "deploy/gcp directory must exist"
    files = sorted(p for p in DEPLOY_GCP_DIR.rglob("*") if p.is_file())
    assert files, "expected files under deploy/gcp"
    for path in files:
        text = path.read_text(encoding="utf-8")
        for match in _EMAIL_RE.finditer(text):
            email = match.group(0)
            assert email.endswith(".iam.gserviceaccount.com"), (
                f"unexpected email-like string in {path.relative_to(REPO_ROOT)}: {email}"
            )


def test_bootstrap_uses_dedicated_network() -> None:
    script = (DEPLOY_GCP_DIR / "bootstrap.sh").read_text(encoding="utf-8")
    assert "--network=default" not in script

    network_creates = re.findall(
        r"gcloud\s+compute\s+networks\s+create\b(?:[^\n\\]|\\\n)+",
        script,
    )
    assert len(network_creates) == 1
    assert "maneeo-net" in network_creates[0]
    assert "--subnet-mode=custom" in network_creates[0]

    subnet_creates = re.findall(
        r"gcloud\s+compute\s+networks\s+subnets\s+create\b(?:[^\n\\]|\\\n)+",
        script,
    )
    assert len(subnet_creates) == 1
    assert "maneeo-asia-south1" in subnet_creates[0]
    assert "--network=maneeo-net" in subnet_creates[0]

    instance_creates = re.findall(
        r"gcloud\s+compute\s+instances\s+create\b(?:[^\n\\]|\\\n)+",
        script,
    )
    assert len(instance_creates) == 1
    assert "--network=maneeo-net" in instance_creates[0]
    assert "--subnet=maneeo-asia-south1" in instance_creates[0]


def test_bootstrap_ssh_only_from_iap() -> None:
    script = (DEPLOY_GCP_DIR / "bootstrap.sh").read_text(encoding="utf-8")
    assert 'NETWORK_TAG="maneeo-prod"' in script
    firewall_creates = re.findall(
        r"gcloud\s+compute\s+firewall-rules\s+create\b(?:[^\n\\]|\\\n)+",
        script,
    )
    assert len(firewall_creates) == 3

    ssh_rules = [cmd for cmd in firewall_creates if "tcp:22" in cmd or "ssh" in cmd]
    assert len(ssh_rules) == 1
    for ssh_rule in ssh_rules:
        assert "--network=maneeo-net" in ssh_rule
        assert "--source-ranges=35.235.240.0/20" in ssh_rule
        assert "0.0.0.0/0" not in ssh_rule
        assert "--target-tags=maneeo-prod" in ssh_rule or '--target-tags="$NETWORK_TAG"' in ssh_rule

    deny_rules = [cmd for cmd in firewall_creates if "--action=DENY" in cmd]
    assert len(deny_rules) == 1
    assert "maneeo-deny-all-ingress" in deny_rules[0]
    assert "--network=maneeo-net" in deny_rules[0]
    assert "--priority=65534" in deny_rules[0]
    assert "--rules=all" in deny_rules[0]
    assert "--source-ranges=0.0.0.0/0" in deny_rules[0]

    web_rules = [cmd for cmd in firewall_creates if cmd not in ssh_rules and cmd not in deny_rules]
    assert len(web_rules) == 1
    assert "--network=maneeo-net" in web_rules[0]
    assert "tcp:80" in web_rules[0]
    assert "tcp:443" in web_rules[0]
    assert "tcp:22" not in web_rules[0]
    assert (
        "--target-tags=maneeo-prod" in web_rules[0]
        or '--target-tags="$NETWORK_TAG"' in web_rules[0]
    )


def test_trigger_docs_have_no_unused_substitutions() -> None:
    _, cloudbuild = _load_cloudbuild()
    defined = set((cloudbuild.get("substitutions") or {}).keys())
    pattern = re.compile(r"(?<![A-Za-z0-9_])(_[A-Z][A-Z0-9_]*)=")
    for path in (DEPLOY_GCP_DIR / "README.md", DEPLOY_GCP_DIR / "bootstrap.sh"):
        text = path.read_text(encoding="utf-8")
        for match in pattern.finditer(text):
            name = match.group(1)
            assert name in defined, (
                f"{path.relative_to(REPO_ROOT)} references undefined Cloud Build substitution "
                f"{name} (defined: {sorted(defined)})"
            )


def test_bootstrap_requires_alert_email(tmp_path: Path) -> None:
    script = DEPLOY_GCP_DIR / "bootstrap.sh"
    assert script.is_file(), "deploy/gcp/bootstrap.sh must exist"
    log_file = tmp_path / "gcloud.log"
    fake_gcloud = tmp_path / "gcloud"
    fake_gcloud.write_text(
        f'#!/usr/bin/env bash\nprintf "%s\\n" "$*" >> "{log_file}"\nexit 0\n',
        encoding="utf-8",
    )
    fake_gcloud.chmod(0o755)

    env = os.environ.copy()
    env.pop("ALERT_EMAIL", None)
    env["PATH"] = f"{tmp_path}{os.pathsep}{env.get('PATH', '')}"

    result = subprocess.run(
        ["bash", str(script)],
        env=env,
        capture_output=True,
        text=True,
    )
    assert result.returncode != 0
    assert not log_file.exists(), f"gcloud should not be called: {log_file.read_text()}"


def test_bootstrap_vm_can_read_dump_bucket() -> None:
    script = (DEPLOY_GCP_DIR / "bootstrap.sh").read_text(encoding="utf-8")
    bindings = re.findall(
        r"gcloud\s+storage\s+buckets\s+add-iam-policy-binding\b(?:[^\n\\]|\\\n)+",
        script,
    )
    vm_bucket_bindings = [
        cmd for cmd in bindings if '"gs://$BUCKET"' in cmd and "serviceAccount:$VM_SA" in cmd
    ]
    assert any("roles/storage.objectViewer" in cmd for cmd in vm_bucket_bindings)
    assert any("roles/storage.objectCreator" in cmd for cmd in vm_bucket_bindings)
    assert "roles/storage.objectAdmin" not in script
    assert "roles/storage.admin" not in script


def test_readme_cutover_switches_standalone_renewals() -> None:
    readme = (DEPLOY_GCP_DIR / "README.md").read_text(encoding="utf-8")
    assert "authenticator = webroot" in readme
    assert "certbot renew --dry-run" in readme


def test_policies_are_valid_json() -> None:
    for name in _EXPECTED_POLICY_FILES:
        path = DEPLOY_GCP_POLICIES_DIR / name
        data = json.loads(path.read_text(encoding="utf-8"))
        assert isinstance(data, dict)
        assert isinstance(data.get("displayName"), str) and data["displayName"].strip()
        conditions = data.get("conditions")
        assert isinstance(conditions, list) and conditions
        channels = data.get("notificationChannels")
        assert isinstance(channels, list) and "__NOTIFICATION_CHANNEL__" in channels


def test_vm_startup_creates_swap_and_installs_agent() -> None:
    script = (DEPLOY_GCP_DIR / "vm-startup.sh").read_text(encoding="utf-8")
    assert "set -euo pipefail" in script
    assert "/swapfile" in script
    assert "/etc/fstab" in script
    assert "mkswap" in script
    assert "swapon" in script
    assert "add-google-cloud-ops-agent-repo.sh" in script
    assert "--also-install" in script
    assert "ops-agent-config" in script
    assert "/etc/google-cloud-ops-agent/config.yaml" in script
    assert "docker-ce" in script
    assert "docker-compose-plugin" in script
    assert "/opt/maneeo/deploy" in script
    assert "700" in script
