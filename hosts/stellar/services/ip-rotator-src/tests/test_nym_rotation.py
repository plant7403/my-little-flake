"""Nym exit rotation: the rotator drives `nym-vpnc`, the proxy asks for it on a session quota wall.

The opencode session path egresses from the host route (the nym exit when the VPN is
up), which WARP rotation never touches. These tests pin the two halves of moving it:
the rotator's guarded reconnect, and the proxy's decision of *when* to ask for one.
"""

import sys
from pathlib import Path
from types import SimpleNamespace

import pytest

SRC_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SRC_DIR))

import rotator  # noqa: E402
import server  # noqa: E402
import zen_session  # noqa: E402
from conftest import StubRequest  # noqa: E402
from test_quota_429_session_fallback import CHAT_BODY, MODEL, quota_429  # noqa: E402


def status_line(exit_ip, state="Connected"):
    return (f"State: {state} wg to 45.91.92.83:51822 [AAA=] → {exit_ip}:51822 [BBB=]\n")


def test_parse_status_reads_state_and_exit():
    assert rotator.parse_nym_status(status_line("185.254.197.160")) == (True, "185.254.197.160")
    assert rotator.parse_nym_status("State: Disconnecting to reconnect\n") == (False, None)
    assert rotator.parse_nym_status("State: Connected wg to 1.2.3.4:1 [a] → [2001:db8::1]:51822 [b]") == (True, "2001:db8::1")


class FakeNym:
    """Stands in for `nym-vpnc`: `reconnect` flips the exit after a 'Disconnecting' poll."""

    def __init__(self, old, new, reconnect_rc=0):
        self.old, self.new, self.reconnect_rc = old, new, reconnect_rc
        self.exit, self.reconnected, self.polls_after = old, False, 0
        self.commands = []

    def run(self, cmd, **_kw):
        verb = cmd[1]
        self.commands.append(verb)
        if verb == "reconnect":
            self.reconnected = True
            return SimpleNamespace(returncode=self.reconnect_rc, stdout="", stderr="boom" if self.reconnect_rc else "")
        if self.reconnected:
            self.polls_after += 1
            if self.polls_after == 1:
                return SimpleNamespace(returncode=0, stdout="State: Disconnecting to reconnect\n", stderr="")
            self.exit = self.new
        return SimpleNamespace(returncode=0, stdout=status_line(self.exit), stderr="")


@pytest.fixture
def nym(monkeypatch):
    def install(fake):
        monkeypatch.setattr(rotator.subprocess, "run", fake.run)
        monkeypatch.setattr(rotator.time, "sleep", lambda _s: None)
        monkeypatch.setattr(rotator, "count_active_flow_leases", lambda: 0)
        monkeypatch.setattr(rotator, "_nym_last_attempt", None)
        monkeypatch.setattr(rotator, "_nym_exit", None)
        monkeypatch.setattr(rotator, "_nym_rotations", 0)
        return fake
    return install


def test_rotate_nym_moves_exit_and_records_it(nym):
    fake = nym(FakeNym("185.254.197.160", "129.232.192.170"))

    assert rotator.rotate_nym("test") is True
    assert rotator._nym_exit == "129.232.192.170"
    assert rotator._nym_rotations == 1
    assert "reconnect" in fake.commands


def test_rotate_nym_is_rate_limited(nym, monkeypatch):
    nym(FakeNym("185.254.197.160", "129.232.192.170"))
    assert rotator.rotate_nym("first") is True

    fake = FakeNym("129.232.192.170", "10.9.8.7")
    monkeypatch.setattr(rotator.subprocess, "run", fake.run)
    assert rotator.rotate_nym("second") is False
    assert "reconnect" not in fake.commands, "a reconnect interrupts the whole host; the limit must hold"


def test_rotate_nym_refuses_when_vpn_is_off(nym, monkeypatch):
    nym(FakeNym("185.254.197.160", "129.232.192.170"))
    monkeypatch.setattr(
        rotator.subprocess, "run",
        lambda cmd, **_k: SimpleNamespace(returncode=0, stdout="State: Disconnected\n", stderr=""),
    )

    assert rotator.rotate_nym("test") is False
    assert "not connected" in rotator._nym_last_error


def test_rotate_nym_same_network_is_a_failure(nym):
    nym(FakeNym("185.254.197.160", "185.254.197.99"))  # same /24

    assert rotator.rotate_nym("test") is False
    assert rotator._nym_rotations == 0


def test_rotate_nym_defers_to_active_streams(nym, monkeypatch):
    fake = nym(FakeNym("185.254.197.160", "129.232.192.170"))
    monkeypatch.setattr(rotator, "count_active_flow_leases", lambda: 2)

    assert rotator.rotate_nym("test") is False
    assert fake.commands == []
    assert rotator.rotate_nym("test", force=True) is True


# --- proxy side: when does a session quota wall ask for a new exit? -----------------


@pytest.fixture
def proxy_nym(monkeypatch):
    calls = []
    monkeypatch.setattr(server, "NYM_ROTATE_ON_QUOTA", True)
    monkeypatch.setattr(server, "_session_quota_fault_at", None)
    monkeypatch.setattr(server, "NYM_HEAL_MAX_ROTATIONS", 1)
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: calls.append(reason) or True)
    return calls


QUOTA_FAULT = zen_session.SessionUnavailable("Free usage limit reached: usage limit")


@pytest.mark.asyncio
async def test_session_quota_fault_rotates_exit_and_retries_session(stub_session, session_upstream, fresh_metrics, proxy_nym):
    stub_session._response = quota_429()
    attempts = []

    original = session_upstream.complete

    def complete(model, prompt, timeout=None, system=None):
        attempts.append(1)
        # First call: the old exit is walled. After the rotation the new exit has quota.
        # 1: the request's own session call; 2-3: both canaries on the same exit; then a fresh exit works
        session_upstream.raises = QUOTA_FAULT if len(attempts) <= 3 else None
        return original(model, prompt, timeout, system)

    zen_session.complete = complete  # restored by the session_upstream fixture

    response = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert len(proxy_nym) == 1, "a session quota fault must ask for exactly one new exit"
    assert response.status_code == 200, "the retry on the new exit was not served"


@pytest.mark.asyncio
async def test_non_quota_session_failure_never_rotates(stub_session, session_upstream, fresh_metrics, proxy_nym):
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionUnavailable("connection refused")

    response = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert response.status_code == 429
    assert proxy_nym == [], "a non-quota failure must not churn the host's VPN"


@pytest.mark.asyncio
async def test_rotation_is_off_unless_enabled(stub_session, session_upstream, fresh_metrics, proxy_nym, monkeypatch):
    monkeypatch.setattr(server, "NYM_ROTATE_ON_QUOTA", False)
    stub_session._response = quota_429()
    session_upstream.raises = QUOTA_FAULT

    await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert proxy_nym == []


@pytest.mark.asyncio
async def test_session_timeout_is_treated_as_a_spent_exit(stub_session, session_upstream, fresh_metrics, proxy_nym):
    """A walled exit makes the session hang to its budget instead of erroring."""
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionTimeout("session backend did not answer in time")

    await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert len(proxy_nym) == 1, "a session that hung to its budget did not ask for a new exit"


def test_heal_replaces_an_exit_that_is_also_spent(monkeypatch):
    """A fresh exit is not a working exit: it must be verified, and replaced if dead."""
    # two canaries on the current exit fail, first fresh exit fails, second works
    timeout = zen_session.SessionTimeout("t")
    rotations, answers = [], iter([timeout, timeout, timeout, None])
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: rotations.append(reason) or True)

    def complete(model, prompt, timeout=None, system=None):
        outcome = next(answers)
        if outcome is not None:
            raise outcome
        return "ok"

    monkeypatch.setattr(zen_session, "complete", complete)

    assert server._heal_session_exit_blocking("m") is True
    assert len(rotations) == 2, "the dead second exit was not replaced"


def test_heal_does_not_rotate_when_the_current_exit_still_answers(monkeypatch):
    """A timeout caused by someone else's reconnect must not start another reconnect."""
    rotations = []
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: rotations.append(reason) or True)
    monkeypatch.setattr(zen_session, "complete", lambda *a, **k: "ok")

    assert server._heal_session_exit_blocking("m") is True
    assert rotations == [], "a healthy exit was rotated away, dropping every connection"


def test_heal_gives_up_after_its_budget(monkeypatch):
    monkeypatch.setattr(server, "NYM_HEAL_MAX_ROTATIONS", 3)
    rotations = []
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: rotations.append(reason) or True)
    monkeypatch.setattr(zen_session, "complete", lambda *a, **k: (_ for _ in ()).throw(zen_session.SessionTimeout("t")))

    assert server._heal_session_exit_blocking("m") is False
    assert len(rotations) == 3


def test_scheduled_warp_rotation_is_skipped_while_nym_is_connected(monkeypatch):
    monkeypatch.setattr(rotator, "_nym_status", lambda: (True, "1.2.3.4"))
    called = []
    monkeypatch.setattr(rotator, "rotate_warp", lambda *a, **k: called.append(1) or True)
    monkeypatch.setattr(rotator, "count_active_flow_leases", lambda: 0)
    stop = rotator.threading.Event()
    ticks = iter([False, True])
    monkeypatch.setattr(stop, "wait", lambda _i: next(ticks))

    rotator.periodic_rotation_loop(1, stop)

    assert called == [], "WARP was rotated under nym, holding the lock for minutes"


def test_one_flaky_canary_does_not_rotate(monkeypatch):
    rotations, answers = [], iter([zen_session.SessionTimeout("t"), None])
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: rotations.append(reason) or True)

    def complete(*_a, **_k):
        outcome = next(answers)
        if outcome is not None:
            raise outcome
        return "ok"

    monkeypatch.setattr(zen_session, "complete", complete)

    assert server._heal_session_exit_blocking("m") is True
    assert rotations == [], "one hung call on a healthy exit cost a reconnect"


def test_no_new_rotation_round_inside_the_cooldown(monkeypatch):
    rotations = []
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: rotations.append(reason) or True)
    monkeypatch.setattr(zen_session, "complete", lambda *a, **k: (_ for _ in ()).throw(zen_session.SessionTimeout("t")))
    monkeypatch.setattr(server, "_heal_last_success", server.time.monotonic())

    assert server._heal_session_exit_blocking("m") is False
    assert rotations == [], "rotated again inside the post-heal cooldown"
