{
  description = "Your new nix config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    #nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-25.11";

    # nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0";
    #determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
    };
    # Home manager
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    #treefmt-nix.url = "github:numtide/treefmt-nix";
    systems.url = "github:nix-systems/default";

    stylix.url = "github:danth/stylix";

    direnv-instant.url = "github:Mic92/direnv-instant";

    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    #nixvim.url = "github:nix-community/nixvim";
    nvf.url = "github:notashelf/nvf";
    # kickstart-nixvim.url = "github:JMartJonesy/kickstart.nixvim"; # !! IM NOT USING IT
    #nix-flatpak.url = "github:gmodena/nix-flatpak"; # unstable branch. Use github:gmodena/nix-flatpak/?ref=<tag> to pin releases.
    #flatpaks.url = "github:GermanBread/declarative-flatpak/stable";

    nixos-facter-modules.url = "github:numtide/nixos-facter-modules"; # !! RPI WEIRD FLAKE

    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    jovian.url = "github:Jovian-Experiments/Jovian-NixOS";

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.0.0";
      #inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix4vscode = {
      url = "github:nix-community/nix4vscode";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    musnix = {
      url = "github:musnix/musnix";
    };
    nix-ld.url = "github:Mic92/nix-ld";
    nix-ld.inputs.nixpkgs.follows = "nixpkgs";
    deploy-rs.url = "github:serokell/deploy-rs";
  };
  outputs =
    {
      self,
      nixpkgs,

      deploy-rs,
      sops-nix,
      disko,
      lanzaboote,
      jovian,
      stylix,
      nix4vscode,
      nixos-hardware,
      systems,
      home-manager,
      nix-ld,

      #determinate,
      ...
    }@inputs:
    let
      inherit (self) outputs;
      #inherit (nixpkgs) lib;
      # Supported systems for your flake packages, shell, etc.
      #system = builtins.currentSystem;
      lib = nixpkgs.lib // home-manager.lib;
      forEachSystem = f: lib.genAttrs (import systems) (system: f pkgsFor.${system});
      pkgsFor = lib.genAttrs (import systems) (
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        }
      );
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      libs = with pkgs; [
        stdenv.cc.cc.lib
        zlib
        openssl
        libffi
        glibc
      ];
      # Unmodified nixpkgs
      #pkgs = import nixpkgs { inherit system; };

      # Small tool to iterate over each systems
      # eachSystem = f: nixpkgs.lib.genAttrs (import systems) (system: f nixpkgs.legacyPackages.${system});

      # Eval the treefmt modules from ./treefmt.nix
      # treefmtEval = eachSystem (pkgs: treefmt-nix.lib.evalModule pkgs ./treefmt.nix);

      # This is a function that generates an attribute by calling a function you
      # pass to it, with each system as an argument

      #forAllSystems = nixpkgs.lib.genAttrs systems;
      #system = builtins.currentSystem;
      # Unmodified nixpkgs
      # pkgs = import nixpkgs { inherit system; };

      # rootPath = ./.;

      /*
        deployPkgs = import nixpkgs {
          inherit system; # ${system}
          overlays = [
            deploy-rs.overlay
            (_self: super: {
              deploy-rs = {
                inherit (pkgs) deploy-rs;
                lib = super.deploy-rs.lib;
              };
            })
          ];
        };
      */
    in
    {
      inherit lib;
      #packages = forAllSystems (system: import ./pkgs nixpkgs.legacyPackages.${system});
      formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt-tree;
      overlays = import ./overlays { inherit inputs; };
      nixosModules = import ./modules/nixos;
      homeManagerModules = import ./modules/home-manager;

      /*
        checks = eachSystem (pkgs: {
             formatting = treefmtEval.${pkgs.system}.config.build.check self;
           });
      */
      nixosConfigurations = {

        stellar = nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./hosts/stellar/configuration.nix

            sops-nix.nixosModules.sops
            disko.nixosModules.disko
            stylix.nixosModules.stylix
            nixos-hardware.nixosModules.common-pc-laptop
            nixos-hardware.nixosModules.common-pc-ssd
            nix-ld.nixosModules.nix-ld
            { programs.nix-ld.dev.enable = true; }
            #{
            #  nixpkgs.overlays = [ nix4vscode.overlays.default ];
            #}

            lanzaboote.nixosModules.lanzaboote
            (
              { pkgs, lib, ... }:
              {
                environment.systemPackages = [ pkgs.sbctl ];
                boot.loader.systemd-boot.enable = lib.mkForce false;
                boot.lanzaboote = {
                  enable = true;
                  pkiBundle = "/var/lib/sbctl";
                  autoGenerateKeys.enable = true;
                  /*
                    autoEnrollKeys = {
                      enable = true;
                      includeChecksumsFromTPM = true;
                      autoReboot = false;
                    };
                  */
                };
              }
            )
            #inputs.musnix.nixosModules.musnix
            #{
            #  musnix.enable = true;
            #  musnix.alsaSeq.enable = true;
            #  musnix.ffado.enable = true;
            #  musnix.rtcqs.enable = true;
            #  musnix.kernel.realtime = false;
            #}
          ];
        };
      };
      devShells.default = pkgs.mkShell {
        packages = [ pkgs.uv ];
        env.LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath libs;
      };

      deploy.nodes = {
        immortal = {
          sshOpts = [
            "-p"
            "3370"
          ];
          hostname = "100.64.0.1";
          fastConnection = true;
          profiles = {
            system = {
              sshUser = "root";
              path = deploy-rs.lib.activate.nixos self.nixosConfigurations.immortal;
              user = "root";
              remoteBuild = true;
            };
          };
        };

        saturn = {
          sshOpts = [
            "-p"
            "3370"
          ];
          hostname = "100.64.0.4";
          fastConnection = true;
          profiles = {
            system = {
              sshUser = "root";
              path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.saturn;
              user = "root";
              remoteBuild = true;
            };
          };
        };

        luna = {
          sshOpts = [
            "-p"
            "3370"
          ];
          hostname = "100.64.0.2";
          fastConnection = true;
          profiles = {
            system = {
              sshUser = "root";
              path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.luna;
              user = "root";
            };
          };
        };

        pluto = {
          sshOpts = [
            "-p"
            "3370"
          ];
          hostname = "100.64.0.5";
          fastConnection = true;
          profiles = {
            system = {
              sshUser = "root";
              path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.pluto;
              user = "root";
            };
          };
        };
        horizon = {
          sshOpts = [
            "-p"
            "3370"
          ];
          hostname = "100.64.0.6";
          fastConnection = true;
          profiles = {
            system = {
              sshUser = "root";
              path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.horizon;
              user = "root";
              remoteBuild = true;
            };
          };
        };
        stellar = {
          sshOpts = [
            "-p"
            "3370"
          ];
          hostname = "100.64.0.7";
          fastConnection = true;
          profiles = {
            system = {
              sshUser = "root";
              path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.stellar;
              user = "root";
              remoteBuild = true;
            };
          };
        };
      };

      # This is highly advised, and will prevent many possible mistakes
      #checks = builtins.mapAttrs (_system: deployLib: deployLib.deployChecks self.deploy) deploy-rs.lib;

    };
}
