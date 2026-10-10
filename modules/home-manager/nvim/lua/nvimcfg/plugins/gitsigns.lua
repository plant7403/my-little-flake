-- gitsigns.nvim.
--
-- Setup only. This file deliberately defines NO keymaps: <leader>gs/gr/gS/gR/gb/gp/gh
-- live in nvimcfg.keymaps with the rest of the contract. What it does publish is the
-- hunk-navigation table that keymaps.lua needs for the <leader>gh (`ih`) hunk text
-- object, which has no equivalent vim mapping.
pcall(function()
  local ok, gitsigns = pcall(require, "gitsigns")
  if not ok then
    return
  end

  gitsigns.setup({
    -- Off on purpose: inline blame re-renders on every cursor line change, which
    -- is both noisy and measurably slower in large C files. <leader>gb toggles it
    -- for the times you actually want to read it.
    current_line_blame = false,
    signcolumn = "yes",
    -- Line-level highlighting fights the C preprocessor and long Python lines;
    -- the hunk signs in the signcolumn carry the same information more quietly.
    numhl = false,
    -- Untracked files have no hunks to navigate; attaching only wastes work.
    attach_to_untracked = false,
    preview_config = { border = "single" },
  })

  -- Consumed by nvimcfg.keymaps for the <leader>gh (`ih`) hunk text object.
  -- Kept on a plain table rather than a vim global: a global would leak into the
  -- user's session and outlive this config.
  local nav = {
    hunk_prev = function()
      return gitsigns.nav_hunk("prev")
    end,
    hunk_next = function()
      return gitsigns.nav_hunk("next")
    end,
    -- Operator-pending entry point for `ih`: enters the hunk, then yanks/copies/
    -- deletes within it. gitsigns marks the region itself.
    hunk_text_object = function(motion)
      return gitsigns.select_hunk({ op = motion })
    end,
  }

  -- nvimcfg.keymaps reads this lazily, after every plugin file has loaded.
  vim.g.nvimcfg_gitsigns_nav = nav
end)