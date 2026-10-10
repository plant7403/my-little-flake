-- telescope-nvim.
--
-- LAZY BY DESIGN: requiring telescope eagerly cost ~290 ms of a ~1.4 s startup
-- (measured with --startuptime) for a picker that may never be opened in a
-- session. So nothing is required at startup here.
--
-- What we own is our DEFAULTS, which must be applied before the first picker
-- builds. `setup()` below does that, and nvimcfg.keymaps calls it immediately
-- before each picker invocation, so a picker is never reachable unconfigured.
--
-- NOTE: this version of telescope exports only `setup`, `load_extension` and
-- `register_extension` from init.lua — there is no `telescope.load()`.
--
-- This file owns ONLY the plugin defaults and the `projects` extension that
-- <leader>fp needs. The picker *invocations* (<leader>ff/fg/fr/fb/fh/fp) are
-- defined in nvimcfg.keymaps so the keymap contract stays in one file.

local M = {}

local applied = false

---Apply our telescope defaults exactly once, immediately before a picker opens.
function M.setup()
  if applied then
    return
  end

  local ok, telescope = pcall(require, "telescope")
  if not ok then
    return
  end

  telescope.setup {
    defaults = {
      prompt_position = "top",
      sorting_strategy = "good",
      -- Keep build artefacts and interpreter caches out of every picker: on a nix
      -- system these hold thousands of paths and drown out the real hits.
      file_ignore_patterns = {
        "%.git/",
        "%.jj/",
        "%.hg/",
        "%.venv/",
        "__pycache__/",
        "node_modules/",
        "/result",
        "/target",
        "/nix/store",
      },
    },
  }

  -- <leader>fp (recent project files) needs this extension; the others are built
  -- in. A missing/mismatched extension must not break the picker.
  pcall(telescope.load_extension, "projects")

  applied = true
end

return M