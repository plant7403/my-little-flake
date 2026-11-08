"""Dual-family egress booking in ``rotator``.

WARP's IPv4 pool is tiny and frozen for hours while every fresh registration
gets a new IPv6 /64. Judging rotations on IPv4 alone booked real moves as
failures and left /health degraded.
"""
import os
import sys
from contextlib import ExitStack
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.environ.setdefault("METRICS_DB_PATH", "/tmp/proxytest/metrics.db")

import pytest  # noqa: E402

import rotator  # noqa: E402

OLD_V6 = "2a09:bac1:23c0:30::566:54"


@pytest.fixture(autouse=True)
def _clean_state():
    rotator._current_ip = "104.28.192.78"
    rotator._current_v6 = OLD_V6
    rotator._consecutive_rotation_failures = 0
    yield


def _book(new_ip, new_v6):
    with patch("rotator.get_ip_location", return_value={}):
        return rotator.record_successful_rotation(
            new_ip, "104.28.192.78", "t", "test", new_v6=new_v6, old_v6=OLD_V6,
        )


def test_ipv6_prefix_move_books_a_rotation_when_ipv4_is_frozen():
    assert _book("104.28.192.78", "2a09:bac5:310e:3632::566:46") is True
    assert rotator._current_v6 == "2a09:bac5:310e:3632::566:46"
    # IPv4 identity must not be overwritten by the unchanged address.
    assert rotator._current_ip == "104.28.192.78"


def test_same_ipv6_slash64_does_not_count_as_a_move():
    # Different host bits, same /64: the same egress network.
    assert _book("104.28.192.78", "2a09:bac1:23c0:30::dead:beef") is False


def test_rotate_warp_succeeds_when_only_ipv6_moved():
    with ExitStack() as stack:
        stack.enter_context(patch("rotator._warp_daemon_reachable", return_value=True))
        stack.enter_context(patch("rotator._run_warp_cli"))
        stack.enter_context(patch("rotator._wait_for_warp_connected", return_value=True))
        stack.enter_context(patch("rotator.time.sleep"))
        stack.enter_context(patch("rotator.get_ip_location", return_value={}))
        stack.enter_context(
            patch("rotator._wait_for_egress", return_value=(None, "2a09:bac5:1::1"))
        )
        assert rotator.rotate_warp("t", force=True) is True
    assert rotator._consecutive_rotation_failures == 0
    assert rotator._current_v6 == "2a09:bac5:1::1"
