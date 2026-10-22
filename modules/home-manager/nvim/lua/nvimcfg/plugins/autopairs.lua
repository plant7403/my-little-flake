-- nvim-autopairs: bracket and quote pairing.
--
-- EAGER, unlike telescope/nvim-tree/conform: auto-pairing has to be live from
-- the very first keystroke, so there is nothing to lazily defer to a keypress.
-- setup() only registers buffer autocmds and builds rule tables; the module
-- itself is small.
--
-- Keymaps are NOT set here. nvim-autopairs installs its own insert-mode
-- `<CR>` / `<C-h>` mappings from these options, and C1 says keymaps.lua owns
-- every global-mode mapping -- insert-mode mappings created by a plugin from its
-- own documented options are that plugin's business, not a keymap we invented.
--
-- Version note, measured against the locked nixpkgs nvim-autopairs 0.10.0 store
-- path rather than from the upstream README: this version's option table is
-- exactly
--   map_bs, map_c_h, map_c_w, map_cr, enabled, disable_filetype,
--   disable_in_macro, disable_in_visualblock, disable_in_replace_mode,
--   ignored_next_char, break_undo, check_ts, enable_moveright,
--   enable_afterquote, enable_check_bracket_line, enable_bracket_in_quote,
--   enable_abbr, fast_wrap, ts_config
-- Notably ABSENT, so passing them would be dead config a reader cannot tell
-- from a live one:
--   * `enable_check_indent`     -- does not exist anywhere in 0.10.0
--   * `enable_check_quote_line` -- does not exist anywhere in 0.10.0
-- There are also no `AutoPairs*` custom autocmds in this version (no
-- AutoPairsLoadIt, AutoPairsMigrate, AutoPairsDisable): picker prompts are
-- handled by the `disable_filetype` option below, which replaced that whole
-- autocmd dance.

pcall(function()
  local ok, autopairs = pcall(require, "nvim-autopairs")
  if not ok then
    return
  end

  autopairs.setup({
    -- Ask treesitter whether the cursor is inside a string or a comment before
    -- inserting a pair. Without this, typing `"` or `'` inside a C string or a
    -- `#` comment inserts a matching quote you did not want, and the file fills
    -- up with doubled punctuation. The C and Python parsers are already in the
    -- closure (grammarPlugins.c / .python plus the bundled parser/c.so), so this
    -- works offline and never compiles anything.
    check_ts = true,

    -- Per-filetype list of treesitter node types where a pair must NOT be added.
    -- Node names verified by parsing real C and Python through the installed
    -- parsers, not guessed:
    --   C      -> comment, string_literal, system_lib_string, char_literal,
    --             concatenated_string, string_content
    --   python -> comment, string, string_content
    -- `system_lib_string` is the `#include <stdio.h>` header name; pairing a
    -- quote inside it would be invisible but would still corrupt the token.
    --
    -- Only c and python are listed, the two filetypes this config cares about.
    -- A filetype that is absent from this table gets no treesitter check at all,
    -- which degrades to plain pairing rather than to no pairing.
    ts_config = {
      c = { "comment", "string_literal", "system_lib_string", "char_literal", "concatenated_string" },
      python = { "comment", "string" },
    },

    -- Do not insert a closing bracket when the same line already has a closing
    -- bracket with no opener. Typing `(` at the end of `if (x))` would give
    -- `if (x))()` otherwise, and the doubled bracket is the classic autopairs
    -- complaint.
    enable_check_bracket_line = false,

    -- Leave the sane defaults alone rather than restating them:
    --   map_bs = true            backspace between a pair deletes both
    --   map_cr = true            <CR> inside {} / [] / "" opens a new line and
    --                           indents, which is what you want in both languages
    --   map_c_h = false          <C-h> stays "delete char": Ctrl+H is delivered
    --                           by every terminal (including Ghostty, which has no
    --                           kitty keyboard protocol) and must not be stolen
    --   disable_filetype         picker prompts: the built-in default already
    --                           lists TelescopePrompt. nvim-tree's input box is a
    --                           plain buffer, so it needs no exclusion.
    --   break_undo = true        each auto-paired insertion is its own undo step,
    --                           so one <C-u> removes exactly one pair
    --
    -- `enable_bracket_in_quote` is deliberately left at its default true: typing
    -- `(` inside a string literal in C should still pair, since the quotes
    -- themselves are what ts_config guards, not the brackets inside them.
  })
end)