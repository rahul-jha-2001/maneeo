"""Tests for Docker Compose deployment configuration and nginx templates."""

from __future__ import annotations

import copy
import re
from pathlib import Path
from typing import Any

import yaml

BACKEND_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = BACKEND_DIR.parent
DEPLOY_PROD_DIR = REPO_ROOT / "deploy" / "prod"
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

    Relative paths are resolved against ``backend/``.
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
