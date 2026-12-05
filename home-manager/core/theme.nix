{ ... }:
{
  home.pointerCursor.enable = true;

  stylix = {
    enableReleaseChecks = true;
    targets = {
      rofi = {
        enable = false;
      };
    };
    # Color scheme is owned by the system stylix module
    # (modules/nixos/stylix.nix, base16Scheme metheme) and followed here via
    # homeManagerIntegration.followSystem = true. Do NOT define base16Scheme
    # here — a second definition would be dead code / a second source of truth.
  };
  xdg.userDirs.setSessionVariables = true;
}
