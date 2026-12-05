{
  pkgs,
  lib,
  config,
  ...
}: # ### https://github.com/nix-community/home-manager/issues/1224 #####
let
  my_theme = pkgs.fetchFromGitHub {
    owner = "calebephrem";
    repo = "quantum-zsh";
    rev = "28cd3e651ba21434e9fcf3a473a0dee2f343842e";
    hash = "sha256-m1dqOd0kd5OkpTDStCeK/Ra/g1sDdSF1DIbJQCc2Uww=";
  };
  customDir = pkgs.stdenv.mkDerivation {
    name = "oh-my-zsh-custom-dir";
    phases = [ "buildPhase" ];
    buildPhase = ''
      mkdir -p $out/themes
      cp ${my_theme}/quantum.zsh-theme $out/themes/my_theme.zsh-theme
    '';
  };
  tmuxStatusInfo = pkgs.writeShellScript "tmux-status-info" ''
    #!/usr/bin/env bash
    set -euo pipefail
    bat=""
    for d in /sys/class/power_supply/BAT*; do
      [ -d "$d" ] || continue
      cap=$(cat "$d/capacity" 2>/dev/null || echo "?")
      status=$(cat "$d/status" 2>/dev/null || echo "")
      case "$status" in
        Charging) icon="⚡";;
        Full) icon="⚡";;
        *) icon="🔋";;
      esac
      bat="''${icon}''${cap}%"
      break
    done
    [ -z "$bat" ] && bat="AC"
    load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo "?")
    host=$(hostname 2>/dev/null || echo "?")
    echo "''${bat} | load ''${load} | ''${host}"
  '';
in
{
  #home.file."${config.xdg.cacheHome}/oh-my-zsh/.keep".text = "";

  programs.fish.enable = true;
  # programs.fzf.tmux.shellIntegrationOptions
  programs.fzf.tmux.enableShellIntegration = true;
  home.packages = [
    pkgs.mosh
    pkgs.zsh-bd
    pkgs.fzf
    pkgs.autojump
    pkgs.sqlite-interactive
    pkgs.zoxide
    pkgs.bat
    pkgs.cod
    #pkgs.eza
    pkgs.colorls
  ];
  programs.man = {
    enable = true;
    generateCaches = true; # will take little time
  };
  programs.btop = {
    enable = true;
    settings = {
      #color_theme = "default";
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

  programs.tmux = {
    enable = true;
    terminal = "tmux-256color";
    historyLimit = 50000;
    mouse = true;
    keyMode = "vi";
    escapeTime = 10;
    baseIndex = 1;
    clock24 = true;
    focusEvents = true;
    # false: `new-session -A -s 0` in tmux.conf spawned an extra session 0 on
    # every server start (scripts, continuum restore, herdr children).
    newSession = false;
    disableConfirmationPrompt = true;
    secureSocket = true;
    extraConfig = ''
      # Right-click menus must survive mouse release; tmux's MouseDown3
      # bindings omit -O, so they vanish as soon as the button is released.
      # Idempotent: skip bindings already carrying -O (config reloads).
      run-shell 'tmux list-keys -T root | sed -n "/MouseDown3/ { /display-menu -O/!s/display-menu /display-menu -O /; p; }" | tmux source-file /dev/stdin'
      # Truecolor + modern terminal features (tmux 3.4+ style, replaces ',*:Tc').
      set -as terminal-features ',*:RGB,*:hyperlinks,*:usstyle'
      set -as terminal-overrides ',*:Smulx=\E[4::%p1%dm'
      set -g extended-keys on
      set -g extended-keys-format csi-u
      set -g allow-passthrough on
      set -g set-clipboard on
      set -g detach-on-destroy off
      set -g display-time 2000
      set -g monitor-activity on
      set -g visual-activity off

      # Env hygiene: panes of an old server otherwise keep stale sockets
      # (agent, wayland, dbus, niri) from whatever started the server.
      set -g update-environment "DISPLAY WAYLAND_DISPLAY XAUTHORITY SSH_AUTH_SOCK SSH_AGENT_PID SSH_CONNECTION SSH_TTY DBUS_SESSION_BUS_ADDRESS NIRI_SOCKET XDG_CURRENT_DESKTOP XDG_SESSION_ID KRB5CCNAME"
      # Panes open in the current directory; r reloads config.
      bind c new-window -c "#{pane_current_path}"
      bind '"' split-window -v -c "#{pane_current_path}"
      bind % split-window -h -c "#{pane_current_path}"
      bind r source-file ~/.config/tmux/tmux.conf \; display "reloaded"
      bind -T copy-mode-vi v send -X begin-selection
      bind -T copy-mode-vi y send -X copy-selection-and-cancel

      # Renumber windows so closing one never leaves gaps.
      set -g renumber-windows on

      # Keep windows labelled by session/window/pane.
      set -g set-titles on
      set -g set-titles-string "#S:#I:#W"

      # Copy-mode scrollback search with fzf (fuzzback upstream expects /).
      # Everything else (resize, split, navigate) honours tilish defaults.

      # Keep session/status sane and light for a standby multiplexer.
      # (status-interval/history-limit are set below / via historyLimit.)

      # Pane spawn must be POSIX: some session managers create panes via
      # `exec bash <env-file>` and wait for the file to be deleted. When
      # default-shell is xonsh, xonsh's exec blocks consumption. Keep POSIX
      # shell for pane spawn, keep xonsh as interactive shell via
      # default-command.
      set -g default-shell "${pkgs.bash}/bin/bash"
      # System-wrapped xonsh (xontribs installed); bare pkgs.xonsh fails xontrib loads.
      set -g default-command "/run/current-system/sw/bin/xonsh"
      # Pane indexing: keep window at 1, force pane to 0 (some tooling
      # targets ^.0 before per-session overrides).
      set -g pane-base-index 0
      # Agent panes: keep output when a command exits, keep names stable for
      # scripts targeting windows, and survive sessions being churned.
      set -g remain-on-exit on
      set -g automatic-rename off
      set -g allow-rename off
      set -g exit-empty off

      # Status-right: battery/load/hostname (tmuxStatusInfo script) + clock.
      # Refreshed every 15s so the energy-saving TTY/herdr tiers still have
      # at-a-glance power/load visibility without a GUI bar.
      set -g status-interval 15
      set -g status-right "#[fg=#585b70,bg=#1e1e2e] #(${tmuxStatusInfo}) | %Y-%m-%d %H:%M "
      set -g status-right-length 160
    '';
    plugins = with pkgs; [
      {
        plugin = tmuxPlugins.resurrect;
        extraConfig = "set -g @resurrect-strategy-nvim 'session'";
      }
      {
        plugin = tmuxPlugins.continuum;
        extraConfig = ''
          set -g @continuum-restore 'on'
          set -g @continuum-save-interval '60' # minutes
        '';
      }
      {
        plugin = tmuxPlugins.tilish;
        #extraConfig = "test ";
      }

      tmuxPlugins.tmux-which-key

      {
        plugin = tmuxPlugins.fuzzback;
        extraConfig = ''
          set -g @fuzzback-popup 1
          set -g @fuzzback-popup-size '90%'
          set -g @fuzzback-fzf-colors 'bg+:#313244,pointer:#f5c2e7,info:#a6e3a1,hl:#cba6f7,hl+:#89b4fa,gutter:#1e1e2e'
        '';
      }
      {
        plugin = tmuxPlugins.tmux-thumbs;
        extraConfig = "";
      }
      {
        plugin = tmuxPlugins.dotbar;
        extraConfig = ''
          # supposing you use catppuccin moccha
          set -g @tmux-dotbar-bg "#1e1e2e"
          set -g @tmux-dotbar-fg "#585b70"
          set -g @tmux-dotbar-fg-current "#cdd6f4"
          set -g @tmux-dotbar-fg-session "#9399b2"
          set -g @tmux-dotbar-fg-prefix "#cba6f7"

          set -g @tmux-dotbar-position top

          # Move session indicator to the right (defaults to "left")
          set -g @tmux-dotbar-session-position "right"

          # Change the text (default to " #S ") while keeping the prefix highlight logic
          set -g @tmux-dotbar-session-text "[#S]"

          set -g @tmux-dotbar-ssh-icon '󰌘'
          set -g @tmux-dotbar-ssh-icon-only false
          set -g @tmux-dotbar-ssh-enabled true
        '';
      }
    ];
  };
  # programs.atuin = {
  # enable = true;
  # daemon.enable = true;
  # themes = {
  # "my-theme" = {
  # theme.name = "My Theme";
  # colors = {
  # Base = "#22233c";
  # Title = "#FFFFFF";
  # };
  # };
  # };
  #
  # };
  programs.zsh = {
    enable = true;
    envExtra = ''
      umask 077
      # EXA_API_KEY for the coding tool (build-with-exa skill, rg76): lazy sops
      # read, explicit env wins; silent empty until owner adds exa/api-key via
      # sops + rebuilds. Value never printed (length checks only).
      export EXA_API_KEY="''${EXA_API_KEY:-$(cat /run/secrets/exa-api-key 2>/dev/null || true)}"
    '';
    dirHashes = {
      docs = "${config.home.homeDirectory}/Documents";
      vids = "${config.home.homeDirectory}/Videos";
      dl = "${config.home.homeDirectory}/Downloads";
      flake = "${config.home.homeDirectory}/my_little_flake";
      pa = "${config.home.homeDirectory}/Pak-Unity/pak-unity-flake";
    };

    #dotDir = "${config.xdg.configHome}/zsh";
    autosuggestion.highlight = "fg=#ad00ad,bg=cyan,bold,underline";
    autosuggestion.enable = true;
    enableCompletion = true;
    enableVteIntegration = true;
    syntaxHighlighting.enable = true;
    #zprof.enable = true;
    historySubstringSearch.enable = true;
    autocd = true;

    shellAliases = {
      vim = "nvim";
      #ls = "ls --color -G";
      nano = "nvim";
      ctrl-l = "clear";
      C-l = "ctrl-l";
      control-l = "clear";
      clean = "clear";
      r2 = "aws --profile r2 --endpoint-url https://03af1b41c1aa6fe21d9b3a645dca423e.r2.cloudflarestorage.com";
      cat = "bat";
      ls = "colorls";
    };

    initContent = lib.mkMerge [
      (lib.mkBefore ''
        HISTDB_FILE=''${XDG_DATA_HOME-$HOME/.local/share}/zsh/history.db
        #source <(cod init $$ zsh)
        # Do this early so fast-syntax-highlighting can wrap and override this
        if autoload history-search-end; then
          zle -N history-beginning-search-backward-end history-search-end
          zle -N history-beginning-search-forward-end  history-search-end
        fi
        autoload -Uz compinit && compinit
        autoload -U colors && colors

        # export FPATH="${pkgs.eza}/completions/zsh:$FPATH"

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

        # MOTD is for plain human logins only. Agent CLIs, tmux and herdr all
        # mark their shells (or panes); printing there leaks the banner into
        # tool output and clutters every new pane.
        if [[ -t 0 ]] && [[ -z ''${OMPCODE:-} && -z ''${CLAUDECODE:-} && -z ''${AGENT:-} && -z ''${PI_SESSION_ID:-} && -z ''${CODEX_THREAD_ID:-} && -z ''${TMUX:-} && -z ''${HERDR_ENV:-} ]] && [[ -r /var/lib/rust-motd/motd ]]; then
          cat /var/lib/rust-motd/motd
        fi
      '')
      ''
        # disable sort when completing `git checkout`
        zstyle ':completion:*:git-checkout:*' sort false
        # set descriptions format to enable group support
        # NOTE: don't use escape sequences (like '%F{red}%d%f') here, fzf-tab will ignore them
        zstyle ':completion:*:descriptions' format '[%d]'
        # set list-colors to enable filename colorizing
        # zstyle ':completion:*' list-colors ''\${("s.:.") LS_COLORS}
        # force zsh not to show completion menu, which allows fzf-tab to capture the unambiguous prefix
        zstyle ':completion:*' menu yes
        # preview directory's content with eza when completing cd
        zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always $realpath'
        # custom fzf flags
        # NOTE: fzf-tab does not follow FZF_DEFAULT_OPTS by default
        zstyle ':fzf-tab:*' fzf-flags --color=fg:1,fg+:2 --bind=tab:accept
        # To make fzf-tab follow FZF_DEFAULT_OPTS.
        # NOTE: This may lead to unexpected behavior since some flags break this plugin. See Aloxaf/fzf-tab#455.
        zstyle ':fzf-tab:*' use-fzf-default-opts yes
        # switch group using `<` and `>`
        zstyle ':fzf-tab:*' switch-group '<' '>'

        # ohmyposh
        #eval "$(oh-my-posh init zsh)"
        # ZSH_THEME="ykali-zsh/ykali-zsh"
        zstyle $pattern list-format '%F%P%r%(h.%I%i. -> %L%l%r)'

        zstyle ':notify:*' error-title "Command failed (in #{time_elapsed} seconds)"
        zstyle ':notify:*' success-title "Command finished (in #{time_elapsed} seconds)"
        zstyle ':notify:*' activate-terminal yes
        zstyle ':notify:*' app-name sh
        zstyle ':notify:*' expire-time 2500
        zstyle ':notify:*' always-notify-on-failure no
        zstyle ':notify:*' blacklist-regex 'find|git'
        zstyle ':notify:*' enable-on-ssh yes
        zstyle ':notify:*' always-check-active-window yes
        zstyle ':notify:*' check-focus no
      ''
      (lib.mkAfter ''
        nixify() {
          if [ ! -e ./.envrc ]; then
            echo "use nix" > .envrc
            direnv allow
          fi
          if [[ ! -e shell.nix ]] && [[ ! -e default.nix ]]; then
            cat > default.nix <<'EOF'
        with import <nixpkgs> {};
        mkShell {
          nativeBuildInputs = [
            bashInteractive
          ];
        }
        EOF
            ${"EDITOR:-vim"} default.nix
          fi
        }
        flakify() {
          if [ ! -e flake.nix ]; then
            nix flake new -t github:nix-community/nix-direnv .
          elif [ ! -e .envrc ]; then
            echo "use flake" > .envrc
            direnv allow
          fi
          ${"EDITOR:-vim"} flake.nix
        }
      '')
    ];

    history = {
      path = "\${XDG_DATA_HOME-$HOME/.local/share}/zsh/history";
      save = 1000500;
      size = 1000000;
      expireDuplicatesFirst = true;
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
      theme = "my_theme";
      custom = "${customDir}";
      plugins = [
        "git"
        "sudo"
        "command-not-found"
        "z"
        "history"
        "systemd"
        #"fzf"
      ];
    };
    plugins = [
      {
        name = "zsh-autosuggestions";
        file = "./share/zsh-autosuggestions/zsh-autosuggestions.zsh";
        src = pkgs.zsh-autosuggestions;
      }
      #{
      #  name = pkgs.zsh-syntax-highlighting.pname;
      #  inherit (pkgs.zsh-syntax-highlighting) src;
      #}
      /*
            {
              name = "classy-touch";
              src = pkgs.fetchFromGitHub {
                owner = "yarisgutierrez";
                repo = "classyTouch_oh-my-zsh";
                rev = "9c9af38ddf20d742da43ba8438fe0a002cc5b9b1";
                hash = "sha256-RESUBhfAwQwfp0z74I/ZEjrMSVs+iE7nGM6DiwASvNY=";
              };
            }
            {
              name = "Lambda-mod";
              src = pkgs.fetchFromGitHub {
                owner = "halfo";
                repo = "lambda-mod-zsh-theme";
                rev = "f8b6ca5e348b15d1a1ffd5174747ea77f542bd4b";
                hash = "sha256-owMfGcy0CC5+ZiMQKCa121pOEznS+/ZWqI6vqSfzFb8=";
              };
            }
            {
              name = "hyperzsh";
              src = pkgs.fetchFromGitHub {
                owner = "tylerreckart";
                repo = "hyperzsh";
                rev = "bb5fa0e997e02083d78fd1a7f7550857259c569b";
                hash = "sha256-gBp9VBcwvh8KHD7M2s6s9Idb/GdJNb45dNVn1iwL4AQ=";
              };
            }
            {
              name = "quantum";
              src = pkgs.fetchFromGitHub {
                owner = "calebephrem";
                repo = "quantum-zsh";
                rev = "28cd3e651ba21434e9fcf3a473a0dee2f343842e";
                hash = "sha256-m1dqOd0kd5OkpTDStCeK/Ra/g1sDdSF1DIbJQCc2Uww=";
              };
            }
            {
              name = "ultima.zsh-theme";
              src = pkgs.fetchFromGitHub {
                owner = "intilem";
                repo = "ultima.zsh-theme";
                rev = "9626145bcccc617d0c1e2b2d9e65036d3d6a7d20";
                hash = "sha256-97jrXoHhbK72+1ebmY5E6cze7WyaEKhwCnEOPWDzvpA=";
              };
            }
            {
              name = "ohmyzsh-theme-passion";
              src = pkgs.fetchFromGitHub {
                owner = "ChesterYue";
                repo = "ohmyzsh-theme-passion";
                rev = "7f06398c0a3c046f80f6162047b64a1c0ab7f76d";
                hash = "sha256-uFEGxcqkdWCroZ0L3h4G4uE6C75bG6IDbDnptkbxgj0=";
              };
            }
            {
              name = "amreshpro-zsh-theme";
              src = pkgs.fetchFromGitHub {
                owner = "amreshpro";
                repo = "zsh-theme";
                rev = "a7de6a35c1b67288686ffaefa7cd81e4da1e418b";
                hash = "sha256-r1iCog3brq3drOl8ja7EoGCIthZmVRMtPB2QutxsgSQ=";
              };
            }
            {
              name = "ykali-zsh";
              src = pkgs.fetchFromGitHub {
                owner = "JeffreyYAJ";
                repo = "ykali-zsh";
                rev = "cbe702bf750adef0c29c7172f44a5989c82085d6";
                hash = "sha256-PFLE6p92r+mKfATBWRarRIdNABqHC4Yn8ZflbdzK4TA=";
              };
            }
      */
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
      /*
        {
          name = "you-should-use";
          src = pkgs.fetchFromGitHub {
            owner = "MichaelAquilina";
            repo = "zsh-you-should-use";
            rev = "2be37f376c13187c445ae9534550a8a5810d4361";
            sha256 = "0yhwn6av4q6hz9s34h4m3vdk64ly6s28xfd8ijgdbzic8qawj5p1";
          };
        }
      */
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
      #{
      #  name = "notify";
      #  src = pkgs.fetchFromGitHub {
      #     owner = "marzocchi";
      #     repo = "notify";
      #     rev = "9c1dac81a48ec85d742ebf236172b4d92aab2f3f";
      #     hash = "sha256-ovmnl+V1B7J/yav0ep4qVqlZOD3Ex8sfrkC92dXPLFI=";
      #   };
      # }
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
      #{
      #  name = "zoxide"; # probably is already nixpkgs
      #  file = "zoxide.plugin.zsh";
      #  src = pkgs.fetchFromGitHub {
      #    owner = "ajeetdsouza";
      #    repo = "zoxide";
      #    rev = "f00fe0f0aeaeaf8fda48ca467c706a5174830b77";
      #    hash = "sha256-7WkVyUHKpeBS1OvDL4jCwNTNl0TTNznWvtrIzACnBt8=";
      #  };
      #}
      #{
      #  name = "fzf-tab";
      #  src = pkgs.zsh-fzf-tab;
      #  file = "share/fzf-tab/fzf-tab.plugin.zsh";
      #}
      #{
      #  name = "zoxide";
      #  src = pkgs.zoxide;
      #  file = "share/zoxide/zoxide.plugin.zsh";
      #}

    ];
  };

  #programs.starship.configPath

  /*
    programs.starship.enableInteractive = true;
    programs.starship.enableTransience = true;
    programs.starship.enable = true;
    programs.starship.enableZshIntegration = true;
    programs.starship.enableBashIntegration = true;
    programs.starship.enableNushellIntegration = true;
    programs.starship.presets = [ "nerd-font-symbols" ];
    programs.starship.settings = { };
  */

  programs.nix-your-shell = {
    enable = true;

    # # Optional: Enable for selected shells. Default: `home.shell.enable<Shell>Integration`.
    # enableFishIntegration = true;
    # enableNushellIntegration = true;
    # enableZshIntegration = true;

    # # Optional: Whether to pipe the build output through nix-output-monitor. Default: false.
    # nix-output-monitor.enable = true;
  };

  home.persistence."/persist" = {
    directories = [
      #".cache/oh-my-zsh"
      # ".cache/nix-index"
      ".local/share/zsh"
      # tmux resurrect/continuum save state (resurrect saves to ~/.tmux/resurrect)
      ".tmux"
      #".config/atuin"
      #".local/share/atuin"
      #".atuin"

    ];
    files = [
      #".config/zsh/.zsh_history"
      #".zsh_history"
    ];
  };
}
