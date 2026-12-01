{
  home.persistence."/persist" = {
    # blocksort
    directories = [

      ".cache/thumbnails"
      ".local/share/keyrings"

      ".config/Bitwarden"
      ".config/Signal"
      ".local/share/Grayjay/"
      ".local/share/DBeaverData"
      ".local/share/Steam"
      ".steam"

      "Bitwig Studio"
      ".BitwigStudio"

      # paperwm/pingbot persist dropped 2026-09-14 (ydr): extensions
      # uninstalled, no GNOME Shell under niri.

      "VirtualBox VMs"
      ".config/VirtualBox/"
      ".local/share/PrismLauncher"
      "Downloads"
      ".config/transmission"

      "Projects"
      "Pak-Unity"

      # opencode state (db 324M+WAL, cache) - prevents wipe on btrfs rollback (issue my-little-flake-733)
      ".local/share/opencode"
      ".cache/opencode"
      ".local/state/opencode"
      ".config/opencode"

      # niri/noctalia (issue my-little-flake-8hn)
      ".config/niri"
      ".config/noctalia"
      ".local/state/noctalia"
      ".local/share/niri"

      # zed/easyeffects (thunderbird already in desktop/thunderbird.nix)
      ".config/zed"
      ".local/share/zed"
      ".config/FreeTube"
      ".local/share/firefoxpwa"

      # opencode-benchmark-dashboard (prompts, results, solutions)
      ".local/share/opencode-benchmark-dashboard"

      # beads state (.bt/ project registry, Dolt history)
      ".local/share/bt"
      ".config/bt"

      # passless FIDO2 authenticator (config, password store, local data)
      ".config/passless"
      ".local/share/passless"

      # agent-manager state (state.db/shm/wal, hooks, message-feed.json).
      # config.toml itself is declarative (agent-manager.nix); the directory
      # must persist so runtime state survives btrfs rollback.
      ".config/agent-manager"

      # hermes runtime state (sessions, skills, memory, auth.json, .env).
      # config.yaml itself is declarative (home-manager/hermes.nix); the
      # directory must persist so sessions survive btrfs rollback.
      ".hermes"

      # herdr agent multiplexer (sessions, worktrees, state)
      ".herdr"
      ".config/herdr"

      # agent-of-empires session manager (issue my-little-flake-py8):
      # sessions.json + profiles + scratch dirs + config.toml + debug.log
      # all live here (post-xdg_linux migration); worktrees are relative
      # (next to repos, covered by "Projects"), tmux socket is runtime.
      ".config/agent-of-empires"

      # user notes (rollback wipes unpersisted $HOME subdirs)
      "Documents/Notes"

      # lock-agent on-lock sweep state (reports, events.log, pid flags).
      # Task 8 ORACLE-HARDENING (c): btrfs rollback must not wipe failure memory.
      ".local/state/lock-agent"

      # lemma MCP memory server state (lemma.db, sessions, logs)
      ".lemma"

      # pi agent state (sessions, installed npm/git packages, auth.json,
      # models-store.json). Config itself is declarative (home-manager/pi.nix);
      # the directory must persist so sessions + packages survive rollback.
      ".pi"

      # omp (oh-my-pi fork) agent state (sessions, config.yml rewrites,
      # agent.db, models cache). Config/models declarative
      # (home-manager/omp.nix); directory persists so sessions survive
      # btrfs rollback (same pattern as .pi above).
      ".omp"

      # `lemma` only — NOT all of ~/.agents. Persisting the whole ~/.agents
      # dir makes it a bind-mount, which shadows ~/.agents/skills/<name> and
      # silently defeats home-manager/skills.nix: HM renders those skills into
      # the store but cannot write through the mount, so omp sees none of them
      # (verified 2026-10-11: all 14 absent while present in
      # home-manager-files). Narrow the mount to the one path HM does not
      # manage — lemma's live dir, written by lemma's own updater — so it
      # survives a btrfs rollback without shadowing the Nix-managed skills.
      # terminal-browser is a symlink into ~/.local/share/terminal-browser and
      # is re-created by that tool's installer, so it needs no persist entry.
      ".agents/skills/lemma"

      # claude (Claude Code) agent state (history.jsonl, projects/,
      # sessions/, file-history/, backups/, plugins/). Config is a real
      # file, not declarative, so the directory persists for the same
      # reason as .pi/.omp above: session history is unrecoverable work.
      ".claude"

      # power-tier-switch recorded tier (battery-profiles todo 8/12:
      # helper writes ~/.local/state/power-tier-switch/tier on every
      # tier apply/cycle; .local/state is NOT blanket-persisted — only
      # the entries listed here survive btrfs rollback).
      ".local/state/power-tier-switch"

      # opencode dispatcher logs (issue my-little-flake-d6f)
      ".local/state/opencode-dispatcher"
    ];
    # blocksort
    files = [

      #".screenrc"

      # ".z"

      # ".config/chromium/NativeMessagingHosts"

      #".nix-defexpr/channels_root"

      #".nix-defexpr/channels"
    ];
  };
}
