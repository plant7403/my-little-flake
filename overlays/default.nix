{ inputs, ... }: {
  # p7y laziness note: every overlay below is a function returning a lazy
  # attrset — `import ../pkgs` / `import inputs.nixpkgs-unstable` evaluate
  # nothing until an attribute is actually demanded, so keeping `additions`
  # global costs no extra eval. `unstable-packages` likewise only imports
  # nixpkgs-unstable when `unstablePkgs` is accessed. Do NOT "eagerly"
  # pre-evaluate these (e.g. builtins.attrValues) for "warmth".
  # This one brings our custom packages from the 'pkgs' directory
  # NOTE: no craneLib injection (slim-the-build 2026-10-01 removed aoe, the
  # only crane consumer). Re-add `final // { craneLib = inputs.crane.mkLib
  # final; }` if a crane-built package returns. `crane` input stays for the
  # vc1s stale-input prune to decide.
  additions =
    final: _prev:
    (import ../pkgs final)
    // {
      workmux = inputs.workmux.packages.${final.stdenv.hostPlatform.system}.default;
      sops-mcp = final.callPackage ../pkgs/sops-mcp { };
    };

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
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

    # NOTE: noctalia override removed 2026-10-01 (slim-the-build): the border
    # postPatch never applied to the flake (cachix) package we actually run,
    # and overrideAttrs broke the cache for the pkgs.noctalia copy used by
    # niri-wallpaper-watcher. Stock nixpkgs noctalia is binary-cached again.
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
