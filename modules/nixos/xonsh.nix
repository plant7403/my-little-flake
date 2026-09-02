{
  lib,
  config,
  pkgs,
  ...
}:
with lib;
{
  options.modules.xonsh = {
    enable = mkEnableOption "service";
  };

  config = {
    #users.users."inti".shell = lib.mkForce pkgs.xonsh;
    users.defaultUserShell = pkgs.bash;
    home-manager.users."inti".programs.carapace.enable = true;
    environment.systemPackages = with pkgs; [
      vivid
      psutils
      #python315FreeThreading
      # python314
      # python314Packages.pip
      iay
      gitprompt-rs
      prmt
      # spaceship-prompt
      jj-starship
      python314Packages.jupyter-core
      python314Packages.jupyter-client
      python314Packages.notebook
      python314Packages.jupyterlab
      coreutils-prefixed
      # python314Packages.euporie
      # (lib.meta.lowPrio python314)
    ];
    # services.jupyter.enable = true;
    # services.jupyterhub.enable = true;
    # services.jupyter.user = "inti";

    programs.xonsh = {
      config = ''
        xonsh-cat  /var/lib/rust-motd/motd

        xontrib load coreutils

        xontrib load abbrevs
        xontrib load autovox
        xontrib load bashisms
        xontrib load distributed
        # xontrib load fish_completer
        xontrib load jupyter
        xontrib load pdb
        xontrib load vox
        xontrib load voxapi
        xontrib load whole_word_jumping
        xontrib load xog
        xontrib load direnv
        xontrib load fzf_completions
        xontrib load prompt_bar
        xontrib load term_integration
        xontrib load history_looseene

        $fzf_history_binding = "c-r"
        $fzf_ssh_binding = "c-s"
        $fzf_file_binding = "c-t"
        $fzf_dir_binding = "c-g"

        $CARAPACE_BRIDGES='zsh,fish,bash,inshellisense,argcomplete' # optional
        $COMPLETIONS_CONFIRM=True
        exec($(carapace _carapace))
        $COMMANDS_CACHE_SAVE_INTERMEDIATE = True
        $UPDATE_OS_ENVIRON = True
        $VC_GIT_INCLUDE_UNTRACKED = True
        $XONSH_BUILTINS_TO_CMD = True
        # $XONSH_COMMANDS_CACHE_TRACE = True
        # $XONSH_COPY_ON_DELETE = True
        # $XONSH_STDERR_PREFIX = "err: "
        # $XONSH_CAPTURE_ALWAYS = True
        $COMPLETE_DOTS = "always"
        $ASYNC_PROMPT_THREAD_WORKERS = 4
        $COMPLETION_IN_THREAD = True
        $ENABLE_ASYNC_PROMPT = True
        $XONSH_SUPPRESS_WELCOME = True
        # $MOUSE_SUPPORT = True
        # $UPDATE_COMPLETIONS_ON_KEYPRESS = True
        # $UPDATE_PROMPT_ON_KEYPRESS = True
        $XONSH_AUTOPAIR = True
        # $XONSH_CACHE_EVERYTHING = True
        $XONSH_COMPLETER_EMOJI_PREFIX = "::"
        $XONSH_COMPLETER_SYMBOLS_PREFIX = ":::"
        $XONSH_HISTORY_SIZE = (18128, 'commands')
        # $COMPLETIONS_DISPLAY = "readline"



        $LS_COLORS="$(vivid generate molokai)"
        alias ls="gls --color"
        alias ocs='opencode -c'
        alias ocss='opencode session list'
        $BASE16_SHELL = $HOME + "/.config/base16-shell/"
        # xontrib load base16_shell
        #./xonsh-prewarmed-zellij
        # xontrib load powerline3 prompt_ret_code
        xontrib load jedi

        $XONSH_COLOR_STYLE = 'rrt'

        # # the foreground/background colors of the prompt-fields can be configured as below.
        # # This works for custom fields as well
        # # The format is `<prompt-field-name>__pl_colors`. It can be a function returning `tuple[str, str]`
        # # or set tuples directly as below.
        $PROMPT_FIELDS["cwd__pl_colors"] = ("PINK", "CYAN")

        # # choose the powerline glyph used
        $POWERLINE_MODE = "powerline" # if not set then it will choose random
        # # available modes: round/down/up/flame/squares/ruiny/lego

        # $RIGHT_PROMPT = '{long_cmd_duration:⌛{}}{user:{{BOLD_RED}}🤖{}}{hostname:{{BOLD_#FA8072}}🖥{}}'
        # $XONTRIB_CD_LONG_DURATION = 5  # default
        xontrib load cmd_done
        $ALIAS_COMPLETIONS_OPTIONS_BY_DEFAULT = True
        $XONSH_HISTORY_SIGINT_FLUSH = True
        $HISTCONTROL = "ignorespace,ignoreerr,ignoredups"

        # $ALIAS_COMPLETIONS_OPTIONS_LONGEST = True
        $AUTO_CD = True
        # $AUTO_SUGGEST_IN_COMPLETIONS = True
        $XONSH_STORE_STDOUT = True
        $BASH_COMPLETIONS += ["~/.bash_completion"]
        $CMD_COMPLETIONS_SHOW_DESC = True
        $COLOR_RESULTS = True
        $SHELL_TYPE = "prompt_toolkit"
        # $THREAD_SUBPROCS = True
        $XONSH_CAPTURE_ALWAYS = True
        $XONSH_CTRL_BKSP_DELETION = True
        # XONSH_HISTORY_IGNORE_REGEX
        # $XONSH_HISTORY_MATCH_ANYWHERE = True
        $COMPLETION_QUERY_LIMIT = 50000
      '';
      enable = true;
      bashCompletion.enable = true;
      extraPackages = ps: [
        ps.setuptools
        ps.prompt-toolkit
        # ps.psutil
        # ps.pip
        ps.numpy
        ps.jupyterlab
        ps.ipykernel
        ps.ipykernel
        ps.xonsh.xontribs.xonsh-direnv
        ps.xonsh.xontribs.xontrib-abbrevs
        ps.xonsh.xontribs.xontrib-vox
        # ps.euporie

        (ps.buildPythonPackage {
          name = "xontrib-cmd-done";
          version = "0.3.2";
          format = "pyproject";
          src = pkgs.fetchFromGitHub {
            owner = "jnoortheen";
            repo = "xontrib-cmd-durations";
            rev = "c4101bb94ca54507e0af588963ea46424c10e090";
            hash = "sha256-qFIjXBLyNqGnrslMvhqKpTvJDT79yWdHkDvS6JebVUk=";
          };
          buildInputs = [
            pkgs.python314Packages.setuptools
          ];
          postPatch = ''
            cat > pyproject.toml <<TOML
            [project]
            name = "xontrib-cmd-done"
            version = "0.3.2"
            description = "Show long running commands durations in prompt with option to send notification when terminal is not focused."
            readme = "README.md"
            requires-python = ">=3.7"
            license = { text = "MIT" }
            keywords = ["xontrib", "xonsh"]

            [tool.setuptools]
            package-data = { "xontrib" = ["*.py"] }

            [tool.setuptools.packages.find]
            include = ["xontrib*"]
            exclude = ["docs*", "tests*"]

            [project.entry-points."xonsh.xontribs"]
            cmd_done = "xontrib.cmd_done"

            [build-system]
            requires = ["setuptools>=43.0.0", "wheel"]
            build-backend = "setuptools.build_meta"
            TOML
          '';
          doCheck = false;
        })
        #xontrib-envrc

        ps.xonsh.xontribs.xontrib-bashisms
        ps.xonsh.xontribs.xontrib-debug-tools
        ps.xonsh.xontribs.xontrib-distributed
        ps.jedi
        ps.xonsh.xontribs.xontrib-jupyter

        (ps.buildPythonPackage {
          name = "xontrib-prompt-bar";
          version = "05250af31c80ff67fa44273069cbb43c95741400";
          format = "pyproject";
          src = pkgs.fetchFromGitHub {
            owner = "anki-code";
            repo = "xontrib-prompt-bar";
            rev = "05250af31c80ff67fa44273069cbb43c95741400";
            hash = "sha256-25Lc7FCIaNdFpffxxplIVZXMgqWkW8dW7ZRvMrvqfZ8=";
          };
          buildInputs = [
            pkgs.python314Packages.setuptools
          ];
          postPatch = ''
            cat > pyproject.toml <<TOML
            [project]
            name = "xontrib-prompt-bar"
            version = "0.0.1"
            description = "xontrib-prompt-bar"
            requires-python = ">=3.8"
            license = { text = "MIT" }

            [tool.setuptools]
            package-data = { "xontrib" = ["*.py"] }

            [tool.setuptools.packages.find]
            include = ["xontrib*"]
            exclude = ["docs*", "tests*"]

            [project.entry-points."xonsh.xontribs"]
            prompt_bar = "xontrib.prompt_bar"

            [build-system]
            requires = ["setuptools>=43.0.0", "wheel"]
            build-backend = "setuptools.build_meta"
            TOML
          '';
          doCheck = false;
        })

        (ps.buildPythonPackage {
          name = "xontrib-term-integrations";
          version = "1ae335ea4a0abebf15a8812cf3ebbba6d5b3e1d0";
          format = "pyproject";
          src = pkgs.fetchFromGitHub {
            owner = "jnoortheen";
            repo = "xontrib-term-integrations";
            rev = "1ae335ea4a0abebf15a8812cf3ebbba6d5b3e1d0";
            hash = "sha256-WIbY+uWHeGlM6tdzztSfTLrNOu0T2nYf/szYvdsXbzg=";
          };
          buildInputs = [
            pkgs.python314Packages.setuptools
          ];
          postPatch = ''
            cat > pyproject.toml <<TOML
            [project]
            name = "xontrib-term-integrations"
            version = "0.0.1"
            description = "xontrib-term-integrations"
            requires-python = ">=3.8"
            license = { text = "MIT" }

            [tool.setuptools.packages.find]
            include = ["xontrib*", "xontrib_term_integrations*"]
            exclude = ["docs*", "tests*"]

            [tool.setuptools.package-dir]
            xontrib = "xontrib"
            xontrib_term_integrations = "xontrib_term_integrations"

            [project.entry-points."xonsh.xontribs"]
            term_integration = "xontrib.term_integration"

            [build-system]
            requires = ["setuptools>=43.0.0", "wheel"]
            build-backend = "setuptools.build_meta"
            TOML
          '';
          doCheck = false;
        })

        (ps.buildPythonPackage {
          name = "xontrib-history-looseene";
          version = "ed16de890ef1b33494d4633492479cb070b9caee";
          format = "pyproject";
          src = pkgs.fetchFromGitHub {
            owner = "Hammer2900";
            repo = "xontrib-history-looseene";
            rev = "ed16de890ef1b33494d4633492479cb070b9caee";
            hash = "sha256-of8TkPFL+9fy+Lpv43MPMKYaEAd0NkXAaN0OmBadexg=";
          };
          buildInputs = [
            pkgs.python314Packages.setuptools
          ];
          postPatch = ''
            cat > pyproject.toml <<TOML
            [project]
            name = "xontrib-history-looseene"
            version = "0.0.1"
            description = "xontrib-history-looseene"
            requires-python = ">=3.8"
            license = { text = "MIT" }

            [tool.setuptools]
            package-data = { "xontrib_looseene" = ["*.py"] }

            [tool.setuptools.packages.find]
            include = ["xontrib_looseene*"]
            exclude = ["docs*", "tests*"]

            [project.entry-points."xonsh.xontribs"]
            history_looseene = "xontrib_looseene.main"

            [build-system]
            requires = ["setuptools>=43.0.0", "wheel"]
            build-backend = "setuptools.build_meta"
            TOML
          '';
          doCheck = false;
        })

        # ps.xonsh.xontribs.xontrib-onepath
        # ps.xonsh.xontribs.xontrib-fzf-completions

        # ps.xonsh.xontribs.xontrib-voxapi
        ps.xonsh.xontribs.xontrib-whole-word-jumping
        # ps.xonsh.xontribs.xontrib-fish-completer
        # ps.xonsh.xontribs.xontrib-prompt-bar
        # ps.xonsh.xontribs.xontrib-term-integrations
        #ps.xonsh.xontribs.xontrib-envrc

        (ps.buildPythonPackage {
          name = "xontrib-fzf-completions";
          version = "321aa59caa3223b89ca09bce56abc53361257858";
          format = "pyproject";
          src = pkgs.fetchFromGitHub {
            owner = "doronz88";
            repo = "xontrib-fzf-completions";
            rev = "321aa59caa3223b89ca09bce56abc53361257858";
            hash = "sha256-qPDX4VsNX9h0wIuXoIdWOljXWP9ZO2y06lDu/flU8Eo=";
          };
          buildInputs = [
            pkgs.python314Packages.setuptools
          ];
          postPatch = ''
            cat > pyproject.toml <<TOML
            [project]
            name = "xontrib-fzf-completions"
            version = "0.0.1"
            description = "fzf completions for xonsh"
            readme = "README.md"
            requires-python = ">=3.8"
            license = { text = "GNU GENERAL PUBLIC LICENSE Version 3, 29 June 2007" }
            keywords = ["shell", "xonsh", "xontrib"]
            authors = [
                { name = "doronz88", email = "doron88@gmail.com" }
            ]

            [project.urls]
            "Homepage" = "https://github.com/doronz88/xontrib-fzf-completions"

            [tool.setuptools]
            package-data = { "xontrib_fzf_completions" = ["xontrib/*.xsh"] }

            [tool.setuptools.packages.find]
            exclude = ["docs*", "tests*"]

            [project.entry-points."xonsh.xontribs"]
            fzf_completions = "xontrib_fzf_completions"

            [build-system]
            requires = ["setuptools>=43.0.0", "wheel"]
            build-backend = "setuptools.build_meta"
            TOML
            mkdir -p xontrib_fzf_completions && touch xontrib_fzf_completions/__init__.py
          '';
          doCheck = false;
        })
      ];
      package = pkgs.xonsh.override {
        # python3 = pkgs.python314;
        extraPackages = ps: [
          (ps.buildPythonPackage rec {
            name = "xontrib-fish-completer";
            version = "0.0.1";
            src = pkgs.fetchFromGitHub {
              owner = "xonsh";
              repo = "${name}";
              rev = "${version}";
              sha256 = "PhhdZ3iLPDEIG9uDeR5ctJ9zz2+YORHBhbsiLrJckyA=";
            };
            meta = {
              homepage = "https://github.com/xonsh/xontrib-fish-completer";
              description = "Populate rich completions using fish and remove the default bash based completer";
              license = pkgs.lib.licenses.mit;
              maintainers = [ ];
            };
            prePatch = ''
              pkgs.lib.substituteInPlace pyproject.toml --replace '"xonsh>=0.12.5"' ""
            '';
            patchPhase = "sed -i -e 's/^dependencies.*$/dependencies = []/' pyproject.toml";
            doCheck = false;
          })

          (ps.buildPythonPackage {
            name = "xonsh-cheatsheet";
            version = "0.21.2.0";
            # format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "anki-code";
              repo = "xonsh-cheatsheet";
              rev = "cb9f8508f37ade621d8416cd3804d8ce2041e98b";
              hash = "sha256-W1KwzngUrUuZGR+nLg0NuQAcj46je0r+/+nIOK+/CM4=";
            };
            doCheck = false;
          })

          (ps.buildPythonPackage rec {
            name = "xontrib-zoxide";
            version = "v1.0.0";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "dyuri";
              repo = "${name}";
              rev = "${version}";
              sha256 = "9xAR2R7IwGttv84qVb+8TkW6OAK6OGLW3o/tDQnUwII=";
            };
            doCheck = false;
          })

          (ps.buildPythonPackage {
            name = "xontrib-onepath";
            version = "75f7a547c3fa3bc0af5955518e9aa467af520e2f";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "anki-code";
              repo = "xontrib-onepath";
              rev = "${version}";
              hash = "sha256-tilVYfRkiSdG3jtN6GAZe0E1/A8kzJ/yZUSGNUyAc5k=";
            };
            meta = {
              homepage = "https://github.com/xonsh/";
              description = "Python zzzzz..";
              license = pkgs.lib.licenses.mit;
              maintainers = [ ];
            };
            buildInputs = [
              pkgs.python314Packages.pdm-pep517
              pkgs.python314Packages.hatchling
              pkgs.python314Packages.setuptools
              pkgs.python314Packages.poetry-core
            ];
            doCheck = false;
          })

          # (ps.buildPythonPackage {
          #   name = "carapace-bin";
          #   version = "v1.0.0";
          #   format = "pyproject";
          #   src = pkgs.fetchFromGitHub {
          #     owner = "carapace-sh";
          #     repo = "carapace-bin";
          #     rev = "5dd4aceb6b8fea7a977006eaf734cfb5a607e78e";
          #     hash = "sha256-rnbSuypFK+aMOPJW+iwsJbWRjgJO/8nuqgrihPmux5c=";
          #   };
          # })-

          (ps.buildPythonPackage {
            name = "cmd_done";
            version = "0.3.2";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "jnoortheen";
              repo = "xontrib-cmd-durations";
              rev = "c4101bb94ca54507e0af588963ea46424c10e090";
              hash = "sha256-qFIjXBLyNqGnrslMvhqKpTvJDT79yWdHkDvS6JebVUk=";
            };
            nativeBuildInputs = [
              pkgs.python314Packages.pip
              pkgs.python314Packages.poetry-core
              pkgs.python314Packages.notify-py
            ];
            doCheck = false;
          })

          (ps.buildPythonPackage {
            name = "xontrib-jedi";
            version = "0cb4219380e1b891d2d311234b2f318f26190675";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "xonsh";
              repo = "xontrib-jedi";
              rev = "0cb4219380e1b891d2d311234b2f318f26190675";
              hash = "sha256-EvkZJ4ddZuj+c7Oatcu95Bqo6mALSC2EmjswHnBsZOw=";
            };
            nativeBuildInputs = [
              pkgs.python314Packages.pip
              pkgs.python314Packages.poetry-core
              # pkgs.python314Packages.jedi
              pkgs.python314Packages.jedi-language-server
            ];
            doCheck = false;
            meta = {
              homepage = "https://github.com/xonsh/";
              description = "Python zzzzz..";
              license = pkgs.lib.licenses.mit;
              maintainers = [ ];
            };
          })

          (ps.buildPythonPackage {
            name = "xontrib-mpl";
            version = "v1.0.0";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "xonsh";
              repo = "xontrib-mpl";
              rev = "bfb4a01c649c9d5835c3dc002c017cd6684460db";
              hash = "sha256-qdALyLbwW0IPJW9U0JbC/SETRv1AkpcLyPkKwI72wTc=";
            };
          })

          (ps.buildPythonPackage {
            name = "xxh";
            version = "0.8.16";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "xxh";
              repo = "xxh";
              rev = "1034852d2f1f5ed11495b2e3d0d551f8dda4ffa4";
              hash = "sha256-p3K7m6xZ28zrmJCNSME5gxIJsfNSp42LSETCSzZE2Vc=";
            };
          })

          (ps.buildPythonPackage {
            name = "jupyter";
            version = "v1.0.0";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "xonsh";
              repo = "xontrib-jupyter";
              rev = "11cf4640bd9f1751fc8d2887a158e3ee7103fdc4";
              hash = "sha256-bzEXZldkawhmnNkUgimVaWGm7P01F9EDgKxzbhDJs2c=";
            };
            # nativeBuildInputs = [
            #   pkgs.python3Packages.pip
            #   pkgs.python3Packages.poetry-core
            # ];
          })
          (ps.buildPythonPackage {
            name = "prewarm";
            version = "v1.0.0";
            src = pkgs.fetchFromGitHub {
              owner = "anki-code";
              repo = "xonsh-prewarmed";
              rev = "f05f37609b240fa3ed28195277fb114996efc077";
              hash = "sha256-r3sXyGnhfcaevV92Cjd4cP+Sg4AdiwgfoBwyJsqdRNY=";
            };
            # nativeBuildInputs = [
            #   pkgs.python3Packages.pip
            #   pkgs.python3Packages.poetry-core
            # ];
          })

          (ps.buildPythonPackage {
            name = "xontrib-distr";
            version = "v1.0.0";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "xonsh";
              repo = "xontrib-distributed";
              rev = "91420b6819dda54ee8cc445beb41c1401ce053a9";
              hash = "sha256-/r9BNUaMMEtMzLNpeYjhlrrsNJJXCVTHsWsIYStDFA8=";
            };
            # nativeBuildInputs = [
            #   pkgs.python3Packages.pip
            #   pkgs.python3Packages.poetry-core
            # ];
          })

          (ps.buildPythonPackage {
            name = "AstraLuma";
            version = "0.0.1";
            src = pkgs.fetchFromGitHub {
              owner = "AstraLuma";
              repo = "xontrib-z";
              rev = "1082b586cbc97f54a754ea2392e0d88b02ad943b";
              hash = "sha256-p54QbVpE9LeMiP1DZkbyQBGKBZ1kFtFjyuuZYTQovZU=";
            };
            meta = {
              homepage = "https://github.com/xonsh/";
              description = "Python zzzzz..";
              license = pkgs.lib.licenses.mit;
              maintainers = [ ];
            };
          })

          (ps.buildPythonPackage {
            name = "xontrib-whole-word-jumping";
            version = "0.0.1";
            src = pkgs.fetchFromGitHub {
              owner = "xonsh";
              repo = "xontrib-whole-word-jumping";
              rev = "05b20dd13a251cc8cadd2b80ff81b05678802e78";
              hash = "sha256-quwtTIPEVcVAyVIE//nNkW0O8gwUT2Adaxr3esoTjh8=";
            };
            meta = {
              homepage = "https://github.com/xonsh/";
              description = "Python zzzzz..";
              license = pkgs.lib.licenses.mit;
              maintainers = [ ];
            };
          })

          (ps.buildPythonPackage {
            name = "base16-shell";
            version = "0.0.1";
            src = pkgs.fetchFromGitHub {
              owner = "ErickTucto";
              repo = "xontrib-base16-shell";
              rev = "685450d2319eeed826cb253522f6ca9a6f9c48dc";
              hash = "sha256-bqv+8N22/bvJtRuMvHd4N/voVG0tycz18KV+2wF+VAQ=";
            };
            meta = {
              homepage = "https://github.com/xonsh/";
              description = "Python zzzzz..";
              license = pkgs.lib.licenses.mit;
              maintainers = [ ];
            };
          })

          (ps.buildPythonPackage {
            name = "xontrib-envrc";
            version = "2.0.0";
            src = pkgs.fetchFromGitHub {
              owner = "arkhan";
              repo = "xontrib-envrc";
              rev = "bcfd4426759f6e070897360bcfa4ff78e2a7146b";
              hash = "sha256-/Eh526FZUqZf2+yKfisOfteNv77LeOpt6Ho8EGCJrP0=";
            };
            #nativeBuildInputs = [
            #  pkgs.python3Packages.pip
            #  pkgs.python3Packages.xonsh
            #];

          })

          (ps.buildPythonPackage {
            name = "xontrib-powerline3";
            version = "0.0.1";
            src = pkgs.fetchFromGitHub {
              owner = "jnoortheen";
              repo = "xontrib-powerline3";
              rev = "6a2bb6175aff9b676adac92a68a3420908027dbe";
              hash = "sha256-iR1t88QC411cdaYsSe4IPBiZ/H8SU/ZgXCsN369kwCo=";
            };
            meta = {
              homepage = "https://github.com/xonsh";
              description = "Python xontrib-powerline3.";
              license = pkgs.lib.licenses.mit;
              maintainers = [ ];
            };
          })

          # (ps.buildPythonPackage rec {
          #   name = "xontrib-prompt-starship";
          #   version = "dd9262fdfcd256408b881952339db84c8b29da8d";
          #   format = "pyproject";
          #   src = pkgs.fetchFromGitHub {
          #     owner = "anki-code";
          #     repo = "${name}";
          #     rev = "${version}";
          #     sha256 = "LIqwlbn3XsbdJ1wT7Q+9Ex2heIq6EIDPCWUNLVn3N5k=";
          #   };
          #   #nativeBuildInputs = [
          #   #  pkgs.python3Packages.pip
          #   #  pkgs.python3Packages.poetry-core
          #   #];
          # })
          (ps.buildPythonPackage {
            name = "broot";
            #format = "pyproject";
            src = fetchFromGitHub {
              owner = "Canop";
              repo = "broot";
              rev = "0cca9c1687a7b2d44d07e8f670d3bca430b67635";
              hash = "sha256-DmDFFAmqJYmXIllxRKQxVcF2lDC4uOiq9d1fHLZm2g4=";
            };
          })

          (ps.buildPythonPackage {
            name = "xontrib-argcomplete";
            format = "pyproject";
            src = fetchFromGitHub {
              owner = "anki-code";
              repo = "xontrib-argcomplete";
              rev = "0cca9c1687a7b2d44d07e8f670d3bca430b67635";
              hash = "sha256-DmDFFAmqJYmXIllxRKQxVcF2lDC4uOiq9d1fHLZm2g4=";
            };
          })
          (ps.buildPythonPackage {
            name = "xontrib-readable-traceback";
            format = "pyproject";
            src = fetchFromGitHub {
              owner = "vaaaaanquish";
              repo = "xontrib-readable-traceback";
              rev = "d87ddfae258cc928abdff364fac5a108d49f2308";
              hash = "sha256-ek+GTWGUpm2b6lBw/7n4W46W2R0Gy6JxqWoLuQilCXQ=";
            };
          })
        ];
      };
    };
    # environment.persistence."/persist".directories = [
    #   ""
    # ];
    programs.zoxide.enableXonshIntegration = true;
    programs.direnv.enableXonshIntegration = true;
  };
}
