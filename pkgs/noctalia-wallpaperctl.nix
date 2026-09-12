{
  lib,
  writeShellApplication,
  python3,
  glib,
  xdg-utils,
}:
writeShellApplication {
  name = "noctalia-wallpaperctl";
  runtimeInputs = [
    python3
    glib
    xdg-utils
  ];
  text = ''
    # noctalia-wallpaperctl — bar-button worker for the Noctalia wallpaper widgets.
    # Actions: toggle (freeze/unfreeze rotation), delete-current (trash + next),
    # reveal (open current wallpaper's folder in the file manager).
    # Gesture map: [widget.wallpaper] middle=delete-current, right=settings-toggle
    # (untouched); [widget.wallpaper-manager] left=toggle, middle=reveal,
    # right=settings-toggle. Adding another action: add a new case branch below
    # + document it in --help.
    set -u

    STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
    STATE_FILE="$STATE_DIR/settings.toml"
    WALLPAPER_DIR="$HOME/Pictures/Wallpapers"
    DRY_RUN="''${WALLPAPERCTL_DRY_RUN:-0}"
    for a in "$@"; do
      case "$a" in --dry-run | -n) DRY_RUN=1 ;; esac
    done

    usage() {
      echo "usage: noctalia-wallpaperctl {toggle|delete-current|reveal} [--dry-run]" >&2
      echo "  toggle          flip [wallpaper.automation] enabled in state file + config-reload" >&2
      echo "  delete-current  trash current wallpaper (inside ~/Pictures/Wallpapers only) + wallpaper-next" >&2
      echo "  reveal          open current wallpaper's folder in the file manager" >&2
      echo "Gestures: [widget.wallpaper] middle=delete-current, right=settings-toggle;" >&2
      echo "  [widget.wallpaper-manager] left=toggle, middle=reveal, right=settings-toggle." >&2
      echo "Note: default FM is nemo, which has no --select flag, so reveal opens" >&2
      echo "  the containing directory instead of selecting the file." >&2
    }

    need() {
      command -v "$1" >/dev/null 2>&1 || {
        echo "noctalia-wallpaperctl: required command '$1' not on PATH" >&2
        exit 127
      }
    }

    # Resolve the currently displayed wallpaper:
    # 1. focused-output connector via niri -> wallpaper-get <conn>
    # 2. bare wallpaper-get (default/effective path)
    # 3. state file [wallpaper.monitors.*] / [wallpaper.last] / [wallpaper.default]
    current_wallpaper() {
      local conn="" p=""
      if command -v niri >/dev/null 2>&1; then
        conn="$(niri msg focused-output 2>/dev/null | grep -oE '"[^"]+"' | head -1 | tr -d '"')"
        if [ -n "$conn" ]; then
          p="$(noctalia msg wallpaper-get "$conn" 2>/dev/null)" && [ -n "$p" ] && {
            echo "$p"
            return 0
          }
        fi
      fi
      p="$(noctalia msg wallpaper-get 2>/dev/null)" && [ -n "$p" ] && {
        echo "$p"
        return 0
      }
      python3 - "$STATE_FILE" <<'PYEOF'
    import sys, tomllib
    try:
        with open(sys.argv[1], "rb") as f:
            st = tomllib.load(f)
    except OSError:
        sys.exit(1)
    wp = st.get("wallpaper", {})
    for _name, mon in (wp.get("monitors", {}) or {}).items():
        if isinstance(mon, dict) and mon.get("path"):
            print(mon["path"])
            sys.exit(0)
    for key in ("last", "default"):
        sec = wp.get(key, {}) or {}
        if isinstance(sec, dict) and sec.get("path"):
            print(sec["path"])
            sys.exit(0)
    sys.exit(1)
    PYEOF
    }

    do_toggle() {
      need noctalia
      need python3
      if [ "$DRY_RUN" = "1" ]; then
        echo "[dry-run] would flip [wallpaper.automation] enabled in $STATE_FILE + 'noctalia msg config-reload'"
        exit 0
      fi
      [ -f "$STATE_FILE" ] || {
        echo "noctalia-wallpaperctl: state file missing: $STATE_FILE" >&2
        exit 1
      }
      NEW_STATE="$(python3 - "$STATE_FILE" <<'PYEOF'
    import os, re, sys, tempfile
    path = sys.argv[1]
    with open(path, encoding="utf-8") as f:
        lines = f.readlines()
    section_re = re.compile(r"^\s*\[(?P<name>[^\]]+)\]\s*$")
    key_re = re.compile(r"^(\s*enabled\s*=\s*)(true|false)(\s*(?:#.*)?)$")
    section = None
    flipped = None
    for i, line in enumerate(lines):
        m = section_re.match(line.rstrip("\n"))
        if m:
            section = m.group("name").strip()
            continue
        if section == "wallpaper.automation":
            k = key_re.match(line.rstrip("\n"))
            if k:
                flipped = "false" if k.group(2) == "true" else "true"
                lines[i] = k.group(1) + flipped + k.group(3) + "\n"
                break
    if flipped is None:
        print("noctalia-wallpaperctl: [wallpaper.automation] enabled key not found", file=sys.stderr)
        sys.exit(1)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".settings.toml.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.writelines(lines)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    print(flipped)
    PYEOF
      )" || exit 1
      echo "rotation enabled=$NEW_STATE"
      noctalia msg config-reload
    }

    do_delete_current() {
      need noctalia
      need gio
      need python3
      local target
      target="$(current_wallpaper)" || {
        echo "noctalia-wallpaperctl: could not resolve current wallpaper" >&2
        exit 1
      }
      # Guard: only ever touch files inside ~/Pictures/Wallpapers.
      local real_target real_dir
      real_target="$(realpath -m "$target")"
      real_dir="$(realpath -m "$WALLPAPER_DIR")"
      case "$real_target" in
        "$real_dir"/*) ;;
        *)
          echo "noctalia-wallpaperctl: REFUSING — outside $real_dir: $real_target" >&2
          exit 2
          ;;
      esac
      [ -f "$real_target" ] || {
        echo "noctalia-wallpaperctl: not a regular file (already gone?): $real_target" >&2
        exit 1
      }
      if [ "$DRY_RUN" = "1" ]; then
        echo "[dry-run] would trash: $real_target + 'noctalia msg wallpaper-next'"
        exit 0
      fi
      gio trash -- "$real_target" || exit 1
      echo "trashed: $real_target"
      # Shuffle history (wallpaper_shuffle.json) self-prunes: ShuffleState::pick()
      # erase_ifs seen-paths that are no longer among directory candidates, so no
      # manual pruning is needed after wallpaper-next re-scans the directory.
      noctalia msg wallpaper-next
    }

    do_reveal() {
      need noctalia
      need python3
      local target
      target="$(current_wallpaper)" || {
        echo "noctalia-wallpaperctl: could not resolve current wallpaper" >&2
        exit 1
      }
      # Guard: only ever reveal files inside ~/Pictures/Wallpapers (same as delete).
      local real_target real_dir dir
      real_target="$(realpath -m "$target")"
      real_dir="$(realpath -m "$WALLPAPER_DIR")"
      case "$real_target" in
        "$real_dir"/*) ;;
        *)
          echo "noctalia-wallpaperctl: REFUSING — outside $real_dir: $real_target" >&2
          exit 2
          ;;
      esac
      dir="$(dirname "$real_target")"
      if [ "$DRY_RUN" = "1" ]; then
        echo "[dry-run] would reveal: $real_target (open $dir in file manager)"
        exit 0
      fi
      # nemo (the default FM per xdg-mime) has no --select flag, so open the
      # containing directory. xdg-open respects the default FM (nemo.desktop).
      if command -v xdg-open >/dev/null 2>&1; then
        xdg-open "$dir" >/dev/null 2>&1 &
      elif command -v gio >/dev/null 2>&1; then
        gio open "$dir" >/dev/null 2>&1 &
      else
        echo "noctalia-wallpaperctl: no file manager launcher (xdg-open/gio) on PATH" >&2
        exit 127
      fi
      echo "revealed: $real_target (opened $dir)"
    }

    case "''${1:-}" in
      toggle) do_toggle ;;
      delete-current) do_delete_current ;;
      reveal) do_reveal ;;
      -h | --help | help) usage ;;
      *) usage && exit 2 ;;
    esac
  '';
  meta = with lib; {
    description = "Bar-button worker for Noctalia wallpaper widgets: freeze/unfreeze rotation, trash current wallpaper, reveal it in the file manager";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "noctalia-wallpaperctl";
  };
}
