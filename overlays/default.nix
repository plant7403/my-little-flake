{ inputs, ... }: {
  # p7y laziness note: every overlay below is a function returning a lazy
  # attrset — `import ../pkgs` / `import inputs.nixpkgs-unstable` evaluate
  # nothing until an attribute is actually demanded, so keeping `additions`
  # global costs no extra eval. `unstable-packages` likewise only imports
  # nixpkgs-unstable when `unstablePkgs` is accessed. Do NOT "eagerly"
  # pre-evaluate these (e.g. builtins.attrValues) for "warmth".
  # This one brings our custom packages from the 'pkgs' directory
  # Inject craneLib for packages that need it (aoe) so NixOS eval doesn't break
  additions =
    final: _prev:
    (import ../pkgs (
      final
      // {
        craneLib = inputs.crane.mkLib final;
      }
    ))
    // {
      workmux = inputs.workmux.packages.${final.stdenv.hostPlatform.system}.default;
      sops-mcp = final.callPackage ../pkgs/sops-mcp { };
    };

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
    noctalia = prev.noctalia.overrideAttrs (oldAttrs: {
      postPatch = (oldAttrs.postPatch or "") + ''
        # Match bar border (secondary, 3px) for panels / menus / popups / OSD / notifications
        #  - bar: [bar.main] border="secondary" border_width=3.0 in home-manager/config/settings.toml
        #  - panels/cards/popups default to Outline/1px; patch to secondary/3px
        substituteInPlace src/ui/style.h \
          --replace-fail "inline constexpr float borderWidth = 1.0F;" "inline constexpr float borderWidth = 3.0F;"

        # Box / Flex card & panel styles
        substituteInPlace src/ui/controls/box.cpp \
          --replace-fail "colorSpecFromRole(ColorRole::Outline)" "colorSpecFromRole(ColorRole::Secondary)"
        substituteInPlace src/ui/controls/flex.cpp \
          --replace-fail "colorSpecFromRole(ColorRole::Outline)" "colorSpecFromRole(ColorRole::Secondary)"

        # Attached/floating panel backgrounds (panel_manager + persistent host)
        substituteInPlace src/shell/panel/panel_manager.cpp \
          --replace-fail "colorSpecFromRole(ColorRole::Outline" "colorSpecFromRole(ColorRole::Secondary"
        substituteInPlace src/shell/panel/persistent_panel_host.cpp \
          --replace-fail "colorSpecFromRole(ColorRole::Outline" "colorSpecFromRole(ColorRole::Secondary"

        # OSD popup card (outline -> secondary, width already patched via style.h)
        substituteInPlace src/shell/osd/osd_overlay.cpp \
          --replace-fail "colorSpecFromRole(ColorRole::Outline)" "colorSpecFromRole(ColorRole::Secondary)"

        # Notification toast: keep Error for critical, map normal Outline -> secondary
        substituteInPlace src/shell/notification/notification_toast.cpp \
          --replace-fail "ColorRole::Outline), borderWidth" "ColorRole::Secondary), borderWidth"
      '';
    });

    # NOTE: libfprint-tod / fprintd-tod overrides removed (unused, kept in git history)
  };

  # When applied, the unstable nixpkgs set (declared in the flake inputs) will
  # be accessible through 'pkgs.unstablePkgs'
  unstable-packages = final: _prev: {
    unstablePkgs = import inputs.nixpkgs-unstable {
      system = final.stdenv.hostPlatform.system;
      config.allowUnfree = true;
    };
  };

}
