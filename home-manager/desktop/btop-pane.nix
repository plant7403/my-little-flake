{ pkgs, ... }:
let
  # Focus watcher for the btop popup: closes the popup as soon as another
  # window takes focus (click outside), and exits when the popup goes away.
  watcher = pkgs.writeShellScript "btop-pane-watch" ''
    export PATH="${pkgs.lib.makeBinPath [ pkgs.jq pkgs.niri ]}:$PATH"
    target="$1"
    niri msg --json event-stream | while IFS= read -r event; do
      kind=$(jq -r "keys[0]" <<<"$event")
      case "$kind" in
        WindowFocusChanged)
          focused=$(jq -r ".WindowFocusChanged.id // empty" <<<"$event")
          if [[ "$focused" != "$target" ]]; then
            niri msg action close-window --id "$target" || true
            exit 0
          fi
          ;;
        WindowClosed)
          closed=$(jq -r ".WindowClosed.id // empty" <<<"$event")
          if [[ "$closed" == "$target" ]]; then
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
  # The spawned window is watched in the background and closes as soon as it
  # loses focus, so clicking anywhere outside behaves like a dropdown.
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

      window_id() {
        niri msg --json windows |
          jq -r '.[] | select(.app_id == "btop-pane") | .id' |
          head -n1
      }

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

      # Wait for the window to map so the watcher knows what to track.
      id=""
      for _ in $(seq 1 100); do
        id="$(window_id)"
        [[ -n "$id" ]] && break
        sleep 0.1
      done
      [[ -z "$id" ]] && exit 0

      # Detach the watcher so it outlives this script and dies with the popup.
      setsid --fork ${watcher} "$id" >/dev/null 2>&1 &
    '';
  };
in
{
  home.packages = [ btopPane ];
}
