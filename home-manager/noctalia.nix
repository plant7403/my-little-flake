{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # tordex/processes (community plugin) shells out to `python3`; its stats.py
  # imports gi (PyGObject), psutil and PIL. The system python3 has none of
  # them, so give only the noctalia service a python that does.
  processMonitorPython = pkgs.python3.withPackages (ps: [
    ps.pygobject3
    ps.psutil
    ps.pillow
  ]);

  # Gtk3 pulls Gdk/GdkX11 typelibs whose deps (Pango, PangoCairo, xlib, ...)
  # are not on gi's default search path.
  giTypelibPath = lib.makeSearchPath "lib/girepository-1.0" [
    pkgs.gtk3
    pkgs.gdk-pixbuf
    pkgs.pango.out
    pkgs.at-spi2-core
    pkgs.gobject-introspection
    pkgs.harfbuzz
    pkgs.glib.out
  ];

  # Shadow python3 only for noctalia child processes; the rest of the
  # session keeps the normal python3.
  python3WithGtk = pkgs.writeShellScriptBin "python3" ''
    export GI_TYPELIB_PATH=${giTypelibPath}''${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}
    exec ${processMonitorPython}/bin/python3 "$@"
  '';

  noctaliaWithProcessPython = pkgs.writeShellScriptBin "noctalia" ''
    export PATH=${python3WithGtk}/bin:$PATH
    exec ${lib.getExe config.programs.noctalia.package} "$@"
  '';
in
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

  # tordex/processes runs `python3` from PATH; prepend our wrapped python for
  # the shell only, while preserving the manager-provided PATH.
  systemd.user.services.noctalia.Service.ExecStart =
    lib.mkForce "${noctaliaWithProcessPython}/bin/noctalia";
}
