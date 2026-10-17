# Declarative deskmat (Mod+Shift+Slash) config.
# Mirrors niri.nix binds — update this file when binds change.
# Also persists tealdeer cache for deskmat tldr integration.
{ ... }:
{
  xdg.configFile."deskmat/config.yaml".text = ''
    # ── Appearance ──────────────────────────────────────────────────────────────
    theme: monokai-pro

    # metheme override (from home-manager/config/stylix.json dark)
    colors:
      bg: "#27292e"
      bg_lighter: "#32363d"
      bg_card: "#32363d"
      bg_hover: "#4c4f5c"
      fg: "#EAF2FF"
      fg_dim: "#B0BCCC"
      fg_muted: "#7A6B7B"
      comment: "#685a67"
      red: "#ff29a8"
      orange: "#00f6d9"
      yellow: "#f0ffaa"
      green: "#0badff"
      cyan: "#00eaff"
      purple: "#8265ff"
      border: "#4c4f5c"
      border_dim: "#32363d"

    font_family: "SauceCodePro Nerd Font Mono"
    # gw5+10: ~10% darker with the system (was 0.40).
    opacity: 0.50

    # ── Layout ──────────────────────────────────────────────────────────────────
    default_expanded: "Launchers & System"
    cmd_width: 215
    desc_width: 195

    # ── Keybindings (overlay internal) ──────────────────────────────────────────
    keys:
      close: Escape
      expand_all: e
      collapse_all: c
      search: slash

    # ═══════════════════════════════════════════════════════════════════════════════
    # Commands — left and right columns
    # ═══════════════════════════════════════════════════════════════════════════════

    left:
      # ── Launchers ───────────────────────────────────────────────────────────────
      - category: "Launchers & System"
        accent: cyan
        sections:
          - title: "Applications"
            expanded: true
            groups:
              - name: "Terminals & Browsers"
                commands:
                  - cmd: "Super+T"
                    desc: "alacritty — terminal (Ghostty fallback)"
                    example: "opens Alacritty"
                  - cmd: "Super+G"
                    desc: "librewolf — browser"
                    example: "opens LibreWolf"
                  - cmd: "Super+D"
                    desc: "fuzzel — app launcher"
                    example: "fuzzel run dialog"
                  - cmd: "Alt+Tab"
                    desc: "window-switcher (noctalia)"
                    example: "switch between windows"

          - title: "Panels & UI"
            expanded: true
            groups:
              - name: "Noctalia Panels"
                commands:
                  - cmd: "Super+Space"
                    desc: "launcher panel"
                    example: "noctalia launcher"
                  - cmd: "Super+S"
                    desc: "control-center panel"
                    example: "noctalia control center"
                  - cmd: "Super+Comma"
                    desc: "settings toggle"
                    example: "noctalia settings"
                  - cmd: "Super+Y"
                    desc: "bar toggle"
                    example: "hide/show bar"
                  - cmd: "Super+O"
                    desc: "overview"
                    example: "niri overview"

              - name: "Scratchpads & Clipboard"
                commands:
                  - cmd: "Super+P"
                    desc: "scratchpad toggle"
                    example: "nirius scratchpad-toggle"
                  - cmd: "Super+E"
                    desc: "scratchpad show"
                    example: "nirius scratchpad-show"
                  - cmd: "Super+Ctrl+P"
                    desc: "follow mode"
                    example: "nirius toggle-follow-mode"
                  - cmd: "Super+Shift+V"
                    desc: "clipboard panel"
                    example: "noctalia clipboard"

              - name: "Notes & Bookmarks"
                commands:
                  - cmd: "Super+Shift+N"
                    desc: "notes panel"
                    example: "noctalia notes"
                  - cmd: "Super+Shift+O"
                    desc: "bookmarks panel"
                    example: "noctalia bookmarks"
                  - cmd: "Super+Shift+A"
                    desc: "animations picker"
                    example: "niri-animations picker"

              - name: "Power Tiers"
                commands:
                  - cmd: "Super+Shift+1"
                    desc: "tier ultra-tty (agents on-demand)"
                    example: "power-tier-switch ultra-tty"
                  - cmd: "Super+Shift+2"
                    desc: "tier adv-tty"
                    example: "power-tier-switch adv-tty"
                  - cmd: "Super+Shift+3"
                    desc: "tier basic-gui"
                    example: "power-tier-switch basic-gui"
                  - cmd: "Super+Shift+4"
                    desc: "tier full-beautiful"
                    example: "power-tier-switch full-beautiful"
                  - cmd: "Super+Shift+B"
                    desc: "cycle power tier"
                    example: "ultra→adv→basic→full"

          - title: "Utilities"
            groups:
              - name: "Info & Tools"
                commands:
                  - cmd: "Super+Alt+I"
                    desc: "window info"
                    example: "show focused window details"
                  - cmd: "Super+Alt+O"
                    desc: "copy JSON to opencode"
                    example: "copy window JSON + notify"
                  - cmd: "Super+Alt+L"
                    desc: "lock session"
                    example: "noctalia session lock"
                  - cmd: "Super+Alt+S"
                    desc: "orca screen reader"
                    example: "toggle orca"
                  - cmd: "Super+Shift+/"
                    desc: "deskmat (this sheet)"
                    example: "re-open cheat sheet"

              - name: "System"
                commands:
                  - cmd: "Super+Escape"
                    desc: "inhibit shortcuts"
                    example: "toggle keyboard inhibit"
                  - cmd: "Super+Shift+E"
                    desc: "quit niri"
                    example: "exit compositor"
                  - cmd: "Ctrl+Alt+Delete"
                    desc: "quit niri"
                    example: "exit compositor"
                  - cmd: "Super+Shift+P"
                    desc: "power off monitors"
                    example: "turn off displays"
                  - cmd: "Super+/"
                    desc: "cheatbind overlay"
                    example: "parsed niri cheatsheet"

      # ── Focus & Move ───────────────────────────────────────────────────────────
      - category: "Focus & Move"
        accent: green
        sections:
          - title: "Focus"
            expanded: true
            groups:
              - name: "Column & Window"
                commands:
                  - cmd: "Super+H / Left"
                    desc: "focus column left"
                    example: "move focus left"
                  - cmd: "Super+L / Right"
                    desc: "focus column right"
                    example: "move focus right"
                  - cmd: "Super+K / Up"
                    desc: "focus window up"
                    example: "move focus up"
                  - cmd: "Super+J / Down"
                    desc: "focus window down"
                    example: "move focus down"
                  - cmd: "Super+Home"
                    desc: "focus first column"
                    example: "jump to first column"
                  - cmd: "Super+End"
                    desc: "focus last column"
                    example: "jump to last column"

              - name: "Monitor"
                commands:
                  - cmd: "Super+Shift+arrows"
                    desc: "focus monitor"
                    example: "focus monitor left/right/up/down"
                  - cmd: "Super+Shift+HJKL"
                    desc: "focus monitor"
                    example: "H=left J=down K=up L=right"

              - name: "Workspace"
                commands:
                  - cmd: "Super+Page_Down / U"
                    desc: "focus workspace down"
                    example: "next workspace"
                  - cmd: "Super+Page_Up / I"
                    desc: "focus workspace up"
                    example: "previous workspace"
                  - cmd: "Super+1-9"
                    desc: "focus workspace N"
                    example: "Super+3 → workspace 3"
                  - cmd: "Super+WheelScrollDown"
                    desc: "focus workspace down"
                    example: "scroll down"
                  - cmd: "Super+WheelScrollUp"
                    desc: "focus workspace up"
                    example: "scroll up"
                  - cmd: "Super+WheelScrollRight"
                    desc: "focus column right"
                    example: "scroll right"
                  - cmd: "Super+WheelScrollLeft"
                    desc: "focus column left"
                    example: "scroll left"
                  - cmd: "Super+Shift+WheelScrollDown"
                    desc: "focus column right"
                    example: "shift+scroll"
                  - cmd: "Super+Shift+WheelScrollUp"
                    desc: "focus column left"
                    example: "shift+scroll"

          - title: "Move"
            expanded: true
            groups:
              - name: "Column & Window"
                commands:
                  - cmd: "Super+Ctrl+HJKL"
                    desc: "move column/window"
                    example: "Ctrl+arrow/HJKL"
                  - cmd: "Super+Ctrl+Home"
                    desc: "move to first column"
                    example: "jump to first"
                  - cmd: "Super+Ctrl+End"
                    desc: "move to last column"
                    example: "jump to last"

              - name: "Monitor"
                commands:
                  - cmd: "Super+Shift+Ctrl+arrows"
                    desc: "move to monitor"
                    example: "move to monitor left/right"
                  - cmd: "Super+Shift+Ctrl+HJKL"
                    desc: "move to monitor"
                    example: "H=left J=down K=up L=right"

              - name: "Workspace"
                commands:
                  - cmd: "Super+Ctrl+Page_Down / U"
                    desc: "move to workspace down"
                    example: "move column to next ws"
                  - cmd: "Super+Ctrl+Page_Up / I"
                    desc: "move to workspace up"
                    example: "move column to prev ws"
                  - cmd: "Super+Shift+Page_Down / U"
                    desc: "move workspace down"
                    example: "swap workspace order"
                  - cmd: "Super+Shift+Page_Up / I"
                    desc: "move workspace up"
                    example: "swap workspace order"
                  - cmd: "Super+Ctrl+WheelScrollDown"
                    desc: "move to workspace down"
                    example: "scroll"
                  - cmd: "Super+Ctrl+WheelScrollUp"
                    desc: "move to workspace up"
                    example: "scroll"
                  - cmd: "Super+Ctrl+WheelScrollRight"
                    desc: "move column right"
                    example: "scroll"
                  - cmd: "Super+Ctrl+WheelScrollLeft"
                    desc: "move column left"
                    example: "scroll"
                  - cmd: "Super+Ctrl+Shift+WheelScrollDown"
                    desc: "move column right"
                    example: "scroll"
                  - cmd: "Super+Ctrl+Shift+WheelScrollUp"
                    desc: "move column left"
                    example: "scroll"

              - name: "Workspace 1-9 (bugs)"
                commands:
                  - cmd: "Super+Ctrl+1-9"
                    desc: "⚠ likely bug (my-little-flake-zad)"
                    example: "all map to move-to-workspace-down"
                  - cmd: "Super+Shift+Ctrl+1-9"
                    desc: "⚠ likely bug (my-little-flake-zad)"
                    example: "all map to move-to-workspace-down"

      # ── Layout ─────────────────────────────────────────────────────────────────
      - category: "Layout"
        accent: purple
        sections:
          - title: "Column Management"
            expanded: true
            groups:
              - name: "Consume & Expel"
                commands:
                  - cmd: "Super+BracketLeft"
                    desc: "consume-or-expel left"
                    example: "absorb/expel window left"
                  - cmd: "Super+BracketRight"
                    desc: "consume-or-expel right"
                    example: "absorb/expel window right"
                  - cmd: "Super+Period"
                    desc: "expel from column"
                    example: "remove window from column"

              - name: "Column Width"
                commands:
                  - cmd: "Super+Minus"
                    desc: "column width -10%"
                    example: "shrink column"
                  - cmd: "Super+Equal"
                    desc: "column width +10%"
                    example: "grow column"
                  - cmd: "Super+R"
                    desc: "switch preset width"
                    example: "cycle preset column widths"
                  - cmd: "Super+Shift+R"
                    desc: "switch preset width (back)"
                    example: "cycle backwards"

              - name: "Window Height"
                commands:
                  - cmd: "Super+Shift+Minus"
                    desc: "window height -10%"
                    example: "shrink window height"
                  - cmd: "Super+Shift+Equal"
                    desc: "window height +10%"
                    example: "grow window height"
                  - cmd: "Super+Ctrl+Shift+R"
                    desc: "preset window height"
                    example: "cycle preset heights"
                  - cmd: "Super+Ctrl+R"
                    desc: "reset window height"
                    example: "restore default height"

          - title: "Window Modes"
            expanded: true
            groups:
              - name: "Maximize & Fullscreen"
                commands:
                  - cmd: "Super+F"
                    desc: "maximize column"
                    example: "expand to fill width"
                  - cmd: "Super+Shift+F"
                    desc: "fullscreen"
                    example: "fullscreen window"
                  - cmd: "Super+M"
                    desc: "maximize to edges"
                    example: "fill entire screen"
                  - cmd: "Super+Ctrl+F"
                    desc: "expand column width"
                    example: "expand to available width"

              - name: "Center"
                commands:
                  - cmd: "Super+C"
                    desc: "center column"
                    example: "center focused column"
                  - cmd: "Super+Ctrl+C"
                    desc: "center visible columns"
                    example: "center all visible columns"

              - name: "Floating & Tabbed"
                commands:
                  - cmd: "Super+B"
                    desc: "toggle floating"
                    example: "float/unfloat window"
                  - cmd: "Super+W"
                    desc: "toggle tabbed"
                    example: "tabbed display"
                  - cmd: "Super+Ctrl+Space"
                    desc: "switch layout"
                    example: "cycle layout mode"

    right:
      # ── Window Management ──────────────────────────────────────────────────────
      - category: "Window Management"
        accent: yellow
        sections:
          - title: "Window Actions"
            expanded: true
            groups:
              - name: "Close & Quit"
                commands:
                  - cmd: "Super+Q"
                    desc: "close window"
                    example: "close focused window"
                  - cmd: "Super+Shift+E"
                    desc: "quit niri"
                    example: "exit compositor"
                  - cmd: "Ctrl+Alt+Delete"
                    desc: "quit niri"
                    example: "exit compositor"

              - name: "Screenshots"
                commands:
                  - cmd: "Print"
                    desc: "screenshot"
                    example: "area select"

      # ── Media ──────────────────────────────────────────────────────────────────
      - category: "Media & Hardware"
        accent: orange
        sections:
          - title: "Audio"
            expanded: true
            groups:
              - name: "Playback"
                commands:
                  - cmd: "XF86AudioPlay"
                    desc: "playerctl play-pause"
                    example: "toggle playback"
                  - cmd: "Pause"
                    desc: "playerctl pause"
                    example: "pause only"
                  - cmd: "XF86AudioNext"
                    desc: "playerctl next"
                    example: "next track"
                  - cmd: "XF86AudioPrev"
                    desc: "playerctl previous"
                    example: "previous track"

              - name: "Volume"
                commands:
                  - cmd: "XF86AudioRaiseVolume"
                    desc: "volume up (noctalia)"
                    example: "noctalia msg volume-up"
                  - cmd: "XF86AudioLowerVolume"
                    desc: "volume down (noctalia)"
                    example: "noctalia msg volume-down"
                  - cmd: "XF86AudioMute"
                    desc: "volume mute (noctalia)"
                    example: "noctalia msg volume-mute"
                  - cmd: "Super+TouchpadScrollUp"
                    desc: "volume -0.02"
                    example: "touchpad scroll"
                  - cmd: "Super+TouchpadScrollDown"
                    desc: "volume +0.02"
                    example: "touchpad scroll"

              - name: "Microphone"
                commands:
                  - cmd: "XF86AudioMicMute"
                    desc: "mic mute toggle"
                    example: "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"

          - title: "Display"
            groups:
              - name: "Brightness"
                commands:
                  - cmd: "XF86MonBrightnessUp"
                    desc: "brightness up (noctalia)"
                    example: "noctalia msg brightness-up"
                  - cmd: "XF86MonBrightnessDown"
                    desc: "brightness down (noctalia)"
                    example: "noctalia msg brightness-down"
                  - cmd: "Shift+XF86MonBrightnessUp"
                    desc: "kbd backlight up"
                    example: "brightnessctl kbd_backlight"
                  - cmd: "Shift+XF86MonBrightnessDown"
                    desc: "kbd backlight down"
                    example: "brightnessctl kbd_backlight"

      # ── Debug ──────────────────────────────────────────────────────────────────
      - category: "Debug"
        accent: red
        sections:
          - title: "Niri Debug"
            expanded: false
            groups:
              - name: "Debug Toggles"
                commands:
                  - cmd: "Super+Shift+Ctrl+T"
                    desc: "debug: toggle tint"
                    example: "toggle-debug-tint"
                  - cmd: "Super+Shift+Ctrl+O"
                    desc: "debug: toggle opaque"
                    example: "debug-toggle-opaque-regions"
                  - cmd: "Super+Shift+Ctrl+D"
                    desc: "debug: toggle damage"
                    example: "debug-toggle-damage"

      # ── Extras ─────────────────────────────────────────────────────────────────
      - category: "Extras"
        accent: cyan
        sections:
          - title: "Application Keybinds"
            expanded: false
            groups:
              - name: "Ghostty"
                commands:
                  - cmd: "Ctrl+Z"
                    desc: "close surface (ghostty)"
                    example: "close tab/split"

              - name: "Alacritty"
                commands:
                  - cmd: "Ctrl+K"
                    desc: "form feed (alacritty)"
                    example: "clear screen"

              - name: "Xonsh shell"
                commands:
                  - cmd: "Ctrl+R"
                    desc: "history search"
                    example: "search shell history"
                  - cmd: "Ctrl+S"
                    desc: "ssh session"
                    example: "ssh quick-connect"
                  - cmd: "Ctrl+T"
                    desc: "file picker"
                    example: "select file"
                  - cmd: "Ctrl+G"
                    desc: "dir picker"
                    example: "select directory"
                  - cmd: "snip <cmd>"
                    desc: "trimmed output wrapper"
                    example: "single simple cmds only, never pipes/loops"

      # ── Editor (Zed, VSCode keymap) ──────────────────────────────────────────
      - category: "Editor (Zed)"
        accent: green
        sections:
          - title: "Zed Essentials"
            expanded: true
            groups:
              - name: "Navigate"
                commands:
                  - cmd: "Ctrl+P"
                    desc: "quick open file"
                    example: "fuzzy file finder"
                  - cmd: "Ctrl+Shift+P"
                    desc: "command palette"
                    example: "run any command"
                  - cmd: "Ctrl+G"
                    desc: "go to line"
                    example: "jump to line number"
                  - cmd: "F12"
                    desc: "go to definition"
                    example: "jump to symbol"
                  - cmd: "Alt+F12"
                    desc: "peek definition"
                    example: "inline preview"
                  - cmd: "Ctrl+Shift+F"
                    desc: "search in project"
                    example: "global text search"
                  - cmd: "Ctrl+Shift+E"
                    desc: "explorer panel"
                    example: "file tree focus"

              - name: "Edit"
                commands:
                  - cmd: "Ctrl+D"
                    desc: "select next occurrence"
                    example: "multi-cursor add"
                  - cmd: "Ctrl+Shift+L"
                    desc: "select all occurrences"
                    example: "edit all at once"
                  - cmd: "Ctrl+/"
                    desc: "toggle comment"
                    example: "comment line"
                  - cmd: "Alt+Up / Down"
                    desc: "move line"
                    example: "move current line"
                  - cmd: "Shift+Alt+F"
                    desc: "format document"
                    example: "run formatter"
                  - cmd: "F2"
                    desc: "rename symbol"
                    example: "rename everywhere"
                  - cmd: "Ctrl+."
                    desc: "quick fix"
                    example: "code actions"

              - name: "Panels"
                commands:
                  - cmd: "Ctrl+`"
                    desc: "terminal toggle"
                    example: "integrated terminal"
                  - cmd: "Ctrl+B"
                    desc: "sidebar toggle"
                    example: "hide/show sidebar"
                  - cmd: "Ctrl+,"
                    desc: "settings"
                    example: "open settings"
                  - cmd: "Ctrl+K Ctrl+S"
                    desc: "keyboard shortcuts"
                    example: "edit keybindings"

      # ── Git & jj ─────────────────────────────────────────────────────────────
      - category: "Git & jj"
        accent: yellow
        sections:
          - title: "Git Daily"
            expanded: false
            groups:
              - name: "Inspect"
                commands:
                  - cmd: "git status -sb"
                    desc: "short status + branch"
                    example: "what changed"
                  - cmd: "git log --oneline -10"
                    desc: "recent commits"
                    example: "last 10 one-liners"
                  - cmd: "git diff"
                    desc: "unstaged diff"
                    example: "review changes"
                  - cmd: "git diff --staged"
                    desc: "staged diff"
                    example: "review to-commit"

              - name: "Commit & Sync"
                commands:
                  - cmd: "git add <file>"
                    desc: "stage file (never -p headless)"
                    example: "stage for commit"
                  - cmd: "git commit -m \"msg\""
                    desc: "commit (never bare)"
                    example: "commit with message"
                  - cmd: "git pull --rebase"
                    desc: "pull + rebase"
                    example: "update branch"
                  - cmd: "git push"
                    desc: "push (work NOT done until this)"
                    example: "publish work"
                  - cmd: "git stash / pop"
                    desc: "shelve changes"
                    example: "park work temporarily"

              - name: "Branches & Worktrees"
                commands:
                  - cmd: "git switch -c <name>"
                    desc: "new branch"
                    example: "start feature lane"
                  - cmd: "git worktree add <path>"
                    desc: "linked worktree"
                    example: "parallel lane (mongols pattern)"
                  - cmd: "rad push / git push rad"
                    desc: "radicle mirror"
                    example: "publish to radicle"

          - title: "jj (jujutsu)"
            expanded: false
            groups:
              - name: "Basics"
                commands:
                  - cmd: "jj st"
                    desc: "status"
                    example: "working copy changes"
                  - cmd: "jj log"
                    desc: "commit graph"
                    example: "view history"
                  - cmd: "jj diff"
                    desc: "uncommitted diff"
                    example: "review changes"
                  - cmd: "jj desc -m \"msg\""
                    desc: "describe change"
                    example: "set commit message"
                  - cmd: "jj new"
                    desc: "new change on top"
                    example: "start next change"
                  - cmd: "jj squash"
                    desc: "fold into parent"
                    example: "amend parent"
                  - cmd: "jj undo"
                    desc: "undo last op"
                    example: "recover from mistake"

      # ── NixOS & Flake ────────────────────────────────────────────────────────
      - category: "NixOS & Flake"
        accent: purple
        sections:
          - title: "Rebuild & Deploy"
            expanded: false
            groups:
              - name: "Switch"
                commands:
                  - cmd: "nh os switch"
                    desc: "rebuild + activate (manual PIN)"
                    example: "primary deploy path"
                  - cmd: "sudo nixos-rebuild switch --flake ."
                    desc: "classic rebuild"
                    example: "needs FIDO PIN"
                  - cmd: "agent trigger"
                    desc: "nixos-rebuild-agent start"
                    example: "sudo -n systemctl start (no PIN)"
                  - cmd: "nix fmt"
                    desc: "format tree (nixfmt)"
                    example: "before commit"

              - name: "Flake"
                commands:
                  - cmd: "nix flake update"
                    desc: "bump all inputs"
                    example: "needs github token if rate-limited"
                  - cmd: "nix flake check"
                    desc: "eval + checks"
                    example: "CI-equivalent locally"
                  - cmd: "nix build .#<pkg>"
                    desc: "build custom package"
                    example: "nix build .#passless"
                  - cmd: "nix-collect-garbage -d"
                    desc: "delete old generations"
                    example: "free ESP + store"

              - name: "Inspect"
                commands:
                  - cmd: "readlink /nix/var/nix/profiles/system"
                    desc: "current generation"
                    example: "system-NNN-link"
                  - cmd: "nix store diff-closures"
                    desc: "compare generations"
                    example: "what changed"

      # ── Agents (bd / opencode) ───────────────────────────────────────────────
      - category: "Agents"
        accent: orange
        sections:
          - title: "Beads (bd)"
            expanded: false
            groups:
              - name: "Track"
                commands:
                  - cmd: "bd ready --json"
                    desc: "unblocked work"
                    example: "what can I do"
                  - cmd: "bd show <id>"
                    desc: "issue details"
                    example: "read before claim"
                  - cmd: "bd update <id> --claim"
                    desc: "claim atomically"
                    example: "start work"
                  - cmd: "bd close <id> --reason"
                    desc: "complete work"
                    example: "finish + reason"
                  - cmd: "bd dolt push / pull"
                    desc: "sync issue DB"
                    example: "before git push"

              - name: "Session Close"
                commands:
                  - cmd: "git pull --rebase"
                    desc: "sync first"
                    example: "avoid divergent push"
                  - cmd: "bd dolt push && git push"
                    desc: "push issues + code"
                    example: "work done only when pushed"
                  - cmd: "git status"
                    desc: "must show clean"
                    example: "verify nothing stranded"
  '';

  home.persistence."/persist" = {
    directories = [
      ".cache/tealdeer"
    ];
    files = [ ];
  };
}
