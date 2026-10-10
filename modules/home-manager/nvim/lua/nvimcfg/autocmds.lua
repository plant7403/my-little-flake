-- Auto commands that matter for this user, each with a why-comment.
-- All guards use pcall so absent features cannot break startup.
-- No generic autocmds — only the ones below.

local augroup = vim.api.nvim_create_augroup("nvimcfg", { clear = true })

-- Trim trailing whitespace on save for code filetypes. Markdown is excluded
-- INSIDE the callback: two trailing spaces are a hard line break there, so
-- trimming would corrupt the content.
--
-- The filetype check must be inside the callback, not at config-load time:
-- at load time `vim.bo.filetype` is still empty for the first buffer, so a
-- source-time check evaluated false and this autocmd was never registered.
local trim_fts = { "c", "cpp", "python", "lua", "html", "css", "javascript", "typescript" }
vim.api.nvim_create_autocmd("BufWritePre", {
  group = augroup,
  pattern = "*",
  callback = function()
    if not vim.tbl_contains(trim_fts, vim.bo.filetype) then
      return
    end
    local view = vim.fn.winsaveview()
    vim.cmd([[%s/\s\+$//e]])
    vim.fn.winrestview(view)
  end,
  desc = "trim trailing whitespace (excl. markdown)",
})

-- Create missing parent directories on save, so writing to a new path in a new
-- directory does not fail with E212.
vim.api.nvim_create_autocmd("BufWritePre", {
  group = augroup,
  pattern = "*",
  callback = function()
    if vim.bo.buftype ~= "" then
      return
    end
    local dir = vim.fn.fnamemodify(vim.fn.expand("%:p"), ":h")
    if dir ~= "" and vim.fn.isdirectory(dir) == 0 then
      vim.fn.mkdir(dir, "p")
    end
  end,
  desc = "mkdir -p parent directory on save",
})

-- Close scratch / help / quickfix buffers with :bd.
vim.api.nvim_create_autocmd("BufWipeout", {
  group = augroup,
  pattern = "*",
  callback = function()
    if vim.bo.buftype ~= "nofile" then
      return
    end
    -- A list buffer is the quickfix/location window itself; wiping it while it
    -- is the last window would take nvim down with it.
    if vim.bo.buflisted then
      return
    end
    vim.cmd("bd")
  end,
  desc = "close unlisted scratch/help buffers",
})

-- Highlight a yank briefly so you can see where the text came from. 200ms is
-- long enough to catch it, short enough not to linger on the next edit.
vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup,
  pattern = "*",
  callback = function()
    pcall(function()
      if vim.fn.hlexists("Yank") == 1 then
        vim.highlight.on_yank({ timeout = 200 })
      end
    end)
  end,
  desc = "highlight yank for 200ms",
})

-- Populate the quickfix list so :copen and <leader>ld see current diagnostics.
-- Deliberately does NOT `copen`: jumping the user into a quickfix window every
-- time a diagnostic arrives steals the cursor mid-edit.
vim.api.nvim_create_autocmd("DiagnosticChanged", {
  group = augroup,
  pattern = "*",
  callback = function()
    pcall(vim.diagnostic.setqflist)
  end,
  desc = "refresh quickfix list on diagnostic change (no window jump)",
})