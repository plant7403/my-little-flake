{
  description = "Your new nix config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Connected test MicroVM: `nix run .#microvm-test` then ssh root@localhost -p 2222.
    # Host /nix/store is shared via 9p so no store image is built.
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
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
    sops-nix = {
      url = "github:mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Chaotic-AUR nyx — the successor to the archived chaotic-nyx. Chosen because
    # its kernel is published to the public nyx binary cache (verified: out/dev/modules
    # all serve narinfo 200 at rev 4cde6dd2). IMPORTANT: NO nixpkgs follows — nyx pins
    # nixpkgs to a channel tarball and its cache is keyed to that pin; following ours
    # would turn every rebuild into a multi-hour local LTO kernel compile.
    chaotic.url = "git+https://github.com/chaotic-cx/nyx?ref=nyxpkgs-unstable";
    mcp-nixos = {
      url = "git+https://github.com/utensils/mcp-nixos";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Low-footprint Go MCP server for the Nix ecosystem (bin: nix-mcp);
    # exposed as pkgs.nix-mcp via overlays/default.nix `additions`.
    nix-mcp = {
      url = "github:whitestrake/nix-mcp";
    };
    cheatbind = {
      url = "github:Xhelliom/cheatbind";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Oh My Pi (omp) coding agent: prebuilt release binary, daily-updated
    # versions.json upstream. Overlay exposes pkgs.oh-my-pi (bin: omp).
    omp-nix = {
      url = "github:yuxqiu/omp-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # ip-rotator proxy + WARP rotation loop: sources, tests and NixOS modules live
    # in their own repo. The remote is down, so this is the local checkout; it is
    # path: input: deploys the current working tree, including uncommitted edits.
    # refresh the narHash in flake.lock with `nix flake update ip-rotator`.
    ip-rotator.url = "path:/home/inti/Projects/ip-rotator";
    # Native Matrix desktop client (Qt/Rust SDK). No nixpkgs follows: upstream
    # pins its own build inputs.
    lightning-matrix = {
      url = "git+https://github.com/lightning-matrix/lightning";
    };

    # Tern plugins (declaratively linked into ~/.config/tern/plugins/<id>).
    # Monorepos: source the plugin subdir from the pinned repo.
    tern-kai = {
      url = "github:Yupmoh/tern-plugins";
      flake = false;
    };
    tern-todocanvas = {
      url = "github:duzui300/tern-plugins";
      flake = false;
    };
    tern-flashcards = {
      url = "github:peterrauscher/tern-flashcards";
      flake = false;
    };
    tern-omp-bridge = {
      url = "github:theblazehen/tern-omp-bridge";
      flake = false;
    };
    # omp-stretch Tern-side click router (needed when omp < 19.8.7; host has omp 19.8.4).
    tern-omp-stretch = {
      url = "github:materemias/omp-stretch";
      flake = false;
    };
    tern-overseer = {
      url = "github:mmnavarr/overseer/511bcf8a170887949e504b298fa0aba47b40aab8";
      flake = false;
    };

    tern-git-tasks = {
      url = "github:meviusisback/git-tasks-tern";
      flake = false;
    };

    tern-beads = {
      url = "github:wangm23456/tern-plugin-beads";
      flake = false;
    };
    tern-blastworks-tools = {
      url = "github:blastworksai/tools";
      flake = false;
    };
    # Newly added Awesome Tern picks (pure Luau / activation-managed).
    tern-forgejo-tui = {
      url = "github:Seljuke/tern-forgejo-tui";
      flake = false;
    };
    tern-obsidian = {
      url = "github:dbydd/tern-obsidian";
      flake = false;
    };
    pinentry-tern = {
      url = "github:etnperlong/pinentry-tern";
      flake = false;
    };
    tern-jj-status = {
      url = "github:resYuto/tern-jj";
      flake = false;
    };
    omp-cache-meter = {
      url = "github:andreiverdes/omp-cache-meter";
      flake = false;
    };
    tern-agent-scheduler = {
      url = "github:bmanturner/tern-agent-scheduler";
      flake = false;
    };
    # Remaining Awesome Tern picks (not zero-cost, activation-managed where needed).
    tern-annotate = {
      url = "github:hyper-stition/tern-annotate";
      flake = false;
    };
    tern-pr-guide = {
      url = "github:jubbydev/tern-pr-guide";
      flake = false;
    };
    sterna = {
      url = "github:materemias/sterna";
      flake = false;
    };
    tern-pdf = {
      url = "github:cxnmai/tern-pdf";
      flake = false;
    };
    tern-margin = {
      url = "github:Noctivoro/tern-margin";
      flake = false;
    };
    # tern-nom draws nom/nix build output natively in Tern (also wraps nh).
    tern-plugins-nom = {
      url = "github:tdortman/tern-plugins";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs =
    {
      self,
      nixpkgs,
      sops-nix,
      disko,
      lanzaboote,
      stylix,
      home-manager,
      nixos-hardware,
      microvm,
      ...
    }@inputs:
    let
      inherit (self) outputs;
      systems = [
        "aarch64-linux"
        "x86_64-linux"
      ];

      lib = nixpkgs.lib // home-manager.lib;

      pkgs = import nixpkgs {
        system = "x86_64-linux";
        overlays = [
          (_final: prev: {
            python3Packages = prev.python3Packages // {
              mcp = prev.python3Packages.mcp.overrideAttrs (old: {
                postPatch = (old.postPatch or "") + ''
                  sed -i 's/class MCPError/class McpError/' $(find . -path "*/mcp/*" -name exceptions.py);
                '';
              });
              fastmcp-slim = prev.python3Packages.fastmcp-slim.overrideAttrs (_old: {
                doInstallCheck = false;
                buildPhase = "mkdir -p $out/lib/python3.14/site-packages/fastmcp/tools; echo 'dummy' > $out/lib/python3.14/site-packages/fastmcp/tools/function_tool.py";
                installPhase = "echo 'dummy installed'";
              });
            };
          })
          (import ./overlays { inherit inputs; }).mcp-nixos-fastmcp4
          (import ./overlays { inherit inputs; }).mcp-nixos-default
          (import ./overlays { inherit inputs; }).modifications
          (import ./overlays { inherit inputs; }).additions
        ];
        config.allowUnfree = true;
      };

      forAllSystems = nixpkgs.lib.genAttrs systems;

    in
    {
      inherit lib;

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
            nixos-hardware.nixosModules.common-pc-laptop
            nixos-hardware.nixosModules.common-pc-ssd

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
        # Minimal test guest for VM-requiring checks (connected to this flake).
        microvm-test = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit inputs outputs; };
          modules = [
            microvm.nixosModules.microvm
            {
              networking.hostName = "microvm-test";
              system.stateVersion = lib.trivial.release;
              users.users.root.password = "microvm-test";
              services.openssh = {
                enable = true;
                settings.PermitRootLogin = "yes";
              };
              networking.firewall.allowedTCPPorts = [ 22 ];
              microvm = {
                mem = 512;
                vcpu = 1;
                hypervisor = "qemu";
                interfaces = [
                  {
                    type = "user";
                    id = "microvm";
                    mac = "02:00:00:00:00:01";
                  }
                ];
                forwardPorts = [
                  {
                    from = "host";
                    host.port = 2222;
                    guest.port = 22;
                  }
                ];
                shares = [
                  {
                    proto = "9p";
                    tag = "ro-store";
                    source = "/nix/store";
                    mountPoint = "/nix/.ro-store";
                  }
                ];
                socket = "control.socket";
              };
            }
          ];
        };
      };
      packages.x86_64-linux.microvm-test =
        self.nixosConfigurations.microvm-test.config.microvm.declaredRunner;
      packages.x86_64-linux.color-banner = pkgs.color-banner;
      packages.x86_64-linux.lightning-matrix-client =
        inputs.lightning-matrix.packages.x86_64-linux.lightning-matrix-client;

      # Standalone home-manager for the remote build user egkuznet@c2r19s1
      # (Ubuntu + nix-portable, no NixOS). Build the activation package with
      #   nix build .#homeConfigurations.builder.activationPackage
      # and activate it ON the builder (see home-manager/builder.nix header).
      # Kept out of nixosConfigurations: stellar never evaluates this.
      homeConfigurations.builder = home-manager.lib.homeManagerConfiguration {
        pkgs = pkgs;
        extraSpecialArgs = { inherit inputs outputs; };
        modules = [ ./home-manager/builder.nix ];
      };

    };
}
