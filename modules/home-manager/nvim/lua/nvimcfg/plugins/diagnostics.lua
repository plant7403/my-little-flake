-- Diagnostic presentation: signs, virtual text, underline, float.
--
-- Scope (C4): this file only decides HOW a diagnostic looks. Turning
-- diagnostics into a quickfix/loclist belongs to autocmds.lua, and opening
-- that list belongs to keymaps.lua -- neither is built here.

vim.diagnostic.config({
  virtual_text = {
    -- Empty prefix on purpose. The default glyph eats two cells and shoves the
    -- message right, which is unreadable once the message runs into the
    -- 100-column marker set in options.lua.
    prefix = "",
    -- Show the provider ("LSP", "ruff", ...) only when a buffer has more than
    -- one source. A lone diagnostic needs no attribution.
    source = "if_many",
    spacing = 4,
  },
  signs = true,
  underline = true,
  -- Never redraw while typing: the virtual text reflows on every keystroke and
  -- shoves the cursor column sideways.
  update_in_insert = false,
  severity_sort = true,
  float = {
    -- NOT focusable, deliberately. A focusable diagnostic float takes the
    -- cursor away from the buffer you were reading, which is the one thing
    -- vim.diagnostic.open_float() exists to avoid. Keep this false.
    focusable = false,
    style = "minimal",
    border = "rounded",
    source = "if_many",
    header = "",
    prefix = "",
  },
})

-- Sign glyphs for the signcolumn.
--
-- These four were all empty strings, so a diagnostic still PLACED a sign -- it
-- just rendered as a blank cell.
--
-- The fix is deliberately not a hand-typed Nerd Font codepoint. That is how the
-- table ended up empty in the first place, and a private-use codepoint pasted
-- into source is invisible to anyone reading the diff. nvim-web-devicons is
-- asked first, and measured on the version installed here (0.100) it cannot
-- answer: its tables only cover filenames and extensions, so
--   get_icon("DiagnosticError", nil, { default = false })  -> nil
--   get_icon("DiagnosticError", nil, { default = true })   -> the one generic
--     default glyph (U+F0F6), identical for all four severities.
-- Four identical glyphs are no more readable than four blanks, so the ASCII
-- fallbacks are used: one cell wide, correct in a stock Ghostty with no patched
-- font, and the severity colour still arrives through `texthl`.
local devicons = (function()
  local ok, di = pcall(require, "nvim-web-devicons")
  return ok and di or nil
end)()

local function devicon_for(severity)
  if not devicons then
    return nil
  end
  local icon = devicons.get_icon("Diagnostic" .. severity, nil, { default = false })
  -- Guard against the generic default glyph: it is the same pictograph for
  -- every unknown name, so it carries no severity information.
  if not icon or icon == "" or icon == devicons.get_default_icon().icon then
    return nil
  end
  return icon
end

local sign_fallbacks = {
  Error = "E",
  Warn = "W",
  Hint = "H",
  Info = "I",
}

for severity, fallback in pairs(sign_fallbacks) do
  local hl = "DiagnosticSign" .. severity
  vim.fn.sign_define(hl, {
    text = devicon_for(severity) or fallback,
    texthl = hl,
    numhl = hl,
  })
end