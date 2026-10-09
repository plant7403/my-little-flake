{
  pkgs,
  lib,
  config,
  ...
}:
{
  sops.secrets."system/nix-token" = {
    sopsFile = ../../secrets/common.yaml;
    # Used for both nix (extra-access-tokens) and git credential helper
  };

  programs.gitui.enable = true;

  programs.git = {
    enable = true;
    lfs = {
      enable = true;
    };
    #iniContent.gpg.format = lib.mkForce "gpg";
    signing.format = "openpgp";
    settings = {
      checkout.defaultRemote = "origin";
      # NixOS renders /etc/ssh/ssh_config as a symlink into /nix/store whose
      # Include targets (libvirt/systemd ssh_config.d) are owned by uid 65534,
      # not root. OpenSSH refuses to read a config file not owned by root or
      # the invoking user, so every git remote over ssh dies with
      # "Bad owner or permissions on /nix/store/.../ssh_config.d/...".
      # The store is read-only so the modes cannot be corrected; skipping the
      # system config and reading the user-owned ~/.ssh/config is the fix.
      core.sshCommand = "ssh -F /home/inti/.ssh/config";
      core.eol = "lf";
      #gpg.format = lib.mkForce "gpg";
      #commit.gpgsign = true;
      user = {
        email = "me@o.o";
        name = "me";
        #signingkey = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC4OqADgjR4tD/2BFBTfhoi8AchffLyayrr0X5FSKC00ONzNpYeynuw9+bVbZ5a+O1EI3PPyCXKlmC4U3ZGl/jJWauhyXvT0068LC+hVwJfBwrHNbaq9b1Urgz2Mcv2tX9jbpi0hnxHwCQDTNtXptgxDvSLdz86gc6cBg48Y0cntSeNbHbvWFrcZ0iXUJYMpSVHNKPyR25r7SeNtXFvXzPTjPq/+wGsfnhXqbNDwec41zMsc4TBxHVKELFa1AaQF4QQ2SPQsWLSJ151EkybM4OfBxLulgqCzBYkHfjlqWuQqCwN9DOgFimoFLWJT9f8PUOHsu8q0ryTx7viyiFXK51enMGvthP4uRLWn6WdDb7zhe48HGbkWkVXETx78u5bL7hyIlMu9L3AB8gWKI7BYD+FrUyZkasK/e+JO0ECoil4c6jasqInvLVcyQY0loVyppL89CGTZZfTreZLv4Tt6rFuF9sBQ/FqDuA2L2wRgPZKRj1HiO3pppiAKuu5EG2Faotoi49WqM+RJD6O1RG7jWjCYKHB8TfiqrObJt9YRjYBctbWlNzZQs6oC1hKsLkfx1fjSA8PLDevPvK5jPgU6cUEFK22GouVxbdp8ZicTsi7AK6xGxJ2uENPAMFIuh6tqU6u9nI7mceK0vv343Y3pvvc0MawH/nS4+kIG57lL8hnNQ== cardno:19_271_673";
      };
      diff.colorMoved = "zebra";
      fetch.prune = true;
      init.defaultBranch = "main";
      rebase.autostash = true;
      rebase.autoSquash = true;
      pull.rebase = false;
      push.autoSetupRemote = true;
      merge.tool = "zeditor";
      merge.conflictStyle = "diff3";
      diff.tool = "zedidor";
      mergeTool = {
        keepBackup = false;
        zeditor.cmd = "code --wait --new-window $MERGED";
      };
      difftool.zeditor.cmd = "code --wait --new-window --diff $LOCAL $REMOTE";
      include.path = "./local";
      # GitHub token from sops (system/nix-token = "extra-access-tokens = github.com= <token>")
      # Makes `git clone https://github.com/...` use the same PAT that Nix uses for
      # `extra-access-tokens`, without storing the token in the Nix store.
      # Scoped to github.com only so it doesn't leak to git.disroot.org etc.
      credential."https://github.com".helper =
        "!f() { token=$(cat ${
          config.sops.secrets."system/nix-token".path
        } 2>/dev/null | sed -n 's/.*github\\.com= *//p' | tr -d ' \\n'); if [ -n \"$token\" ]; then echo \"username=oauth2\"; echo \"password=$token\"; fi; }; f";
      # Authenticated wrapper, not a plain URL rewrite: the token also has to
      # reach `gh` and the git-lfs batch API, which read GH_TOKEN (see
      # home.packages below). Git aliases, not shell aliases, because xonsh is
      # the login shell and its alias block lives in modules/nixos/xonsh.nix.
      alias = {
        ghp = "!git-gh pull";
        ghf = "!git-gh fetch";
        ghc = "!git-gh clone";
      };
    };
  };
  programs.jujutsu = {
    enable = true;
    settings = {
      # Config reference
      # https://andre.arko.net/2025/10/15/jj-part-4-configuration/
      # consider user.name/email unset to encourage setting them per-repo?
      user.name = config.programs.git.settings.user.name;
      user.email = config.programs.git.settings.user.email;
      git.colocate = true;

      /*
        signing = {
             behavior = "own";
             backend = "ssh";
             key = config.programs.git.settings.user.signingkey;
           };
      */
      colors = {
        commit_id = "magenta";
        change_id = "cyan";
        "working_copy empty" = "green";
        "working_copy placeholder" = "red";
        "working_copy description placeholder" = "yellow";
        "working_copy empty description placeholder" = "green";
        prefix = {
          bold = true;
          fg = "cyan";
        };
        rest = {
          bold = false;
          fg = "bright black";
        };
        "node elided" = "yellow";
        "node working_copy" = "green";
        "node conflict" = "red";
        "node immutable" = "red";
        "node normal" = {
          bold = false;
        };
        "node" = {
          bold = false;
        };
      };
      git = {
        sign-on-push = true;
        write-change-id-header = true;
      };
      aliases = {
        d = [ "diff" ];
        l = [ "log" ];
        ll = [
          "log"
          "-r"
          ".."
        ];
        tug = [
          "bookmark"
          "move"
          "--from"
          "heads(::@- & bookmarks())"
          "--to"
          "@-"
        ];
      };
      revsets = {
        log = "current_work";
      };
      revset-aliases = {
        "stack()" = "ancestors(reachable(@, mutable()), 2)";
        "stack(x)" = "ancestors(reachable(x, mutable()), 2)";
        "stack(x, n)" = "ancestors(reachable(x, mutable()), n)";
        "current_work" = "trunk()..@ | @..trunk() | trunk() | @:: | fork_point(trunk() | @)";
      };
      template-aliases = {
        "abbreviate_timestamp_suffix(s, suffix, abbr)" = ''
          if(
              s.ends_with(suffix),
              s.remove_suffix(suffix) ++ label("timestamp", abbr)
          )
        '';
        "abbreviate_relative_timestamp(s)" = ''
          coalesce(
              abbreviate_timestamp_suffix(s, " millisecond", "ms"),
              abbreviate_timestamp_suffix(s, " second", "s"),
              abbreviate_timestamp_suffix(s, " minute", "m"),
              abbreviate_timestamp_suffix(s, " hour", "h"),
              abbreviate_timestamp_suffix(s, " day", "d"),
              abbreviate_timestamp_suffix(s, " week", "w"),
              abbreviate_timestamp_suffix(s, " month", "mo"),
              abbreviate_timestamp_suffix(s, " year", "y"),
              s
          )
        '';
        "format_timestamp(timestamp)" = ''
          coalesce(
              if(timestamp.after("1 minute ago"), label("timestamp", "<=1m")),
              abbreviate_relative_timestamp(timestamp.ago().remove_suffix(' ago').remove_suffix('s'))
          )
        '';
      };
      templates = {
        draft_commit_description = ''
          concat(
            coalesce(description, default_commit_description, "\n"),
            if(
              config("ui.should-sign-off").as_boolean() && !description.contains("Signed-off-by: " ++ author.name()),
              "\nSigned-off-by: " ++ author.name() ++ " <" ++ author.email() ++ ">",
            ),
            surround(
              "\nJJ: This commit contains the following changes:\n", "",
              indent("JJ:     ", diff.stat(72)),
            ),
            "\nJJ: ignore-rest\n",
            diff.git(),
          )
        '';
      };
    };
  };
  # Authenticated GitHub wrapper.
  #
  # Git's own https transport is not REST-quota'd, but git-lfs batch requests,
  # submodule fetches and `gh` all call api.github.com. Anonymous that is
  # 60 req/h per egress IP and stellar shares 104.28.224.82 with other hosts —
  # measured 60/60 exhausted, while the same request with this token returns
  # 5000/5000. Same sops PAT as nix extra-access-tokens
  # (modules/nixos/system/frameworks.nix:167) and the credential helper above.
  #
  # The token is read from the decrypted secret at runtime and passed via the
  # environment, never argv, so `ps` cannot observe it.
  home.packages = [
    (pkgs.writeShellApplication {
      name = "git-gh";
      runtimeInputs = [ pkgs.git ];
      text = ''
        token_path=${lib.escapeShellArg config.sops.secrets."system/nix-token".path}
        if [[ ! -r "$token_path" ]]; then
          printf 'git-gh: secret %s is not readable\n' "$token_path" >&2
          exit 1
        fi
        token=$(sed -n 's/.*github\.com= *//p' "$token_path" | tr -d ' \n')
        if [[ -z "$token" ]]; then
          printf 'git-gh: no github.com token in %s\n' "$token_path" >&2
          exit 1
        fi
        # Covers `gh` and the git-lfs batch API, which read these directly.
        export GH_TOKEN="$token"
        export GITHUB_TOKEN="$token"
        # An unauthenticated interactive fallback would just burn the 60/h
        # ceiling again and look like a hang.
        export GIT_TERMINAL_PROMPT=0
        # Drop ambient helpers first so nothing answers before ours; scope the
        # replacement to github.com so other remotes never see the token.
        exec git \
          -c credential.helper= \
          -c "credential.https://github.com.helper=!f() { echo username=oauth2; echo password=\$GH_TOKEN; }; f" \
          "$@"
      '';
    })
  ];

  home.persistence."/persist" = {
    directories = [ ];
    files = [ ];
  };
}
