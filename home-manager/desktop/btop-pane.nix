{ pkgs, lib, ... }:
let
  # Tiny layer-shell click catcher: a fullscreen transparent surface above
  # regular windows whose input region excludes the popup rect. Any click
  # outside the popup closes it. This gives real click-outside behavior even
  # with focus-follows-mouse enabled (hovering does nothing).
  grabber = pkgs.stdenv.mkDerivation {
    pname = "btop-pane-grab";
    version = "0.1";
    src = ./btop-pane-grab;
    nativeBuildInputs = [
      pkgs.pkg-config
      pkgs.wayland-scanner
      pkgs.wayland-protocols
    ];
    buildInputs = [ pkgs.wayland ];
    buildPhase = ''
      runHook preBuild
      # wlr-layer-shell references xdg_popup from xdg-shell, so generate both.
      wayland-scanner client-header \
        ${pkgs.wayland-protocols}/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml \
        xdg-shell-client-protocol.h
      wayland-scanner private-code \
        ${pkgs.wayland-protocols}/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml \
        xdg-shell-protocol.c
      wayland-scanner client-header \
        ${pkgs.wlr-protocols}/share/wlr-protocols/unstable/wlr-layer-shell-unstable-v1.xml \
        wlr-layer-shell-unstable-v1-client-protocol.h
      wayland-scanner private-code \
        ${pkgs.wlr-protocols}/share/wlr-protocols/unstable/wlr-layer-shell-unstable-v1.xml \
        wlr-layer-shell-unstable-v1-protocol.c
      $CC -O2 -Wall -Wextra -o btop-pane-grab btop-pane-grab.c \
        wlr-layer-shell-unstable-v1-protocol.c xdg-shell-protocol.c \
        $(pkg-config --cflags --libs wayland-client)
      runHook postBuild
    '';
    installPhase = ''
      install -Dm755 btop-pane-grab $out/bin/btop-pane-grab
    '';
  };

  # Watches the popup: cleans up the grabber when the popup closes, and closes
  # the popup when the user switches to another workspace (the layer surface is
  # per-output, so it would otherwise keep catching clicks on the new
  # workspace).
  watcher = pkgs.writeShellScript "btop-pane-watch" ''
    export PATH="${lib.makeBinPath [ pkgs.jq pkgs.niri ]}:$PATH"
    target="$1"
    grabber_pid="$2"
    target_ws="$3"

    cleanup() {
      kill "$grabber_pid" 2>/dev/null || true
    }

    if ! niri msg --json windows |
      jq -e --argjson id "$target" '.[] | select(.id == $id)' >/dev/null; then
      cleanup
      exit 0
    fi

    niri msg --json event-stream | while IFS= read -r event; do
      kind=$(jq -r "keys[0]" <<<"$event")
      case "$kind" in
        WindowClosed)
          closed=$(jq -r ".WindowClosed.id // empty" <<<"$event")
          if [[ "$closed" == "$target" ]]; then
            cleanup
            exit 0
          fi
          ;;
        WorkspaceActivated)
          ws=$(jq -r ".WorkspaceActivated.id // empty" <<<"$event")
          focused=$(jq -r ".WorkspaceActivated.focused // false" <<<"$event")
          if [[ "$focused" == "true" && -n "$ws" && "$ws" != "$target_ws" ]]; then
            niri msg action close-window --id "$target" || true
            cleanup
            exit 0
          fi
          ;;
      esac
    done
  '';

  # Right-click action for Noctalia's system-stats summary widget. Keeps one
  # dedicated btop window (Alacritty app-id "btop-pane") and toggles it:
  #   - no window        -> spawn it as a floating dropdown under the bar
  #   - window unfocused -> focus it
  #   - window focused   -> close it
  # While it is open, a click catcher dismisses it on any click outside.
  btopPane = pkgs.writeShellApplication {
    name = "btop-pane";
    runtimeInputs = with pkgs; [
      alacritty
      btop
      jq
      niri
      util-linux
    ];
    text = ''
      # Noctalia actions inherit the service environment, which can keep a
      # stale NIRI_SOCKET across a niri restart. Fall back to the newest live
      # socket in the runtime dir.
      if [[ -z "''${NIRI_SOCKET:-}" || ! -S "$NIRI_SOCKET" ]]; then
        newest=""
        for socket in /run/user/"$(id -u)"/niri.wayland-*.sock; do
          [[ -S "$socket" ]] || continue
          if [[ -z "$newest" || "$socket" -nt "$newest" ]]; then
            newest="$socket"
          fi
        done
        NIRI_SOCKET="$newest"
        export NIRI_SOCKET
      fi
      if [[ -z "''${NIRI_SOCKET:-}" || ! -S "$NIRI_SOCKET" ]]; then
        echo "btop-pane: no niri socket found" >&2
        exit 1
      fi

      windows="$(niri msg --json windows)"
      id="$(jq -r '.[] | select(.app_id == "btop-pane") | .id' <<<"$windows" | head -n1)"

      if [[ -n "$id" ]]; then
        if jq -e --argjson id "$id" \
          '.[] | select(.id == $id) | .is_focused' <<<"$windows" >/dev/null; then
          niri msg action close-window --id "$id"
        else
          niri msg action focus-window --id "$id"
        fi
        exit 0
      fi

      niri msg action spawn -- \
        alacritty --class btop-pane,btop-pane --title btop -e btop

      # Wait for the window to map, then read its real floating rect. Niri
      # reports floating positions in output-local logical pixels.
      win=""
      for _ in $(seq 1 100); do
        win="$(niri msg --json windows |
          jq -c '.[] | select(.app_id == "btop-pane")' | head -n1)"
        [[ -n "$win" ]] && break
        sleep 0.1
      done
      [[ -z "$win" ]] && exit 0

      id="$(jq -r '.id' <<<"$win")"
      ws="$(jq -r '.workspace_id // empty' <<<"$win")"
      x="$(jq -r '.layout.tile_pos_in_workspace_view[0] // empty | round' <<<"$win")"
      y="$(jq -r '.layout.tile_pos_in_workspace_view[1] // empty | round' <<<"$win")"
      w="$(jq -r '.layout.window_size[0] // empty' <<<"$win")"
      h="$(jq -r '.layout.window_size[1] // empty' <<<"$win")"
      x="''${x:-95}"
      y="''${y:-38}"
      w="''${w:-900}"
      h="''${h:-700}"

      # Transparent click catcher over everything except the popup.
      nohup ${grabber}/bin/btop-pane-grab \
        ${pkgs.niri}/bin/niri "$id" "$x" "$y" "$w" "$h" >/dev/null 2>&1 &
      grabber_pid=$!

      setsid --fork ${watcher} "$id" "$grabber_pid" "$ws" >/dev/null 2>&1 &
    '';
  };
in
{
  home.packages = [ btopPane ];
}
