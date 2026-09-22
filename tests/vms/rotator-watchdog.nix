# Mutual watchdog for the dual rotator VMs (vm-rotator-a <-> vm-rotator-b).
#
# TEST-ONLY QA machinery (see tests/vms/common.nix notice). No disko, no LUKS,
# no real secrets: peer SSH uses the throwaway pair
# tests/vms/rotator-watchdog-key{,.pub} (mode 0600, test-only).
#
# NETWORKING TRUTH (read before touching peer.* defaults):
# - Each QEMU slirp backend is an isolated NAT. Guests CANNOT reach each other
#   directly; peer traffic goes via the host gateway 10.0.2.2 through
#   host-side forwards. Hence `peer.host` defaults to the slirp gateway and
#   `peer.sshPort`/`peer.proxyPort` are per-VM parameters, not constants.
# - REQUIRED hostfwd additions on the QEMU command lines (convention: A=2223,
#   B=2224; single-rotator legacy 2222 stays untouched):
#     vm-rotator-a: -hostfwd tcp::2223-:22   (guest sshd binds 0.0.0.0, works)
#     vm-rotator-b: -hostfwd tcp::2224-:22
#   A watches B, so A sets peer.sshPort=2224; B watches A, peer.sshPort=2223.
# - NO proxy hostfwd is used by the watchdog. The proxy binds 127.0.0.1:8000
#   inside the guest while slirp forwards land on the guest EXTERNAL interface
#   (10.0.2.15) and get RST, so the probe POST runs INSIDE the peer over the
#   same peer-SSH channel (curl to 127.0.0.1:<peer.proxyPort> via ssh exec,
#   per .omo/evidence/dual-rotator-watchdog/p1-probes.md). `peer.proxyPort`
#   is the loopback port curled inside the peer (default 8000; guest-internal
#   ports 8000/8001 are never changed by this module).
# - An optional host-side proxy forward (e.g. -hostfwd tcp::18080-:8000) is
#   for manual observation only and RSTs for the reason above; the watchdog
#   never uses it.
#
# SESSION-INDEPENDENCE: timer-activated oneshot, BatchMode SSH (no agent
# forwarding, no password), persistent state under /var/lib/rotator-watchdog
# (StateDirectory=, never /tmp), Restart=no. Never depends on any opencode
# session or interactive SSH shell.
#
# FLAP-GUARD (mandatory): a single 429 NEVER restarts the peer. Action needs
# N=3 consecutive quota hits (429 + X-Rate-Limit-Reason exactly `quota` +
# body error.type in {Free,Go,Black}UsageLimitError) AND a 15min cooldown
# since the last action. `rate_limit`/`upstream_rate_limit` are log-only.
# Escalation: after 2 proxy restarts with quota persisting, restart the
# peer's rotator.service instead (rotation cannot refill quota, but the
# ladder proves the proxy path is exhausted; soak tuning owns what follows).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.rotator-watchdog;
in
{
  options.services.rotator-watchdog = {
    enable = lib.mkEnableOption "mutual rotator peer watchdog (test-VM QA only)";
    ownName = lib.mkOption {
      type = lib.types.str;
      description = "Name of THIS VM, used in journal log lines (e.g. vm-rotator-a).";
    };
    peer = {
      host = lib.mkOption {
        type = lib.types.str;
        default = "10.0.2.2";
        description = "Address of the peer as seen from this guest: the slirp host gateway (isolated NATs cannot address guests directly).";
      };
      proxyPort = lib.mkOption {
        type = lib.types.port;
        default = 8000;
        description = "Loopback proxy port curled INSIDE the peer over SSH (guest-internal; never change 8000/8001).";
      };
      sshPort = lib.mkOption {
        type = lib.types.port;
        description = "HOST-side port forwarded to the PEER guest's sshd (e.g. 2224 when this VM watches vm-rotator-b).";
      };
      hostKeyAlias = lib.mkOption {
        type = lib.types.str;
        default = "rotator-peer";
        description = "SSH HostKeyAlias for the peer (stable known_hosts entry; per-VM files set the peer hostname).";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # Scoped NOPASSWD so the PEER watchdog (ssh as inti, BatchMode) can
    # restart units without a password. Mirrors the oplire-reconnect pattern
    # (absolute /run/current-system/sw/bin paths, no wildcards).
    security.sudo.extraRules = [
      {
        users = [ "inti" ];
        commands = [
          {
            command = "/run/current-system/sw/bin/systemctl restart ip-rotator-proxy";
            options = [ "NOPASSWD" ];
          }
          {
            command = "/run/current-system/sw/bin/systemctl restart rotator";
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];

    systemd.services.rotator-watchdog =
      let
        watchScript = pkgs.writeShellScript "rotator-watchdog" ''
          set -uo pipefail
          OWN="${cfg.ownName}"
          PEER_HOST="${cfg.peer.host}"
          PEER_SSH_PORT="${toString cfg.peer.sshPort}"
          PEER_PROXY_PORT="${toString cfg.peer.proxyPort}"
          PEER_ALIAS="${cfg.peer.hostKeyAlias}"
          KEY="/etc/rotator-watchdog-key"
          NEED=3
          COOLDOWN=900
          STATE_DIR="$STATE_DIRECTORY"
          HITS_F="$STATE_DIR/consecutive-hits"
          COOLDOWN_F="$STATE_DIR/last-action-epoch"
          RESTARTS_F="$STATE_DIR/proxy-restarts"
          OUT_F="$STATE_DIR/probe.out"
          SSH="ssh -i $KEY -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o HostKeyAlias=$PEER_ALIAS -o ConnectTimeout=10 -p $PEER_SSH_PORT"
          SUDO_SYS="sudo -n /run/current-system/sw/bin/systemctl"

          log() { echo "[rotator-watchdog $OWN] $*"; }
          readnum() { v=$(cat "$1" 2>/dev/null || echo 0); case "$v" in ""|*[!0-9]*) echo 0 ;; *) echo "$v" ;; esac; }

          # --- 1. probe the PEER proxy from INSIDE the peer (loopback-only
          # service; direct TCP from here cannot reach guest 127.0.0.1). ---
          log "probing peer $PEER_ALIAS via $PEER_HOST:$PEER_SSH_PORT (inside-peer curl to 127.0.0.1:$PEER_PROXY_PORT)"
          # shellcheck disable=SC2029
          if ! $SSH "inti@$PEER_HOST" "curl -s -D /tmp/rotator-watchdog.hdrs -o /tmp/rotator-watchdog.body -w \"HTTP_CODE:%{http_code}\" --max-time 120 -X POST http://127.0.0.1:$PEER_PROXY_PORT/v1/chat/completions -H \"Content-Type: application/json\" -d '{\"model\":\"glm-4.5-air\",\"messages\":[{\"role\":\"user\",\"content\":\"ping\"}],\"max_tokens\":1}'; echo RC:$?; echo ---WATCHDOG-HDRS---; cat /tmp/rotator-watchdog.hdrs 2>/dev/null; echo ---WATCHDOG-BODY---; cat /tmp/rotator-watchdog.body 2>/dev/null; echo ---WATCHDOG-END---" > "$OUT_F" 2>&1; then
            log "peer SSH transport failed (no probe data); counters untouched"
            exit 0
          fi
          code=$(grep -a -o 'HTTP_CODE:[0-9]*' "$OUT_F" | tail -n 1 | cut -d: -f2)
          [ -z "$code" ] && code="000"
          reason=$(sed -n '/---WATCHDOG-HDRS---/,/---WATCHDOG-BODY---/p' "$OUT_F" | grep -a -i -o -E '^X-Rate-Limit-Reason:[[:space:]]*[^[:space:]]+' | head -n 1 | awk -F: '{gsub(/^[ \t]+/, "", $2); print $2}' || true)
          [ -z "$reason" ] && reason="none"
          etype=$(sed -n '/---WATCHDOG-BODY---/,/---WATCHDOG-END---/p' "$OUT_F" | grep -a -v '^---' | ${pkgs.python3}/bin/python3 -c "import json,sys; raw=sys.stdin.read(); d=json.loads(raw) if raw.strip() else {}; e=d.get('error', {}) if isinstance(d, dict) else {}; print(e.get('type', ''') if isinstance(e, dict) else ''')" 2>/dev/null || true)
          [ -z "$etype" ] && etype="unparsed"

          # --- 2. quota verdict: ALL THREE conjuncts (p1-probes.md P1). ---
          quota_hit=0
          if [ "$code" = "429" ] && [ "$reason" = "quota" ]; then
            case "$etype" in
              FreeUsageLimitError|GoUsageLimitError|BlackUsageLimitError) quota_hit=1 ;;
            esac
          fi
          log "probe outcome: http=$code reason=$reason body_type=$etype quota_hit=$quota_hit"

          now=$(date +%s)
          if [ "$quota_hit" = "1" ]; then
            hits=$(readnum "$HITS_F")
            hits=$((hits + 1))
            echo "$hits" > "$HITS_F"
            log "quota streak $hits/$NEED"
          else
            echo 0 > "$HITS_F"
            echo 0 > "$RESTARTS_F"
            if [ "$code" = "429" ]; then
              log "non-quota 429 (reason=$reason): log-only, streak+ladder reset"
            else
              log "no quota signal: streak+ladder reset"
            fi
            exit 0
          fi

          # --- 3. flap-guard: N consecutive + cooldown. ---
          if [ "$hits" -lt "$NEED" ]; then
            log "below threshold ($hits/$NEED): no action"
            exit 0
          fi
          last=$(readnum "$COOLDOWN_F")
          if [ $((now - last)) -lt "$COOLDOWN" ]; then
            log "cooldown active ($((now - last))s < ''${COOLDOWN}s): no action"
            exit 0
          fi

          # --- 4. act: proxy restart x2, then escalate to rotator. ---
          restarts=$(readnum "$RESTARTS_F")
          if [ "$restarts" -lt 2 ]; then
            log "ACTION: restarting peer ip-rotator-proxy (proxy restart #$((restarts + 1))/2)"
            # shellcheck disable=SC2029
            if $SSH "inti@$PEER_HOST" "$SUDO_SYS restart ip-rotator-proxy"; then
              log "peer ip-rotator-proxy restart ok"
            else
              log "peer ip-rotator-proxy restart FAILED (rc=$?)"
            fi
            echo $((restarts + 1)) > "$RESTARTS_F"
          else
            log "ESCALATION: quota persists after 2 proxy restarts; restarting peer rotator.service"
            # shellcheck disable=SC2029
            if $SSH "inti@$PEER_HOST" "$SUDO_SYS restart rotator"; then
              log "peer rotator restart ok"
            else
              log "peer rotator restart FAILED (rc=$?)"
            fi
            echo 0 > "$RESTARTS_F"
          fi
          echo "$now" > "$COOLDOWN_F"
          echo 0 > "$HITS_F"
          log "action done; cooldown armed, streak reset"
        '';
      in
      {
        description = "mutual rotator peer watchdog (quota probe + flap-guarded peer restart)";
        path = with pkgs; [
          curl
          openssh
          python3
          coreutils
          gnugrep
          gawk
          bash
        ];
        serviceConfig = {
          Type = "oneshot";
          Restart = "no";
          ExecStart = "${watchScript}";
          TimeoutStartSec = "5min";
          StateDirectory = "rotator-watchdog";
          StandardOutput = "journal";
          StandardError = "journal";
          SyslogIdentifier = "rotator-watchdog";
        };
      };

    systemd.timers.rotator-watchdog = {
      description = "mutual rotator peer watchdog timer";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "5min";
        OnUnitActiveSec = "5min";
      };
    };
  };
}
