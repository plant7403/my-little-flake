{
  description = "Your new nix config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    systems = {
      url = "github:nix-systems/default";
    };
    stylix = {
      url = "github:danth/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pinpam = {
      url = "github:razelighter777/pinpam";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia = {
      # url = "github:noctalia-dev/noctalia";
      url = "github:noctalia-dev/noctalia/cachix";
      # IMPORTANT: no nixpkgs follows — the cachix branch's binary cache is built
      # against its pinned nixpkgs; following ours would rebuild noctalia locally.
      # Same intentional exception as chaotic below (extra nixpkgs in lock is expected).
    };
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    niri = {
      url = "github:epireyn/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Niri animation presets for the Noctalia niri-animations plugin
    # (issue my-little-flake-kouk). Flakeless repo, just .kdl files.
    # git+https (not github:) — avoids the api.github.com rate limit
    # that blocked `nix flake lock` for github: URLs on shared egress.
    nirimation = {
      url = "git+https://github.com/XansiVA/nirimation";
      flake = false;
    };
    direnv-instant = {
      url = "github:Mic92/direnv-instant";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nvf = {
      url = "github:notashelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # NOTE: nixos-facter-modules removed (RPI-only, breaks x86_64 stellar eval)
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.1.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # VM-ONLY builder nixpkgs (tiered-test-vms Todo 3): pinned 25.05 because
    # pinned disko (2026-06) predates the nixpkgs vmTools kernel-args break
    # (aggregateModules no longer carries `target') and cannot drive the
    # image builder on current unstable. Used ONLY by tests/vms/boot.nix
    # (disko.imageBuilder.pkgs/kernelPackages); nothing else follows it.
    # Same intentional exception as noctalia/chaotic (extra nixpkgs in lock).
    nixpkgs-vmbuilder = {
      url = "github:NixOS/nixpkgs/18dd725c29603f582cf1900e0d25f9f1063dbf11";
    };
    sops-nix = {
      url = "github:mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    musnix = {
      url = "github:musnix/musnix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    crane = {
      url = "github:ipetkov/crane";
      # NOTE: crane has no `nixpkgs` input to follow (nix warns on override); left unfollowed intentionally
    };
    workmux = {
      url = "github:raine/workmux/f8535fc";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-ld = {
      url = "github:Mic92/nix-ld";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # NOTE: deploy-rs / nix-cachyos-kernel inputs removed (unused)
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable"; # IMPORTANT: no nixpkgs follows — their cache (nyx-cache) builds the cachyos kernel against their pinned nixpkgs; following ours would rebuild the kernel locally
    cheatbind = {
      url = "github:Xhelliom/cheatbind";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "git+https://github.com/oxalica/rust-overlay?ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    omp = {
      url = "github:can1357/oh-my-pi";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs =
    {
      self,
      nixpkgs,
      musnix,
      # deploy-rs,
      sops-nix,
      disko,
      lanzaboote,
      stylix,
      systems,
      home-manager,
      crane,
      # nix-ld,
      # nix-cachyos-kernel,
      chaotic,
      #determinate,
      noctalia,
      noctalia-greeter,
      nixos-hardware,
      ...
    }@inputs:
    let
      inherit (self) outputs;
      systems = [
        "aarch64-linux"
        "x86_64-linux"
      ];

      lib = nixpkgs.lib // home-manager.lib;

      pkgs = nixpkgs.legacyPackages.x86_64-linux;

      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      inherit lib;
      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            # bitwig-6 is a local-only blob (see pkgs/bitwig-6/bitwig.nix):
            # allow just it, keep everything else strict.
            # NOTE: lib.getName parses "bitwig-studio-6.1.deb" as pname
            # "bitwig-studio", so that is what must be listed.
            config.allowUnfreePredicate =
              pkg:
              builtins.elem (lib.getName pkg) [
                "bitwig-studio6"
                "bitwig-studio"
                "bitwig.jar"
              ];
          };
          craneLib = inputs.crane.mkLib pkgs;
        in
        import ./pkgs (pkgs // { inherit craneLib; })
      );
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
      overlays = import ./overlays { inherit inputs; };
      nixosModules = import ./modules/nixos;
      homeManagerModules = import ./modules/home-manager;
      nixosConfigurations = {
        stellar = nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./hosts/stellar/configuration.nix
            sops-nix.nixosModules.sops
            disko.nixosModules.disko
            stylix.nixosModules.stylix
            # stylix.homeModules.stylix
            chaotic.nixosModules.default
            # nix-cachyos-kernel.overlays.pinned
            nixos-hardware.nixosModules.common-pc-laptop
            nixos-hardware.nixosModules.common-pc-ssd

            # nix-ld.nixosModules.nix-ld

            lanzaboote.nixosModules.lanzaboote
            (
              { pkgs, lib, ... }:
              {
                # m -fr /mnt/boot/EFI/Linux/nixos-generation-*.efi /mnt/boot/efi/nixos
                environment.systemPackages = [ pkgs.sbctl ];
                boot.loader.systemd-boot.enable = lib.mkForce false;
                boot.lanzaboote = {
                  measuredBoot = {
                    # DISABLED 2026-09-03 (40h): lanzaboote's installer-time
                    # "Predicting the PCR state" shells to systemd-pcrlock
                    # make-policy, which cannot complete on this Intel fTPM:
                    # stale-NV path fails StartAuthSession 0x9a2, fresh-NV
                    # path fails PIN seal Esys_Create 0x2c2. Either failure
                    # aborts "install bootloader", so no generation ever
                    # becomes boot default. LUKS keeps FIDO2+password
                    # fallback; re-enable + re-enroll once pcrlock works.
                    enable = false;
                    pcrs = [
                      0
                      4
                      7
                    ];
                  };
                  configurationLimit = 3; # fewer signed generations = faster bootloader install
                  enable = true;
                  pkiBundle = "/var/lib/sbctl";
                  autoGenerateKeys.enable = true;
                  autoEnrollKeys = {
                    enable = true;
                    #includeChecksumsFromTPM = true;
                    autoReboot = false;
                    allowBrickingMyMachine = true;
                    #includeFirmwareBuiltinKeys = true;
                    includeMicrosoftKeys = false;
                  };
                };
              }
            )
            # musnix.nixosModules.musnix
            # {
            #  musnix.enable = true;
            #  musnix.alsaSeq.enable = true;
            #  musnix.ffado.enable = true;
            #  musnix.rtcqs.enable = true;
            #  musnix.kernel.realtime = true;
            #  }
          ];
        };
        vm-boot = nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./tests/vms/boot.nix
            sops-nix.nixosModules.sops
            disko.nixosModules.disko
          ];
        };
        vm-desktop = nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./tests/vms/desktop.nix
            sops-nix.nixosModules.sops
          ];
        };
        vm-full = nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./tests/vms/full.nix
            sops-nix.nixosModules.sops
          ];
        };
      };

      # deploy.nodes = {
      #   stellar = {
      #     sshOpts = [
      #       "-p"
      #       "3370"
      #     ];
      #     hostname = "100.64.0.7";
      #     fastConnection = true;
      #     profiles = {
      #       system = {
      #         sshUser = "root";
      #         path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.stellar;
      #         user = "root";
      #         remoteBuild = true;
      #       };
      #     };
      #   };
      # };

      # This is highly advised, and will prevent many possible mistakes
      #checks = builtins.mapAttrs (_system: deployLib: deployLib.deployChecks self.deploy) deploy-rs.lib;

    };
}
