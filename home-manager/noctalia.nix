{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # The home-manager service wraps programs.noctalia.package independently of
  # the NixOS module, so apply the same thermal-rearm patch here.
  patchedNoctalia = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
    patches = (old.patches or []) ++ [ ../patches/noctalia-fingerprint-thermal-rearm.patch ];
  });

  # Plugins that shell out to `python3` (tordex/processes stats.py, remo/noctes,
  # ahmedhossamdev/reading-list, inti/agent-glow, amancode22/global-menu, miixz/
  # reaction) need a richer interpreter than the system one: gi (PyGObject),
  # psutil, PIL, dbus-python, and pip so noctalia/wallpaper_depth can build its
  # own venv. Only the noctalia service gets this python.
  processMonitorPython = pkgs.python3.withPackages (ps: [
    ps.pygobject3
    ps.psutil
    ps.pillow
    ps.dbus-python
    ps.pip
  ]);

  # Gtk3 pulls Gdk/GdkX11 typelibs whose deps (Pango, PangoCairo, xlib, ...)
  # are not on gi's default search path. gtk-layer-shell is miixz/reaction's
  # overlay typelib.
  giTypelibPath = lib.makeSearchPath "lib/girepository-1.0" [
    pkgs.gtk3
    pkgs.gdk-pixbuf
    pkgs.pango.out
    pkgs.at-spi2-core
    pkgs.gobject-introspection
    pkgs.harfbuzz
    pkgs.glib.out
    pkgs.gtk-layer-shell
  ];

  # alexander/screen-toolkit samples colours with `hyprpicker`, which is built
  # for Hyprland's IPC but only needs wlr-screencopy + layer-shell for the
  # eyedropper path. niri speaks both, and slurp/grim/imagemagick are already
  # installed for the capture actions, so expose hyprpicker's CLI (interactive
  # point pick, `--format=hex`, `--radius`) on top of them. Keeps the plugin's
  # own scripts untouched.
  hyprpickerNiri = pkgs.writeShellScriptBin "hyprpicker" ''
    for arg in "$@"; do
      case "$arg" in
        --help | -h)
          echo "hyprpicker (niri shim: slurp + grim + imagemagick)"
          echo "  --no-fancy --format=hex --radius=<px>"
          exit 0
          ;;
      esac
    done

    geom=$(slurp -p -f '%x,%y %wx%h') || exit 1
    hex=$(grim -g "$geom" -t png - | magick png:- -format '%[hex:p{0,0}]' info:-) || exit 1
    printf '#%s\n' "$hex"
  '';
  # faminec/terminal-widgets drives windows through Hyprland's `hyprctl`;
  # this shim maps the subset it uses onto `niri msg` (no plugin fork).
  hyprctlNiri = pkgs.writeShellScriptBin "hyprctl" ''
    exec ${pkgs.python3}/bin/python3 ${./hyprctl-niri.py} "$@"
  '';

  # Binaries the enabled plugins declare in their manifest `dependencies`
  # and that were missing from the session PATH. `hyprctl` is now a
  # niri-backed shim for terminal-widgets; `hyprpicker` is covered above.
  # `umbriel` is a compositor, `grabit` is an out-of-tree proprietary app,
  # `nvidia-smi` needs an NVIDIA GPU (this box is Intel Iris Plus).
  pluginDeps = with pkgs; [
    # nightwatch75/file-search — disk-usage tab (ncdu 2.x + jq)
    ncdu
    # alexander/screen-toolkit — OCR, QR, palette, lens, recording
    slurp
    tesseract
    imagemagick
    zbar
    translate-shell
    grim
    wl-screenrec
    wf-recorder
    gpu-screen-recorder
    # davemhammer/gocryptfs — encrypted volume mount/unmount
    gocryptfs
    keyutils
    # demencia89/androidconnect + icefish/phone-connect — mDNS discovery
    avahi
    # arrifat346afs/systempulse — Intel GPU telemetry (`nvtop -s`)
    nvtopPackages.intel
    # ishan0121/wallpaper-deck — palette generation
    matugen
    # goldesquemoon/screen-mirror
    wl-mirror
    # pulser/hover-widgets
    wlrctl
    # baizhu/input-echo-bar
    showmethekey
    # faminec/terminal-widgets
    cava
    cbonsai
    unimatrix
    pipes
    lavat
    hyprctlNiri
    # umedbazarov/webapp-maker
    file
    # umedbazarov/webapp-maker — refresh the icon cache and desktop database
    # after writing ~/.local/share/applications entries (both are optional
    # there, but without them new webapps don't show up until a re-login).
    gtk3
    desktop-file-utils
    # alexander/screen-toolkit — eyedropper (`hyprpicker` CLI on niri)
    hyprpickerNiri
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
  ]
  ++ pluginDeps;

  programs.noctalia = {
    enable = true;
    systemd.enable = true;
    package = patchedNoctalia;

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
        pkgs.gtk3
        pkgs.gtk-layer-shell
      ]
    }"
  ];

  # tordex/processes runs `python3` from PATH; prepend our wrapped python for
  # the shell only, while preserving the manager-provided PATH.
  systemd.user.services.noctalia.Service.ExecStart =
    lib.mkForce "${noctaliaWithProcessPython}/bin/noctalia";
}
