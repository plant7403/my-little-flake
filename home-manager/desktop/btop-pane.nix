{ pkgs, ... }:
let
  # Right-click action for Noctalia's system-stats summary widget. Keeps one
  # dedicated btop window (Alacritty app-id "btop-pane") and toggles it:
  #   - no window       -> spawn it as a tiled niri pane
  #   - window unfocused -> focus it
  #   - window focused   -> close it
  btopPane = pkgs.writeShellApplication {
    name = "btop-pane";
    runtimeInputs = with pkgs; [
      alacritty
      btop
      jq
      niri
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
      else
        niri msg action spawn -- \
          alacritty --class btop-pane,btop-pane --title btop -e btop
      fi
    '';
  };
in
{
  home.packages = [ btopPane ];
}
