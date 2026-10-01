{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.modules.nix-builder-client;
in
{
  options.modules.nix-builder-client = {
    enable = mkEnableOption "optional Docker-hosted Nix remote builder (Tailscale stable-IP primary, Cloudflare tunnel fallback)";
    hostName = mkOption {
      type = types.str;
      default = "";
      description = "Cloudflare tunnel hostname (no scheme). Refresh on every container restart until a named tunnel lands. Empty disables the Cloudflare transport.";
    };
    hostKey = mkOption {
      type = types.str;
      default = "";
      description = "Cloudflare builder ssh-ed25519 host public key (full one-line .pub content).";
    };
    publicHostKeyBlob = mkOption {
      type = types.str;
      default = "";
      description = "Base64 blob of the Cloudflare host key (second field of the .pub line) for nix.buildMachines.publicHostKey.";
    };
    tailscaleIp = mkOption {
      type = types.str;
      default = "";
      description = "Tailscale IPv4 of the builder (e.g. 100.64.0.18). Literal IP because stellar's WARP-owned DNS cannot resolve MagicDNS. Empty disables the Tailscale transport.";
    };
    tailscaleHostKey = mkOption {
      type = types.str;
      default = "";
      description = "Tailscale builder ssh host public key (ssh-keyscan line, e.g. ssh-ed25519 AAAA...).";
    };
    tailscalePublicHostKeyBlob = mkOption {
      type = types.str;
      default = "";
      description = "Base64 blob of the Tailscale host key (second field) for nix.buildMachines.publicHostKey.";
    };
    tailscalePort = mkOption {
      type = types.port;
      default = 22;
      description = "SSH port of the Tailscale builder (2223 when the container sshd is port-published behind the host sshd).";
    };
    maxJobs = mkOption {
      type = types.int;
      default = 0;
      description = "Stays 0 until the root key is verified live; then raise.";
    };
    speedFactor = mkOption {
      type = types.int;
      default = 0;
      description = "Stays 0 until the root key is verified live; then raise.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion =
          (cfg.hostName != "" && cfg.hostKey != "" && cfg.publicHostKeyBlob != "")
          || (cfg.tailscaleIp != "" && cfg.tailscaleHostKey != "" && cfg.tailscalePublicHostKeyBlob != "");
        message = "modules.nix-builder-client needs a complete transport: Cloudflare (hostName, hostKey, publicHostKeyBlob) or Tailscale (tailscaleIp, tailscaleHostKey, tailscalePublicHostKeyBlob). See docker/nix-builder.";
      }
    ];

    environment.systemPackages = [ pkgs.cloudflared ];

    programs.ssh = {
      knownHosts =
        (optionalAttrs (cfg.hostName != "") {
          "nix-builder" = {
            hostNames = [
              "nix-builder"
              cfg.hostName
            ];
            publicKey = cfg.hostKey;
          };
        })
        // (optionalAttrs (cfg.tailscaleIp != "") {
          "nix-builder-ts" = {
            hostNames = [
              "nix-builder-ts"
              cfg.tailscaleIp
            ];
            publicKey = cfg.tailscaleHostKey;
          };
        });
      extraConfig = ''
        ${optionalString (cfg.hostName != "") ''
          Host nix-builder
            HostName ${cfg.hostName}
            User root
            IdentityFile /root/.ssh/nix-builder-remote
            ProxyCommand ${pkgs.cloudflared}/bin/cloudflared access ssh --hostname ${cfg.hostName}
            # Multiplex handshake-bound .drv copies (relay-only tailnet does
            # ~5 files/sec with a fresh SSH per file). Matches the owner
            # /root/.ssh/config override (user config wins); this is the
            # declarative default for fresh systems.
            ControlMaster auto
            ControlPersist 10m
            ControlPath /root/.ssh/cm-%r@%h-%p
            BatchMode yes
            ConnectTimeout 30
        ''}
        ${optionalString (cfg.tailscaleIp != "") ''
          Host nix-builder-ts
            HostName ${cfg.tailscaleIp}
            Port ${toString cfg.tailscalePort}
            User root
            IdentityFile /root/.ssh/nix-builder-remote
            # Multiplex handshake-bound .drv copies (relay-only tailnet does
            # ~5 files/sec with a fresh SSH per file). Matches the owner
            # /root/.ssh/config override (user config wins); this is the
            # declarative default for fresh systems.
            ControlMaster auto
            ControlPersist 10m
            ControlPath /root/.ssh/cm-%r@%h-%p
            BatchMode yes
            ConnectTimeout 15
        ''}
      '';
    };

    sops.secrets."nix-builder/ssh-key" = {
      owner = "root";
      mode = "0600";
      path = "/root/.ssh/nix-builder-remote";
    };

    systemd.tmpfiles.rules = [
      "d /root/.ssh 0700 root root -"
    ];

    nix.distributedBuilds = true;
    nix.settings.builders-use-substitutes = true;
    # Tailscale entry first (preferred): stable IP, no tunnel churn.
    # Cloudflare entry second (fallback): survives tailnet outages.
    nix.buildMachines =
      (optional (cfg.tailscaleIp != "") {
        hostName = "nix-builder-ts";
        system = "x86_64-linux";
        protocol = "ssh-ng";
        sshUser = "root";
        sshKey = "/root/.ssh/nix-builder-remote";
        publicHostKey = cfg.tailscalePublicHostKeyBlob;
        maxJobs = cfg.maxJobs;
        speedFactor = cfg.speedFactor;
        supportedFeatures = [
          "nixos-test"
          "benchmark"
          "big-parallel"
          "kvm"
        ];
        mandatoryFeatures = [ ];
      })
      ++ (optional (cfg.hostName != "") {
        hostName = "nix-builder";
        system = "x86_64-linux";
        protocol = "ssh-ng";
        sshUser = "root";
        sshKey = "/root/.ssh/nix-builder-remote";
        publicHostKey = cfg.publicHostKeyBlob;
        maxJobs = cfg.maxJobs;
        speedFactor = cfg.speedFactor;
        supportedFeatures = [
          "nixos-test"
          "benchmark"
          "big-parallel"
          "kvm"
        ];
        mandatoryFeatures = [ ];
      });
  };
}
