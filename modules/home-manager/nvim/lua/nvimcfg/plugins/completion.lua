-- Completion: nvim-cmp wiring, the only place cmp mappings are allowed to live
-- (C1 -- keymaps.lua owns every global-mode mapping, this file owns nothing
-- outside cmp's own `mapping` tables).
--
-- Deliberately no `<CR>`-selects-the-highlight behaviour and no `completeopt`
-- fiddling here: options.lua owns 'completeopt', and cmp sets its own
-- `completion.completeopt` to "menu,menuone,noselect" (cmp/config/default.lua),
-- which is exactly the "first entry preselected but not inserted" feel.

pcall(function()
  local ok, cmp = pcall(require, "cmp")
  if not ok then
    return
  end

  local ok_luasnip, luasnip = pcall(require, "luasnip")
  if not ok_luasnip then
    luasnip = nil
  end

  -- Runtime glyph source. Never paste a Nerd Font codepoint into this file: see
  -- the note on the sign glyphs in diagnostics.lua for the same reasoning.
  local devicons = (function()
    local ok_di, di = pcall(require, "nvim-web-devicons")
    return ok_di and di or nil
  end)()

  local source_labels = {
    nvim_lsp = "[LSP]",
    luasnip = "[Snip]",
    buffer = "[Buf]",
    path = "[Path]",
  }

  cmp.setup({
    snippet = {
      expand = function(args)
        if luasnip then
          luasnip.lsp_expand(args.body)
        end
      end,
    },
    -- <CR> confirms WITHOUT selecting: confirming an entry you have not looked
    -- at inserts the wrong name. `completeopt=noselect` (set by cmp) means
    -- <CR> only ever confirms an entry you actually navigated to.
    mapping = cmp.mapping.preset.insert({
      ["<C-Space>"] = cmp.mapping.complete(),
      ["<C-e>"] = cmp.mapping.abort(),
      ["<CR>"] = cmp.mapping.confirm({ select = false }),
      ["<Tab>"] = cmp.mapping(function(fallback)
        if cmp.visible() then
          cmp.select_next_item()
        elseif luasnip and luasnip.expand_or_jumpable() then
          luasnip.expand_or_jump()
        else
          fallback()
        end
      end, { "i", "s" }),
      ["<S-Tab>"] = cmp.mapping(function(fallback)
        if cmp.visible() then
          cmp.select_prev_item()
        elseif luasnip and luasnip.jumpable(-1) then
          luasnip.jump(-1)
        else
          fallback()
        end
      end, { "i", "s" }),
    }),
    sources = cmp.config.sources({
      { name = "nvim_lsp", priority = 1000 },
      { name = "luasnip", priority = 750 },
    }, {
      { name = "buffer", priority = 500 },
      { name = "path", priority = 250 },
    }),
    formatting = {
      -- No "kind" column: it used to be a 29-entry table in which EVERY value
      -- was an empty string, so every single row rendered a blank cell.
      fields = { "abbr", "menu" },
      format = function(entry, vim_item)
        local source = entry.source and entry.source.name
        local kind = (entry.data and entry.data.kind) or entry.kind

        -- File entries (the `path` source) get a genuine per-file glyph pulled
        -- out of devicons at runtime: get_icon("main.c") resolves through the
        -- extension table to a 3-byte glyph + the DevIconC highlight. This is
        -- the one column where devicons genuinely has an answer.
        --
        -- LSP kinds are the opposite case: devicons 0.100 has no kind table at
        -- all (get_icon("Function") is nil for every kind, with or without
        -- `default`), because its tables only hold filenames and extensions.
        -- So the kind is rendered as its NAME, next to the source label --
        -- `foo(int)   Function  [LSP]` -- which is also what VS Code shows in
        -- place of a kind icon.
        if source == "path" and devicons and type(vim_item.abbr) == "string" then
          local icon = devicons.get_icon(vim_item.abbr, nil, { default = false })
          if icon and icon ~= "" then
            vim_item.abbr = icon .. " " .. vim_item.abbr
          end
        end

        local label = source_labels[source] or (source and ("[" .. source .. "]")) or ""
        vim_item.menu = (kind and (kind .. "  ") or "") .. label
        return vim_item
      end,
    },
    window = {
      completion = cmp.config.window.bordered(),
      documentation = cmp.config.window.bordered(),
    },
    experimental = {
      -- VS Code's inline grey suggestion. Only works against a real LSP source;
      -- the buffer/path sources simply contribute nothing here.
      ghost_text = true,
    },
  })

  cmp.setup.cmdline(":", {
    mapping = cmp.mapping.preset.cmdline(),
    sources = cmp.config.sources({
      { name = "path" },
    }, {
      { name = "cmdline" },
    }),
  })

  cmp.setup.cmdline("/", {
    mapping = cmp.mapping.preset.cmdline(),
    sources = {
      { name = "buffer" },
    },
  })
end)