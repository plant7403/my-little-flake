{ inputs, ... }: {
  # Every overlay below is a function returning a lazy attrset — `import
  # ../pkgs` evaluates nothing until an attribute is actually demanded, so
  # keeping `additions` global costs no extra eval. Do NOT "eagerly"
  # pre-evaluate these (e.g. builtins.attrValues) for "warmth".
  # This one brings our custom packages from the 'pkgs' directory
  additions =
    final: _prev:
    (import ../pkgs final)
    // {
      # sops-mcp comes from ../pkgs (pkgs/sops-mcp.nix); override only nix-mcp.
      nix-mcp = inputs.nix-mcp.packages.${final.stdenv.hostPlatform.system}.default;
    };

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = _final: prev: {
    # clevis + luksmeta: drop asciidoc/dblatex/inkscape doc chain (inkscape
    # alone is a multi-hour source build). Initrd unlock uses the binaries;
    # docs are dispensable. Chain: clevis|luksmeta -> asciidoc-full ->
    # dblatex-full -> inkscape-1.4.4. Proven live 2026-09-22: doc-stripped
    # clevis output is store-valid (r8jf64...). Referrer proof:
    # `nix-store -q --referrers asciidoc-full.drv` == luksmeta.drv (clevis was
    # a red herring — its nativeBuildInputs were already clean).
    clevis = prev.clevis.overrideAttrs (old: {
      # Drop the `man` output and its nativeBuildInputs (asciidoc).
      # Keeps only `out` (binary + systemd units) — no inkscape.
      outputs = [ "out" ];
      nativeBuildInputs = builtins.filter (
        drv: !(prev.lib.hasInfix "asciidoc" (toString drv))
      ) old.nativeBuildInputs;
    });
    luksmeta = prev.luksmeta.overrideAttrs (old: {
      # Already outputs=["out"]; just drop asciidoc from nativeBuildInputs.
      nativeBuildInputs = builtins.filter (
        drv: !(prev.lib.hasInfix "asciidoc" (toString drv))
      ) old.nativeBuildInputs;
    });

    # nixpkgs' cargoSetupHook now exports AWS_LC_SYS_USE_SYSTEM=1 for every
    # cargo package; firecracker has no system AWS-LC in buildInputs and its
    # aws-lc-sys 0.44.0 treats that as a hard failure. Build the bundled copy.
    firecracker = prev.firecracker.overrideAttrs (_old: {
      dontCargoUseSystemLibs = true;
    });

    # btop: in the process list, show only the program name (no Command
    # column) at normal popup/split widths. btop already does this below 56
    # columns, but then gives the name a tiny 8-char field; raise that cutoff
    # to 160 columns and let the name column absorb the reclaimed space. At
    # fullscreen/maximized width the normal Program + Command layout returns.
    # Upstream has no option for this (btop#657), so patch the two layout
    # lines. --replace-fail makes a nixpkgs bump that moves an anchor break
    # the build loudly, not silently.
    btop = prev.btop.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace src/btop_draw.cpp --replace-fail \
          'prog_size = (width > 70 ? 16 : ( width > 55 ? 8 : width - user_size - thread_size - 33));' \
          'prog_size = (width >= 160 ? 16 : width - user_size - thread_size - 33);'
        substituteInPlace src/btop_draw.cpp --replace-fail \
          'cmd_size = (width > 55 ? width - prog_size - user_size - thread_size - 33 : -1);' \
          'cmd_size = (width >= 160 ? width - prog_size - user_size - thread_size - 33 : -1);'
        substituteInPlace src/btop_draw.cpp --replace-fail \
          'cmd_size += 5;' \
          'if (cmd_size > 0) cmd_size += 5;'
      '';
    });

    # NOTE: noctalia override removed 2026-10-01 (slim-the-build): the border
    # postPatch never applied to the flake (cachix) package we actually run,
    # and overrideAttrs broke the cache for the pkgs.noctalia copy used by
    # niri-wallpaper-watcher. Stock nixpkgs noctalia is binary-cached again.

    # NOTE: libfprint-tod / fprintd-tod overrides removed (unused, kept in git history)
  };

  # mcp-nixos: provides mcp-nixos package + fastmcp4 overlay to fix upstream version mismatch
  # nixpkgs python3Packages.fastmcp (3.4.7) cannot import against its own mcp 2.2.0
  # (mcp.server.lowlevel.server.request_ctx is gone), so nixpkgs' mcp-nixos is
  # unbuildable; build the flake input's package against its vendored fastmcp 4
  # instead. nixpkgs' mcp-types inherits version/src from the *final* mcp, while
  # the input's fastmcp4 extension picks mcp from mcp-types.version -> infinite
  # recursion; pin mcp-types to the previous layer's mcp to break the cycle.
  mcp-nixos-default = final: _prev: {
    mcp-nixos = inputs.mcp-nixos.lib.mkMcpNixos {
      pkgs = final;
      python3Packages = final.python3Packages.overrideScope (
        _: pyPrev: {
          mcp-types = pyPrev.mcp-types.overrideAttrs { inherit (pyPrev.mcp) version src; };
        }
      );
    };
  };

  # omp (oh-my-pi) from the omp-nix flake input -> pkgs.oh-my-pi.
  # Pinned to 19.0.1: 19.7.0 removed @earendil-works/pi-tui compat that
  # pi-lens/workflow plugins still import, breaking plugin load. 19.0.1 also
  # keeps the Kitty scrollback-placement cleanup fix (upstream #19749).
  # Revisit when pi-lens + @quintinshaw/pi-dynamic-workflows ship 19.7.0 compat.
  omp =
    final: _prev:
    let
      upstream = inputs.omp-nix.overlays.default final _prev;
      pin = {
        x86_64-linux = {
          version = "19.0.1";
          url = "https://github.com/can1357/oh-my-pi/releases/download/v19.0.1/omp-linux-x64";
          nixHash = "sha256-bO7wRDCFG7EFDG/aOvRnQS60ShHfCm/4Eh/mAQE8VBU=";
        };
        aarch64-linux = {
          version = "19.0.1";
          url = "https://github.com/can1357/oh-my-pi/releases/download/v19.0.1/omp-linux-arm64";
          nixHash = "sha256-I37eD0mU1h9SOALEz1YtTki650wYit15LQbQUbkHzs8=";
        };
        x86_64-darwin = {
          version = "19.0.1";
          url = "https://github.com/can1357/oh-my-pi/releases/download/v19.0.1/omp-darwin-x64";
          nixHash = "sha256-jWJQLu3ox6QzEXmENNCjGhwCSjq8Vr7cTaIAzM+U/qE=";
        };
        aarch64-darwin = {
          version = "19.0.1";
          url = "https://github.com/can1357/oh-my-pi/releases/download/v19.0.1/omp-darwin-arm64";
          nixHash = "sha256-L+Qgu9APgYmYFuUcvuuVk6+lnZNo1iydPnhTXVQOMvY=";
        };
      };
      system = final.stdenv.hostPlatform.system;
    in
    upstream
    // {
      oh-my-pi =
        if pin ? ${system} then upstream.oh-my-pi.override (pin.${system}) else upstream.oh-my-pi;
    };
  mcp-nixos-fastmcp4 = final: prev: inputs.mcp-nixos.overlays.fastmcp4 final prev;

}
