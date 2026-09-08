# Declarative agent-manager (YoanWai/agent-manager) user config.
#
# agent-manager runs AI-agent sessions (opencode, claude, codex, grok, gemini,
# pi, hermes, command-code) on a private tmux server (`tmux -L agentmgr`) and
# reads ~/.config/agent-manager/config.toml (TOML). Missing fields/blocks are
# backfilled from built-in defaults at launch, so this file intentionally
# ships MINIMAL overrides only:
#   - upstream pane-rule regex improvements keep flowing (a shipped `rules`
#     array would pin stale regexes; upstream docs tell you to delete `rules`
#     to pick up new ones),
#   - the binary never needs to rewrite this file (store symlink stays valid).
#
# FIRST-ADOPTION TRAP (2026-09-03): home.persistence bind-mounts the persist
# dir OVER $HOME AFTER HM linkGeneration runs, so on the very first rebuild
# with this entry the fresh config.toml symlink lands in the shadowed real
# dir and the live (mounted) dir looks empty. Fix once by placing the store
# symlink into the persist dir (HM writes through the active mount on every
# later activation, so subsequent rebuilds self-maintain):
#   ln -s /nix/store/*-home-manager-files/.config/agent-manager/config.toml \
#     ~/.config/agent-manager/config.toml
# Side effect of that first rebuild: the pre-existing unmanaged state
# (stock config, old state.db session rows, hooks/) stays shadowed under the
# mount, harmless (~2 MB). The `stellar` group was re-created in the new db.
#
# What lives where:
#   - config.toml  -> managed here (this module, read-only store symlink)
#   - state.db (+shm/wal), hooks/, message-feed.json -> runtime state, WRITABLE,
#     persisted via home.persistence (see home-manager/persist.nix). Never
#     manage state.db declaratively.
#   - groups (e.g. `stellar`) -> runtime state in state.db, created once via
#     `agent-manager create-group stellar --directory /home/inti/my-little-flake`.
#     They survive rebuilds through persistence, not through this file.
#   - skills (opencode: clonedeps, codemap, deepwork, nixos, reflect, simplify,
#     verification-planning, worktrees, ...) -> live in ~/.config/opencode/skills
#     and are inherited automatically by every opencode session agent-manager
#     spawns. Nothing to wire here; .config/opencode is already persisted.
#   - MCP servers (mcp-nixos, context7, grafana, sops-mcp) -> configured in
#     home-manager/opencode.nix; spawned opencode sessions pick them up via
#     OPENCODE_CONFIG merge. Nothing to duplicate here.
{ lib, pkgs, ... }:
let
  tomlFormat = pkgs.formats.toml { };
  settings = {
    poll_interval = "2s";
    # `o`/`F3` opens a directory here. Chain when unset: $AGENT_MANAGER_EDITOR
    # -> GUI editors on PATH -> $VISUAL/$EDITOR (currently nano). Prefer zed.
    editor = "zed";
    tools = {
      # Primary CLI on stellar (home-manager managed, :3000 serve + web).
      opencode = {
        command = "opencode";
      };
      # Secondary CLI (imperative install, used via `claude-zen` wrapper through
      # oplire :8080; ANTHROPIC_BASE_URL is set by home-manager/programs.nix).
      claude = {
        command = "claude";
      };
      # Hermes Agent (declarative install via pkgs/hermes-agent.nix, oplire
      # :8080 wiring in home-manager/hermes.nix). Upstream tested default
      # launches the classic REPL with `--cli`; remaining fields (status
      # rules, prompt_mode send, session_store hermes, mcp hermes) backfill
      # from built-in defaults at launch.
      hermes = {
        command = "hermes --cli";
      };
      # Plain-shell tabs. Never offered by tool pickers; `space`/`C`/`f`
      # refuse them. Inherits tmux default-command (xonsh) from programs.tmux.
      terminal = {
        command = "";
        shell = true;
      };
    };
  };
in
{
  home.packages = [
    pkgs.agent-manager
    pkgs.tmux
    pkgs.git
  ];

  home.sessionVariables = {
    AGENT_MANAGER_EDITOR = "zed";
  };

  xdg.configFile."agent-manager/config.toml" = {
    force = true; # replace the stock first-run file on first rebuild
    source = tomlFormat.generate "agent-manager-config.toml" settings;
  };
}
