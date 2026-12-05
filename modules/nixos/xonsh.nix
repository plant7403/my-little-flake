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
    # xxh keeps this shell on remote Linux hosts without installing there;
    # ~/.xxh stays hermetic, and the shell is fetched on first connect.
    home-manager.users."inti".xdg.configFile."xxh/config.xxhc".text = ''
      hosts:
        ".*":
          +s: xonsh
          +I:
            - xxh-shell-xonsh
    '';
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
      starship
      jj-starship
      # NOTE: jupyterlab/notebook/jupyter-core/jupyter-client removed — use devShell instead
      coreutils-prefixed
      # Python coding tools (declarative; no imperative uv tool installs).
      python314Packages.ipython
      python314Packages.ptpython
      marimo
      basedpyright
      uv
      xxh
      # python314Packages.euporie
      # (lib.meta.lowPrio python314)
    ];
    # services.jupyter.enable = true;
    # services.jupyterhub.enable = true;
    # services.jupyter.user = "inti";

    programs.xonsh = {
      # Fast shim: only real terminals parse the full rc from xonshrc.full.
      # Zed's `$SHELL -l -i -c` env capture has no tty and skips the ~276-line
      # rc, whose xonsh parsing cost dominates startup under load.
      config = builtins.readFile ./xonshrc.fast;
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
            # Upstream writes segment JSON non-atomically; an interrupted write
            # leaves 0-byte files that make DiskSegment abort xonsh startup.
            substituteInPlace xontrib_looseene/backend.py \
              --replace "json.loads((self.path / 'vocab.json').read_text('utf-8'))" "json.loads((self.path / 'vocab.json').read_text('utf-8') or '{}')" \
              --replace "json.loads((self.path / 'doc_idx.json').read_text())" "json.loads((self.path / 'doc_idx.json').read_text() or '{}')"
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
          pname = "xontrib-fzf-completions";
          version = "0.0.3";
          format = "wheel";
          src = pkgs.fetchurl {
            url = "https://files.pythonhosted.org/packages/be/52/25a3f1d0e07339ff032412345e490323c5152c4ec417bcbfb5433529c9a5/xontrib_fzf_completions-0.0.3-py3-none-any.whl";
            hash = "sha256-EpJ3489MrwJ3LUdaWQgjIdLoahj6JcEB2HMJ+1HjT1o=";
          };
          doCheck = false;
        })
        (
          let
            _tokenize-output = ps.buildPythonPackage {
              pname = "tokenize-output";
              version = "0.4.10";
              format = "wheel";
              src = pkgs.fetchurl {
                url = "https://files.pythonhosted.org/packages/0e/ac/616053a95c2ab3eddf086222235434287124887369d700eb089eb5f337da/tokenize_output-0.4.10-py3-none-any.whl";
                hash = "sha256-Hvsw4inSaEDl/0wjydj8+wWaZBwgsyhv3ynrqqub21w=";
              };
              propagatedBuildInputs = [ ps.demjson3 ];
              doCheck = false;
            };
          in
          ps.buildPythonPackage {
            pname = "xontrib-output-search";
            version = "0.6.6";
            format = "setuptools";
            src = pkgs.fetchurl {
              url = "https://files.pythonhosted.org/packages/dd/0c/dee502a20fbd4d18a39131f7549c6f72759748251b6a7b95b6d6e6f69e51/xontrib_output_search-0.6.6.tar.gz";
              hash = "sha256-x3nM/+0oIqOIWOTLUxaCtRKgA11bacwRdlJj2styBjI=";
            };
            nativeBuildInputs = [ ps.setuptools ];
            propagatedBuildInputs = [ _tokenize-output ];
            doCheck = false;
          }
        )

        (ps.buildPythonPackage {
          pname = "xontrib-pipeliner";
          version = "0.5.1";
          format = "wheel";
          src = pkgs.fetchurl {
            url = "https://files.pythonhosted.org/packages/2c/87/9fa50c4379f97a27a9802583798cc1b4c33f8375856f03d03321076fe784/xontrib_pipeliner-0.5.1-py3-none-any.whl";
            hash = "sha256-j1uOGl77ioCX57M3K7GbqmrtGtC2EYq4S1HEbr8Nz9w=";
          };
          propagatedBuildInputs = [
            ps.xonsh
            ps.six
          ];
          doCheck = false;
        })
        (ps.buildPythonPackage {
          pname = "xontrib-hist-format";
          version = "0.0.14";
          format = "wheel";
          src = pkgs.fetchurl {
            url = "https://files.pythonhosted.org/packages/eb/64/66204c5b7a856e26741b9aa8bd52b893b4643ae6e3c9853eb578a32775c5/xontrib_hist_format-0.0.14-py3-none-any.whl";
            hash = "sha256-2ecYKA8bC9DYVU1x+y0IofWOjVA8RLUXRfspKrMSzjM=";
          };
          doCheck = false;
        })
        (ps.buildPythonPackage {
          pname = "xontrib-clp";
          version = "0.1.7";
          format = "wheel";
          src = pkgs.fetchurl {
            url = "https://files.pythonhosted.org/packages/d2/b0/cb611ea4188a1656f450e57cb97394e900bd82c86baed889bdb6392fe645/xontrib_clp-0.1.7-py3-none-any.whl";
            hash = "sha256-eryGVpnTvZSv0lpvB3yx0pthYGFzbDiQsqFtl9qGjNI=";
          };
          propagatedBuildInputs = [
            ps.xonsh
            ps.pyperclip
          ];
          doCheck = false;
        })

        (ps.buildPythonPackage {
          pname = "xontrib-sh";
          version = "0.3.2";
          format = "pyproject";
          src = pkgs.fetchPypi {
            pname = "xontrib_sh";
            version = "0.3.2";
            hash = "sha256-01KrEwkv01gf/e1/0MNvvsmLMRWZf/8KYANlIMUQSho=";
          };
          buildInputs = [ ps.setuptools ];
          postPatch = ''
            cat > pyproject.toml <<TOML
            [project]
            name = "xontrib-sh"
            version = "0.3.2"
            description = "Paste and run commands from bash, zsh, fish, tcsh, pwsh, cmd in xonsh shell."
            readme = "README.md"
            requires-python = ">=3.6"
            license = { text = "BSD" }
            keywords = ["xontrib", "xonsh"]

            [tool.setuptools]
            package-data = { xontrib = ["*.py"] }

            [tool.setuptools.packages.find]
            include = ["xontrib*"]

            [project.entry-points."xonsh.xontribs"]
            sh = "xontrib.sh"

            [build-system]
            requires = ["setuptools>=43.0.0", "wheel"]
            build-backend = "setuptools.build_meta"
            TOML
          '';
          doCheck = false;
        })

        (ps.buildPythonPackage {
          pname = "xontrib-hist-navigator";
          version = "1.0.1";
          format = "pyproject";
          src = pkgs.fetchPypi {
            pname = "xontrib-hist-navigator";
            version = "1.0.1";
            hash = "sha256-0vfjw/yzDjHioz1d0BUyeVXaGDs6qBPKDVQny18fWRc=";
          };
          propagatedBuildInputs = [ ps.prompt-toolkit ];
          buildInputs = [ ps.setuptools ];
          postPatch = ''
            cat > pyproject.toml <<TOML
            [project]
            name = "xontrib-hist-navigator"
            version = "1.0.1"
            description = "A Xonsh plugin to navigate between directories like fish's prevd/nextd"
            readme = "README.md"
            requires-python = ">=3.9"
            license = { text = "MIT" }
            keywords = ["xontrib", "xonsh"]

            [tool.setuptools]
            package-data = { xontrib = ["*.py"] }

            [tool.setuptools.packages.find]
            include = ["xontrib*"]

            [project.entry-points."xonsh.xontribs"]
            hist_navigator = "xontrib.hist_navigator"

            [build-system]
            requires = ["setuptools>=43.0.0", "wheel"]
            build-backend = "setuptools.build_meta"
            TOML
          '';
          doCheck = false;
        })
      ];
    };
    # Full rc is loaded by xonshrc.fast only when stdin is a real terminal.
    environment.etc."xonsh/xonshrc.full".source = ./xonshrc.full;
    # environment.persistence."/persist".directories = [
    #   ""
    # ];
    programs.zoxide.enableXonshIntegration = true;
    programs.direnv.enableXonshIntegration = true;
  };
}
