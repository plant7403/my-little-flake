{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.services.herdr;

  # Catppuccin Mocha hex values (matching dotbar in zsh.nix + tmux dotbar).
  # Only keys verified as valid herdr theme.custom values (see `herdr --default-config`):
  # sidebar_bg, active_row_bg, selection_bg, panel_bg, accent, red, green (+ blue/yellow already passing `herdr config check`).
  catppuccin = {
    base = "#1e1e2e"; # panel_bg
    mantle = "#181825"; # sidebar_bg
    surface0 = "#313244"; # active_row_bg
    surface1 = "#45475a"; # selection_bg
    mauve = "#cba6f7"; # accent
    blue = "#89b4fa";
    green = "#a6e3a1";
    yellow = "#f9e2af";
    red = "#f38ba8";
  };

  scrollbackLines = 50000;
  # 50k lines * ~200 bytes avg = ~10MB (matches Ghostty default + tmux historyLimit 50000)
  scrollbackBytes = scrollbackLines * 200;

  # One shorthand per line; consumed by herdr-install-plugins.service.
  # restartTriggers on this file re-runs installs when the list changes.
  pluginsFile = pkgs.writeText "herdr-plugins.txt" (concatStringsSep "\n" cfg.plugins + "\n");
  # The mobile bridge refuses to bind anything but loopback (upstream
  # `assertBridgeHost`); its only off-box reachability is the separate
  # forwarding listener selected by lanProxyHost in bridge.json.
  #
  # `tailscale serve` is NOT an option on this host: the control server is
  # headscale, which does not implement the endpoint serve needs.
  # `tailscale serve --bg http://127.0.0.1:8787` fails with "error enabling
  # https feature: error 404 Not Found" and leaves no config; `tailscale cert`
  # fails with "500 invalid domain". Declaring services.tailscale.serve would
  # land a tailscale-serve unit that fails on every boot, so don't.
  #
  # Hence the forwarding listener, with the tailnet IPv4 resolved per start
  # rather than hardcoded: a stale address leaves the proxy bound to an
  # interface that no longer exists, and the phone with nothing to connect to.
  bridgeLanProxy = pkgs.writeShellScript "herdr-bridge-lan-proxy" ''
    set -u
    cfgdir="$HOME/.config/herdr/plugins/config/herdr.mobile-bridge"
    statedir="$HOME/.local/state/herdr/plugins/herdr.mobile-bridge"
    mkdir -p "$cfgdir"
    ip=$(tailscale ip -4 2>/dev/null | head -n1)
    if [ -z "$ip" ]; then
      # Not fatal: tailscaled may still be logging in. Keeping the previous
      # bridge.json beats writing an empty lanProxyHost, which upstream
      # rejects outright and which would take the gateway down.
      echo "herdr-bridge: no tailscale IPv4 yet, leaving bridge.json untouched"
      exit 0
    fi
    # 100.64.0.0/10 is the whole tailscale CGNAT range, so the ACL admits
    # tailnet peers only. 18787 never appears in allowedTCPPorts:
    # networking.firewall.trustedInterfaces = [ "tailscale0" ]
    # (modules/nixos/tailscale.nix) accepts that interface regardless of port,
    # so the listener stays off the LAN and off the open firewall.
    want=$(printf '{"lanProxyHost":"%s","lanProxyPort":18787,"lanProxyAllowedCidrs":["100.64.0.0/10"],"allowedOrigin":"http://%s:18787"}\n' "$ip" "$ip")
    if [ -f "$cfgdir/bridge.json" ] && [ "$(cat "$cfgdir/bridge.json")" = "$want" ]; then
      exit 0
    fi
    echo "herdr-bridge: writing bridge.json for tailscale IP $ip"
    printf '%s\n' "$want" > "$cfgdir/bridge.json.tmp"
    chmod 600 "$cfgdir/bridge.json.tmp"
    mv "$cfgdir/bridge.json.tmp" "$cfgdir/bridge.json"
    # Any change here changes the gateway's config fingerprint, and the
    # launcher then refuses to reuse the running process (restartRequired)
    # instead of silently keeping stale settings. Stop it so the plugin's own
    # [[startup]] ensure starts a child matching the new config.
    plugin=$(find "$HOME/.config/herdr/plugins/github" -maxdepth 1 \
      -name 'herdr.mobile-bridge-*' -print -quit 2>/dev/null || true)
    if [ -n "$plugin" ] && [ -f "$plugin/src/launcher.js" ]; then
      (
        cd "$plugin" &&
          ${pkgs.nodejs}/bin/node src/launcher.js stop \
          --config-dir "$cfgdir" --state-dir "$statedir" >/dev/null 2>&1 || true
      )
    fi
  '';

  # Build the herdr config.toml declaratively.
  # Keys verified against herdr v0.8.2 docs: https://herdr.dev/docs/configuration/
  # Full option surface visible via `herdr --default-config`.
  herdrConfig = pkgs.writeText "herdr-config.toml" ''
    onboarding = false

    [theme]
    name = "catppuccin"
    auto_switch = false

    [theme.custom]
    sidebar_bg = "${catppuccin.mantle}"
    active_row_bg = "${catppuccin.surface0}"
    selection_bg = "${catppuccin.surface1}"
    panel_bg = "${catppuccin.base}"
    accent = "${catppuccin.mauve}"
    green = "${catppuccin.green}"
    blue = "${catppuccin.blue}"
    yellow = "${catppuccin.yellow}"
    red = "${catppuccin.red}"

    [terminal]
    # Explicit xonsh: the server runs under systemd user env where $SHELL may
    # not be xonsh, and empty would fall back to /bin/sh. Use the system-wrapped
    # xonsh (has xontribs); bare pkgs.xonsh fails every `xontrib load`.
    default_shell = "/run/current-system/sw/bin/xonsh"
    shell_mode = "login"
    new_cwd = "follow"

    [session]
    # Upstream default is true; kept true as of 2026-10-10 (owner asked to
    # get conversation resume back). It costs real work at every login, so
    # it was explicitly false until then -- see the Oct-2 evidence below,
    # which is why it was ever turned off and what to watch for again.
    #
    # On boot herdr restores session.json panes and starts
    # `omp --resume=<path>` in each pane with an agent_session ref. Four
    # stale Oct-2 sessions cold-booted 12s after the server came up:
    #   02:27:19 omp 5972 -> 01a0fcfc (-Downloads, 517 rows)   81 TTSR rules
    #   02:27:19 omp 5977 -> 01a0fdcc  02:27:19 omp 5981 -> 01a0fa57
    #   02:27:19 omp 5982
    #   02:28:55-02:29:11 all four: "Session exit recorded ... dispose"
    # Each cold boot spends ~4s registering 54-81 TTSR rules plus MCP
    # prompt-command refresh, and every one was torn down ~90s later when
    # the pane was replaced -- so the whole cost bought nothing. Panes
    # still come back as shells in their saved cwd.
    #
    # That failure mode was stale panes, not resume itself: restoring
    # yesterday's sessions is the point, and the panes that got replaced
    # within 90s were the ones you did not want back anyway.
    # services.herdr.resume.enable is the deliberate counterpart -- it
    # reopens the previous boot's sessions on demand (`herdr-resume`,
    # --dry-run first) instead of blindly on every boot.
    resume_agents_on_restore = true

    [worktrees]
    directory = "~/.herdr/worktrees"

    # NixOS declarative install: never self-update the /nix/store binary in
    # the background. Keep the agent-detection manifest fresh instead.
    [update]
    channel = "stable"
    version_check = false
    manifest_check = true

    [server]
    headless_cols = 120
    headless_rows = 40

    [remote]
    # Herdr-managed ssh config adds ServerAlive keepalives + control socket
    # on top of ~/.ssh/config (user values still win). Survives NAT timeouts.
    manage_ssh_config = true

    [experimental]
    # Keep recent pane screen history across full server restarts.
    pane_history = true

    [ui]
    sidebar_width = 26
    sidebar_min_width = 18
    sidebar_max_width = 36
    sidebar_start_collapsed = false
    sidebar_collapsed_mode = "compact"
    mouse_capture = true
    copy_on_select = true
    host_cursor = "auto"
    redraw_on_focus_gained = true
    mouse_scroll_lines = 3
    confirm_close = true
    prompt_new_tab_name = true
    prompt_new_workspace_name = false
    pane_borders = true
    pane_outer_borders = true
    pane_scrollbars = true
    pane_gaps = true
    show_agent_labels_on_pane_borders = true
    hide_tab_bar_when_single_tab = false
    tab_bar_position = "top"
    window_title = "{hostname}: {workspace}"
    agent_panel_sort = "spaces"
    status_indicators = "dots"

    [ui.sidebar.agents]
    row_gap = 0
    rows = [["state_icon", "workspace", "tab"], ["agent"]]

    # Noctalia is the desktop notifier (its built-in daemon, see
    # home-manager/stellar.nix where mako was removed for it).
    # "system" pushes background agent done/blocked to the desktop daemon via
    # dbus so you
    # see it even when herdr is not focused. "herdr" alone is in-app only.
    [ui.toast]
    delivery = "system"
    delay_seconds = 1

    [ui.toast.herdr]
    position = "bottom-right"

    [ui.toast.clipboard]
    enabled = true
    position = "bottom-center"

    # Scrollback: 50k lines matching tmux historyLimit
    [advanced]
    scrollback_limit_bytes = ${toString scrollbackBytes}

    # Keybindings: tmux-style prefix ctrl+a. Outer herdr owns ctrl+a; nested
    # tmux keeps its default ctrl+b, so the prefixes never collide.
    # Prefix history: ctrl+alt+p shadowed opencode's command_list, then
    # ctrl+alt+a; moved to ctrl+a on owner request for tmux muscle memory
    # (bare ctrl+a is readline's beginning-of-line, same tradeoff as tmux).
    # rename_tab left ctrl+alt+r (clashed with reload); now tmux's prefix+comma.
    # Outer herdr wins with opencode inside; use its palette there.
    [keys]
    prefix = "ctrl+a"
    help = "prefix+?"
    settings = "prefix+s"
    open_notification_target = "prefix+o"
    remote_image_paste = "ctrl+v"

    # Tab / workspace management (prefix for tmux-style actions; ctrl+alt kept for workspaces)
    new_tab = "prefix+c"
    close_tab = "prefix+shift+x"
    next_tab = "prefix+n"
    previous_tab = "prefix+p"
    rename_tab = "prefix+comma"
    switch_tab = "prefix+1..9"
    switch_workspace = "prefix+shift+1..9"
    move_tab_previous = "alt+shift+left"
    move_tab_next = "alt+shift+right"
    next_workspace = "ctrl+alt+n"
    previous_workspace = "ctrl+alt+p"
    new_workspace = "ctrl+alt+s"
    close_workspace = "ctrl+alt+shift+w"
    rename_workspace = "ctrl+alt+shift+r"
    workspace_picker = "ctrl+alt+e"
    new_worktree = "prefix+shift+g"

    # Pane focus: tmux-style prefix+arrows.
    focus_pane_left = "prefix+left"
    focus_pane_down = "prefix+down"
    focus_pane_up = "prefix+up"
    focus_pane_right = "prefix+right"
    cycle_pane_next = "prefix+tab"
    cycle_pane_previous = "prefix+shift+tab"
    focus_agent = "prefix+alt+1..9"

    # Pane splits (tmux-style)
    split_vertical = "prefix+percent"
    split_horizontal = "prefix+quote"
    close_pane = "prefix+x"
    rename_pane = "prefix+shift+p"

    # Resize mode
    resize_mode = "prefix+r"

    # Sidebar
    toggle_sidebar = "prefix+b"

    # Misc
    goto = "prefix+g"
    detach = "prefix+d"
    copy_mode = "prefix+["
    edit_scrollback = "prefix+e"
    zoom = "prefix+z"
    reload_config = "prefix+shift+r"
    # Direct number navigation (no prefix): alt+1..9 tabs, ctrl+alt+1..9 workspaces.
    [keys.indexed]
    tabs = "alt"
    workspaces = "ctrl+alt"


    # Popups: session-modal terminals, layout untouched. btop via
    # programs.btop; lazygit for git status in any workspace.
    [[keys.command]]
    key = "prefix+alt+g"
    type = "popup"
    command = "lazygit"
    width = "80%"
    height = "80%"

    [[keys.command]]
    key = "prefix+alt+b"
    type = "popup"
    command = "btop"
    width = "80%"
    height = "80%"


    # Sounds stay off: noctalia/system toasts already cover background agents.
    [ui.sound]
    enabled = false
  '';
in
{
  options.services.herdr = {
    enable = mkEnableOption "herdr agent multiplexer";
    package = mkOption {
      type = types.package;
      default = pkgs.herdr;
      defaultText = "pkgs.herdr";
      description = "The herdr package to use.";
    };
    plugins = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [
        "cloudmanic/herdr-plus"
        "zenbu-labs/terminal-browser/herdr-plugin"
      ];
      description = ''
        Herdr plugin shorthands (owner/repo[/subdir]) installed declaratively
        via `herdr plugin install --yes` by herdr-install-plugins.service.
        Upstream marketplace is unreviewed: skim each herdr-plugin.toml +
        scripts before adding here. Plugins run as your user with full CLI.
      '';
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    environment.etc."herdr/config.toml".source = herdrConfig;

    systemd.user.services.herdr = {
      description = "Herdr agent multiplexer server";
      # Global user units start in EVERY user manager, including the greetd
      # greeter (UID 996): without this condition herdr ran as greeter,
      # could not reach inti's state dirs, and crash-looped with EPERM
      # ("Operation not permitted", restart counter 10+ every boot) until
      # greeter teardown after login. inti's own instance was always healthy.
      unitConfig = {
        ConditionUser = "inti";
      };
      after = [ "graphical-session-pre.target" ];
      # default.target too so herdr runs on TTY/SSH without a graphical session.
      wantedBy = [
        "graphical-session.target"
        "default.target"
      ];
      # Pull the plugin installer in WITHOUT ordering this server behind it.
      # Wants= (not Before=) means herdr comes up immediately and the
      # installer runs alongside it; the installer itself is
      # After=herdr.service, so it still waits for the server socket that
      # `herdr plugin install` talks to. Removing wantedBy from the
      # installer (it no longer blocks login) needs this to keep installs
      # happening at all.
      wants = [
        "graphical-session-pre.target"
        "herdr-install-plugins.service"
      ];
      # Config change reloads (no session loss); binary change restarts.
      reloadTriggers = [ herdrConfig ];
      restartTriggers = [ cfg.package ];
      # curl: manifest_check + version_check shell out to curl; the user
      # service PATH is otherwise minimal (log showed ENOENT on every check).
      # tailscale: bridgeLanProxy resolves the tailnet IPv4 for bridge.json.
      # ~/.nix-profile: imperative `nix profile` tools (omp + ~420 others)
      # live only there; without it every herdr pane says "omp not found".
      # /run/wrappers (setuid sudo) + system/user profiles: panes inherit this
      # PATH, and without them sudo/nixos-rebuild/etc. are "not found".
      path = [
        pkgs.curl
        pkgs.tailscale
        "/run/wrappers"
        "/run/current-system/sw"
        "/etc/profiles/per-user/inti"
        "/home/inti/.nix-profile"
      ];
      serviceConfig = {
        Type = "simple";
        ExecStartPre = "${bridgeLanProxy}";
        ExecStart = "${cfg.package}/bin/herdr server";
        ExecReload = "${cfg.package}/bin/herdr server reload-config";
        Restart = "always";
        RestartSec = 2;
        # NO NoNewPrivileges/RestrictSUIDSGID/PrivateTmp: every pane (and any
        # tmux started inside one) inherits them, which made sudo fail
        # ("no new privileges" flag) and split /tmp/tmux-* sockets off from
        # the host. This unit is an interactive shell host, not a daemon.
        ProtectSystem = "full";
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        # 16GiB host: herdr+omp sessions+MCP sidecars hit 3.7G RSS / 2.8G swap and thrashed.
        MemoryHigh = "8G";
        MemoryMax = "10G";
        MemorySwapMax = "2G";
        TasksMax = 800;
        ManagedOOMMemoryPressure = "kill";
        ManagedOOMMemoryPressureLimit = "60%";
      };
      environment = {
        # Point herdr at the declarative config; do NOT override XDG_CONFIG_HOME
        # which would redirect logs/state into /etc.
        HERDR_CONFIG_PATH = "/etc/herdr/config.toml";
      };
    };

    systemd.user.services.herdr-install-plugins = mkIf (cfg.plugins != [ ]) {
      description = "Herdr declarative plugin installer";
      # Same greeter guard as the server: global user units also start in
      # the greetd greeter (UID 996), where installs would fail + retry.
      unitConfig = {
        ConditionUser = "inti";
      };
      # NOT wantedBy default.target / graphical-session.target.
      # wantedBy implies Before= on those targets, so this oneshot sat on
      # the login critical path: `systemd-analyze --user blame` put it at
      # 47.2s of the 49.4s "Startup finished", delaying every later unit.
      # The work is a network clone + cargo/go build per plugin, and one
      # unreachable plugin (zoetrope: "Could not resolve host:
      # github.com") still burned its retries inside that window.
      # `restartTriggers = [ pluginsFile ]` plus the herdr.service Wants
      # below is what actually starts it: a plugin-list edit restarts it,
      # and a fresh login starts it in parallel with the rest of the
      # session instead of ahead of it.
      restartTriggers = [ pluginsFile ];
      # Plugins build from source at install time, and the unit PATH is
      # otherwise minimal, so every toolchain a plugin's build command
      # shells out to must be named here or the install fails:
      #   cargo  - board, agent-quota, navigator, projects (`cargo build`)
      #   gcc    - auto-title (`go build` needs cgo)
      #   ld     - link step of the Rust builds
      #   nodejs - radar (`node bin/setup.js`)
      # A failed build is logged and skipped (script is `|| true`-guarded),
      # so a missing toolchain silently shrinks the installed plugin set
      # instead of failing the unit -- that is how 9/31 plugins went
      # missing without anyone noticing. See my-little-flake-vv29.
      # NB: `pkgs.stdenv.cc.gcc` does NOT exist; the top-level `pkgs.gcc`
      # alias is the valid one (`stdenv.cc` only exposes `cc`).
      path = [
        pkgs.git
        pkgs.curl
        pkgs.bash
        # auto-title builds with `go build` (install-time Go toolchain).
        pkgs.go
        pkgs.cargo
        pkgs.nodejs
        pkgs.gcc
        pkgs.binutils
        cfg.package
      ];
      script = ''
        # `herdr plugin install` clones into ~/.config/herdr/plugins/
        # .tmp-install-<pid>-<ms> and only removes that directory when the
        # plugin's build command SUCCEEDS. Every failed build or failed
        # clone leaves it behind forever: 38 orphaned dirs, 981 MB, oldest
        # from Sep 19, inside a 3.5 GB plugins tree on a 78%-full volume.
        # Reclaim them before installing. `-mmin +60` cannot race a live
        # install -- our own run just started, so nothing we create is an
        # hour old yet.
        stale=$(find "$HOME/.config/herdr/plugins" -maxdepth 1 \
          -type d -name '.tmp-install-*' -mmin +60 2>/dev/null || true)
        if [ -n "$stale" ]; then
          echo "$stale" | while IFS= read -r dir; do
            echo "PURGE stale install dir: $dir"
            rm -rf "$dir" || echo "WARN: could not remove $dir"
          done
        fi
        # Every herdr invocation is `|| true`-guarded: unit scripts run
        # under `set -e`, and a single failed plugin must NEVER fail the
        # unit (a failed user unit fails the whole system switch, exit 4).
        # `plugin list` membership is the only success signal.
        list=$(herdr plugin list 2>/dev/null || true)
        while IFS= read -r plugin; do
          [ -n "$plugin" ] || continue
          # `plugin list` prints [github:<owner>/<repo>[/subdir]@<commit>],
          # so match the full source string (ids come from manifests and
          # differ: aigora.lantern, clauth, ...).
          if echo "$list" | grep -qF "github:$plugin@"; then
            echo "OK: $plugin already installed"
            continue
          fi
          # NOTE: --yes MUST follow the shorthand (0.8.2 prints usage and
          # exits 0 otherwise). One retry: rapid GitHub clones
          # occasionally fail fast and succeed seconds later.
          echo "herdr plugin install $plugin --yes"
          herdr plugin install "$plugin" --yes 2>&1 || true
          list=$(herdr plugin list 2>/dev/null || true)
          if ! echo "$list" | grep -qF "github:$plugin@"; then
            echo "RETRY in 5s: $plugin"
            sleep 5
            herdr plugin install "$plugin" --yes 2>&1 || true
            list=$(herdr plugin list 2>/dev/null || true)
          fi
          echo "$list" | grep -qF "github:$plugin@" \
            || echo "WARN: install failed for $plugin (continuing)"
        done < ${pluginsFile}

        # Some Node plugins ship a pnpm-lock.yaml but declare no [[build]] step,
        # so herdr never installs their deps — the plugin clones successfully
        # but crashes at runtime on missing node_modules. For every installed
        # plugin matching that profile, run pnpm install explicitly.
        for dir in "$HOME"/.config/herdr/plugins/github/*/; do
          manifest=$(find "$dir" -name herdr-plugin.toml 2>/dev/null | head -1)
          [ -n "$manifest" ] || continue
          grep -q '\[\[build\]\]' "$manifest" && continue
          [ -f "$dir/pnpm-lock.yaml" ] || continue
          [ -d "$dir/node_modules" ] && continue
          echo "pnpm install for $(basename "$dir")"
          # cd into the plugin, never `pnpm --dir`: corepack resolves the pnpm
          # version from the CWD's packageManager field, so --dir still runs
          # corepack's default pnpm and pnpm then rejects the project's pinned
          # version with ERR_PNPM_BAD_PM_VERSION.
          ( cd "$dir" && corepack pnpm install --frozen-lockfile 2>&1 ) || true
          if [ ! -d "$dir/node_modules" ]; then
            echo "RETRY plain pnpm install for $(basename "$dir")"
            ( cd "$dir" && corepack pnpm install 2>&1 ) || true
          fi
          [ -d "$dir/node_modules" ] \
            || echo "WARN: pnpm install left no node_modules for $(basename "$dir") (continuing)"
        done
      '';
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
    };
  };
}
