import json
import logging
from typing import Any

import pytest
from opentelemetry.sdk.trace import TracerProvider

from src.shared.observability.logging import (
    bind_request_context,
    configure_logging,
    get_logger,
)


def test_bound_context_appears_on_every_event(log_events: list[dict[str, Any]]) -> None:
    bind_request_context(request_id="req-1", store_id="store-9")
    log = get_logger("test")

    log.info("first.happened")
    log.warning("second.happened")

    assert [e["event"] for e in log_events] == ["first.happened", "second.happened"]
    assert all(e["request_id"] == "req-1" and e["store_id"] == "store-9" for e in log_events)
    assert [e["level"] for e in log_events] == ["info", "warning"]


def test_sensitive_fields_are_masked_in_events(log_events: list[dict[str, Any]]) -> None:
    get_logger("test").info("customer.saved", phone_number="+919876543210", note="ok")

    assert log_events[0]["phone_number"] == "***"
    assert log_events[0]["note"] == "ok"


def test_stdlib_logger_calls_go_through_the_chain(log_events: list[dict[str, Any]]) -> None:
    bind_request_context(request_id="req-2")

    logging.getLogger("some.library").warning("hi")

    assert log_events[0]["event"] == "hi"
    assert log_events[0]["level"] == "warning"
    assert log_events[0]["request_id"] == "req-2"


def test_events_carry_static_fields(log_events: list[dict[str, Any]]) -> None:
    get_logger("test").info("x.happened")

    event = log_events[0]
    assert event["service"] == "retail-backend"
    assert event["environment"] == "test"
    assert event["version"]
    assert event["timestamp"].endswith("Z")


def test_trace_ids_added_inside_an_active_span(log_events: list[dict[str, Any]]) -> None:
    tracer = TracerProvider().get_tracer("test")

    get_logger("test").info("outside.span")
    with tracer.start_as_current_span("work"):
        get_logger("test").info("inside.span")

    outside, inside = log_events
    assert "trace_id" not in outside
    assert len(inside["trace_id"]) == 32
    assert len(inside["span_id"]) == 16


def test_json_renderer_emits_valid_json_with_required_fields(
    capsys: pytest.CaptureFixture[str],
) -> None:
    configure_logging(log_format="json", level="INFO")

    get_logger("test").info("order.created", order_id="o-1")

    line = capsys.readouterr().out.strip().splitlines()[-1]
    payload = json.loads(line)
    assert payload["event"] == "order.created"
    assert payload["order_id"] == "o-1"
    for field in ("level", "timestamp", "service", "environment"):
        assert field in payload
