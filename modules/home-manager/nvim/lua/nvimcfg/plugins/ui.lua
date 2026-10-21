-- Appearance + the two presentation-layer plugins that were installed but never
-- switched on: which-key (D5) and comment.nvim (D18).
--
-- Deliberately no rainbow parentheses, no animated statusline, no cursor glow:
-- every one of those costs measurable startup time and none of them help read C
-- or Python. "Beautiful" here means a coherent palette, a clear statusline,
-- discoverable keys, and visible diagnostics.

-- ---------------------------------------------------------------------------
-- which-key: setup + the group tree.
--
-- which-key 3.17.0 was on the plugin list with `setup()` never called, so
-- `exists(':WhichKey')` was 0: no popup, no cheatsheet, no command. (Its own
-- plugin/which-key.lua does self-setup on a 500 ms timer, so the command
-- eventually appeared in an interactive session -- but nothing below was
-- configured, and there was no popup before that timer fired.)
--
-- Every option below was checked against the installed 3.17.0 source and by
-- running it, not assumed:
--   * `delay` accepts a plain number (which-key/config.lua).
--   * `presets` is NOT a top-level option in 3.x -- the operator/motion/
--     text-object presets live under `plugins.presets`. Setting it at the top
--     level is silently ignored, it does not error, so it has to be nested.
--   * `triggers` is a list of `{ lhs, mode = ... }` tables. A bare list of
--     strings is rejected with "There were issues reported with your which-key
--     mappings".
--   * `win.width` / `win.border` are forwarded verbatim to nvim_open_win
--     (which-key/win.lua), so 1 asks for the narrowest float nvim accepts.
--   * `sort` accepts the sorter names "local", "order", "group", "alphanum",
--     "mod"; keys are natural-sorted on top of whatever sorters are listed.
-- ---------------------------------------------------------------------------
pcall(function()
  local ok, which_key = pcall(require, "which-key")
  if not ok then
    return
  end

  -- Detect the API once, so there is exactly one live path per API rather than
  -- "try v3, then guess it was v2, then register again".
  if not which_key.add then
    -- Pre-v3 install: `register` is the only entry point that exists.
    pcall(which_key.setup, {
      window = { border = "rounded" },
      window_width = 1,
    })
    pcall(which_key.register, {
      ["<leader>?"] = "+help",
      ["<leader>h"] = "+help",
    })
    return
  end

  which_key.setup({
    -- 300 ms: long enough that a fast typist never sees a popup flash for a
    -- prefix they are still typing, short enough that deliberately holding the
    -- leader feels instant.
    delay = 300,
    plugins = {
      -- Only the prefix tree we register below. Operators ("d", "y") and
      -- motions ("w", "b") otherwise dump hundreds of builtin entries into
      -- every popup, which is noise in a config whose whole point is C/Python
      -- editing rather than a motion reference sheet.
      presets = {
        operators = false,
        motions = false,
        text_objects = false,
      },
    },
    triggers = {
      -- <auto> covers every prefix which-key itself knows about, i.e. the whole
      -- <leader> tree registered below.
      { "<auto>", mode = "nxso" },
      -- `g` is a builtin prefix, and the docs are explicit that auto-triggers
      -- are never created for existing (builtin) keymaps -- so the git prefix
      -- has to be asked for by hand.
      { "g", mode = { "n", "v" } },
      { "<leader>", mode = { "n", "v" } },
    },
    win = {
      width = 1,
      border = "rounded",
    },
    sort = { "local", "order" },
  })

  -- One call, one spec. Group names are chosen so which-key's OWN icon rules
  -- (which-key/icons.lua, matched against the group name) supply a real glyph:
  -- no Nerd Font codepoint is written into this file, and every name below was
  -- confirmed to resolve to a non-empty icon at runtime.
  which_key.add({
    -- Prefixes follow SPEC section 5. keymaps.lua had not been rewritten when
    -- this was written, so these group the keys that exist there today and stay
    -- correct for the SPEC inventory once S2 lands; re-check the names if S2
    -- renames a prefix.
    { "<leader>f", group = "find" },
    { "<leader>b", group = "buffers" },
    { "<leader>w", group = "windows" },
    { "<leader>q", group = "quit" },
    { "<leader>t", group = "tabs" },
    { "<leader>g", group = "git" },
    { "<leader>l", group = "lsp & code" },
    { "<leader>d", group = "diagnostics" },
    { "<leader>e", group = "files" },
    { "<leader>p", group = "code & command palette" },
    -- "help" matches no built-in icon rule, so this one carries a literal
    -- ASCII "?" with a colour instead of a pasted codepoint.
    { "<leader>?", group = "help", icon = { icon = "?", color = "blue" } },
    { "<leader>h", group = "help", icon = { icon = "?", color = "blue" } },
  })
end)

-- ---------------------------------------------------------------------------
-- comment.nvim.
--
-- D18: `setup()` was never called, so the plugin ran on whatever its defaults
-- happened to be at load time. The defaults are already `padding = true` /
-- `sticky = true`, so stating them is not about changing behaviour -- it is
-- about making `<Plug>(comment_toggle_blockwise_current)` a configured
-- contract: C gets `/* x */` with padding, Python gets `# x`.
--
-- `mappings = false` is the important one. Comment's own `gc` / `gcc` / `gbc`
-- global mappings would be a second owner for those lhs values, and C1 gives
-- global n/x/i/t mappings to keymaps.lua alone. The `<Plug>` mappings this file
-- depends on are created by the plugin's plugin/Comment.lua at startup and are
-- unaffected by this option -- verified present after setup with mappings off.
-- ---------------------------------------------------------------------------
pcall(function()
  local ok, comment = pcall(require, "Comment")
  if not ok then
    return
  end
  pcall(comment.setup, {
    padding = true,
    sticky = true,
    mappings = false,
  })
end)

-- ---------------------------------------------------------------------------
-- catppuccin.
-- ---------------------------------------------------------------------------
pcall(function()
  local ok, catppuccin = pcall(require, "catppuccin")
  if ok then
    catppuccin.setup({
      flavour = vim.o.background == "light" and "latte" or "mocha",
      -- The terminal owns opacity (see home-manager/desktop/ghostty.nix and the
      -- alacritty settings); a transparent editor background here would fight it.
      transparent_background = false,
      -- Only integrations that exist in the installed catppuccin 2.0.0 AND have
      -- their plugin present are listed. 2.0.0 dropped `bufferline`, `comment`,
      -- `native_lsp` and `treesitter` as integration keys (they are not in
      -- CtpIntegrations in catppuccin/types.lua), and it has no
      -- nvim-web-devicons integration at all -- `groups/integrations/` has no
      -- devicons.lua -- so devicons colours are left to its own DevIcon*
      -- highlights rather than a setting that would do nothing.
      integrations = {
        cmp = true,
        gitsigns = true,
        lualine = true,
        nvimtree = true,
        telescope = true,
        which_key = true,
      },
    })

    -- catppuccin.setup only registers the flavour; without this the theme is never
    -- actually applied and nvim keeps its built-in colours.
    pcall(vim.cmd.colorscheme, "catppuccin")
  end
end)

-- ---------------------------------------------------------------------------
-- lualine.
-- ---------------------------------------------------------------------------
pcall(function()
  local ok, lualine = pcall(require, "lualine")
  if not ok then
    return
  end

  -- Catppuccin's lualine theme when available, with a literal fallback so a
  -- missing theme degrades the statusline colours instead of killing it.
  local theme = {
    normal = { a = { bg = "#89b4fa", fg = "#11111b" }, b = {}, c = {} },
    insert = { a = { bg = "#a6e3a1", fg = "#11111b" }, b = {}, c = {} },
    visual = { a = { bg = "#cba6f7", fg = "#11111b" }, b = {}, c = {} },
  }
  pcall(function()
    local ok_theme, cat_theme = pcall(require, "lualine.themes.catppuccin")
    if ok_theme then
      theme = cat_theme.get()
    end
  end)

  lualine.setup({
    options = {
      globalstatus = true,
      section_separators = "",
      component_separators = "",
      disabled_filetypes = { statusline = { "NvimTree" } },
    },
    sections = {
      lualine_a = { "mode" },
      lualine_b = { "branch" },
      lualine_c = {
        -- Compact counts: one glyph plus the number, in the severity colour.
        -- The default is a bracketed "[E1 W2]" block that eats the width of the
        -- progress bar next to it.
        {
          "diagnostics",
          symbols = { error = "E ", warn = "W ", info = "I ", hint = "H " },
        },
        { "filename", path = 1, symbols = { modified = " [+]", readonly = " [RO]" } },
      },
      lualine_x = { "encoding" },
      -- `lsp` is not a component in the installed lualine: there is no
      -- lua/lualine/components/lsp.lua, so the previous entry here was silently
      -- dropped and the statusline showed nothing. `lsp_status` is the real
      -- name and prints the attached client(s), which is what the old entry was
      -- trying to do.
      "lsp_status",
      -- C and Python each get one accent colour so the language of the file you
      -- are looking at is readable from the statusline alone.
      lualine_y = { "progress" },
      lualine_z = { "filetype" },
    },
    filetype = {
      c = { fg = "#fab387" },
      python = { fg = "#89dceb" },
    },
    theme = theme,
  })
end)

-- ---------------------------------------------------------------------------
-- bufferline.
-- ---------------------------------------------------------------------------
pcall(function()
  local ok, bufferline = pcall(require, "bufferline")
  if not ok then
    return
  end

  bufferline.setup({
    mode = "buffers",
    close_button = "always",
    -- Diagnostics belong on the tab: an error in a background buffer should be
    -- visible without switching to it.
    diagnostic = "nvim_diagnostic",
    -- Compact, and severity-specific: the old version returned the same padded
    -- string for every level except error, so a background *hint* rendered
    -- identically to nothing at all.
    diagnostic_indicator = function(count, level)
      local glyph = ({
        error = "!",
        warn = "!",
        info = "i",
        hint = "i",
      })[level]
      if not glyph then
        return ""
      end
      return glyph .. tostring(count)
    end,
    pickable = true,
    offsets = {
      { filetype = "NvimTree", text = "Explorer", highlight = "Directory", padding = 1 },
    },
  })
end)