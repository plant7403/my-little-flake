-- Appearance: theme + statusline + bufferline.
--
-- Deliberately no rainbow parentheses, no animated statusline, no cursor glow:
-- every one of those costs measurable startup time and none of them help read C
-- or Python. "Beautiful" here means a coherent palette, a clear statusline, and
-- visible diagnostics.

pcall(function()
  local ok, catppuccin = pcall(require, "catppuccin")
  if ok then
    catppuccin.setup({
      flavour = vim.o.background == "light" and "latte" or "mocha",
      -- The terminal owns opacity (see home-manager/desktop/ghostty.nix and the
      -- alacritty settings); a transparent editor background here would fight it.
      transparent_background = false,
      integrations = {
        telescope = true,
        native_lsp = { enabled = true },
        which_key = true,
        treesitter = true,
        gitsigns = true,
        nvim_tree = true,
        lualine = true,
        bufferline = true,
        comment = true,
      },
    })

    -- catppuccin.setup only registers the flavour; without this the theme is never
    -- actually applied and nvim keeps its built-in colours.
    pcall(vim.cmd.colorscheme, "catppuccin")
  end
end)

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
        "diagnostics",
        { "filename", path = 1, symbols = { modified = " [+]", readonly = " [RO]" } },
      },
      lualine_x = { "encoding", "lsp" },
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
    diagnostic_indicator = function(count, level)
      return level == "error" and (" " .. count .. " ") or " "
    end,
    pickable = true,
    offsets = {
      { filetype = "NvimTree", text = "Explorer", highlight = "Directory", padding = 1 },
    },
  })
end)