{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.modules.nvim;
in
{
  options = {
    modules.nvim = {
      enable = lib.mkEnableOption "neovim configuration (programs.neovim + hand-written Lua)";
    };
  };

  # Hand-rolled programs.neovim instead of nvf (the previous approach here): nvf
  # pulls a large module graph and its binding defaults are deliberately unusual,
  # which fights the "normal editor muscle memory" goal. Neovim is 0.12 here, so
  # native `vim.lsp.enable` covers C and Python without lspconfig or null-ls.
  #
  # NB: this home-manager version exposes the option as `programs.neovim`;
  # `programs.nvim` no longer exists.
  config = lib.mkIf cfg.enable {
    home.packages = [
      pkgs.gram
      # C language server. There is no `pkgs.clangd` and no
      # `pkgs.llvmPackages.clangd` in this nixpkgs — clangd ships inside the
      # clang-tools wrapper, verified on this host: the live
      # /etc/profiles/per-user/inti/bin/clangd resolves to
      # ...-clang-tools-21.1.8/bin/clangd.
      pkgs.clang-tools
      # Python server + linter + formatter in one small Rust binary. Chosen over
      # pyright/basedpyright precisely because it does not drag nodejs into the
      # closure.
      pkgs.ruff
    ];

    programs.neovim = {
      enable = true;

      # MUST be the unwrapped package: home-manager applies its own wrapper to
      # splice in the plugins and treesitter parsers below. Passing the
      # already-wrapped `neovim` here fails to evaluate, because the wrapper reads
      # `.lua` off the package it is given.
      package = pkgs.neovim-unwrapped;
      defaultEditor = true;

      # This host's home.stateVersion predates the 26.05 flip, so neovim's
      # withPython3/withRuby default to true and emit an eval warning on every
      # rebuild. Set them explicitly. Both are false: nothing in this config is a
      # python/ruby neovim plugin, and skipping those wrappers keeps the closure
      # smaller.
      withPython3 = false;
      withRuby = false;
      viAlias = true;
      vimAlias = true;

      # Plugin list. All from the nixpkgs binary cache, so nothing is built here.
      #
      # Everything that must be visible on the runtimepath belongs HERE, not in
      # extraPackages: extraPackages only extends PATH/LUA_PATH.
      plugins = with pkgs.vimPlugins; [
        plenary-nvim
        telescope-nvim
        nvim-tree-lua
        nvim-web-devicons
        gitsigns-nvim
        which-key-nvim
        comment-nvim
        bufferline-nvim
        lualine-nvim
        catppuccin-nvim
        nvim-treesitter

        # Autocomplete: nvim-cmp + sources + snippet engine
        nvim-cmp
        cmp-nvim-lsp
        cmp-buffer
        cmp-path
        cmp-cmdline
        luasnip
        cmp_luasnip

        # Three plugins the Lua config ASSUMED but which were never declared
        # here. That is not a cosmetic omission: nothing on the runtimepath means
        # every `require` of them raised, and because those calls sit inside
        # `pcall` the failure was invisible — the feature simply never happened.
        # All three are pure-Lua vimplugin wrappers with an empty
        # `propagatedBuildInputs`, verified on this host, so none of them drags
        # nodejs (or any other toolchain) into the closure:
        #   nix-instantiate --eval -E '(import <nixpkgs> {}).vimPlugins.<x>.propagatedBuildInputs'
        #   → [ ]   for all three.
        #
        # conform-nvim — closes D3. `<C-S-f>` ran `require("conform")` and got
        #   nothing, so format was a no-op even though clang-format and ruff were
        #   already installed via home.packages above. Only the plugin wiring was
        #   missing. Setup lives in lua/nvimcfg/plugins/conform.lua.
        conform-nvim
        #
        # nvim-autopairs — the editing contract (brackets, quotes, and the
        #   <C-S-d>/<C-S-k> line operations around them) assumes paired editing
        #   that nothing ever installed, same failure mode as D3. Setup lives in
        #   lua/nvimcfg/plugins/autopairs.lua.
        nvim-autopairs
        #
        # persistence-nvim — closes D15. `sessionoptions` was configured in
        #   options.lua while nothing in the config ever called mksession or
        #   sourced a session, so the option was dead weight. This package is what
        #   makes `:PersistenceSave` / `:PersistenceLoad` real commands and what
        #   installs the VimLeavePre autosave. The directory it writes into is
        #   owned by lua/nvimcfg/plugins/persistence.lua (C7) and must not be
        #   named here.
        persistence-nvim

        # Treesitter PARSERS. These MUST be the `grammarPlugins.*` wrappers,
        # which emit `parser/<lang>.so` exactly where Neovim looks. Two
        # alternatives were measured and rejected on this host:
        #   * `nvim-treesitter.withPlugins` is a verified no-op in this nixpkgs —
        #     it returns the bare plugin path, so no parser ever arrives.
        #   * `tree-sitter-grammars.*` names its parser `parser`, not
        #     `parser/<lang>.so`, so Neovim never finds it.
        nvim-treesitter.grammarPlugins.c
        nvim-treesitter.grammarPlugins.python
        nvim-treesitter.grammarPlugins.vim

        # Treesitter highlight QUERIES (queries/<lang>/highlights.scm).
        #
        # The grammar plugins above are necessary but NOT sufficient: each ships
        # only parser/<lang>.so with no queries, so highlighting would silently do
        # nothing. tree-sitter-grammars is the package that carries the queries.
        #
        # Only python needs this: neovim-unwrapped already bundles parser/c.so and
        # parser/vim.so together with its own queries, verified on this host.
        #
        # tree-sitter-grammars exposes `queries/` at the package root, but Neovim
        # expects queries under queries/<lang>/, so a linkFarm puts them at the
        # path Neovim actually looks for.
        (pkgs.linkFarm "nvim-treesitter-queries-python" {
          "queries/python/highlights.scm" =
            "${pkgs.tree-sitter-grammars.tree-sitter-python}/queries/highlights.scm";
          "queries/python/tags.scm" = "${pkgs.tree-sitter-grammars.tree-sitter-python}/queries/tags.scm";
        })
      ];
    };

    # `force` so a hand-created ~/.config/nvim from an earlier experiment cannot
    # shadow the declarative config after a rebuild.
    #
    # NOTE: the previous ~/.config/nvim on this host was already broken (it aborted
    # on `colorscheme catppuccin-mocha`, E185) and is not referenced anywhere in
    # this repo. A copy was preserved at
    # ~/Documents/Notes/nvim-config-backup-2026-10-09 before this replaced it.
    xdg.configFile."nvim" = {
      source = ./nvim;
      recursive = true;
      force = true;
    };
  };
}
