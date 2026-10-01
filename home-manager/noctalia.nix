{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.noctalia.homeModules.default
  ];

  home.packages = [
    pkgs.noctalia-wallpaperctl
  ];

  programs.noctalia = {
    enable = true;
    systemd.enable = true;

    # mkForce (lk9e): our TOML is the complete app-managed config and matches
    # the live system. Since the nixpkgs_2 bump to b4fd65b the input module
    # defines dock.background_opacity=0.5 at default priority, colliding with
    # our TOML value — force ours so eval merges deterministically.
    settings = lib.mkForce (builtins.fromTOML (builtins.readFile ./config/settings.toml));

    customPalettes.stylix = lib.mkForce (builtins.fromJSON (builtins.readFile ./config/stylix.json));
  };

  # k6f: wallpaper_depth venv (pip numpy/onnxruntime wheels) dlopens
  # libstdc++/libz via the stock glibc loader, which ignores NIX_LD_LIBRARY_PATH
  # (nix-ld shim only engages for /lib64/ld-linux binaries, not store-python).
  # Give the service a real LD_LIBRARY_PATH; pipewire.jack preserves the
  # manager-provided entry this override replaces.
  systemd.user.services.noctalia.Service.Environment = [
    "LD_LIBRARY_PATH=${
      lib.makeLibraryPath [
        pkgs.stdenv.cc.cc
        pkgs.zlib
        pkgs.pipewire.jack
      ]
    }"
  ];
}
