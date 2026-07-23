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
    #users.users."egor".shell = lib.mkForce "${pkgs.xonsh}/bin/xonsh";
    environment.systemPackages = with pkgs; [
      carapace
      carapace-bridge
      vivid
      psutils
      #python315FreeThreading
      python314
      python314Packages.pip

      # (lib.meta.lowPrio python314)
    ];
    programs.xonsh = {
      config = ''
        xontrib load coreutils

        xontrib load abbrevs
        xontrib load autovox
        xontrib load bashisms
        xontrib load distributed
        xontrib load fish_completer
        xontrib load jupyter
        xontrib load pdb
        xontrib load vox
        xontrib load voxapi
        xontrib load whole_word_jumping
        xontrib load xog

        $ALIAS_COMPLETIONS_OPTIONS_BY_DEFAULT = True
        $ASYNC_PROMPT_THREAD_WORKERS = 4
        $AUTO_CD = True
        $AUTO_CONTINUE = True
        $AUTO_PUSHD = True
        $AUTO_SUGGEST_IN_COMPLETIONS = True
        $CMD_COMPLETIONS_SHOW_DESC = True
        $COMMANDS_CACHE_SAVE_INTERMEDIATE = True
        $COMPLETION_IN_THREAD = True
        $ENABLE_ASYNC_PROMPT = True
        $MOUSE_SUPPORT = True
        $UPDATE_COMPLETIONS_ON_KEYPRESS = True
        $UPDATE_PROMPT_ON_KEYPRESS = True
        $XONSH_AUTOPAIR = True
        $XONSH_CACHE_EVERYTHING = True
        $XONSH_HISTORY_MATCH_ANYWHERE = True
        $XONSH_COMPLETER_EMOJI_PREFIX = "::"
        $XONSH_COMPLETER_SYMBOLS_PREFIX = ":::"
        $XONSH_HISTORY_SIZE = (18128, 'commands')


        $LS_COLORS="$(vivid generate molokai)"
        # #alias ls="gls --color"
        $BASE16_SHELL = $HOME + "/.config/base16-shell/"
        # xontrib load base16_shell
        #./xonsh-prewarmed-zellij
        # xontrib load powerline3 prompt_ret_code
        # xontrib load jedi

        $XONSH_COLOR_STYLE = 'rrt'

        # # the foreground/background colors of the prompt-fields can be configured as below.
        # # This works for custom fields as well
        # # The format is `<prompt-field-name>__pl_colors`. It can be a function returning `tuple[str, str]`
        # # or set tuples directly as below.
        $PROMPT_FIELDS["cwd__pl_colors"] = ("WHITE", "CYAN")

        # # choose the powerline glyph used
        $POWERLINE_MODE = "powerline" # if not set then it will choose random
        # # available modes: round/down/up/flame/squares/ruiny/lego

        # define the prompts using the format style and you are good to go
        /*   $PROMPT = "".join(
            [
                "{vte_new_tab_cwd}",
                "{cwd:{}}",
                "{gitstatus:{}}",
                "{ret_code}",
                "{background_jobs}",
                os.linesep,
                "{full_env_name: 🐍{}}",
                "$",
            ]
        )
        $RIGHT_PROMPT = "".join(
            (
                "{long_cmd_duration: ⌛{}}",
                "{user: 🤖{}}",
                "{hostname: 🖥{}}",
                "{localtime: 🕰{}}",
            )
        ) */
      '';
      enable = true;
      bashCompletion.enable = true;
      extraPackages = ps: [
        ps.setuptools
        # ps.python314.pip
        ps.pip
        ps.numpy
        ps.xonsh.xontribs.xontrib-vox
        #xontrib-envrc

        ps.xonsh.xontribs.xontrib-abbrevs
        ps.xonsh.xontribs.xontrib-bashisms
        ps.xonsh.xontribs.xontrib-debug-tools
        ps.xonsh.xontribs.xontrib-distributed
        # ps.xonsh.xontribs.xontrib-envrc
        # ps.xonsh.xontribs.xontrib-jedi
        #ps.jedi
        #ps.jedi-language-server
        ps.xonsh.xontribs.xontrib-jupyter
        # ps.xonsh.xontribs.xontrib-voxapi
        ps.xonsh.xontribs.xontrib-whole-word-jumping
        ps.xonsh.xontribs.xontrib-fish-completer
        #ps.xonsh.xontribs.xontrib-envrc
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
            # nativeBuildInputs = [
            #   pkgs.python3Packages.pip
            #   pkgs.python3Packages.poetry-core
            # ];
          })
          (ps.buildPythonPackage {
            name = "xontrib-jedi";
            version = "v0.2.0";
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
              pkgs.python314Packages.jedi
              pkgs.python314Packages.jedi-language-server
            ];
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
            # nativeBuildInputs = [
            #   pkgs.python3Packages.pip
            #   pkgs.python3Packages.poetry-core
            # ];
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
            format = "pyproject";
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

          (ps.buildPythonPackage w {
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

          (ps.buildPythonPackage rec {
            name = "xontrib-prompt-starship";
            version = "dd9262fdfcd256408b881952339db84c8b29da8d";
            format = "pyproject";
            src = pkgs.fetchFromGitHub {
              owner = "anki-code";
              repo = "${name}";
              rev = "${version}";
              sha256 = "LIqwlbn3XsbdJ1wT7Q+9Ex2heIq6EIDPCWUNLVn3N5k=";
            };
            #nativeBuildInputs = [
            #  pkgs.python3Packages.pip
            #  pkgs.python3Packages.poetry-core
            #];
          })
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
