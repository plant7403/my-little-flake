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
      # Same intentional exception as nix-cachyos-kernel below (extra nixpkgs in lock is expected).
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
    # Same intentional exception as noctalia/nix-cachyos-kernel (extra nixpkgs in lock).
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
    # CachyOS kernel, light single-purpose flake (replaces archived
    # chaotic-nyx 2026-10-01). IMPORTANT: no nixpkgs follows — the release
    # branch is prebuilt against its pinned nixpkgs; following ours would
    # rebuild the kernel locally.
    # git+https (not github:) — avoids the api.github.com rate limit
    # that blocks `nix flake lock` on shared egress (same as nirimation).
    nix-cachyos-kernel.url = "git+https://github.com/xddxdd/nix-cachyos-kernel?ref=release";
    # Chaotic-AUR nyx — the successor to the archived chaotic-nyx. Chosen because
    # its kernel is published to the public nyx binary cache (verified: out/dev/modules
    # all serve narinfo 200 at rev 4cde6dd2). IMPORTANT: NO nixpkgs follows — nyx pins
    # nixpkgs to a channel tarball and its cache is keyed to that pin; following ours
    # would turn every rebuild into a multi-hour local LTO kernel compile.
    chaotic.url = "git+https://github.com/chaotic-cx/nyx?ref=nyxpkgs-unstable";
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
      sops-nix,
      disko,
      lanzaboote,
      stylix,
      systems,
      home-manager,
      crane,
      # nix-ld,
      nix-cachyos-kernel,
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

      # VM definitions — on-demand only. stellar rebuild does NOT evaluate these
      # (WITH_VMS=1 --impure to expose as nixosConfigurations for `nixos-rebuild build-vm`,
      # or `nix build .#vm-tty` / `.#vm-tty-vm` via packages).
      # NOTE: --impure is REQUIRED for the nixosConfigurations path: flake eval is pure,
      # so builtins.getEnv returns "" without it and WITH_VMS-gated attrs stay hidden.
      vmDefs = {
        vm-boot = [
          ./tests/vms/boot.nix
          sops-nix.nixosModules.sops
          disko.nixosModules.disko
        ];
        vm-desktop = [
          ./tests/vms/desktop.nix
          sops-nix.nixosModules.sops
        ];
        vm-full = [
          ./tests/vms/full.nix
          sops-nix.nixosModules.sops
        ];
        vm-tty = [
          ./tests/vms/tty.nix
          sops-nix.nixosModules.sops
        ];
        vm-rotator = [
          ./tests/vms/rotator.nix
          sops-nix.nixosModules.sops
        ];
        vm-warp-rotator = [
          ./tests/vms/warp-rotator.nix
          sops-nix.nixosModules.sops
        ];
        vm-opencode-warp = [
          ./tests/vms/opencode-warp.nix
          sops-nix.nixosModules.sops
        ];
        vm-usb = [
          ./tests/vms/usb.nix
          sops-nix.nixosModules.sops
        ];
        # vm-pluto: emulated aarch64 UEFI guest of the pluto host config.
        # `.#vm-pluto` cross-checks the guest closure; the BOOTABLE artifact
        # is .#nixosConfigurations.pluto-vm.config.system.build.images.qemu-efi
        # (the `.#vm-pluto-vm` run script is aarch64 and cannot run on x86_64).
        vm-pluto = [
          ./tests/vms/pluto.nix
          sops-nix.nixosModules.sops
        ];
      };
      mkVm =
        modules:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs outputs; };
          modules = modules;
        };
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
          basePkgs = import ./pkgs (pkgs // { inherit craneLib; });
          # On-demand VM builds via `nix build .#vm-tty` (toplevel) or `.#vm-tty-vm` (run-vm script).
          # Not evaluated during `nixos-rebuild switch --flake .#stellar`.
          vmPkgs = lib.optionalAttrs (system == "x86_64-linux") (
            lib.mapAttrs' (
              name: modules: lib.nameValuePair name (mkVm modules).config.system.build.toplevel
            ) vmDefs
            // lib.mapAttrs' (
              name: modules: lib.nameValuePair "${name}-vm" (mkVm modules).config.system.build.vm
            ) vmDefs
          );
        in
        basePkgs // vmPkgs
      );
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
      # Hermetic checks: `nix flake check` runs them, and none of them touch
      # live Zen, live WARP or free-tier quota. ip-rotator runs the real fork
      # against a scriptable fake upstream inside a guest (see
      # tests/ip-rotator/README.md). Gated to x86_64-linux like the VMs.
      checks = forAllSystems (
        system:
        lib.optionalAttrs (system == "x86_64-linux") {
          ip-rotator = import ./tests/ip-rotator/nix-test.nix {
            pkgs = nixpkgs.legacyPackages.${system};
          };
          # Proves the out-of-tree 88XXau driver really loads in the audit
          # kernel - the one thing a build cannot show.
          wifi-audit = import ./tests/wifi-audit/nix-test.nix {
            pkgs = nixpkgs.legacyPackages.${system};
          };
        }
      );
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
        # pluto — Raspberry Pi 4B (aarch64-linux), minimal base.
        # Cross-built SD/USB-SSD image from stellar:
        #   nix build .#nixosConfigurations.pluto.config.system.build.sdImage
        pluto = nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./hosts/pluto/configuration.nix
            sops-nix.nixosModules.sops
            stylix.nixosModules.stylix
            inputs.nixos-hardware.nixosModules.raspberry-pi-4
          ];
        };
        # pluto-vm — emulated aarch64 UEFI guest of the pluto host config
        # (tests/vms/pluto.nix). Unconditional (no WITH_VMS gate) so the
        # libvirt image path is always available:
        #   nix build .#nixosConfigurations.pluto-vm.config.system.build.images.qemu-efi
        pluto-vm = nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./tests/vms/pluto.nix
            sops-nix.nixosModules.sops
            stylix.nixosModules.stylix
          ];
        };
      }
      // lib.optionalAttrs (builtins.getEnv "WITH_VMS" == "1") (
        lib.mapAttrs (_: modules: mkVm modules) vmDefs
      );

      # Standalone home-manager for the remote build user egkuznet@c2r19s1
      # (Ubuntu + nix-portable, no NixOS). Build the activation package with
      #   nix build .#homeConfigurations.builder.activationPackage
      # and activate it ON the builder (see home-manager/builder.nix header).
      # Kept out of nixosConfigurations: stellar never evaluates this.
      homeConfigurations.builder = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        extraSpecialArgs = { inherit inputs outputs; };
        modules = [ ./home-manager/builder.nix ];
      };

    };
}
