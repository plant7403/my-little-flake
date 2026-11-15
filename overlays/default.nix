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
      sops-mcp = final.callPackage ../pkgs/sops-mcp { };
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

    # btop: elide Nix store hashes in the process Command column so that
    # /nix/store/6qqq5prql4952z0wfm5ymjfr7cx4ab7z-systemd-262/lib/... reads as
    # /nix/store/...ab7z-systemd-262/lib/... (last 4 hash chars kept).
    # Display-only: filtering, sorting and the detailed view use the original
    # command. Upstream has no option for this (btop#657; PRs #1859/#1924
    # unmerged), so patch the one drawing call. --replace-fail makes a
    # nixpkgs bump that moves the anchor break the build loudly, not silently.
    btop = prev.btop.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace src/btop_draw.cpp --replace-fail \
          'const auto san_cmd = replace_ascii_control(p.cmd);' \
          'const auto san_cmd = replace_ascii_control([](std::string s) { for (size_t p = 0; (p = s.find("/nix/store/", p)) != std::string::npos;) { const size_t h = p + 11; if (h + 33 <= s.size() and s[h + 32] == 45) { s.replace(h, 32, "..." + s.substr(h + 28, 4)); p = h + 7; } else p = h; } return s; }(p.cmd));'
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

  # omp (oh-my-pi) from the omp-nix flake input -> pkgs.oh-my-pi
  omp = inputs.omp-nix.overlays.default;
  mcp-nixos-fastmcp4 = final: prev: inputs.mcp-nixos.overlays.fastmcp4 final prev;

}
