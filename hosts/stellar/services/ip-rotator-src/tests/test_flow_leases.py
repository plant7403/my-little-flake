"""Flow lease accounting tests — what the rotation gate actually depends on.

The gate in ``rotator.rotate_warp`` is binary: it defers when
``count_active_flow_leases()`` is non-zero and has no capacity ceiling, so
every case here is about *whether* leases are live and counted correctly,
not about how many one session may hold.

If a per-session capacity model (``MAX_FLOW_LEASES``, distinct ``flow_key``
counting) is ever added, this file is where its budget test belongs; the
concurrency case below is what such a change would have to update.
"""

import sys
import time
from contextlib import ExitStack, contextmanager
from pathlib import Path
from unittest.mock import patch

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import rotator  # noqa: E402
import server  # noqa: E402


@contextmanager
def _rotation_with_warp_faked(new_ip):
    """Fake every WARP interaction ``rotate_warp`` makes past the lease gate.

    The gate is the only thing under test, so the rotation itself is faked:
    no CLI, no tunnel, no egress probe, no history write.
    """
    with ExitStack() as stack:
        stack.enter_context(patch("rotator._warp_daemon_reachable", return_value=True))
        stack.enter_context(patch("rotator._run_warp_cli"))
        stack.enter_context(patch("rotator._wait_for_warp_connected", return_value=True))
        stack.enter_context(patch("rotator._wait_for_egress", return_value=(new_ip, None)))
        stack.enter_context(patch("rotator.get_public_ip", return_value=new_ip))
        stack.enter_context(patch("rotator.is_distinct_network", return_value=True))
        stack.enter_context(patch("rotator.record_successful_rotation", return_value=True))
        yield


class TestFlowLeaseAccounting:
    def test_lease_is_counted_and_released(self):
        """A live lease counts; releasing it returns the count to zero."""
        lease_id = server.acquire_flow_lease()
        assert rotator.count_active_flow_leases() == 1
        assert rotator.has_active_flow_leases() is True

        server.release_flow_lease(lease_id)
        assert rotator.count_active_flow_leases() == 0
        assert rotator.has_active_flow_leases() is False

        # Releasing twice must not raise or resurrect the row.
        server.release_flow_lease(lease_id)
        assert rotator.count_active_flow_leases() == 0

    def test_concurrent_requests_each_hold_a_lease(self):
        """One session's N in-flight requests hold N leases.

        Pinned deliberately: the gate defers on *any* lease, so per-request
        and per-session accounting defer rotation identically today. A
        per-session capacity cap would change this number deliberately.
        """
        lease_ids = [server.acquire_flow_lease() for _ in range(8)]
        try:
            assert rotator.count_active_flow_leases() == 8
            assert rotator.has_active_flow_leases() is True
        finally:
            for lease_id in lease_ids:
                server.release_flow_lease(lease_id)
        assert rotator.count_active_flow_leases() == 0

    def test_rotation_deferred_while_any_stream_live(self):
        """A non-forced rotation is deferred while a stream holds a lease."""
        lease_id = server.acquire_flow_lease()
        try:
            assert rotator.has_active_flow_leases() is True
            with _rotation_with_warp_faked("1.2.3.4"):
                assert rotator.rotate_warp("test-rotation") is False
        finally:
            server.release_flow_lease(lease_id)

    def test_gate_can_open_when_all_streams_finished(self):
        """With no live lease the same rotation proceeds past the gate."""
        lease_id = server.acquire_flow_lease()
        server.release_flow_lease(lease_id)
        assert rotator.has_active_flow_leases() is False

        with _rotation_with_warp_faked("5.6.7.8"):
            assert rotator.rotate_warp("scheduled-rotation") is True

    def test_lease_ttl_expiry_self_heals(self):
        """An expired lease is swept and stops blocking the gate."""
        original_ttl = server.FLOW_LEASE_TTL_SECONDS
        server.FLOW_LEASE_TTL_SECONDS = 1
        try:
            server.acquire_flow_lease()
            assert rotator.count_active_flow_leases() == 1
            time.sleep(1.2)
            # count_active_flow_leases() sweeps expired rows before counting.
            assert rotator.count_active_flow_leases() == 0
            assert rotator.has_active_flow_leases() is False
        finally:
            server.FLOW_LEASE_TTL_SECONDS = original_ttl


if __name__ == "__main__":
    pytest.main([__file__, "-v"])
