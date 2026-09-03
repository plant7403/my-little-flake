{
  description = "Your new nix config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware";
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
    pinpam.url = "github:razelighter777/pinpam";
    noctalia = {
      # url = "github:noctalia-dev/noctalia";
      url = "github:noctalia-dev/noctalia/cachix";
      # inputs.nixpkgs.follows = "nixpkgs"; # this line is optional, prevents downloading two versions of nixpkgs but disables cache
    };
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    niri = {
      url = "github:epireyn/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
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
    # nixos-facter-modules = {
    #   url = "github:numtide/nixos-facter-modules"; # !! RPI WEIRD FLAKE
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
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
    sops-nix = {
      url = "github:mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    musnix = {
      url = "github:musnix/musnix";
    };
    crane = {
      url = "github:ipetkov/crane";
    };
    workmux = {
      url = "github:raine/workmux/f8535fc";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-ld = {
      url = "github:Mic92/nix-ld";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # deploy-rs.url = "github:serokell/deploy-rs";
    # nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable"; # IMPORTANT
    cheatbind = {
      url = "github:Xhelliom/cheatbind";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "git+https://github.com/oxalica/rust-overlay?ref=master";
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
          pkgs = nixpkgs.legacyPackages.${system};
          craneLib = inputs.crane.mkLib pkgs;
        in
        import ./pkgs (pkgs // { inherit craneLib; })
      );
      formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt-tree;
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
                  configurationLimit = 8;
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
