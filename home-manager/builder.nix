# Standalone home-manager config for the remote build user.
#
# Host: c2r19s1 (Ubuntu 22.04, school box), user egkuznet over
#   ssh -p 2222 egkuznet@100.64.0.18
# Nix: nix-portable, NP_LOCATION=/media/egkuznet/External/.nix-portable
#   (no /nix store; store lives on the 120G external disk, NOT the 4.7G /home).
#
# Purpose: manage the *build-role* env declaratively before using this box
# as stellar's --build-host (ssh:// legacy protocol, daemonless).
# Deliberately minimal AND non-invasive: this is a shared, actively-used
# account, so this config manages ONLY build-role files. It does NOT take
# over shells (.bashrc/.profile untouched), services, or desktop state.
#
# Install / upgrade (run ON the builder as egkuznet; read ALL of this first):
#
#   Fresh clone — never reuse the dirty ~/my-little-flake checkout:
#     git clone ssh://git@git.disroot.org/me/my-little-flake.git /var/tmp/builder-home-flake
#     # overlay this lane's files if uncommitted:
#     #   <local>% ssh -p 2222 egkuznet@100.64.0.18 'cat > FILE' < FILE
#     cd /var/tmp/builder-home-flake && git add home-manager/builder.nix flake.nix
#     # ^^^ REQUIRED: flakes only see git-tracked files. Stage-only, never commit here.
#   First-time nix.conf handover (HM takes over the file):
#     mv ~/.config/nix/nix.conf ~/.config/nix/nix.conf.pre-hm
#   Build the generation (sandbox=false comes from nix.conf):
#     ~/builder-bin/nix build --no-warn-dirty \
#       .#homeConfigurations.builder.activationPackage --out-link /var/tmp/hm-gen
#   Activate WITHOUT the home-manager CLI (its nix-env/nix-build deps don't
#   exist under nix-portable). Needs classic tools on PATH from the store nix
#   (adjust version to whatever `nix path-info nixpkgs#nix` resolves to):
#     NIXBIN=/nix/store/qfwk7cyvb885l2mc06ac3a7nmv19nigi-nix-2.34.8/bin
#     NP_RUNTIME=bwrap ~/builder-bin/nix-shell -p bashInteractive --run \
#       "export PATH=$NIXBIN:\$PATH; bash $(cat /var/tmp/hm-gen)/activate"
#
# Environment facts this config depends on (all verified 2026-10-01):
# - NP_RUNTIME=bwrap is REQUIRED (nix-portable auto-select breaks on run;
#   see DavHau/nix-portable#66). Default `nix` runtime builds fine but cannot
#   execute store binaries here.
# - NP_LOCATION=/var/tmp/np (nvme SSD, not the USB disk, not 4.7G /home).
#   Set in ~/builder-bin/* wrappers AND ~/.zshenv (zshenv, NOT zshrc:
#   non-interactive ssh (the --build-host path) sources zshenv only).
# - Kernel blocks unprivileged userns, hence sandbox = false below (required
#   for anything built on this box, incl. the ssh:// --build-host path).
# - nix-portable ships no nix-env/nix-channel (documented missing features).
# - Direct ./result/activate does NOT work outside a runtime (/nix invisible).
# - No ~/.local/state/home-manager/generations bookkeeping (CLI never runs);
#   future upgrades repeat the build+activate above, not `home-manager switch`.
{ pkgs, ... }:
{
  home.username = "egkuznet";
  home.homeDirectory = "/home/egkuznet";
  home.stateVersion = "25.11";

  # Non-NixOS (Ubuntu): profile/env integration without systemd units.
  targets.genericLinux.enable = true;
  programs.home-manager.enable = true;
  news.display = "silent";

  # Build-role nix.conf. Makes flakes + remote-substitution explicit.
  # nix-portable already enabled flakes via its own conf; duplicating here
  # is harmless and keeps the effective config obvious in one place.
  # NOTE: there is deliberately NO allowUnfree here — `allowUnfree` is not a
  # valid nix.conf setting (nix warns "unknown setting" and ignores it).
  # Unfree allowance lives in nixpkgs config below, the only channel that
  # reads it.
  xdg.configFile."nix/nix.conf".text = ''
    experimental-features = nix-command flakes
    builders-use-substitutes = true
    # REQUIRED on c2r19s1: unprivileged user namespaces are kernel-blocked
    # (unshare -m fails), so the build sandbox can never work here. Without
    # this, every locally-built derivation fails with "setting up a private
    # mount namespace: Operation not permitted" — including the ssh://
    # --build-host path, which builds ON this box. Single-user build account,
    # substitutable nixpkgs closures unaffected.
    sandbox = false
  '';

  # Per-user nixpkgs config: the ONLY place `allowUnfree` is valid.
  # (nix.conf has no such setting; nix warns "unknown setting" and ignores it.)
  xdg.configFile."nixpkgs/config.nix".text = ''
    { allowUnfree = true; }
  '';

  # Build-role tools only. No shell managers, no services, no desktop.
  home.packages = with pkgs; [
    git
    jq
  ];
}
