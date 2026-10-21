-- Auto commands that matter for this user, each with a why-comment.
-- Only the ones below: no generic autocmds, and every one of them earns its
-- place by fixing or enabling something the user can check.
--
-- This module owns three seams the rest of the config calls into
-- (nvimcfg.keymaps is a consumer, never a second builder):
--   * the diagnostics → quickfix bridge (C4)          M.refresh_quickfix
--   * the closed-file ring behind <C-S-t>              M.reopen_last / reopen_at
--   * the User NvimcfgSessionSave lifecycle event     (C7, for S5's plugin)
--
-- Guards use pcall only where the callee is genuinely optional — a plugin module
-- that another slice owns, or an :edit on a path that may no longer exist. A
-- pcall around core API would hide a real defect instead.

local M = {}

local augroup = vim.api.nvim_create_augroup("nvimcfg", { clear = true })

-- Diagnostics → quickfix bridge (contract C4, defect D7).
--
-- This is the ONLY place a quickfix list is ever built from diagnostics. The old
-- handler called `pcall(vim.diagnostic.setqflist)` with no arguments, which
-- populates nothing: the measured quickfix list stayed at 0 entries, so there
-- was no problems panel at all and <leader>dl / <leader>dL / <C-S-m> all opened
-- an empty window. `vim.diagnostic.setqflist()` is deliberately NOT used — the
-- items are assembled here so each entry carries the fields a problems panel
-- needs and so one buffer's list can be built without replacing the global one.
--
-- The panel is never opened automatically. Jumping the cursor into a list window
-- every time a diagnostic arrives steals it mid-edit, which is exactly the kind
-- of interruption this rewrite is removing.

local QF_TITLE = "nvimcfg: problems"

-- Errors and warnings only. INFO and HINT entries in a list you step through
-- with <leader>dn/<leader>dp are noise; the float still shows them on demand.
local qf_types = {
  [vim.diagnostic.severity.ERROR] = "E",
  [vim.diagnostic.severity.WARN] = "W",
}

local function buffer_items(bufnr)
  local items = {}
  -- Every namespace, not just the LSP one. Real diagnostics land in
  -- `nvim.lsp.diagnostic`, but a tree parser, a standalone linter, or a probe
  -- using its own namespace must all reach the panel too — filtering to one
  -- namespace would silently drop them. Namespaces are visited in sorted order
  -- so the list does not reshuffle between refreshes.
  local namespaces = vim.api.nvim_get_namespaces()
  local names = vim.tbl_keys(namespaces)
  table.sort(names)
  for _, name in ipairs(names) do
    for _, d in ipairs(vim.diagnostic.get(bufnr, { namespace = namespaces[name] })) do
      local qf_type = qf_types[d.severity]
      if qf_type then
        -- 0-indexed in the diagnostic API, 1-indexed in the quickfix API.
        local end_lnum = d.end_lnum or d.lnum
        local end_col = d.end_col or d.col
        items[#items + 1] = {
          bufnr = bufnr,
          lnum = d.lnum + 1,
          col = d.col + 1,
          end_lnum = end_lnum + 1,
          end_col = end_col + 1,
          text = d.message,
          type = qf_type,
          -- 'module' is the diagnostic source (which tool spoke), 'pattern' the
          -- diagnostic code (LSP error code or a rule name) when there is one.
          module = d.source or "",
          pattern = d.code ~= nil and tostring(d.code) or "",
        }
      end
    end
  end
  return items
end

---Quickfix items for one buffer, without touching any list. Exported so
---<leader>dq ("quickfix for this file") reuses this instead of rebuilding it.
---@param bufnr integer? defaults to the current buffer
---@return table[] items
function M.quickfix_for_buffer(bufnr)
  return buffer_items(bufnr or vim.api.nvim_get_current_buf())
end

---Rebuild the global problems list from every loaded, listed buffer.
---@return integer number of entries in the list
function M.refresh_quickfix()
  local items = {}
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].buflisted then
      for _, item in ipairs(buffer_items(bufnr)) do
        items[#items + 1] = item
      end
    end
  end

  -- Two calls on purpose: " " builds a brand new list from scratch (a zero-valued
  -- {list} means "new list"), then "r" writes the same items into the list that
  -- is now current. The net result is a fully replaced list whose title and
  -- length always agree with its contents — including the empty case, which is
  -- how an error you just fixed stops lingering in the panel.
  vim.fn.setqflist({}, " ", { title = QF_TITLE, items = items })
  vim.fn.setqflist({}, "r", { title = QF_TITLE, items = items })

  return #items
end

-- The primary trigger: the server published, changed or cleared diagnostics.
vim.api.nvim_create_autocmd("DiagnosticChanged", {
  group = augroup,
  pattern = "*",
  callback = function()
    M.refresh_quickfix()
  end,
  desc = "refresh quickfix list on diagnostic change (no window jump)",
})

-- A freshly opened buffer never fires DiagnosticChanged until something
-- publishes to it — which for a slow first LSP handshake, or for a filetype with
-- no server at all, can be never. These two events mean "there is something new
-- to show" and keep the panel populated without waiting for a publish.
vim.api.nvim_create_autocmd({ "BufWritePost", "FileType" }, {
  group = augroup,
  pattern = "*",
  callback = function()
    M.refresh_quickfix()
  end,
  desc = "rebuild quickfix list on buffer write and on filetype detection",
})

-- Once after startup, so diagnostics a startup plugin already produced are in the
-- list before the first <leader>dl instead of only after the next edit.
vim.api.nvim_create_autocmd("VimEnter", {
  group = augroup,
  pattern = "*",
  once = true,
  callback = function()
    M.refresh_quickfix()
  end,
  desc = "seed the quickfix list once after startup",
})

-- Yank flash (defect D6).
--
-- The old handler was gated on `hlexists("Yank") == 1`, and no colour scheme
-- defines a group with that literal name — the measured value was 0, so the
-- autocmd never highlighted anything. The gate is deleted rather than
-- compounded with a second condition.
--
-- `vim.hl.on_yank` is the 0.12-native entry point (`vim.highlight.on_yank` is
-- the legacy alias). 200 ms is long enough to catch where the text came from,
-- short enough not to linger into the next edit, and 'Search' is the existing
-- highlight group so no new colour has to be defined. The capability is checked
-- once at load: on a build without it nothing is registered, rather than
-- registering a callback that silently does nothing.
if vim.hl and vim.hl.on_yank then
  vim.api.nvim_create_autocmd("TextYankPost", {
    group = augroup,
    pattern = "*",
    callback = function()
      vim.hl.on_yank({ timeout = 200, higroup = "Search" })
    end,
    desc = "highlight yank for 200ms",
  })
end

-- Selection-scoped whitespace rendering.
--
-- 'list' is off by default (see options.lua) and switched on only while a visual
-- selection exists: markers on trailing spaces and tabs help exactly when you
-- are about to delete or reflow those characters, and are pure noise the rest of
-- the time. 'list' is a window-local option, so every window is visited; the
-- comparison is what keeps a CursorMoved handler from rewriting the option (and
-- forcing a redraw) on every keystroke.
local function set_list(enable)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.wo[win].list ~= enable then
      vim.wo[win].list = enable
    end
  end
end

-- `mode(1)` reports the current mode without consuming a pending operator, so it
-- is safe to call from CursorMoved. Covers v/V/<C-v> and their select variants
-- s/S/<C-s>.
local function in_visual_mode()
  local mode = vim.fn.mode(1)
  return mode:find("^[vVsS]") ~= nil or mode == "\22" or mode == "\19"
end

-- BufWinEnter is here so a window opened while a selection is already active
-- gets the markers too, rather than inheriting a stale per-window value.
vim.api.nvim_create_autocmd({ "ModeChanged", "BufWinEnter" }, {
  group = augroup,
  pattern = "*",
  callback = function()
    set_list(in_visual_mode())
  end,
  desc = "show whitespace markers while a visual selection exists",
})

-- Leaving visual mode, or dropping into insert, is where the markers have to go
-- back off. CursorMoved covers the rest: a mode change that never produced a
-- ModeChanged event, or a window whose per-window value drifted.
vim.api.nvim_create_autocmd({ "VisualLeave", "InsertEnter" }, {
  group = augroup,
  pattern = "*",
  callback = function()
    set_list(false)
  end,
  desc = "hide whitespace markers outside visual mode",
})

vim.api.nvim_create_autocmd("CursorMoved", {
  group = augroup,
  pattern = "*",
  callback = function()
    if not in_visual_mode() then
      set_list(false)
    end
  end,
  desc = "hide whitespace markers when no selection remains",
})

-- Format on save (contract C5, opt-in).
--
-- Default is OFF. A formatter that rewrites the file every time you save is a
-- change you cannot see coming, and its diff is hardest to read when you are
-- mid-thought. Opt in with `let g:nvimcfg_format_on_save = v:true` once you
-- trust the formatter for a filetype; `g:nvimcfg_no_format_on_save` beats it and
-- is the panic switch.
vim.api.nvim_create_autocmd("BufWritePre", {
  group = augroup,
  pattern = "*",
  callback = function()
    if vim.g.nvimcfg_format_on_save ~= true then
      return
    end
    if vim.g.nvimcfg_no_format_on_save == true then
      return
    end
    -- Terminals, quickfix, the file tree and plugin buffers are all
    -- buftype ~= "": running a formatter on them either fails or rewrites
    -- something that is not a file.
    if vim.bo.buftype ~= "" then
      return
    end
    -- The module belongs to nvimcfg.plugins.conform (another slice), so a
    -- missing file has to be a no-op: this handler runs on BufWritePre, where an
    -- error would block the save itself.
    local ok, conform = pcall(require, "nvimcfg.plugins.conform")
    if not ok or type(conform.format) ~= "function" then
      return
    end
    -- No pcall around the call itself: async = false means a formatter failure
    -- is a real defect, and swallowing it would write a half-formatted buffer as
    -- though it had been formatted cleanly.
    conform.format({ timeout_ms = 500, async = false })
  end,
  desc = "format on save (opt-in via g:nvimcfg_format_on_save)",
})

-- Closed-file ring, backing <C-S-t> "reopen last closed file".
--
-- keymaps.lua only calls reopen_last()/reopen_at(); this file is the single
-- owner of the history (C4 style: one builder, many consumers).
local CLOSED_MAX = 32
local closed_files = {} -- FIFO, oldest first

local function publish_closed()
  -- vim.g stores a COPY of a table, so the live list has to be re-assigned after
  -- every change or a later `require("nvimcfg.autocmds")` reads a stale one.
  vim.g.nvimcfg_closed_files = closed_files
end

local function remember_closed(bufnr)
  -- Terminals, quickfix and plugin buffers have no file to reopen.
  if vim.bo[bufnr].buftype ~= "" then
    return
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return
  end
  local path = vim.fn.fnamemodify(name, ":p")
  if path == "" then
    return
  end
  -- Re-opening the same file moves it to the newest slot rather than leaving two
  -- entries for it, so stepping back twice returns to the file before this one.
  for i = #closed_files, 1, -1 do
    if closed_files[i] == path then
      table.remove(closed_files, i)
    end
  end
  closed_files[#closed_files + 1] = path
  while #closed_files > CLOSED_MAX do
    table.remove(closed_files, 1)
  end
  publish_closed()
end

-- Both events: :bd drops the buffer from the list but leaves it loaded, while
-- :bw unloads it too. The ring should record the file either way, and the
-- de-duplication above makes the overlap harmless.
vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
  group = augroup,
  pattern = "*",
  callback = function(args)
    remember_closed(args.buf)
  end,
  desc = "remember closed files for reopen-last",
})

---The closed-file ring, oldest first.
---@return string[] absolute paths
function M.closed_files()
  return vim.deepcopy(closed_files)
end

local function pop_closed(index)
  local path = closed_files[index]
  if not path then
    return false
  end
  table.remove(closed_files, index)
  publish_closed()
  -- A ring entry can be stale (the file was deleted, or it is now a directory),
  -- so a failed :edit must not throw out of a keymap. The entry is dropped
  -- either way: this is a FIFO, not a retry queue.
  pcall(vim.cmd.edit, vim.fn.fnameescape(path))
  return true
end

---Reopen the most recently closed file. Backs <C-S-t>.
---@return boolean whether an entry was popped
function M.reopen_last()
  return pop_closed(#closed_files)
end

---Reopen the nth most recently closed file.
---@param index integer? defaults to the newest entry
---@return boolean whether an entry was popped
function M.reopen_at(index)
  return pop_closed(index or #closed_files)
end

-- Session persistence seam (contract C7, defect D15).
--
-- 'sessionoptions' was configured and nothing ever saved or loaded a session, so
-- it is gone from options.lua. The persistence plugin (nvimcfg.plugins.persistence)
-- owns its own directory and save policy; this file neither implements it nor
-- requires it. All it provides is the lifecycle event, re-emitted as a User
-- autocmd, so that module can hook on without this file knowing it exists.
vim.api.nvim_create_autocmd("VimLeavePre", {
  group = augroup,
  pattern = "*",
  callback = function()
    vim.api.nvim_exec_autocmds("User", { pattern = "NvimcfgSessionSave", modeline = false })
  end,
  desc = "announce VimLeavePre as User NvimcfgSessionSave",
})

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

return M
