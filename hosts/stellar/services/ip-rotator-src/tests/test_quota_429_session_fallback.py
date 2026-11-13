import pytest

from conftest import StubRequest, StubResponse

import server
import zen_session

MODEL = "deepseek-v4.1-flash-free"

CHAT_BODY = {"model": MODEL, "messages": [{"role": "user", "content": "hi"}]}


def quota_429(retry_after="48940"):
    response = StubResponse(
        {
            "error": {
                "type": "FreeUsageLimitError",
                "message": "Free usage limit reached. Free models work in OpenCode",
            }
        }
    )
    response.status_code = 429
    response.headers = {
        "content-type": "application/json",
        "retry-after": retry_after,
    }
    return response


def rate_limit_429():
    response = quota_429(retry_after="7")
    response._body = {"error": {"type": "RateLimitError", "message": "slow down"}}
    return response


def body_of(response):
    return response.body.decode()


@pytest.mark.asyncio
async def test_chat_quota_429_is_served_through_session(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.text = "PONG"
    before = server.metrics["rate_limited_requests"]

    response = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert response.status_code == 200, (
        "a quota 429 on the direct route was handed to the client even though "
        "the session upstream can serve the same model; every free id 429s "
        "directly on this host, so that is a total outage"
    )
    assert "PONG" in body_of(response)
    assert ("complete", MODEL) in [(kind, model) for kind, model, _ in session_upstream.calls]
    assert server.metrics["rate_limited_requests"] == before, (
        "a request served by the session was counted as a rate-limited request"
    )


@pytest.mark.asyncio
async def test_chat_quota_429_keeps_429_when_session_cannot_serve(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionUnavailable("no finished assistant turn")
    before = server.metrics["rate_limited_requests"]

    response = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert response.status_code == 429, "the session did not serve, so the upstream 429 must stand"
    assert response.headers.get("retry-after") == "48940", "the upstream backoff hint was dropped"
    assert "FreeUsageLimitError" in body_of(response)
    assert server.metrics["rate_limited_requests"] == before + 1


@pytest.mark.asyncio
async def test_quota_429_fallback_is_bounded_and_remembered(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionUnavailable("no finished assistant turn")

    first = await server.chat_completions(StubRequest(dict(CHAT_BODY)))
    second = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    # the first request relays the real upstream 429; once the direct path is known walled
    # the second goes session-first and, with the session also failing, is a short 503
    assert first.status_code == 429
    assert first.headers.get("retry-after") == "48940"
    assert second.status_code == 503
    assert int(second.headers["retry-after"]) <= 30
    assert len(session_upstream.calls) == 1, (
        "a model whose session fallback just failed was sent to the session again; "
        "every request would pay the full wait while the quota wall stands"
    )
    assert session_upstream.timeouts == [server.QUOTA_FALLBACK_TIMEOUT_SECONDS], (
        "the quota fallback ran with the session's default 600s wait instead of its own bound"
    )


@pytest.mark.asyncio
async def test_quota_memo_is_per_model(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionUnavailable("no finished assistant turn")

    await server.chat_completions(StubRequest(dict(CHAT_BODY)))
    other = dict(CHAT_BODY, model="glm-5.3-flash-free")
    await server.chat_completions(StubRequest(other))

    assert len(session_upstream.calls) == 2, (
        "one model's quota observation suppressed the session fallback for a different model"
    )


def test_health_reports_quota_wall(monkeypatch):
    monkeypatch.setattr(server, "confirmed_models", [{"id": "a"}, {"id": "b"}])
    monkeypatch.setattr(server, "models_last_probe_ok", True)
    monkeypatch.setitem(server.metrics, "model_probe_cycles", 1)
    monkeypatch.setitem(server.metrics, "model_probe_refused", [])
    rotator = {"status": "ok", "consecutive_failures": 0}

    assert server._model_health_snapshot(rotator)["status"] == "healthy"

    server._note_quota_exhaustion("a")
    partial = server._model_health_snapshot(rotator)
    assert partial["status"] == "degraded"
    assert partial["models_quota_exhausted"] == ["a"]

    server._note_quota_exhaustion("b")
    assert server._model_health_snapshot(rotator)["status"] == "unhealthy", (
        "every advertised model is quota-walled yet /health did not say unhealthy"
    )


WALL_MODELS = ["glm-5.3-flash-free", "beam-free", "iceman-free"]


@pytest.mark.asyncio
async def test_quota_wall_fast_fails_a_fourth_model(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionUnavailable("no finished assistant turn")

    for model in WALL_MODELS:
        await server.chat_completions(StubRequest(dict(CHAT_BODY, model=model)))
    fourth = await server.chat_completions(StubRequest(dict(CHAT_BODY, model="mimo-v2.6-flash-free")))

    assert fourth.status_code == 503, "once the wall is up, a failing session is a prompt retryable 503"
    assert len(session_upstream.calls) == 3, "the 4th model still paid the session wait once the wall was up"


@pytest.mark.asyncio
async def test_session_success_clears_the_wall(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    server._note_quota_exhaustion("a")
    server._note_quota_exhaustion("b")

    response = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert response.status_code == 200
    assert server._quota_exhausted == {}
    assert not server._quota_wall_active()


def test_health_states_the_quota_wall(monkeypatch):
    monkeypatch.setattr(server, "confirmed_models", [])
    monkeypatch.setitem(server.metrics, "model_probe_cycles", 1)
    rotator = {"status": "ok", "consecutive_failures": 0}
    for model in WALL_MODELS[:2]:
        server._note_quota_exhaustion(model)
    server._note_quota_retry(3600)
    assert server._model_health_snapshot(rotator)["quota_wall"]["active"] is False

    server._note_quota_exhaustion(WALL_MODELS[2])
    snap = server._model_health_snapshot(rotator)

    assert snap["quota_wall"]["active"] is True
    assert isinstance(snap["quota_wall"]["retry_at"], str)
    assert snap["status_reasons"][0].startswith("free-tier quota wall")


def test_probe_skips_session_wait_when_wall_is_up(monkeypatch):
    for model in WALL_MODELS:
        server._note_quota_exhaustion(model)
    monkeypatch.setattr(server, "_probe_via_direct_path", lambda m: (False, server.PROBE_QUOTA_WALLED))

    def forbidden(*a, **k):
        raise AssertionError("session probe ran against a known quota wall")

    monkeypatch.setattr(zen_session, "probe_model", forbidden)

    assert server._probe_uncached("x") == (False, "direct:quota_429")
    assert server._probe_reason_is_inconclusive("direct:quota_429")

@pytest.mark.asyncio
async def test_messages_quota_429_is_served_through_session(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.text = "PONG"

    response = await server.anthropic_messages(StubRequest(dict(CHAT_BODY)))

    assert response.status_code == 200
    assert "PONG" in body_of(response)
    assert ("complete", MODEL) in [(kind, model) for kind, model, _ in session_upstream.calls]


@pytest.mark.asyncio
async def test_responses_quota_429_is_served_through_session(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.text = "PONG"

    response = await server.responses_endpoint(StubRequest(dict(CHAT_BODY)))

    assert response.status_code == 200
    assert "PONG" in body_of(response)
    assert ("complete", MODEL) in [(kind, model) for kind, model, _ in session_upstream.calls]


@pytest.mark.asyncio
async def test_rate_limit_429_is_not_routed_to_session(stub_session, session_upstream, fresh_metrics):
    stub_session._response = rate_limit_429()

    response = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert response.status_code == 429
    assert session_upstream.calls == [], (
        "a plain rate limit is 'too many right now' and must stay a client-visible "
        "backoff; only a quota verdict is a statement about the route"
    )
