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
  programs.starship.enableBashIntegration = true;
  programs.starship.enableNushellIntegration = true;
  programs.starship.settings = {
    "cmd_duration" = {
      "format" = "[◄ $duration ](italic white)";
    };
    "rust" = {
      "format" = " [rs](italic) [$symbol$version]($style)";
      "symbol" = "⊃ ";
      "version_format" = "\${raw}";
      "style" = "bold red";
    };
    "swift" = {
      "version_format" = "\${raw}";
      "format" = " [sw](italic) [\${symbol}\${version}]($style)";
      "symbol" = "◁ ";
      "style" = "bold bright-red";
    };
    "aws" = {
      "style" = "bold blue";
      "symbol" = "▲ ";
      "disabled" = true;
      "format" = " [aws](italic) [$symbol $profile $region]($style)";
    };
    "c" = {
      "format" = " [$symbol($version(-$name))]($style)";
      "symbol" = "ℂ ";
    };
    "cpp" = {
      "symbol" = "ℂ ";
      "format" = " [$symbol($version(-$name))]($style)";
    };
    "git_status" = {
      "diverged" =
        "[◇ ▴┤[\${ahead_count}](regular white)│▿┤[\${behind_count}](regular white)│](italic bright-magenta)";
      "stashed" = "[◃◈](italic white)";
      "staged" = "[▪┤[$count](bold white)│](italic bright-cyan)";
      "format" =
        "([⎪$ahead_behind$staged$modified$untracked$renamed$deleted$conflicted$stashed⎥]($style))";
      "conflicted" = "[◪◦](italic bright-magenta)";
      "untracked" = "[◌◦](italic bright-yellow)";
      "modified" = "[●◦](italic yellow)";
      "renamed" = "[◎◦](italic bright-blue)";
      "deleted" = "[✕](italic red)";
      "style" = "bold italic bright-blue";
      "ahead" = "[▴│[\${count}](bold white)│](italic green)";
      "behind" = "[▿│[\${count}](bold white)│](italic red)";
    };
    "lua" = {
      "format" = " [lua](italic) [\${symbol}\${version}]($style)";
      "version_format" = "\${raw}";
      "symbol" = "⨀ ";
      "style" = "bold bright-yellow";
    };
    "bun" = {
      "format" = " [bun](italic) [◫ ($version)](bold bright-green)";
      "version_format" = "\${raw}";
    };
    "buf" = {
      "symbol" = "■ ";
      "format" = " [buf](italic) [$symbol $version $buf_version]($style)";
    };
    "pixi" = {
      "symbol" = "■ ";
      "format" = " pixi [$symbol$version ($environment )]($style)";
    };
    "java" = {
      "symbol" = "∪ ";
      "format" = " java [\${symbol}(\${version} )]($style)";
    };
    "$schema" = "https://starship.rs/config-schema.json";
    "battery" = {
      "full_symbol" = "█";
      "charging_symbol" = "[↑](italic bold green)";
      "discharging_symbol" = "↓";
      "unknown_symbol" = "░";
      "empty_symbol" = "▃";
      "display" = [
        {
          "style" = "italic bold red";
          "threshold" = 20;
        }
        {
          "threshold" = 60;
          "style" = "italic dimmed bright-purple";
        }
        {
          "threshold" = 70;
          "style" = "italic dimmed yellow";
        }
      ];
      "format" = "[ $percentage $symbol]($style)";
    };
    "git_branch" = {
      "format" = " [$branch(:$remote_branch)]($style)";
      "symbol" = "[△](bold italic bright-blue)";
      "style" = "italic bright-blue";
      "truncation_symbol" = "⋯";
      "truncation_length" = 11;
      "ignore_branches" = [
        "main"
        "master"
      ];
      "only_attached" = true;
    };
    "ruby" = {
      "symbol" = "◆ ";
      "version_format" = "\${raw}";
      "style" = "bold red";
      "format" = " [rb](italic) [\${symbol}\${version}]($style)";
    };
    "package" = {
      "symbol" = "◨ ";
      "style" = "dimmed yellow italic bold";
      "format" = " [pkg](italic dimmed) [$symbol$version]($style)";
      "version_format" = "\${raw}";
    };
    "elm" = {
      "format" = " elm [$symbol($version )]($style)";
      "symbol" = "◩ ";
    };
    "memory_usage" = {
      "symbol" = "▪▫▪ ";
      "format" = " mem [\${ram}( \${swap})]($style)";
    };
    "nim" = {
      "symbol" = "▴▲▴ ";
      "format" = " nim [$symbol($version )]($style)";
    };
    "character" = {
      "vimcmd_symbol" = "[■](italic dimmed green)";
      "vimcmd_replace_one_symbol" = "◌";
      "vimcmd_replace_symbol" = "□";
      "vimcmd_visual_symbol" = "▼";
      "format" = "$symbol ";
      "success_symbol" = "[◎](bold italic bright-yellow)";
      "error_symbol" = "[○](italic purple)";
    };
    "time" = {
      "disabled" = false;
      "format" = "[ $time]($style)";
      "time_format" = "%R";
      "utc_time_offset" = "local";
      "style" = "italic dimmed white";
    };
    "spack" = {
      "symbol" = "◇ ";
      "format" = " spack [$symbol$environment]($style)";
    };
    "env_var" = {
      "VIMSHELL" = {
        "format" = "[$env_value]($style)";
        "style" = "green italic";
      };
    };
    "localip" = {
      "ssh_only" = true;
      "format" = " ◯[$localipv4](bold magenta)";
      "disabled" = false;
    };
    "conda" = {
      "symbol" = "◯ ";
      "format" = " conda [$symbol$environment]($style)";
    };
    "dart" = {
      "symbol" = "◁◅ ";
      "format" = " dart [$symbol($version )]($style)";
    };
    "nix_shell" = {
      "pure_msg" = "[⌾](bold dimmed green)";
      "unknown_msg" = "[◌](bold dimmed yellow)";
      "style" = "bold italic dimmed blue";
      "symbol" = "✶";
      "format" = "[$symbol nix⎪$state⎪]($style) [$name](italic dimmed white)";
      "impure_msg" = "[⌽](bold dimmed red)";
    };
    "jobs" = {
      "format" = "[$symbol$number]($style) ";
      "style" = "white";
      "symbol" = "[▶](blue italic)";
    };
    "deno" = {
      "format" = " [deno](italic) [∫ $version](green bold)";
      "version_format" = "\${raw}";
    };
    "docker_context" = {
      "symbol" = "◧ ";
      "format" = " docker [$symbol$context]($style)";
    };
    "elixir" = {
      "symbol" = "△ ";
      "format" = " exs [$symbol $version OTP $otp_version ]($style)";
    };
    "julia" = {
      "format" = " jl [$symbol($version )]($style)";
      "symbol" = "◎ ";
    };
    "continuation_prompt" = "[▸▹ ](dimmed white)";
    "golang" = {
      "symbol" = "∩ ";
      "format" = " go [$symbol($version )]($style)";
    };
    "haskell" = {
      "symbol" = "❯λ ";
      "format" = " hs [$symbol($version )]($style)";
    };
    "format" = ''
      ($nix_shell$container$fill$git_metrics
      )$cmd_duration$hostname$localip$shlvl$shell$env_var$jobs$sudo$username$character'';
    "right_format" =
      "$singularity$kubernetes$directory$vcsh$fossil_branch$git_branch$git_commit$git_state$git_status$hg_branch$pijul_channel$docker_context$package$c$cpp$cmake$cobol$daml$dart$deno$dotnet$elixir$elm$erlang$fennel$fortran$golang$guix_shell$haskell$haxe$helm$java$julia$kotlin$gradle$lua$maven$nim$nodejs$bun$ocaml$opa$perl$php$pulumi$purescript$python$raku$rlang$red$ruby$rust$scala$solidity$swift$terraform$vlang$vagrant$xmake$zig$buf$conda$pixi$meson$spack$memory_usage$aws$gcloud$openstack$azure$crystal$custom$status$os$battery$time";
    "fill" = {
      "symbol" = " ";
    };
    "sudo" = {
      "symbol" = "⋈┈";
      "disabled" = false;
      "format" = "[$symbol]($style)";
      "style" = "bold italic bright-purple";
    };
    "username" = {
      "format" = "[⭘ $user]($style) ";
      "disabled" = false;
      "show_always" = false;
      "style_user" = "bright-yellow bold italic";
      "style_root" = "purple bold italic";
    };
    "git_metrics" = {
      "format" = "([▴$added]($added_style))([▿$deleted]($deleted_style))";
      "added_style" = "italic dimmed green";
      "deleted_style" = "italic dimmed red";
      "ignore_submodules" = true;
      "disabled" = false;
    };
    "nodejs" = {
      "detect_extensions" = [ ];
      "format" = " [node](italic) [◫ ($version)](bold bright-green)";
      "version_format" = "\${raw}";
      "detect_files" = [
        "package-lock.json"
        "yarn.lock"
      ];
      "detect_folders" = [
        "node_modules"
      ];
    };
    "python" = {
      "format" = " [py](italic) [\${symbol}\${version}]($style)";
      "symbol" = "[⌉](bold bright-blue)⌊ ";
      "version_format" = "\${raw}";
      "style" = "bold bright-yellow";
    };
    "add_newline" = true;
    "directory" = {
      "home_symbol" = "⌂";
      "truncation_length" = 2;
      "read_only" = " ◈";
      "use_os_path_sep" = true;
      "style" = "italic blue";
      "repo_root_style" = "bold blue";
      "truncation_symbol" = "□ ";
      "format" = "[$path]($style)[$read_only]($read_only_style)";
      "repo_root_format" =
        "[$before_root_path]($before_repo_root_style)[$repo_root]($repo_root_style)[$path]($style)[$read_only]($read_only_style) [△](bold bright-blue)";
    };
  };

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
