{ config, pkgs, ... }:
{
  # Format of the token file:
  virtualisation = {
    podman.enable = true;
    podman.extraPackages = [ ];
  };

  virtualisation.containers.storage.settings = {
    #storage.driver = "zfs";
    storage.graphroot = "/var/lib/containers/storage";
    storage.runroot = "/run/containers/storage";
    #storage.options.zfs.fsname = "zroot/root/podman";
  };

  virtualisation.containers.containersConf.settings = {
    # podman seems to not work with systemd-resolved
    containers.dns_servers = [
      "8.8.8.8"
      "8.8.4.4"
    ];
  };

  services.gitea-actions-runner.package = pkgs.forgejo-runner;
  services.gitea-actions-runner.instances.${config.networking.hostName} = {
    enable = false;
    url = "https://git.pak.academy";
    settings = {
      cache = {
        enabled = true;
      };
      container = {
        workdir_parent = "/var/lib/gitea-runner/workspace";
      };
      host = {
        workdir_parent = "/var/lib/gitea-runner/action-cache-dir";
      };
    };
    labels = [
      "ubuntu-latest:docker://node:latest"
      "ubuntu-20.04:docker://node:20-bookworm"
      "ubuntu-18.04:docker://node:20-bookworm"
      # Provide native execution on the host using below packages
      "native:host"
    ];
    hostPackages = with pkgs; [
      bash
      coreutils
      curl
      gawk
      gitMinimal
      gnused
      nodejs
      wget
    ];
    name = config.networking.hostName;
    tokenFile = config.sops.secrets."forgejo/runner".path;
  };

  systemd.services."gitea-actions-${config.networking.hostName}" = {
    /*
      after = [
        "${name}-token.service"
        "gitea-runner-nix-image.service"
      ];
      requires = [
        "${name}-token.service"
        "gitea-runner-nix-image.service"
      ];
    */

    # TODO: systemd confinment
    serviceConfig = {
      # Hardening (may overlap with DynamicUser=)
      # The following options are only for optimizing output of systemd-analyze
      AmbientCapabilities = "";
      CapabilityBoundingSet = "";
      # ProtectClock= adds DeviceAllow=char-rtc r
      DeviceAllow = "";
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateMounts = true;
      PrivateTmp = true;
      PrivateUsers = true;
      ProtectClock = true;
      ProtectControlGroups = true;
      ProtectHome = true;
      ProtectHostname = true;
      ProtectKernelLogs = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      ProtectSystem = "strict";
      RemoveIPC = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      UMask = "0066";
      ProtectProc = "invisible";
      SystemCallFilter = [
        "~@clock"
        "~@cpu-emulation"
        "~@module"
        "~@mount"
        "~@obsolete"
        "~@raw-io"
        "~@reboot"
        "~@swap"
        # needed by go?
        #"~@resources"
        "~@privileged"
        "~capset"
        "~setdomainname"
        "~sethostname"
      ];
      SupplementaryGroups = [ "podman" ];
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
        "AF_NETLINK"
      ];

      # Needs network access
      PrivateNetwork = false;
      # Cannot be true due to Node
      MemoryDenyWriteExecute = false;

      # The more restrictive "pid" option makes `nix` commands in CI emit
      # "GC Warning: Couldn't read /proc/stat"
      # You may want to set this to "pid" if not using `nix` commands
      ProcSubset = "all";
      # Coverage programs for compiled code such as `cargo-tarpaulin` disable
      # ASLR (address space layout randomization) which requires the
      # `personality` syscall
      # You may want to set this to `true` if not using coverage tooling on
      # compiled code
      LockPersonality = false;

      # Note that this has some interactions with the User setting; so you may
      # want to consult the systemd docs if using both.
      DynamicUser = true;
    };
  };

  # API key needed to connect to Gitea
  sops.secrets."forgejo/runner" = { };

  /*
    systemd.services.giteaRunnerToken-secret = {
      requiredBy = [
        "gitea-runner-${
          config.services.gitea-actions-runner.instances.${config.networking.hostName}.name
        }.service"
      ];
      before = [
        "gitea-runner-${
          config.services.gitea-actions-runner.instances.${config.networking.hostName}.name
        }.service"
      ];
    };
  */
  environment.persistence."/persist".directories = [
    "/var/lib/private/gitea-runner"
  ];
}
