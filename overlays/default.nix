{ inputs, ... }: {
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
    };

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
    # libfprint-tod = prev.libfprint-tod.overrideAttrs (prevAttrs: rec {
    #   version = "1.94.6+tod1";
    #   src = final.fetchFromGitLab {
    #     domain = "gitlab.freedesktop.org";
    #     owner = "3v1n0";
    #     repo = "libfprint";
    #     rev = "v${version}";
    #     hash = "sha256-Ce56BIkuo2MnDFncNwq022fbsfGtL5mitt+gAAPcO/Y=";
    #   };
    #   mesonFlags = prevAttrs.mesonFlags ++ [
    #     "-Dudev_rules_dir=${placeholder "out"}/lib/udev/rules.d"
    #   ];
    #   nativeBuildInputs = prevAttrs.nativeBuildInputs;
    #   postPatch = ''
    #     ${prevAttrs.postPatch}
    #     patchShebangs ./libfprint/tod/tests/*.sh
    #   '';
    # });

    # fprintd-tod = prev.fprintd-tod.overrideAttrs rec {
    #   version = "1.94.3";
    #   src = final.fetchFromGitLab {
    #     domain = "gitlab.freedesktop.org";
    #     owner = "libfprint";
    #     repo = "fprintd";
    #     rev = "v${version}";
    #     hash = "sha256-shH+ctQAx4fpTMWTmo3wB45ZS38Jf8RknryPabfZ6QE=";
    #   };
    #   patches = null;
    #   postPatch = prev.fprintd.postPatch;
    # };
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
