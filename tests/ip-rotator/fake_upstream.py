#!/usr/bin/env python3
"""Scriptable stand-in for both upstreams the ip-rotator fork talks to.

The fork has exactly two upstreams, and in production both are remote and
unreproducible: Zen (`opencode.ai/zen/v1`) and a local `opencode serve`
session backend. This serves BOTH roles from one port so a test can drive the
real proxy end to end with no network, no WARP and no quota burn.

Routing (one port, two roles):

    <base>/zen/v1/models              -> the Zen catalog
    <base>/zen/v1/chat/completions    -> Zen generation
    /provider                         -> opencode's provider registry
    /session, /session/{id}, ...      -> opencode's session backend

Point the proxy at it with:

    OPENCODE_ZEN_TARGET_BASE=http://127.0.0.1:<port>/zen/v1
    OPENCODE_SESSION_BASE=http://127.0.0.1:<port>

Behaviour is a per-model table loaded from the JSON file named by
``FAKE_UPSTREAM_CONFIG`` (see ``tests/ip-rotator/README.md``). The point of
the table is that every status the proxy has to tell apart gets its own row, so
"which verdict did each status produce" is a fact the test can assert instead
of guess.
"""

import json
import os
import sys
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CONFIG_PATH = os.environ.get("FAKE_UPSTREAM_CONFIG", "")
# Set by the test to simulate a shared-link outage: every generation fails at
# the transport layer, exactly like curl (7) when the WARP SOCKS5 is down.
LINK_DOWN = {"on": False}

with open(CONFIG_PATH) as fh:
    CONFIG = json.load(fh)

CATALOG = CONFIG.get("catalog", {})
PROVIDER_MODELS = CONFIG.get("provider_models", {})
SESSION_MODELS = CONFIG.get("session_models", {})
# Separate defaults because the safe default differs per role: an id nobody
# scripted must look UNKNOWN, not working. Sharing one default would let an
# unlisted model come back 200 and get advertised.
DEFAULT_ZEN = CONFIG.get("default_zen", "unknown")
DEFAULT_SESSION = CONFIG.get("default_session", "session_model_error")

SESSIONS: dict = {}
SESSIONS_LOCK = threading.Lock()


def _behaviour(model_id: str, kind: str) -> str:
    if kind == "zen":
        return CATALOG.get(model_id, DEFAULT_ZEN)
    return SESSION_MODELS.get(model_id, DEFAULT_SESSION)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_args):  # keep the VM journal readable
        pass

    # ---------------------------------------------------------------- helpers
    def _send_json(self, code: int, payload, extra_headers=None):
        body = json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(body)))
        for key, value in (extra_headers or {}).items():
            self.send_header(key, value)
        self.end_headers()
        self.wfile.write(body)

    def _send_sse(self, chunks):
        self.send_response(200)
        self.send_header("content-type", "text/event-stream")
        self.send_header("cache-control", "no-cache")
        self.send_header("connection", "close")
        self.end_headers()
        for text in chunks:
            frame = {"choices": [{"index": 0, "delta": {"content": text}}]}
            self.wfile.write(b"data: " + json.dumps(frame).encode() + b"\n\n")
            self.wfile.flush()
        self.wfile.write(b"data: [DONE]\n\n")
        self.wfile.flush()

    def _free_tier_403(self):
        self._send_json(403, {
            "type": "error",
            "error": {
                "type": "FreeTierError",
                "message": (
                    "OpenCode's free tier can only be used from within OpenCode. "
                    "Download it at https://opencode.ai and keep building."
                ),
            },
        })

    def _body(self):
        length = int(self.headers.get("content-length") or 0)
        if not length:
            return {}
        try:
            return json.loads(self.rfile.read(length))
        except ValueError:
            return {}

    # ------------------------------------------------------------ zen surface
    def do_GET(self):
        if self.path.endswith("/models"):
            ids = sorted(CATALOG)
            self._send_json(200, {
                "object": "list",
                "data": [{"id": i, "object": "model", "owned_by": "opencode"} for i in ids],
            })
            return
        if self.path.rstrip("/") == "/provider":
            # `connected` is load-bearing in the proxy: an id served only by a
            # provider absent from `connected` is treated as unroutable.
            connected = CONFIG.get("connected", ["opencode"])
            self._send_json(200, {
                "connected": connected,
                "default": connected[0] if connected else None,
                "all": [
                    {"id": pid, "models": models}
                    for pid, models in PROVIDER_MODELS.items()
                ],
            })
            return
        if "/session/" in self.path:
            self._serve_session_get()
            return
        self._send_json(404, {"error": "not found"})

    def _serve_session_get(self):
        rest = self.path.split("/session/", 1)[1]
        session_id = rest.split("/")[0]
        with SESSIONS_LOCK:
            known = session_id in SESSIONS
        if not known:
            self._send_json(404, {"error": "session not found"})
            return
        if rest.endswith("/message"):
            with SESSIONS_LOCK:
                stored = list(SESSIONS[session_id].get("messages", []))
            self._send_json(200, stored)
            return
        self._send_json(200, {"id": session_id})

    def do_DELETE(self):
        if "/session/" in self.path:
            session_id = self.path.split("/session/", 1)[1].split("/")[0]
            with SESSIONS_LOCK:
                SESSIONS.pop(session_id, None)
            self.send_response(204)
            self.send_header("content-length", "0")
            self.end_headers()
            return
        self._send_json(404, {"error": "not found"})

    # --------------------------------------------------------------- posting
    def do_POST(self):
        body = self._body()
        if self.path == "/_control/link_down":
            LINK_DOWN["on"] = bool(body.get("on"))
            self._send_json(200, {"link_down": LINK_DOWN["on"]})
            return
        if self.path.rstrip("/").endswith("/chat/completions"):
            self._serve_zen_completion(body)
            return
        if self.path.rstrip("/") == "/session":
            session_id = "ses_fake" + uuid.uuid4().hex[:12]
            with SESSIONS_LOCK:
                SESSIONS[session_id] = {"messages": []}
            self._send_json(200, {"id": session_id})
            return
        if "/session/" in self.path and self.path.rstrip("/").endswith("/message"):
            self._serve_session_turn(body)
            return
        self._send_json(404, {"error": "not found"})

    def _serve_zen_completion(self, body):
        if LINK_DOWN["on"]:
            # The shared-link failure the proxy must not mistake for N dead
            # models. Dropping the connection is what curl reports as (7).
            self.close_connection = True
            try:
                self.connection.close()
            except OSError:
                pass
            return

        model_id = body.get("model", "")
        behaviour = _behaviour(model_id, "zen")

        if behaviour == "ok":
            payload = {
                "id": "chatcmpl_fake",
                "object": "chat.completion",
                "created": 1700000000,
                "model": model_id,
                "choices": [{"index": 0, "message": {"role": "assistant", "content": "PONG"},
                             "finish_reason": "stop"}],
                "usage": {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2},
            }
            if body.get("stream"):
                self._send_sse(["PONG"])
            else:
                self._send_json(200, payload)
            return
        if behaviour == "ok_slow":
            time.sleep(CONFIG.get("slow_seconds", 95))
            self._send_json(200, {"choices": [{"message": {"content": "PONG"}}]})
            return
        if behaviour == "free_tier_403":
            self._free_tier_403()
            return
        if behaviour == "gone_410":
            self._send_json(410, {"error": {"type": "upstream_error", "code": 410}})
            return
        if behaviour == "quota_429":
            self._send_json(429, {"error": {"type": "FreeUsageLimitError",
                                            "message": "free usage exceeded"}},
                            extra_headers={"retry-after": "120"})
            return
        if behaviour == "server_500":
            self._send_json(500, {"error": {"type": "upstream_error", "code": 500}})
            return
        self._send_json(404, {"error": {"type": "ProviderModelNotFoundError",
                                         "message": f"unknown model {model_id}"}})

    def _serve_session_turn(self, body):
        rest = self.path.split("/session/", 1)[1]
        session_id = rest.split("/")[0]
        with SESSIONS_LOCK:
            if session_id not in SESSIONS:
                self._send_json(404, {"error": "session not found"})
                return

        message_id = body.get("messageID", "")
        model_id = (body.get("model") or {}).get("modelID", "")
        behaviour = _behaviour(model_id, "session")

        if behaviour == "session_unavailable":
            self._send_json(503, {"error": "session backend down"})
            return
        if behaviour == "session_model_error":
            # The turn FINISHED and the model itself answered no. This must
            # grade as a refusal about the model, not as a link fault.
            self._send_json(200, {"info": {"role": "assistant", "parentID": message_id,
                                           "error": {"name": "ProviderModelNotFoundError"}},
                                  "parts": []})
            return
        if behaviour == "session_unanswered":
            # Accepted, never answered: the proxy must not read this as a dead
            # model, and must not leave the turn running.
            time.sleep(CONFIG.get("unanswered_seconds", 3600))
            self._send_json(200, {"info": {"role": "assistant", "parentID": message_id},
                                  "parts": []})
            return

        text = "PONG"
        # `finish` and `modelID` are both load-bearing. zen_session verifies
        # the agent loop's exit condition (`finish` must be terminal) AND
        # re-checks which model actually answered (`modelID`), grading a
        # missing or mismatched one as reply_model_unverifiable /
        # reply_model_mismatch. Omitting either makes a scripted-good model
        # look broken, which would make the whole harness lie.
        envelope = {
            "info": {"id": "msg_asst" + uuid.uuid4().hex[:12],
                     "role": "assistant", "parentID": message_id, "modelID": model_id,
                     "finish": "stop",
                     "time": {"created": 1700000000, "completed": 1700000001}},
            "parts": [{"type": "text", "text": text}],
        }
        with SESSIONS_LOCK:
            SESSIONS[session_id].setdefault("messages", []).append(envelope)
        self._send_json(200, envelope)


def main():
    port = int(os.environ.get("FAKE_UPSTREAM_PORT", "8099"))
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    server.daemon_threads = True
    print(f"fake upstream on 127.0.0.1:{port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
