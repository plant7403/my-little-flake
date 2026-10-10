-- nvim-tree.lua (the maintained nvim-tree fork — plain `nvim-tree` does not exist
-- in this nixpkgs, only `nvim-tree-lua`).
--
-- LAZY BY DESIGN, same reasoning as telescope: requiring nvim-tree eagerly cost
-- ~290 ms of a ~1.4 s startup for a tree the user may never open. `setup()` below
-- applies our defaults on first use, and nvimcfg.keymaps calls it immediately
-- before the toggle command, so the tree can never appear unconfigured.

local M = {}

local applied = false

---Apply our nvim-tree defaults exactly once, immediately before first toggle.
function M.setup()
  if applied then
    return
  end

  local ok, nvim_tree = pcall(require, "nvim-tree")
  if not ok then
    return
  end

  -- NOTE: nvim-tree.lua renamed several keys relative to the original nvim-tree.
  -- Git filtering lives under `git.enable` (not `git_ignore`), and the window
  -- option is `preserve_window_proportions` (plural). Passing the original names
  -- makes setup() print "Unknown option" on every startup and silently drop them.
  nvim_tree.setup {
    view = {
      width = 32,
      side = "left",
      -- Opening the tree must not steal width from the code window being read.
      preserve_window_proportions = true,
    },
    git = {
      enable = true,
    },
    filters = {
      dotfiles = false,
      -- Build outputs and interpreter caches: noise in a C/Python tree.
      custom = { ".git", ".venv", "__pycache__", "target", "result" },
    },
    renderer = {
      highlight_git = true,
      icons = {
        show = {
          -- Icons ON: the configured terminal font is SauceCodePro NFM (Nerd Font
          -- Mono patched) per home-manager/config/settings.toml, so the glyphs
          -- render correctly.
          git = true,
          file = true,
          folder_arrow = true,
        },
      },
    },
  }

  applied = true
end

return M