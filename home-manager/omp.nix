# omp (oh-my-pi, can1357 fork of pi) declarative wiring.
#
# Upstream flake provides programs.omp (homeManagerModules.default):
#   programs.omp.settings -> ~/.omp/agent/config.yml (writable copy, not symlink)
# Custom providers live in ~/.omp/agent/models.yml (NOT covered by the module),
# so models.yml ships as a home.file here — same split as pi.nix (settings.json
# managed, auth.json user state).
#
# Provider mirrors home-manager/pi.nix extra-providers.ts: loopback proxy
# over anthropic-messages, key resolved from $MY_API_KEY (exports it at
# runtime; models.yml apiKey uses env-name-or-literal semantics so the
# literal "MY_API_KEY" reads the env first). 6 ids are the working set
# (big-pickle first, nemotron-3.5 excluded: 500s via proxy; jev-1.13-free
# excluded: Decisions-API only chat-unusable) — mirrors pi.nix + opencode.nix.
{ pkgs, inputs, ... }:
{
  imports = [ inputs.omp.homeManagerModules.default ];

  programs.omp = {
    enable = true;
    settings = {
      modelRoles = {
        # Was "my-opencode/big-pickle" -- a local opencode instance on :8080 that
        # nothing binds (curl 000 in ~10ms, no listener). So the DEFAULT role
        # pointed at a dead endpoint: any session or subagent spawn that did not
        # pass an explicit --model failed instantly. Repointed at the only
        # provider with a verified-200 model today. See the local-proxy block
        # for the measured matrix and bd my-little-flake-6goz.
        default = "local-proxy/space-bunny-free";
      };
      enabledModels = [
        "my-opencode/*"
        "local-proxy/*"
      ];
      startup.quiet = true;
    };
  };

  # Custom provider (see header). apiKey is env-var-name-or-literal, resolved
  # at request time -- but MY_API_KEY is NOT set on stellar, so the old
  # `apiKey: MY_API_KEY` resolved to nothing.
  #
  # my-opencode was a local opencode instance on :8080. Nothing binds that port
  # any more, so every request died instantly (000). Repointed at the local
  # ip-rotator proxy, the same fix opencode.nix applied to its rotator-vm. The
  # provider NAME is kept because configs and scripts select it by name. The
  # proxy takes no auth, hence the dummy key rather than the unset MY_API_KEY.
  # big-pickle IS routed by the proxy (429 right now -- rate limited, but
  # reachable; it was 000/dead at :8080).
  home.file.".omp/agent/models.yml".text = ''
    providers:
      # my-opencode: same stellar-local ip-rotator proxy, OPENAI wire format.
      # Repointed 2026-10-03. It was `api: anthropic-messages`, and that route
      # returns 401 for every model -- the proxy forwards the CLIENT's api key
      # upstream instead of the rotator's own credential:
      #   POST /v1/messages + big-pickle -> 401 AuthError "Invalid API key"
      #   proxy log: "Upstream HTTP 401 for model 'big-pickle' on
      #                anthropic_messages using the client's original key"
      # The same model on the openai route returns 200 with real streamed
      # content, so the MODEL was never the problem, the ROUTE was. Verified
      # streaming on the openai route, SSE deltas parsed:
      #   big-pickle                      200 STREAMS-OK 'OK'
      #   ling-3.0-flash-fin-free         200 STREAMS-OK 'OK'
      # This stranded pid 5679 (omp --resume on pts/4), pinned to
      # my-opencode/big-pickle, sitting at an empty prompt for 23.5h with 0
      # assistant turns -- it could not do any work in its configured state.
      # See bd my-little-flake-65er. Root cause of the 401 is separate and
      # belongs to the ip-rotator lane: bd my-little-flake-erh5 (a 401 does
      # not rotate egress, so every retry fails identically).
      my-opencode:
        baseUrl: http://127.0.0.1:8000/v1
        api: openai-completions
        apiKey: rotator-local-dummy
        models:
          - id: big-pickle
            name: big-pickle
            reasoning: true
            input: [text, image]
            contextWindow: 200000
            maxTokens: 4096
          - id: ling-3.0-flash-fin-free
            name: ling-3.0-flash-fin-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.5-free
            name: mimo-v2.5-free
            reasoning: true
            input: [text, image]
            contextWindow: 200000
            maxTokens: 4096
          - id: muse-spark-1.2-contributor-free
            name: muse-spark-1.2-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: muse-spark-1.3-contributor-free
            name: muse-spark-1.3-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
      # rotator-vm: was the dual-VM proxy (VM A :18023, VM B :18024) reached over
      # an ssh -L tunnel ("host ssh -L 18024 -p 2224"). Those tunnels are dead --
      # opencode.nix has said so since 2026-09-29 -- so nothing listens on
      # either port and every rotator-vm request died instantly (curl 000 in
      # ~5ms on both).
      #
      # Repointed at the stellar-local ip-rotator proxy, matching the fix
      # opencode.nix already applied to the same dead tunnel. The provider NAME
      # is kept because `hermes --provider rotator-vm` depends on it; only the
      # endpoint moves.
      #
      # The "(anthropic compat, server.py:1454, verified 200)" claim below was
      # recorded 2026-10-02 and has since DECAYED. Re-measured 2026-10-03
      # 02:45: /v1/messages -> 401 for every model tried (mimo-v2.5-free,
      # big-pickle). The endpoint still exists and still answers; what fails is
      # the credential, because that path forwards the client's key upstream.
      # So this provider is currently BROKEN, exactly as my-opencode was.
      #
      # NOT repointed to the openai route the way my-opencode was, because
      # `hermes --provider rotator-vm` is an external consumer whose expected
      # wire format I cannot verify from here, and guessing wrong would break a
      # working-by-name integration. Recorded rather than changed:
      #   bd my-little-flake-65er.
      # Also note its 4 models are now a strict subset of my-opencode's
      # (mimo-v2.5-free, muse-spark-1.2/1.3-contributor-free,
      # ling-3.0-flash-fin-free), over the same baseUrl -- so it currently adds
      # duplicate ids and no unique capability, which is the same shadowing
      # hazard that got builder-proxy deleted. Collapse it once hermes is
      # checked.
      #
      # The local proxy takes no auth, hence the dummy key -- MY_API_KEY is an
      # env var that is not set on stellar.
      rotator-vm:
        baseUrl: http://127.0.0.1:8000/v1
        api: anthropic-messages
        apiKey: rotator-local-dummy
        models:
          - id: mimo-v2.5-free
            name: mimo-v2.5-free
            reasoning: true
            input: [text, image]
            contextWindow: 200000
            maxTokens: 4096
          - id: muse-spark-1.3-contributor-free
            name: muse-spark-1.3-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: muse-spark-1.2-contributor-free
            name: muse-spark-1.2-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: ling-3.0-flash-fin-free
            name: ling-3.0-flash-fin-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
      # builder-proxy was removed 2026-10-02. It pointed at the remote nix
      # builder c2r19s1 (100.64.0.18:8000 over Tailscale) and declared a model
      # list byte-identical to local-proxy below. That combination was a trap:
      #
      #  - `omp --model space-bunny-free` fuzzy-matches across providers, and
      #    with duplicate ids it could resolve to builder-proxy. An unqualified
      #    model name was not safe to use.
      #  - When c2r19s1 is offline the failure is SILENT. Packets are dropped,
      #    so the TCP connect hangs in SYN-SENT indefinitely: no HTTP status, no
      #    errorMessage in the session jsonl, no retry counter, no timeout. The
      #    agent just displays "Working..." forever while burning CPU. Observed
      #    7+ minutes on a one-line prompt.
      #  - c2r19s1 has been offline ~17h, and its models duplicate local ones,
      #    so it bought no redundancy while guaranteeing a hang.
      #
      # Restore only when the host is actually reachable, and namespace the ids
      # (e.g. builder-space-bunny-free) so they can never shadow local-proxy:
      #   git log -p -- home-manager/omp.nix | grep -n 'builder-proxy'
      # See bd my-little-flake-4c8b.

      # local-proxy: stellar-native ip-rotator pair (ip-rotator-proxy.nix,
      # 127.0.0.1:8000, same fork as the builder).
      #
      # Advertise ONLY ids that work on the STREAMING path, because omp always
      # streams. Measured 2026-10-02 with curl -m 45 stream:true against
      # 127.0.0.1:8000, for all 11 previously-listed ids:
      #
      #   space-bunny-free                   200   8.9s
      #   muse-spark-1.2-contributor-free    429   0.9s
      #   ling-3.0-flash-fin-free            429   0.7s
      #   deepseek-v4-flash-free             429   3.4s
      #   mimo-v2.6-flash-free               429   4.6s
      #   mimo-v2.5-free                     429
      #   muse-spark-1.3-contributor-free    429
      #   longcat-2.5-preview-free           403
      #   nemotron-3-ultra-free              403
      #   nemotron-3.5-lightning-free        403
      #   jev-1.13-free                      000 / 503
      #
      # A previous version of this comment claimed the proxy "re-serves Zen
      # free-tier refusals through a local opencode session (zen_session.py)",
      # so all 11 ids could be listed again. That is FALSE for streaming --
      # re-tested after the builder-proxy removal, longcat-2.5-preview-free
      # with stream:true still returns 403. The fallback does not cover the
      # streaming route, which is the only route omp uses. That false premise
      # is what left 9 of 11 advertised ids unusable.
      #
      # Removed here, because each fails PERSISTENTLY and silently:
      #   longcat-2.5-preview-free, nemotron-3-ultra-free,
      #   nemotron-3.5-lightning-free  -> 403, a policy refusal that will not
      #     clear on its own. A session landing on one shows an opaque 403 and
      #     sits at the prompt looking dead.
      #   jev-1.13-free -> upstream 500s. The proxy retries 3x with backoff
      #     (2.0s -> 2.8s -> 5.2s), so one request spans ~30s and the CLIENT
      #     times out before the proxy's 503 lands. Worst case of the three:
      #     it does not even fail visibly.
      #
      # The 429 ids are KEPT deliberately. Rate limits are transient, they
      # fail fast (0.6-4.6s) and loudly, and they are the only real fallback
      # for the fleet when space-bunny-free saturates. A fast visible error is
      # strictly better than a 30s silent hang.
      #
      # CONSEQUENCE, stated plainly: as of this edit exactly ONE of the eleven
      # ids (space-bunny-free) actually completes a streaming turn. The six
      # 429 ids are down to rate-limit rather than policy, so this list is a
      # genuine fallback tier -- but the fleet has no working primary beyond
      # space-bunny-free. Re-measure before re-adding anything:
      #   for m in <id>; do curl -s -o /dev/null -w "$m %{http_code}\n" -m 45 \
      #     -X POST http://127.0.0.1:8000/v1/chat/completions \
      #     -H 'Content-Type: application/json' \
      #     -d "{\"model\":\"$m\",\"stream\":true,\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}],\"max_tokens\":5}"; done
      #
      # See bd my-little-flake-6goz.
      local-proxy:
        baseUrl: http://127.0.0.1:8000/v1
        api: openai-completions
        auth: none
        models:
          - id: space-bunny-free
            name: space-bunny-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: deepseek-v4-flash-free
            name: deepseek-v4-flash-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: ling-3.0-flash-fin-free
            name: ling-3.0-flash-fin-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.5-free
            name: mimo-v2.5-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.6-flash-free
            name: mimo-v2.6-flash-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: muse-spark-1.2-contributor-free
            name: muse-spark-1.2-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: muse-spark-1.3-contributor-free
            name: muse-spark-1.3-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          # Re-measured 2026-10-03 02:30 with the recipe above (stream:true,
          # -m 60, SSE deltas parsed rather than just the HTTP code): the three
          # ids removed above as "403, a policy refusal that will not clear on
          # its own" now all stream real content, 200, no error in the stream:
          #   longcat-2.5-preview-free     200  STREAMS-OK  "Hey. What do you need?"
          #   nemotron-3-ultra-free        200  STREAMS-OK  "Hey. What do you need?"
          #   nemotron-3.5-lightning-free  200  STREAMS-OK  "OK"
          # The 2026-10-02 403s were transient policy refusals that have since
          # cleared, so the removal reason no longer holds. Re-added to give the
          # fleet a fallback tier that is not merely rate-limited: as of this
          # edit FOUR ids complete a streaming turn instead of one.
          - id: longcat-2.5-preview-free
            name: longcat-2.5-preview-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: nemotron-3-ultra-free
            name: nemotron-3-ultra-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: nemotron-3.5-lightning-free
            name: nemotron-3.5-lightning-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
  '';

  # omp agent state (~/.omp sessions, config.yml rewrites, agent.db)
  # persists via home-manager/persist.nix aggregator (same pattern as .pi),
  # not here — keeps the single-home persist convention.
}
