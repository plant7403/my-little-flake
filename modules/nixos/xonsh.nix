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
    # Wrapped xonsh (programs.xonsh.package + programs.xonsh.extraPackages,
    # same override nixos/modules/programs/xonsh.nix applies for sw/bin/xonsh).
    # The unwrapped pkgs.xonsh has no xontribs, so a login shell pointed at it
    # fails every `xontrib load` with "enabled but not installed" (exit 1).
    users.users."inti".shell = lib.mkForce (
      config.programs.xonsh.package.override {
        extraPackages = config.programs.xonsh.extraPackages;
      }
    );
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
      # NOTE: jupyterlab/notebook/jupyter-core/jupyter-client removed — use devShell instead
      coreutils-prefixed
      # Python coding tools (declarative; no imperative uv tool installs).
      python314Packages.ipython
      python314Packages.ptpython
      marimo
      basedpyright
      uv
      # python314Packages.euporie
      # (lib.meta.lowPrio python314)
    ];
    # services.jupyter.enable = true;
    # services.jupyterhub.enable = true;
    # services.jupyter.user = "inti";

    programs.xonsh = {
      config = ''
        # sshd runs every `exec` request through "$SHELL -c", so any remote
        # command lands in xonsh's subprocess mode. Xonsh has no `command`
        # builtin and no xontrib supplies one, so tools that probe for helpers
        # with `command -v foo` get an external-lookup failure instead of a
        # path. The alias answers the query forms and really execs otherwise
        # (bash semantics) -- a print-only stand-in would silently break
        # `command prog args` in every bashisms-era script.
        # Exit status must be the CHILD's status. Measured against xonsh
        # 0.19: a callable alias returning None reports SUCCESS to the
        # pipeline, so `return None if _rc else 0` made every failed
        # `command` look successful and `cmd || fallback` never ran the
        # fallback. Returning the real status propagates correctly.
        import shutil as _cmd_shutil, subprocess as _cmd_sp
        def _command_alias(args, stdin=None, stdout=None, stderr=None, spec=None, stack=None):
            if args and args[0] in ('-v', '-V', '-p'):
                # bash exits non-zero when any requested name is not found,
                # which is what makes `if command -v foo; then` guards work.
                _rc = 0
                for _n in args[1:]:
                    _p = _cmd_shutil.which(_n)
                    if _p:
                        print(_p, file=stdout)
                    else:
                        _rc = 1
                return _rc
            if not args:
                return 0
            try:
                _rc = _cmd_sp.call(args, stdout=stdout, stderr=stderr)
            except OSError:
                print('command not found: ' + args[0], file=stderr)
                _rc = 127
            return _rc
        aliases['command'] = _command_alias
        # Task 2 (top guard): scrub inherited history state FIRST, before
        # any xontrib load. UPDATE_OS_ENVIRON detypes the backend class to
        # "<class '...SearchEngineHistory'>" into os.environ (poisoning every
        # child -> "Unknown history backend"), and the exported
        # XONTRIB_LOOSEENE_LOADED="True" string makes each child's
        # `xontrib load` a no-op so it can never self-heal. `del $VAR`
        # drops both $ and its export; history then inits AFTER rc from the
        # real class (or the "json" default). UPDATE_OS_ENVIRON stays True.
        import os as _os_top
        _os_top.environ.pop("XONSH_HISTORY_BACKEND", None)
        _os_top.environ.pop("XONTRIB_LOOSEENE_LOADED", None)
        del _os_top
        try:
            del $XONSH_HISTORY_BACKEND
        except Exception:
            pass
        try:
            del $XONTRIB_LOOSEENE_LOADED
        except Exception:
            pass

        # Best-effort motd: rust-motd may not have written the file yet
        # (early boot / impermanence) and xonsh-cat may be absent when this
        # rc is read by an unwrapped xonsh. Never fail startup here.
        # Gated on interactivity: sshd execs every request through
        # "$SHELL -c", and xonsh-cat writes the banner to STDOUT. Under a
        # non-tty stdin (ssh exec, pipe, CI) that pollutes the command's
        # stdout, which breaks every tool framing the channel (NDJSON, etc.).
        # A pty keeps the banner, so interactive startup is unchanged.
        # Agent CLIs, tmux and herdr all mark their shells or panes; skip the
        # banner there so it never leaks into tool output.
        import shutil as _shutil, sys as _sys, os as _os_motd
        from pathlib import Path as _Path
        _motd_file = _Path("/var/lib/rust-motd/motd")
        _motd_skip_env = ("OMPCODE", "CLAUDECODE", "AGENT", "PI_SESSION_ID", "CODEX_THREAD_ID", "TMUX", "HERDR_ENV")
        if (_sys.stdin.isatty()
                and not any(_os_motd.environ.get(k) for k in _motd_skip_env)
                and _shutil.which("xonsh-cat") and _motd_file.is_file()):
            xonsh-cat /var/lib/rust-motd/motd
        del _sys, _shutil, _os_motd, _Path, _motd_file, _motd_skip_env

        xontrib load coreutils

        xontrib load abbrevs
        xontrib load autovox
        xontrib load bashisms
        xontrib load distributed
        # xontrib load fish_completer
        # xontrib load jupyter  # needs jupyterlab/ipykernel: run inside devShell instead
        xontrib load pdb
        xontrib load vox
        xontrib load voxapi
        xontrib load whole_word_jumping
        # Hardened (task 1): one missing xontrib must never abort
        # /etc/xonsh/xonshrc — warn and continue instead of raising.
        try:
            xontrib load xog
        except Exception as _xog_e:
            print(f"warning: xontrib xog unavailable: {_xog_e}")
        xontrib load direnv
        xontrib load fzf_completions
        xontrib load prompt_bar
        xontrib load term_integration
        # Hardened (task 1): same guard as xog above — this xontrib is a
        # custom GitHub-pin build, so never let it abort startup either.
        try:
            xontrib load history_looseene
        except Exception as _hist_e:
            print(f"warning: xontrib history_looseene unavailable: {_hist_e}")
        # Task 2 (mid guard): the load re-exports the detyped class via
        # UPDATE_OS_ENVIRON — pop it at once so later $(...) lines and any
        # child never inherit it. $ keeps the class: history works in-session.
        import os as _os_mid
        _os_mid.environ.pop("XONSH_HISTORY_BACKEND", None)
        del _os_mid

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
        alias ipy='ipython'
        alias pypy='ptpython'
        alias mrb='marimo edit'
        $BASE16_SHELL = $HOME + "/.config/base16-shell/"
        # xontrib load base16_shell
        #./xonsh-prewarmed-zellij
        # xontrib load powerline3 prompt_ret_code
        xontrib load jedi

        $XONSH_COLOR_STYLE = 'rrt'

        # User-installed tools (cover, hermes, ...) live in ~/.local/bin; appended
        # so nix-provided binaries keep precedence. Without it omp plugins that
        # shell out to them (cover-plugin) report the tool as missing.
        $PATH.append($HOME + "/.local/bin")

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

        # Task 2 (end net): keep $XONSH_HISTORY_BACKEND class in-session,
        # never in os.environ — children start clean and load the xontrib
        # via the top/mid guards + their own rc (UPDATE_OS_ENVIRON kept True
        # so LS_COLORS/carapace/direnv exports still work; its flip to True
        # full-syncs once, so re-pop here too, incl. the LOADED flag).
        import os as _os
        _os.environ.pop("XONSH_HISTORY_BACKEND", None)
        _os.environ.pop("XONTRIB_LOOSEENE_LOADED", None)
        del _os

        # Fast session shutdown (2026-09-09): xonsh installs a SIGTERM handler
        # at startup that only flushes history and raises SystemExit, which
        # prompt_toolkit swallows while idle at the prompt — verified live:
        # idle interactive xonsh survives SIGTERM (probe STILL-ALIVE), so
        # ghostty transient scopes and the zed app service hang until systemd
        # SIGKILLs them after the 90s TimeoutStopSec (Sep 8: xonsh PIDs
        # 868881/448709/448736 delayed Exit-the-Session 05:02:41->05:04:11).
        # Restore kernel-default termination after an explicit history flush
        # (re-signalling with SIG_DFL set cannot be swallowed). Verified with
        # XONSHRC probe: PROBE2-EXITED. Nobody sends SIGTERM to interactive
        # shells during normal use; systemd sends it to the whole cgroup at
        # session stop anyway (KillMode=control-group), so foreground
        # children still get their own SIGTERM directly.
        import os as _sig_os
        import signal as _sig_signal
        def _sigterm_fast_exit(signum, frame):
            try:
                hist = getattr(__xonsh__, "history", None)
                if hist is not None:
                    hist.flush(at_exit=True)
            except Exception:
                pass
            _sig_signal.signal(_sig_signal.SIGTERM, _sig_signal.SIG_DFL)
            _sig_os.kill(_sig_os.getpid(), _sig_signal.SIGTERM)
        _sig_signal.signal(_sig_signal.SIGTERM, _sigterm_fast_exit)
        # NOTE: do NOT `del` the _sig_* names (unlike the _os import above):
        # the handler resolves them as function globals at signal time, and
        # deleting them makes it die with NameError instead of exiting
        # (observed live: NameError kept the shell alive past SIGTERM).
      '';
      enable = true;
      bashCompletion.enable = true;
      extraPackages = ps: [
        ps.setuptools
        ps.prompt-toolkit
        # ps.psutil
        # ps.pip
        # NOTE: jupyterlab/numpy/ipykernel/jedi removed — use devShell instead
        ps.xonsh.xontribs.xonsh-direnv
        ps.xonsh.xontribs.xontrib-abbrevs
        ps.xonsh.xontribs.xontrib-vox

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
            ps.setuptools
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

        ps.xonsh.xontribs.xontrib-bashisms
        # xontrib-debug-tools provides BOTH `pdb` and `xog`
        # (`xontrib load pdb` / `xontrib load xog` in `config` above).
        # Do NOT remove: dropping it re-breaks login with
        # "enabled but not installed: ['xog']" + xonshrc CalledProcessError.
        ps.xonsh.xontribs.xontrib-debug-tools
        ps.xonsh.xontribs.xontrib-distributed
        ps.xonsh.xontribs.xontrib-jedi
        # ogz: xontrib-jupyter REMOVED — rc says jupyter needs devShell
        # (jupyterlab/ipykernel live there, not in the login-shell closure).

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
            ps.setuptools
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
            ps.setuptools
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
            ps.setuptools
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

        ps.xonsh.xontribs.xontrib-whole-word-jumping
        # ogz: xontrib-fish-completer REMOVED — `xontrib load fish_completer`
        # is commented out in `config` above, dead weight in the closure.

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
            ps.setuptools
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
    };
    # environment.persistence."/persist".directories = [
    #   ""
    # ];
    programs.zoxide.enableXonshIntegration = true;
    programs.direnv.enableXonshIntegration = true;
  };
}
