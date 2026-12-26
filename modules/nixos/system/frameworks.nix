{
  lib,
  pkgs,
  inputs,
  outputs,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.frameworks;
in
{
  imports = [
    inputs.home-manager.nixosModules.home-manager
    #inputs.nix4vscode.overlays.forVscode
    #inputs.determinate.nixosModules.default
  ];

  options.modules.frameworks = {
    lix = mkOption {
      type = types.bool;
      default = false;
    };
    nh = mkOption {
      type = types.bool;
      default = false;
    };
    ghtoken = mkOption {
      type = types.bool;
      default = false;
    };
    flakeHub = mkOption {
      type = types.bool;
      default = false;
    };
    homeManager = {
      enable = mkOption {
        type = types.bool;
        default = false;
      };
      variant = mkOption {
        type = types.str;
        default = "home.nix";
      };
    };
    distributed = mkOption {
      type = types.bool;
      default = false;
    };
  };
  config = mkMerge [
    {
      nix = {
        nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
        # Pin the flake registry so `nixpkgs` resolves to the system's locked
        # nixpkgs. Project dev envs MUST use `inputs.nixpkgs.url = "nixpkgs";`
        # and direnv MUST override nixpkgs to the registry (see AGENTS rule).
        registry.nixpkgs.flake = inputs.nixpkgs;
        settings = {
          experimental-features = [
            "flakes"
            "nix-command"
          ];
          trusted-users = lib.mkForce [
            "root"
            "inti"
            "@wheel"
          ];
          allowed-users = lib.mkForce [
            "root"
            "inti"
            "@wheel"
          ];
          always-allow-substitutes = true;
          require-sigs = true;
          substituters = lib.mkBefore [
            "https://nix-community.cachix.org"
            # "https://viperml.cachix.org"
            # "https://nixpkgs-unfree.cachix.org"
            # "https://ghostty.cachix.org"
            # "https://devenv.cachix.org"
          ];

          trusted-public-keys = [
            "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
            # "cache.flakehub.com-3:hJuILl5sVK4iKm86JzgdXW12Y2Hwd5G07qKtHTOcDCM="
            # "viperml.cachix.org-1:qZhKBMTfmcLL+OG6fj/hzsMEedgKvZVFRRAhq7j8Vh8="
            # "nixpkgs-unfree.cachix.org-1:hqvoInulhbV4nJ9yJOEr+4wxhDV4xq2d1DK7S6Nj6rs="
            # "ghostty.cachix.org-1:QB389yTa6gTyneehvqG58y0WnHjQOqgnA+wBnpWWxns="
            # "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="

          ];
          auto-optimise-store = true;
          # SMOOTH > FASTER (2026-09-03: desktop froze repeatedly under load —
          # load ~15 on 8 threads, 9 GB swap used, PSI io avg10=72 while a
          # `nix build` ran alongside opencode agents). Cap parallel jobs so
          # the compositor and interactive apps keep headroom. zswap already
          # covers compression (see hardware.nix); no zramSwap on top of it.
          max-jobs = lib.mkDefault 3;
          cores = lib.mkDefault 2;
          connect-timeout = 10;
          commit-lockfile-summary = "Update flake.lock";
          # Store GC must actually free: keep-outputs/derivations=true pins
          # outputs even for deleted generations (disk 83% 2026-09-20).
          keep-outputs = false;
          keep-derivations = false;
          warn-dirty = false;
          keep-going = true;
          log-lines = 100;
          download-buffer-size = mkIf (config.nix.package != pkgs.lixPackageSets.stable.lix) 524288000;
          #reexec = true;
          #NIX_SHOW_STATS=1
          #NIX_COUNT_CALLS=1
        };
      };
      # Slice, not just service weights: services stay in system.slice (weight 100)
      # and would still get half the CPU against user.slice when alone. A dedicated
      # sibling slice keeps ordinary `nix build` low too, not only rebuilds.
      systemd.slices.nix-low.sliceConfig = {
        CPUWeight = 10;
        IOWeight = 10;
      };
      systemd.services.nix-daemon.serviceConfig.Slice = "nix-low.slice";
      nixpkgs = {
        config.allowUnfree = true;
        overlays = [
          inputs.self.overlays.additions
          inputs.self.overlays.modifications
          inputs.self.overlays.mcp-nixos-default
          inputs.self.overlays.omp
        ];

      };
    }
    (mkIf cfg.lix (mkDefault {
      nix.package = pkgs.lixPackageSets.stable.lix;
      nixpkgs.overlays = [
        (_final: prev: {
          inherit (prev.lixPackageSets.stable)
            nixpkgs-review
            nix-eval-jobs
            nix-fast-build
            colmena
            ;
        })
      ];
      warnings =
        if (config.nix.package == pkgs.lixPackageSets.stable.lix) then
          [
            ''
              You have enabled the bar feature of the foo service.
              This is known to cause some specific problems in certain situations.
            ''
          ]
        else
          [ ];
    }))
    (mkIf cfg.nh {
      programs.nh.enable = true;
      programs.nh.package = inputs.tern-plugins-nom.packages.${pkgs.system}.nh;
      programs.nh.flake = "/home/inti/my-little-flake";
      programs.nh.clean = {
        enable = true;
        extraArgs = "--keep-since 3d --keep 2";
        dates = "daily";
      };
      nix.extraOptions = ''
        min-free = ${toString (512 * 1024 * 1024)}
        max-free = ${toString (5120 * 1024 * 1024)}
      '';
      environment.sessionVariables = {
        NH_NO_CHECKS = "true";
        # NH_LOG = "nh=trace";
      };
    })
    (mkIf cfg.ghtoken {
      # NIX_CONFIG="extra-access-tokens = github.com=github_pat_XYZ" nix ...
      # https://github.com/NixOS/nix/issues/6536
      nix.extraOptions = ''
        #!include ${config.sops.secrets."system/nix-token".path}
      '';
      sops.secrets."system/nix-token" = {
        mode = "0440";
        group = config.users.groups.keys.name;
        sopsFile = ../../../secrets/common.yaml;
      };
    })
    (mkIf cfg.flakeHub {
      home-manager.users.inti = {
        home.enableNixpkgsReleaseCheck = false;
      };
    })

    (mkIf cfg.homeManager.enable {
      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      home-manager.users.inti = import ../../../home-manager/${cfg.homeManager.variant};
      #../home-manager/saturn.nix;
      home-manager.extraSpecialArgs = { inherit inputs outputs pkgs; };
      home-manager.backupFileExtension = ".hm-backup";
      home-manager.sharedModules = [
        inputs.sops-nix.homeManagerModules.sops
        inputs.niri.homeModules.niri
      ];
      # home-manager.backupCommand = "${pkgs.trash-cli}/bin/trash-put";
      home-manager.overwriteBackup = true;
      # nixpkgs.overlays = [ inputs.nix4vscode.overlays.forVscode ];
    })

    (mkIf cfg.distributed {
      nix.distributedBuilds = true;
      nix.settings.builders-use-substitutes = true;
      nix.buildMachines = [
        {
          hostName = "horizon";
          system = "x86_64-linux";
          protocol = "ssh-ng";
          maxJobs = 0;
          speedFactor = 0;
          supportedFeatures = [
            "nixos-test"
            "benchmark"
            "big-parallel"
            "kvm"
          ];
          mandatoryFeatures = [ ];
        }
      ];
    })
  ];
}
