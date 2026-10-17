local M = {}

local tips = {
  { category = "General", items = {
    { key = "<leader>ht", desc = "Show this cheatsheet" },
    { key = "<leader>hh", desc = "Health check" },
    { key = "<C-s>", desc = "Save buffer" },
    { key = "<Esc>", desc = "Clear search highlight" },
  }},
  { category = "Find (Telescope)", items = {
    { key = "<leader>ff", desc = "Find files" },
    { key = "<leader>fg", desc = "Live grep" },
    { key = "<leader>fr", desc = "Resume last picker" },
    { key = "<leader>fb", desc = "Buffers" },
    { key = "<leader>fh", desc = "Help tags" },
    { key = "<leader>fp", desc = "Projects" },
  }},
  { category = "Git (Gitsigns)", items = {
    { key = "<leader>gs", desc = "Stage hunk" },
    { key = "<leader>gr", desc = "Reset hunk" },
    { key = "<leader>gS", desc = "Stage buffer" },
    { key = "<leader>gR", desc = "Reset buffer" },
    { key = "<leader>gb", desc = "Toggle blame" },
    { key = "<leader>gp", desc = "Preview hunk" },
    { key = "<leader>gh", desc = "Select hunk (ih)" },
  }},
  { category = "LSP", items = {
    { key = "gd", desc = "Go to definition" },
    { key = "gr", desc = "Go to references" },
    { key = "gI", desc = "Go to implementation" },
    { key = "K", desc = "Hover documentation" },
    { key = "<leader>la", desc = "Code action" },
    { key = "<leader>lf", desc = "Format buffer" },
    { key = "<leader>ll", desc = "Document symbols" },
    { key = "<leader>lr", desc = "Rename symbol" },
  }},
  { category = "Diagnostics", items = {
    { key = "<leader>ld", desc = "Diagnostic float" },
    { key = "<leader>ln", desc = "Diagnostics on this line" },
  }},
  { category = "Autocomplete", items = {
    { key = "<C-Space>", desc = "Trigger completion" },
    { key = "<Tab>", desc = "Next item / expand snippet" },
    { key = "<S-Tab>", desc = "Previous item / jump back" },
    { key = "<CR>", desc = "Confirm selection" },
    { key = "<C-e>", desc = "Abort completion" },
  }},
  { category = "Buffers & Windows", items = {
    { key = "<leader>bd", desc = "Close buffer" },
    { key = "<leader>w", desc = "Write buffer" },
    { key = "<leader>q", desc = "Quit window" },
    { key = "<C-w>h/j/k/l", desc = "Navigate windows" },
    { key = "<leader>e", desc = "Toggle file tree" },
  }},
  { category = "Editing", items = {
    { key = "<C-/>", desc = "Toggle line comment" },
    { key = "<C-_>", desc = "Open terminal" },
    { key = "<leader>tn", desc = "New tab" },
    { key = "<leader>tc", desc = "Close tab" },
    { key = "<leader>to", desc = "Previous tab" },
  }},
}

function M.show()
  local lines = { "Neovim Tips & Cheatsheet", string.rep("=", 40), "" }
  for _, section in ipairs(tips) do
    table.insert(lines, section.category)
    table.insert(lines, string.rep("-", #section.category))
    for _, item in ipairs(section.items) do
      table.insert(lines, string.format("  %-20s %s", item.key, item.desc))
    end
    table.insert(lines, "")
  end
  table.insert(lines, "Press q to close")

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_buf_set_option(buf, "modifiable", false)
  vim.api.nvim_buf_set_option(buf, "filetype", "markdown")

  local width = 50
  local height = math.min(#lines + 2, vim.o.lines - 4)
  local row = math.floor((vim.o.lines - height) / 2)
  local col = math.floor((vim.o.cols - width) / 2)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " Tips ",
    title_pos = "center",
  })

  vim.api.nvim_win_set_option(win, "wrap", false)
  vim.api.nvim_win_set_option(win, "number", false)
  vim.api.nvim_win_set_option(win, "relativenumber", false)
  vim.api.nvim_win_set_option(win, "signcolumn", "no")
  vim.api.nvim_win_set_option(win, "cursorline", true)

  vim.api.nvim_buf_set_keymap(buf, "n", "q", "<cmd>close<CR>", { noremap = true, silent = true })
  vim.api.nvim_buf_set_keymap(buf, "n", "<Esc>", "<cmd>close<CR>", { noremap = true, silent = true })
end

return M
