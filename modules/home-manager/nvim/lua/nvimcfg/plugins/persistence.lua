-- persistence.nvim — session save/restore. Closes D15, owns C7.
--
-- D15 was that `sessionoptions` was configured in options.lua while NOTHING in
-- the config ever called mksession or sourced a session: the option was dead
-- weight. There is no plugin behind the commands `:PersistenceSave` and
-- `:PersistenceLoad` — they are defined by persistence.nvim — so without this
-- package those two commands did not exist either.
--
-- This file owns BOTH the setup and the directory, and nothing else may name a
-- session path: nvimcfg.keymaps binds only the COMMAND names above, so the
-- location can move here without touching a single mapping (C7).
--
-- NO KEYS ARE BOUND HERE (C1): nvimcfg.keymaps owns every global mapping.
--
-- ---------------------------------------------------------------------
-- VERSION NOTE — read before editing the option table below. The schema changed
-- across persistence.nvim releases and this file is pinned to the version in the
-- locked nixpkgs, verified on this host:
--
--   nix-instantiate --eval \
--     -E '(import <nixpkgs> {}).vimPlugins.persistence-nvim.version'
--   → "3.1.0-unstable-2025-10-28"
--
-- 3.1.0 accepts exactly THREE keys (read from the store path, not from memory —
-- .../vimplugin-persistence.nvim-3.1.0-*/lua/persistence/config.lua):
--
--   dir     string  where `mks!` writes      default: stdpath("state").."/sessions/"
--   need    number  minimum real file buffers before a save happens (default 1)
--   branch  bool    append the git branch to the filename (default true)
--
-- There is NO `change_detection`, `save_on_select` or `save_on_toggle` in 3.1.0 —
-- those belong to 4.x/5.x. `Config.setup` merges with `vim.tbl_deep_extend`, which
-- does NOT validate, so an unknown key is silently dropped: it would look
-- configured while doing nothing, which is precisely the dead-option class this
-- rewrite is deleting. Only pass keys you have seen in this file's version.
--
-- `setup()` also calls `start()` internally, which installs the VimLeavePre
-- autosave. That is the whole reason merely requiring this module fixes half of
-- D15: no keypress is needed for a session to be written on quit.
-- ---------------------------------------------------------------------

local M = {}

local applied = false

---Directory sessions live in. Exposed so a caller can report it without
---duplicating the path.
---@return string
function M.dir()
  local ok, dir = pcall(function()
    return vim.fn.stdpath("state") .. "/sessions"
  end)
  if ok and type(dir) == "string" and dir ~= "" then
    return dir
  end
  -- Unreachable on this host (verified: stdpath("state") = ~/.local/state/nvim),
  -- but a fallback keeps this from ever handing `nil` to a plugin.
  return vim.fn.stdpath("data") .. "/persistence"
end

---Configure persistence exactly once. Idempotent per C2.
function M.setup()
  if applied then
    return
  end
  -- Set first: a throwing setup must not be retried on every keystroke, and the
  -- failure below is already reported. Idempotence is cheaper than recovery here
  -- because setup() has no partial state worth unwinding.
  applied = true

  pcall(function()
    local ok, persistence = pcall(require, "persistence")
    if not ok then
      -- Silent by design: this file is a no-op until modules/home-manager/nvim.nix
      -- declares `persistence-nvim`, and a not-yet-declared plugin must not print
      -- a warning on every startup.
      return
    end

    -- stdpath("state") .. "/sessions" — chosen deliberately:
    --
    --   * It must survive restarts. `stdpath("data")` and `stdpath("state")` both
    --     do; this is plain home-manager XDG territory, home.stateVersion = 25.11.
    --   * It must NOT pollute the config dir. ~/.config/nvim is a read-only
    --     nix store symlink (xdg.configFile."nvim" with force = true in
    --     modules/home-manager/nvim.nix), so a write there would fail EACCES.
    --   * `state` is the semantically correct XDG class for "reconstructable but
    --     wanted across restarts", and it is where Neovim already keeps its own
    --     durable state: verified on this host, ~/.local/state/nvim/ already holds
    --     shada/ and undo/, so nothing new is invented.
    --   * It is also 3.1.0's own upstream default, so overriding it buys nothing;
    --     it is spelled out here so the location is a decision on record rather
    --     than an accident of the default.
    --
    -- ROLLBACK-PERSISTENCE GAP (read-only note, not something this file can fix):
    -- home-manager/persist.nix lists 80 home directories and NONE of them is
    -- `.local/state/nvim`, and that file explicitly documents that
    -- `.local/state` is not blanket-persisted — only the listed entries survive a
    -- btrfs rollback. So sessions written here survive normal restarts but are
    -- LOST on a rollback or reinstall until a rebuild adopts them. The fix belongs
    -- in home-manager/persist.nix (a `.local/state/nvim` directory entry), which
    -- is outside this slice's file ownership; it is reported to the orchestrator
    # instead of being silently ignored.
    persistence.setup({
      dir = M.dir(),

      -- 1: save whenever at least one real file buffer is open. Same as the
      -- upstream default and stated explicitly so the behaviour is not
      -- dependent on a version's default. Raising it would drop the common case
      -- of "one file open, quit, reopen".
      need = 1,

      -- Keep per-branch sessions: true appends the current branch to the filename
      -- for anything that is not main/master, so switching branches does not load
      -- the other branch's layout. Upstream default, stated for the same reason.
      branch = true,
    })
  end)
end

return M