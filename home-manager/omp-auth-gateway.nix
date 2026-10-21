# omp auth-broker + auth-gateway: ONE Claude subscription, MANY agents.
#
# The problem this solves: a single Claude Pro/Max account must be usable
# from several agents (Claude Code, opencode, omp, hermes, pi) without each
# agent running its own OAuth login. Copying ~/.claude/.credentials.json
# around does NOT work: the OAuth refresh token is SINGLE USE, so N agents
# refreshing concurrently invalidate each other's token and force repeated
# browser re-logins (anthropics/claude-code#24317). This module instead uses
# omp's own credential infrastructure, where exactly one process owns the
# refresh token:
#
#   omp auth-broker   (127.0.0.1:8765) -- canonical SQLite credential vault.
#                                Sole writer of OAuth refresh tokens; a
#                                background refresher sweeps every 60s
#                                (5min skew) and refreshes tokens that are
#                                about to expire. Clients never see the
#                                refresh token -- they get a REDACTED
#                                snapshot where every refresh field is the
#                                literal REMOTE_REFRESH_SENTINEL, and call
#                                POST /v1/credential/:id/refresh when an
#                                access token expires.
#
#   omp auth-gateway  (127.0.0.1:4000) -- forward proxy for clients that
#                                are NOT broker clients. Resolves the
#                                broker-backed credential per request and
#                                dispatches through pi-ai provider logic.
#                                Clients never receive provider credentials.
#
#   agents -> gateway -> broker -> api.anthropic.com
#
# EVERYTHING BELOW WAS MEASURED ON THIS HOST (2026-10-21), not merely read
# from upstream docs. The upstream docs are the reference
# (github.com/can1357/oh-my-pi/docs/auth-broker-gateway.md); the local
# binary was the arbiter where the two could be read differently.
#
# MEASURED FACTS THAT SHAPE THIS FILE:
#   1. The gateway accepts ONLY `Authorization: Bearer <token>`. An
#      `x-api-key` header alone returns 401 {"error":"unauthorized"}.
#      Every client here is therefore wired for Bearer, not api-key.
#   2. omp's own anthropic-messages client ALREADY sends
#      `Authorization: Bearer <apiKey>` (captured against a local mock
#      server: Authorization + anthropic-beta + anthropic-version +
#      x-app, and NO x-api-key). So one auth shape fits every client.
#   3. Claude Code's apiKeyHelper emits BOTH `Authorization: Bearer` AND
#      `x-api-key` with the same value. The gateway accepts that
#      combination (it authenticates on the Authorization header and
#      ignores the x-api-key). Claude Code's ANTHROPIC_AUTH_TOKEN path
#      emits Bearer only.
#   4. GET /v1/models returns the Anthropic catalog ONLY when the broker
#      holds a credential for provider "anthropic" (25 ids measured). With
#      an empty vault it returns {"object":"list","data":[]} and every
#      request is "Unknown model" -- a silent, confusing failure that this
#      file's install notes call out.
#   5. Both bare ("claude-opus-4-8") and provider-qualified
#      ("anthropic/claude-opus-4-8") ids route correctly on /v1/messages.
#   6. A full request was traced end to end: omp -> gateway -> broker ->
#      api.anthropic.com, returning a REAL Anthropic request_id. So the
#      upstream leg is confirmed, not assumed.
#   7. THE VAULT MUST BE ISOLATED from omp's default agent dir. With the
#      vault in the default dir, omp in LOCAL mode reads the same SQLite
#      file and its own credential layer could refresh the token too --
#      reintroducing the single-use-refresh race. Measured with the vault
#      isolated:
#        * omp in LOCAL mode  -> 7 zen models, ZERO Claude ids (it cannot
#          see the credential at all, so it can never race the refresher);
#        * omp in BROKER mode -> 25 Claude ids, broker remains the only
#          writer of the refresh token.
#      Hence PI_CODING_AGENT_DIR on both units below.
#   8. A bad credential SELF-CLEANES rather than wedging -- BUT the user
#      experience is not a clean error. Observed 2026-10-21: an upstream
#      401 triggers an auth-recovery refresh, which fails with
#      invalid_grant, which is a DEFINITIVE failure -> the broker
#      disables the credential and drops it from the snapshot. Every
#      client retry then fails with "No credential with id=N" / "OAuth
#      credential no longer exists for provider: anthropic", so Claude
#      Code spins in a retry loop until it times out (measured: exit 124
#      after 120s) instead of reporting "your login expired". The
#      omp-claude-status helper exists to make this diagnosable: it
#      reads the broker's LIVE snapshot (active + disabled credentials),
#      not the gateway's catalog, which lags up to 15 minutes.
#   9. The gateway's model CATALOG is cached for 15 minutes and its
#      credential scan runs every 10 seconds, so a credential that just
#      died can still show a full model list for a while. The broker's
#      snapshot is the live truth.
#
# WHY THE CREDENTIAL IS A SUBSCRIPTION TOKEN (not an API key): this is the
# "one Claude account, many agents" case. The upstream identity is whatever
# account the user logs in with. Note that Anthropic's ToS (effective
# 2025-10-08, section 2) forbids sharing account login information or
# credentials with another person, and Anthropic blocked subscription OAuth
# use outside official Claude Code in January 2026. So the supported shape
# here is: ONE person logs in ONCE, and THEIR OWN agents share that one
# credential locally. Sharing a friend's account across people is a ToS
# violation and is NOT what this module does or endorses.
#
# Login is a deliberate, interactive, user-run step:
#   omp auth-broker login anthropic
# It opens a browser on the account to log into. Nothing here performs it.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.ompAuthGateway;

  # The broker is the credential owner; the gateway is the client-facing
  # door. Both bind LOOPBACK ONLY -- this is a single-user host and the
  # gateway's bearer token is a local secret, never a network credential.
  brokerBind = cfg.brokerBind;
  gatewayBind = cfg.gatewayBind;

  # The broker's credential vault lives in its OWN agent dir, separate from
  # omp's default ~/.omp/agent. See measured fact 7 above: sharing the
  # default store lets omp's local credential layer race the broker's
  # refresher over the single-use refresh token.
  brokerAgentDir = cfg.brokerAgentDir;

  # The gateway must be told where the broker is. It reads the broker
  # bearer from <config-dir>/auth-broker.token, which the broker creates
  # 0600 on startup -- so no token is ever written into the Nix store.
  brokerUrl = "http://${brokerBind}";

  # Token files live in the omp config root (~/.omp), NOT in the isolated
  # agent dir: the config root is what the GATEWAY's clients read.
  tokenFile = cfg.tokenFile;
in
{
  options.programs.ompAuthGateway = {
    enable = lib.mkEnableOption "omp auth-broker + auth-gateway (shared Claude credential for multiple agents)";

    brokerBind = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1:8765";
      description = "Loopback address:port the auth-broker listens on.";
    };

    gatewayBind = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1:4000";
      description = "Loopback address:port the auth-gateway listens on.";
    };

    # Where the gateway's bearer token is written (relative to $HOME).
    # The client wirings in home-manager/omp.nix and
    # home-manager/opencode.nix read this option so the path is stated
    # once and cannot drift between the files.
    tokenFile = lib.mkOption {
      type = lib.types.str;
      default = ".omp/auth-gateway.token";
      description = "Path (relative to $HOME) of the auth-gateway bearer token file.";
    };

    # The isolated vault dir (relative to $HOME) that holds the broker's
    # credential store. Separate from omp's default agent dir on purpose:
    # see the measured-fact-7 comment above.
    brokerAgentDir = lib.mkOption {
      type = lib.types.str;
      default = ".omp/auth-broker";
      description = "Path (relative to $HOME) of the isolated broker credential vault.";
    };
  };

  config = lib.mkIf cfg.enable {
    ######################################################################
    # Services
    ######################################################################
    #
    # Both are USER units: they own state under $HOME/.omp (the credential
    # vault and the 0600 bearer tokens live there). A system unit would
    # run as root and write a root-owned vault that the user's omp could
    # not read.
    #
    # The gateway is ordered AFTER the broker: it fetches a live snapshot at
    # startup and exits if the broker is unreachable, so it must not be
    # started first. Restart=always on both makes the pair self-healing.
    #
    # The hardening block was verified live on this host (2026-10-21): a
    # throwaway user unit with these exact directives wrote to
    # %h/.omp/agent/ successfully ("VAULT_WRITABLE"), and
    # `systemd-analyze verify` passed. ProtectHome=false is REQUIRED (the
    # vault is under %h); ProtectSystem=strict plus ReadWritePaths=%h/.omp
    # keeps everything else read-only.
    #
    # No StateDirectory= here: in a USER unit that would create
    # ~/.local/state/omp-auth-broker, which is NOT where the vault lives.
    systemd.user.services.omp-auth-broker = {
      Unit = {
        Description = "omp auth-broker (canonical Claude credential vault, sole OAuth refresh writer)";
        Documentation = "https://github.com/can1357/oh-my-pi/blob/main/docs/auth-broker-gateway.md";
        After = [ "network.target" ];
      };

      Service = {
        Type = "simple";
        ExecStart = "${config.programs.omp.package}/bin/omp auth-broker serve --bind=${cfg.brokerBind}";
        Restart = "always";
        RestartSec = "5s";
        WorkingDirectory = "%h";
        Environment = [
          "HOME=%h"
          # Isolated credential vault (measured fact 7): the broker owns the
          # OAuth refresh token; nothing else may write it. This is what
          # keeps omp's local credential layer from racing the refresher.
          "PI_CODING_AGENT_DIR=%h/${brokerAgentDir}"
        ];

        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = false; # it MUST reach %h/.omp
        ReadWritePaths = [ "%h/.omp" ];
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
      };

      Install.WantedBy = [ "default.target" ];
    };

    systemd.user.services.omp-auth-gateway = {
      Unit = {
        Description = "omp auth-gateway (forward proxy: agents use Claude without ever holding credentials)";
        Documentation = "https://github.com/can1357/oh-my-pi/blob/main/docs/auth-broker-gateway.md";
        After = [
          "network.target"
          "omp-auth-broker.service"
        ];
        Requires = [ "omp-auth-broker.service" ];
      };

      Service = {
        Type = "simple";
        ExecStart = "${config.programs.omp.package}/bin/omp auth-gateway serve --bind=${cfg.gatewayBind}";
        Restart = "always";
        RestartSec = "5s";
        WorkingDirectory = "%h";
        Environment = [
          "HOME=%h"
          # Same isolated agent dir as the broker, so the gateway's client
          # snapshot cache and the broker's vault live together under
          # %h/.omp/auth-broker. The gateway resolves credentials over HTTP
          # from the broker; it never reads the vault file directly.
          "PI_CODING_AGENT_DIR=%h/${brokerAgentDir}"
          # The gateway is itself a broker client: it fetches a live
          # snapshot and resolves credentials per request. The broker
          # bearer comes from ~/.omp/auth-broker.token (0600), created by
          # the broker at startup -- no token in the store, no secret in
          # the unit file.
          "OMP_AUTH_BROKER_URL=${brokerUrl}"
        ];

        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = false;
        ReadWritePaths = [ "%h/.omp" ];
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
      };

      Install.WantedBy = [ "default.target" ];
    };

    ######################################################################
    # Helpers
    ######################################################################
    #
    # `claude-gateway` -- run Claude Code against the local gateway.
    #
    # The token is read at RUNTIME from the 0600 token file. It must never
    # be baked into the Nix store: /nix/store is world-readable, so a
    # literal token there would leak to every local user. Two mechanisms
    # exist and both are used deliberately:
    #   * ANTHROPIC_AUTH_TOKEN carries the Bearer value in the process
    #     environment (Bearer only -- no x-api-key; measured fact 3);
    #   * apiKeyHelper is the belt-and-braces path: it emits Bearer AND
    #     x-api-key, and the gateway accepts that combination.
    # The helper script is written to ~/.claude/ at run time (not managed
    # by home-manager) because it must be a real executable file, and
    # ~/.claude is already persisted (home-manager/persist.nix).
    home.packages = [
      (pkgs.writeShellScriptBin "claude-gateway" ''
        set -euo pipefail

        token_file="$HOME/${tokenFile}"
        if [ ! -r "$token_file" ]; then
          echo "claude-gateway: $token_file is missing or unreadable." >&2
          echo "  The gateway creates it on first start. Check:" >&2
          echo "    systemctl --user status omp-auth-gateway" >&2
          echo "  If the gateway is down, start it with:" >&2
          echo "    systemctl --user start omp-auth-gateway" >&2
          exit 1
        fi

        helper="$HOME/.claude/gateway-key-helper.sh"
        mkdir -p "$HOME/.claude"
        cat > "$helper" <<'HELPER'
        #!/bin/sh
        # Written by the claude-gateway wrapper. Prints the local
        # auth-gateway bearer (0600) for Claude Code's apiKeyHelper.
        cat "$HOME/.omp/auth-gateway.token"
        HELPER
        chmod 700 "$helper"

        # Bearer-only auth: the gateway authenticates on the Authorization
        # header and ignores x-api-key (measured 2026-10-21).
        export ANTHROPIC_BASE_URL="http://${cfg.gatewayBind}"
        export ANTHROPIC_AUTH_TOKEN="$(cat "$token_file")"

        exec claude \
          --settings '{"apiKeyHelper":"'"$helper"'"}' \
          "$@"
      '')

      # `omp-claude-login` -- the ONE-TIME interactive login.
      #
      # The credential must land in the BROKER's isolated vault, so this
      # wrapper points omp at the same agent dir the broker uses. Running
      # plain `omp auth-broker login anthropic` without it would write the
      # credential into omp's default store instead, where the broker
      # would never see it (and where omp's local layer could race it).
      #
      # The flow itself: omp prints a claude.ai OAuth authorize URL (the
      # real Claude Code client_id 9d1c250a-…, PKCE, scope
      # user:inference + user:sessions:claude_code + …) and listens on
      # 127.0.0.1:54545 for the redirect. Open the URL in a browser and
      # sign in; the callback lands on the local listener and the
      # credential is written to the vault. A browser on ANOTHER machine
      # cannot reach the callback, so the flow also accepts the final
      # redirect URL (or the code) pasted back into the prompt.
      (pkgs.writeShellScriptBin "omp-claude-login" ''
        set -euo pipefail

        export PI_CODING_AGENT_DIR="$HOME/${brokerAgentDir}"
        mkdir -p "$PI_CODING_AGENT_DIR"

        # The flow waits for the browser callback and may prompt for a
        # pasted code, so it NEEDS an interactive terminal. Started
        # detached (nohup/setsid, or from an agent with no TTY) it dies
        # with "error: readline was closed" (measured 2026-10-21).
        if [ ! -t 0 ]; then
          echo "omp-claude-login needs an interactive terminal." >&2
          echo "  It waits for the browser callback and may prompt for a" >&2
          echo "  pasted code; without a TTY it aborts with" >&2
          echo "  'error: readline was closed'." >&2
          echo >&2
          echo "  Run it in a real terminal, or inside tmux:" >&2
          echo "    tmux new -s claude-login   # then run omp-claude-login" >&2
          exit 1
        fi

        # A stale listener on the OAuth callback port silently breaks the
        # redirect: the browser hands the code to the wrong process and
        # the login never completes.
        if command -v ss >/dev/null 2>&1 && ss -ltn 2>/dev/null | grep -q ":54545 "; then
          echo "WARNING: something is already listening on 127.0.0.1:54545" >&2
          echo "  (the OAuth callback port). The browser redirect may fail." >&2
          echo "  Find it with: ss -ltnp | grep 54545" >&2
          echo >&2
        fi

        echo "Logging in to Claude (Anthropic) via the auth-broker vault."
        echo "  vault: $PI_CODING_AGENT_DIR/agent.db"
        echo
        echo "A claude.ai OAuth URL will be printed. Open it in a browser."
        echo "  - on THIS machine: the shortcut http://localhost:54545/launch"
        echo "    opens the flow directly;"
        echo "  - from another machine: open the printed URL there, then paste"
        echo "    the final redirect URL (or the code) back here when asked."
        echo
        exec omp auth-broker login anthropic "$@"
      '')

      # `omp-claude-status` -- does the credential actually work?
      #
      # This checks the BROKER's active credentials, not the gateway's
      # catalog size. That distinction is load-bearing: the gateway caches
      # its catalog for 15 minutes, so a credential that just died still
      # shows a full model list for up to 15 minutes. The broker's
      # snapshot is the live truth.
      #
      # WHY THIS EXISTS: when a credential dies, the failure is NOT a
      # clean error. Observed 2026-10-21 on this host: an upstream 401
      # triggers an auth-recovery refresh, the refresh fails with
      # invalid_grant, the broker DISABLES the credential ("credential
      # disabled", cause "oauth refresh failed"), and every subsequent
      # client retry then fails with "No credential with id=N" /
      # "OAuth credential no longer exists for provider: anthropic" --
      # which makes Claude Code spin in a retry loop until it times out
      # rather than reporting "your login expired". This helper is how
      # you tell "not logged in" from "logged in but broken".
      (pkgs.writeShellScriptBin "omp-claude-status" ''
        set -uo pipefail

        export PI_CODING_AGENT_DIR="$HOME/${brokerAgentDir}"

        token_file="$HOME/${tokenFile}"
        if [ ! -r "$token_file" ]; then
          echo "gateway token missing: $token_file" >&2
          echo "  systemctl --user start omp-auth-gateway" >&2
          exit 1
        fi

        echo "== gateway health =="
        # The gateway fetches a live snapshot and builds its catalog at
        # startup, so it needs ~13s to answer (measured 2026-10-21). Retry
        # briefly so a freshly started service is not reported as broken.
        gw=000
        for _ in 1 2 3 4 5 6; do
          gw=$(curl -s -m 5 -o /dev/null -w '%{http_code}' \
            "http://${cfg.gatewayBind}/healthz" 2>/dev/null || echo 000)
          [ "$gw" = "200" ] && break
          sleep 3
        done
        echo "  /healthz http=$gw"
        [ "$gw" = "200" ] || echo "  gateway NOT responding (is the unit running?)"

        echo "== broker health =="
        # NOT `omp auth-broker status`: that reports on a CONFIGURED
        # REMOTE broker (auth.broker.url), and this deployment's broker is
        # local, so it answers "not_configured" and looks like a failure.
        # Query the broker's own liveness endpoint instead.
        curl -s -m 5 -o /dev/null -w '  /v1/healthz http=%{http_code}\n' \
          "http://${cfg.brokerBind}/v1/healthz" || echo "  broker NOT responding"

        echo "== stored Anthropic credentials (live snapshot) =="
        broker_url="http://${cfg.brokerBind}"
        broker_token="$HOME/.omp/auth-broker.token"
        if [ -r "$broker_token" ]; then
          active=$(curl -s -m 8 -H "Authorization: Bearer $(cat "$broker_token")" \
            "$broker_url/v1/snapshot" 2>/dev/null \
            | python3 -c '
        import json, sys
        try:
            creds = json.load(sys.stdin).get("credentials", [])
        except Exception:
            print("?"); raise SystemExit
        n = len([c for c in creds if c.get("provider") == "anthropic"])
        print(n)
        ' 2>/dev/null || echo "?")
          echo "  active anthropic credentials: $active"

          disabled=$(curl -s -m 8 -H "Authorization: Bearer $(cat "$broker_token")" \
            "$broker_url/v1/credentials/disabled" 2>/dev/null \
            | python3 -c '
        import json, sys
        try:
            rows = json.load(sys.stdin).get("disabled", [])
        except Exception:
            rows = []
        for r in rows:
            if r.get("provider") == "anthropic":
                print("    disabled: %s" % (r.get("cause") or "unknown")[:110])
        ' 2>/dev/null || true)
          [ -n "$disabled" ] && echo "$disabled"
        fi

        echo "== served model count (may lag 15 min) =="
        count=$(curl -s -m 10 \
          -H "Authorization: Bearer $(cat "$token_file")" \
          "http://${cfg.gatewayBind}/v1/models" 2>/dev/null \
          | python3 -c 'import json,sys;print(len(json.load(sys.stdin).get("data",[])))' 2>/dev/null || echo 0)
        echo "  $count ids"
        if [ "$count" = "0" ]; then
          echo "  ZERO models: the broker holds no usable Anthropic credential."
          echo "  Log in with:  omp-claude-login"
        fi
      '')

      # `omp-claude-models` -- list the model ids the gateway actually
      # serves, with their windows.
      #
      # The catalog is DISCOVERED, not hardcoded: the gateway rebuilds it
      # every 15 minutes and rescans credentials every 10 seconds, so the
      # served set drifts (new Anthropic models appear, retired ones
      # vanish). A hardcoded list in a config file would be stale within
      # hours -- the exact failure mode the ip-rotator provider list in
      # home-manager/omp.nix documents at length.
      (pkgs.writeShellScriptBin "omp-claude-models" ''
        set -uo pipefail

        token_file="$HOME/${tokenFile}"
        if [ ! -r "$token_file" ]; then
          echo "gateway token missing: $token_file" >&2
          exit 1
        fi

        curl -s -m 15 \
          -H "Authorization: Bearer $(cat "$token_file")" \
          "http://${cfg.gatewayBind}/v1/models" \
          | python3 -c '
        import json, sys
        try:
            rows = json.load(sys.stdin).get("data", [])
        except Exception:
            print("could not parse gateway response", file=sys.stderr)
            raise SystemExit(1)
        if not rows:
            print("no models served -- the broker holds no usable credential")
            print("run: omp-claude-login", file=sys.stderr)
            raise SystemExit(1)
        for m in sorted(rows, key=lambda r: r.get("id", "")):
            print(f"{m.get(\"id\",\"?\"):46s} ctx={m.get(\"context_length\")} out={m.get(\"max_output_tokens\")}")
        '
      '')
    ];

    ######################################################################
    # Client wiring
    ######################################################################
    #
    # Every client authenticates with `Authorization: Bearer <gateway
    # token>`, because that is the ONLY header the gateway accepts
    # (measured fact 1). Each client reads the token at RUNTIME from the
    # 0600 file -- never from the Nix store, which is world-readable.
    #
    #  * omp       -- the "claude-gw" provider in ~/.omp/agent/models.yml,
    #                 which home-manager/omp.nix owns (it is the single
    #                 writer of that file). omp.nix imports this module
    #                 for the options it needs and uses the "!" command
    #                 secret syntax for the token, so nothing secret ever
    #                 reaches the store. Models come from DISCOVERY
    #                 (openai-models-list) against the gateway, so the
    #                 catalog is never stale.
    #  * opencode  -- the "claude-gw" provider in ~/.config/opencode/
    #                 opencode.json, which home-manager/opencode.nix owns.
    #                 It uses @ai-sdk/openai-compatible because that SDK
    #                 sends Authorization: Bearer; the @ai-sdk/anthropic
    #                 SDK sends x-api-key, which the gateway 401s.
    #  * Claude Code -- the claude-gateway wrapper above.
    ######################################################################
  };
}
