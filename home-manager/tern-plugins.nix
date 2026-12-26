{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # tern-pdf invokes target/release/tern-pdf inside its plugin dir; Poppler on PATH.
  ternPdfHelper = pkgs.rustPlatform.buildRustPackage {
    pname = "tern-pdf-helper";
    version = "0.1.0";
    src = inputs.tern-pdf;
    cargoLock.lockFile = "${inputs.tern-pdf}/Cargo.lock";
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    postInstall = ''
      wrapProgram $out/bin/tern-pdf \
        --prefix PATH : ${lib.makeBinPath [ pkgs.poppler-utils ]}
    '';
  };
  ternPdfPlugin = pkgs.runCommand "tern-pdf-plugin" { } ''
    mkdir -p $out/target/release
    cp ${inputs.tern-pdf}/plugin.toml ${inputs.tern-pdf}/host.luau \
      ${inputs.tern-pdf}/window.luau ${inputs.tern-pdf}/style.css $out/
    ln -s ${ternPdfHelper}/bin/tern-pdf $out/target/release/tern-pdf
  '';
in
{
  # Declarative Tern plugins (pattern adopted from plumj-am/nixos tern module).
  # Tern reads ~/.config/tern/plugins/<id>/ (directory name = plugin id).
  # Existing unmanaged plugins (htmlpreview, knowledge.path) are left in place.
  xdg.configFile."tern/plugins/kai".source = "${inputs.tern-kai}/kai";
  xdg.configFile."tern/plugins/flowboard".source = "${inputs.tern-todocanvas}/plugins/flowboard";
  xdg.configFile."tern/plugins/tern-anki".source = inputs.tern-flashcards;
  # omp-bridge (tern half): runs Luau from omp's tern_exec tool; pairs with omp extension.
  xdg.configFile."tern/plugins/omp-bridge".source = inputs.tern-omp-bridge;
  # omp-stretch (tern half): routes stretch-link clicks to omp (needed for omp < 19.8.7; host has 19.8.4).
  xdg.configFile."tern/plugins/omp-stretch".source = "${inputs.tern-omp-stretch}/tern-plugin";
  # Overseer: macOS-targeted per upstream README; linked declaratively (may be limited on Linux).
  xdg.configFile."tern/plugins/overseer".source = inputs.tern-overseer;

  # blastworksai/tools monorepo: TODO is a subdir plugin (read-only /glitch-plan checklist).
  xdg.configFile."tern/plugins/todo".source = "${inputs.tern-blastworks-tools}/plugins/tern/TODO";
  xdg.configFile."tern/plugins/git-tasks".source = inputs.tern-git-tasks;
  # Beads (wangm23456): pure Luau, needs `bd` on PATH. Distinct from Roflochinsky/beads-tern (same id).
  xdg.configFile."tern/plugins/beads".source = inputs.tern-beads;

  # Awesome Tern picks: native Forgejo PR/Actions/issues pane.
  xdg.configFile."tern/plugins/tern-forgejo-tui".source = inputs.tern-forgejo-tui;
  # Native `jj status` lens.
  xdg.configFile."tern/plugins/jj".source = inputs.tern-jj-status;
  # GnuPG pinentry pane (binary installed from its Tern Settings pane).
  xdg.configFile."tern/plugins/pinentry-tern".source = "${inputs.pinentry-tern}/plugin";
  # Scheduled omp agent runs.
  xdg.configFile."tern/plugins/tern-agent-scheduler".source = inputs.tern-agent-scheduler;
  # Prompt-cache countdown; pairs with the @horizonloop/omp-cache-meter omp extension.
  xdg.configFile."tern/plugins/cache-meter".source = "${inputs.omp-cache-meter}/tern-plugin";

  # Remaining Awesome Tern picks.
  xdg.configFile."tern/plugins/annotate".source = inputs.tern-annotate;
  xdg.configFile."tern/plugins/prguide".source = inputs.tern-pr-guide;
  xdg.configFile."tern/plugins/margin".source = inputs.tern-margin;
  xdg.configFile."tern/plugins/pdf".source = ternPdfPlugin;
  # Marketplace (jwl93/tern-related#de4452e, CJK scrubbed): vendored copy, not a flake input.
  xdg.configFile."tern/plugins/marketplace".source = ./tern-vendor/marketplace;

  # Remove the old unmanaged real dir so the vendored symlink can land (home-manager refuses to overwrite it).
  home.activation.ternVendorCleanup = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
    if [ -e "$HOME/.config/tern/plugins/marketplace" ] && [ ! -L "$HOME/.config/tern/plugins/marketplace" ]; then
      rm -rf "$HOME/.config/tern/plugins/marketplace"
    fi
  '';
  # nom/nom-build/nom-shell replaced with the Tern card-drawing build.
  home.packages = [ inputs.tern-plugins-nom.packages.${pkgs.system}.tern-nom ];

  # tern-obsidian needs writable node_modules (bun install), so copy rather than symlink.
  home.activation.ternObsidian = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    export PATH=${
      lib.makeBinPath [
        pkgs.bun
        pkgs.coreutils
      ]
    }:$PATH
    dir="$HOME/.config/tern/plugins/obsidian"
    mkdir -p "$dir"
    cp -r --no-preserve=mode "${inputs.tern-obsidian}/." "$dir/"
    if [ ! -d "$dir/node_modules" ]; then
      (cd "$dir" && $DRY_RUN_CMD bun install --frozen-lockfile)
    fi
  '';

  # Sterna's helpers live at ../contents/scripts relative to tern/, so it needs
  # the whole checkout; Margin needs its `margin` CLI on PATH.
  home.activation.ternExtras = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    export PATH=${
      lib.makeBinPath [
        pkgs.python3
        pkgs.nodejs_24
        pkgs.git
        pkgs.coreutils
      ]
    }:$PATH
    sterna="$HOME/.local/share/sterna"
    mkdir -p "$sterna"
    cp -r --no-preserve=mode "${inputs.sterna}/." "$sterna/"
    chmod -R u+w "$sterna"
    ln -sfn "$sterna/tern" "$HOME/.config/tern/plugins/sterna"
    $DRY_RUN_CMD python3 "$sterna/contents/scripts/install_integration.py" --omp-extension \
      || echo "ternExtras: sterna omp extension install failed" >&2
    marginDir="$HOME/.local/share/tern-margin"
    if [ ! -f "$marginDir/node_modules/tern-margin/bin/margin.mjs" ]; then
      mkdir -p "$marginDir"
      $DRY_RUN_CMD npm install --prefix "$marginDir" --no-audit --no-fund github:Noctivoro/tern-margin \
        || echo "ternExtras: margin CLI install failed; rerun npm install --prefix $marginDir github:Noctivoro/tern-margin" >&2
    fi
    ln -sfn "$marginDir/node_modules/.bin/margin" "$HOME/.local/bin/margin"
  '';
}
