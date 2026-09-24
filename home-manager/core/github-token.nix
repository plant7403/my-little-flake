{ config, ... }:
# Expose sops system/nix-token as GITHUB_TOKEN/GH_TOKEN at shell runtime
# (beads: my-little-flake-h8d0). Secret file holds one line
# `extra-access-tokens = github.com=<PAT>`; extraction mirrors
# home-manager/core/git.nix credential helper. Runtime-only read via
# config.sops.secrets path — never interpolated at eval time, so no
# value lands in /nix/store. Silent when the secret is absent.
{
  sops.secrets."system/nix-token" = {
    sopsFile = ../../secrets/common.yaml;
    # Shared with git.nix nix extra-access-tokens + git credential helper
  };

  programs.bash.initContent = ''
    if [[ -r "${config.sops.secrets."system/nix-token".path}" ]]; then
      _github_token=$(sed -n 's/.*github\.com= *//p' "${
        config.sops.secrets."system/nix-token".path
      }" 2>/dev/null | tr -d ' \n')
      if [[ -n "$_github_token" ]]; then
        export GITHUB_TOKEN="$_github_token"
        export GH_TOKEN="$_github_token"
      fi
      unset _github_token
    fi
  '';

  programs.zsh.initContent = ''
    if [[ -r "${config.sops.secrets."system/nix-token".path}" ]]; then
      _github_token=$(sed -n 's/.*github\.com= *//p' "${
        config.sops.secrets."system/nix-token".path
      }" 2>/dev/null | tr -d ' \n')
      if [[ -n "$_github_token" ]]; then
        export GITHUB_TOKEN="$_github_token"
        export GH_TOKEN="$_github_token"
      fi
      unset _github_token
    fi
  '';
}
