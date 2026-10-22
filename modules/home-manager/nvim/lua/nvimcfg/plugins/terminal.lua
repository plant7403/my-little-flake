-- Terminal toggle. Closes D12, owns C6.
--
-- There is no toggleterminal in this plugin set (C8 forbids adding one), so this
-- drives core `:terminal` — which is also the vim-native muscle memory, and the
-- honest choice for a config whose whole premise is "no weird behaviour".
--
-- What this file adds over what was there is the actual TOGGLE. Three separate
-- mappings each ran a bare `:terminal`, so pressing any of them twice left two
-- terminal buffers open instead of one, while all three advertised themselves as
-- "toggle". One stateful function fixes all three call sites.
--
-- NO KEYS ARE BOUND HERE (C1): nvimcfg.keymaps owns every global mapping and
-- calls M.toggle() from `<C-_>` and `<C-\`>`.
--
-- Everything below is wrapped in pcall so this file can never abort startup or
-- raise out of a keymap.

local M = {}

---Window to return to when the terminal closes. nil means "pick one", which is
---the case for a terminal opened by any other route (`:terminal` typed by hand,
---`sp` from the cmdline, a plugin's own spawn).
---@type integer|nil
local return_to = nil

---Rows for the terminal window.
---
---Derived from `vim.o.lines` rather than hard-coded because the previous mapping
---asked for a literal `terminal 66x24`: that is wrong on every display but one and
---on a short window asks for a split taller than the screen exists. `vim.o.lines`
---always tracks the real terminal, so a fraction of it cannot be wrong.
---
---~30% of the height, floored at 10 rows so a prompt is always usable, and capped
---at half the screen so the code being read above stays visible.
---@return integer
local function rows()
  local ok, lines = pcall(function()
    return vim.o.lines
  end)
  if not ok or type(lines) ~= "number" or lines <= 0 then
    return 10
  end
  local height = math.floor(lines * 0.3)
  return math.max(10, math.min(height, math.floor(lines / 2)))
end

---True when the current buffer is a terminal buffer.
---@return boolean
local function in_terminal()
  local ok, buftype = pcall(function()
    return vim.bo.buftype
  end)
  return ok and buftype == "terminal"
end

---First window that is not showing a terminal buffer, used as a fallback target.
---@return integer|nil
local function first_normal_window()
  local ok, wins = pcall(vim.api.nvim_list_wins)
  if not ok then
    return nil
  end
  for _, win in ipairs(wins) do
    local got, buf = pcall(vim.api.nvim_win_get_buf, win)
    if got then
      local buf_ok, buftype = pcall(function()
        return vim.bo[buf].buftype
      end)
      if buf_ok and buftype ~= "terminal" then
        return win
      end
    end
  end
  return nil
end

---Open a terminal in a bottom split and focus it.
function M.open()
  pcall(function()
    local win = vim.api.nvim_get_current_win()
    -- Remember where to come back to BEFORE the split, or the "previous window"
    -- would be the terminal itself.
    return_to = win

    -- `botright <n>split` then a bare `terminal`: the split fixes the geometry and
    -- the terminal fills it. A single chained `botright 15split | terminal 100x15`
    -- would compute the size twice and can disagree with itself on a small screen.
    vim.cmd("botright " .. rows() .. "split")
    vim.cmd("terminal")

    -- Terminal keys are what the user pressed the toggle for; dropping them into
    -- insert mode is what a shell expects to receive.
    vim.cmd("startinsert")
  end)
end

---Close the terminal buffer and return to the window it was opened from.
function M.close()
  pcall(function()
    local buf = vim.api.nvim_get_current_buf()
    local target = return_to
    return_to = nil

    -- `:close` would leave an orphaned terminal buffer (and its pty) behind, so
    -- wipe the buffer itself: force is required because a running job makes the
    -- buffer 'modified'.
    vim.api.nvim_buf_delete(buf, { force = true })

    -- Wiping the buffer closed its window and Neovim picked some other window;
    -- move to the remembered one if it is still valid.
    if not (target and vim.api.nvim_win_is_valid(target)) then
      target = first_normal_window()
    end
    if target and vim.api.nvim_win_is_valid(target) then
      vim.api.nvim_set_current_win(target)
    end
  end)
end

---The one entry point C6 requires: toggle, never "open another one".
function M.toggle()
  pcall(function()
    if in_terminal() then
      M.close()
    else
      M.open()
    end
  end)
end

---Jump back to an already-open terminal, if there is one. Returns whether it did.
---@return boolean
function M.focus_last()
  local found = false
  pcall(function()
    local wins = vim.api.nvim_list_wins()
    for _, win in ipairs(wins) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype == "terminal" then
        -- Remember the window being left, not the terminal being entered: a
        -- later close() has to return to somewhere that is not a terminal.
        local previous = vim.api.nvim_get_current_win()
        vim.api.nvim_set_current_win(win)
        vim.cmd("startinsert")
        if not return_to then
          return_to = previous
        end
        found = true
        return
      end
    end
  end)
  return found
end

return M