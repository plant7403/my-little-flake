{ pkgs, lib, ... }:
{
  #home.file."${config.xdg.cacheHome}/oh-my-zsh/.keep".text = "";

  home.packages = [
    pkgs.mosh
    pkgs.tmux
    pkgs.zsh-bd
    pkgs.fzf
    pkgs.autojump
    pkgs.sqlite-interactive
    pkgs.zoxide
    pkgs.bat
  ];
  programs.man = {
    enable = true;
    generateCaches = true; # will take little time
  };
  programs.btop = {
    enable = true;
    settings = {
      # color_theme = "default";
      theme_background = false;
      vim_keys = true;
      shown_boxes = "proc cpu";
      rounded_corners = true;
      graph_symbol = "block";
      proc_sorting = "memory";
      proc_reversed = false;
      proc_gradient = true;
    };
  };
  programs.fzf = {
    enable = true;
    defaultCommand = "fd --type f";
  };
  programs.zoxide = {
    enableZshIntegration = true;
  };
  home.shell = {
    enableZshIntegration = true;
  };
  programs = {
    zsh = {
      enable = true;
      envExtra = ''
        umask 077
      '';
      #dotDir = "${config.xdg.configHome}/zsh";
      autosuggestion.enable = true;
      enableCompletion = true;
      enableVteIntegration = true;
      syntaxHighlighting.enable = true;
      historySubstringSearch.enable = true;
      autocd = true;

      shellAliases = {
        vim = "nvim";
        ls = "ls --color";
        ctrl-l = "clear";
        C-l = "ctrl-l";
        control-l = "clear";
        clean = "clear";
        r2 = "aws --profile r2 --endpoint-url https://03af1b41c1aa6fe21d9b3a645dca423e.r2.cloudflarestorage.com";
        cat = "bat";
      };

      initContent = lib.mkMerge [
        (lib.mkBefore ''
          HISTDB_FILE=''${XDG_DATA_HOME-$HOME/.local/share}/zsh/history.db

          # Do this early so fast-syntax-highlighting can wrap and override this
          if autoload history-search-end; then
            zle -N history-beginning-search-backward-end history-search-end
            zle -N history-beginning-search-forward-end  history-search-end
          fi
          autoload -Uz compinit && compinit
          autoload -U colors && colors
          #alias ls='ls -G'

          # history
          setopt share_history

          # globbing
          setopt extended_glob

          # zmv
          autoload -Uz zmv
          alias zcp='zmv -C'
          alias zln='zmv -L'

          # fewer keystrokes
          setopt auto_cd auto_pushd
          setopt menu_complete

          # fewer distractions
          unsetopt beep nomatch notify

          # neofetch
          cat /var/lib/rust-motd/motd

          # starship
          eval "$(starship init zsh)"
        '')
      ];

      history = {
        path = "\${XDG_DATA_HOME-$HOME/.local/share}/zsh/history";
        save = 1000500;
        size = 1000000;
        ignoreAllDups = true;
      };
      history.ignorePatterns = [
        "rm *"
        "pkill *"
        "cp *"
      ];
      #ANSI_MOTD_ART_DIR
      # With Oh-My-Zsh:
      oh-my-zsh = {
        enable = true;
        plugins = [
          "git"
          "sudo"
          "command-not-found"
          "z"
          "history"
          "systemd"
          "fzf"
        ];
      };
      plugins = [
        {
          name = "zsh-autosuggestions";
          file = "./share/zsh-autosuggestions/zsh-autosuggestions.zsh";
          src = pkgs.zsh-autosuggestions;
        }

        {
          name = pkgs.zsh-syntax-highlighting.pname;
          inherit (pkgs.zsh-syntax-highlighting) src;
        }
        {
          name = pkgs.zsh-fast-syntax-highlighting.pname;
          inherit (pkgs.zsh-fast-syntax-highlighting) src;
        }

        {
          name = pkgs.zsh-completions.pname;
          inherit (pkgs.zsh-completions) src;
        }
        {
          name = pkgs.zsh-history-substring-search.pname;
          inherit (pkgs.zsh-history-substring-search) src;
        }

        {
          name = pkgs.zsh-histdb.pname;
          inherit (pkgs.zsh-histdb) src;
        }
        {
          name = "you-should-use";
          src = pkgs.fetchFromGitHub {
            owner = "MichaelAquilina";
            repo = "zsh-you-should-use";
            rev = "2be37f376c13187c445ae9534550a8a5810d4361";
            sha256 = "0yhwn6av4q6hz9s34h4m3vdk64ly6s28xfd8ijgdbzic8qawj5p1";
          };
        }
        {
          name = "async";
          file = "async.zsh";
          src = pkgs.fetchFromGitHub {
            owner = "mafredri";
            repo = "zsh-async";
            rev = "3ba6e2d1ea874bfb6badb8522ab86c1ae272923d";
            sha256 = "3hhZXL8/Ml7UlkkHBPpS5NfUGB5BqgO95UvtpptXf8E=";
          };
        }
        /*
          {
                 name = "ansimotd";
                 file = "zsh-ansimotd.plugin.zsh";
                 src = pkgs.fetchFromGitHub {
                   owner = "yuhonas";
                   repo = "zsh-ansimotd";
                   rev = "2d1e85c75c8042182fe751f105a181043c4e9929";
                   hash = "sha256-VXB0JojkY9vl3iDTtjuHzDJkckK9yYf89I72La8L8v0=";
                 };
               }
        */
        {
          name = "zoxide"; # probably is already nixpkgs
          file = "zoxide.plugin.zsh";
          src = pkgs.fetchFromGitHub {
            owner = "ajeetdsouza";
            repo = "zoxide";
            rev = "f00fe0f0aeaeaf8fda48ca467c706a5174830b77";
            hash = "sha256-7WkVyUHKpeBS1OvDL4jCwNTNl0TTNznWvtrIzACnBt8=";
          };
        }
        {
          name = "fzf-tab";
          src = pkgs.zsh-fzf-tab;
          file = "share/fzf-tab/fzf-tab.plugin.zsh";
        }
        {
          name = "zoxide";
          src = pkgs.zoxide;
          file = "share/zoxide/zoxide.plugin.zsh";
        }

      ];
    };
  };

  #programs.starship.configPath

  programs.starship.enableInteractive = true;
  programs.starship.enableTransience = true;
  programs.starship.enable = true;
  programs.starship.enableZshIntegration = true;
  programs.starship.settings = {
      format = "$directory$all$cmd_duration$jobs$status$shell$line_break$env_var$username$sudo$character";
      right_format = "$battery$time";
      add_newline = true;
      character = {
        format = "$symbol ";
        success_symbol = "[●](bright-green)";
        error_symbol = "[●](red)";
        vicmd_symbol = "[◆](blue)";
      };
      sudo = {
        format = "[$symbol]($style)";
        style = "bright-purple";
        symbol = ":";
        disabled = false;
      };
      username = {
        style_user = "yellow bold";
        style_root = "purple bold";
        format = "[$user]($style) ▻ ";
        disabled = false;
        show_always = false;
      };
      directory = {
        home_symbol = "⌂";
        truncation_length = 2;
        truncation_symbol = "□ ";
        read_only = " △";
        use_os_path_sep = true;
        style = "bright-blue";
      };
      git_branch = {
        format = "[$symbol $branch(:$remote_branch)]($style) ";
        symbol = "[△](green)";
        style = "green";
      };
      git_status = {
        format = "($ahead_behind$staged$renamed$modified$untracked$deleted$conflicted$stashed)";
        conflicted = "[◪ ]( bright-magenta)";
        ahead = "[▲ [$count](bold white) ](green)";
        behind = "[▼ [$count](bold white) ](red)";
        diverged = "[◇ [$ahead_count](bold green)/[$behind_count](bold red) ](bright-magenta)";
        untracked = "[○ ](bright-yellow)";
        stashed = "[$count ](bold white)";
        renamed = "[● ](bright-blue)";
        modified = "[● ](yellow)";
        staged = "[● ](bright-cyan)";
        deleted = "[✕ ](red)";
      };
      deno = {
        format = "deno [∫ $version](blue ) ";
        version_format = "$major.$minor";
      };
      nodejs = {
        format = "node [◫ ($version)]( bright-green) ";
        detect_files = [ "package.json" ];
        version_format = "$major.$minor";
      };
      rust = {
        format = "rs [$symbol$version]($style) ";
        symbol = "⊃ ";
        version_format = "$major.$minor";
        style = "red";
      };
      package = {
        format = "pkg [$symbol$version]($style) ";
        version_format = "$major.$minor";
        symbol = "◫ ";
        style = "bright-yellow ";
      };
      nix_shell = {
        symbol = "⊛ ";
        format = "nix [$symbol$state $name]($style) ";
      };
      aws.disabled = true;
    };
  }

  home.persistence."/persist" = {
    directories = [
      #".cache/oh-my-zsh"
      # ".cache/nix-index"
      ".local/share/zsh"

    ];
    files = [
      #".config/zsh/.zsh_history"
      #".zsh_history"
    ];
  };
}
