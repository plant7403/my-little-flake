{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.firecrab;
  stateDir = "/var/lib/firecrab";
  # Prefix paths are the read-only Nix store on purpose: FireCrab's in-place
  # `firecrab update --apply` is unsupported here; upgrade via flake input.
  libDir = "${pkgs.firecrab}/lib/firecrab";
  dashboardDir = "${pkgs.firecrab}/share/firecrab/dashboard";
  runtimeDir = "/run/firecrab";
  helperSocket = "${runtimeDir}/net-helper.sock";
  commonPath = [
    pkgs.firecrab
    pkgs.firecracker
    pkgs.conntrack-tools
    pkgs.fakeroot
    pkgs.nftables
    pkgs.iproute2
    pkgs.dnsmasq
    pkgs.e2fsprogs
    pkgs.zstd
    pkgs.curl
    pkgs.git
    pkgs.openssh
  ];
in
{
  options.modules.firecrab = {
    enable = lib.mkEnableOption "FireCrab host API and privileged network helper";
  };

  config = lib.mkIf cfg.enable {
    users.groups.firecrab.gid = 987;
    users.users.firecrab = {
      uid = 987;
      isSystemUser = true;
      group = "firecrab";
      home = stateDir;
      createHome = true;
      shell = "/run/current-system/sw/bin/nologin";
      description = "FireCrab API";
      extraGroups = [ "kvm" ];
    };

    environment.persistence."/persist".directories = [ stateDir ];

    systemd.tmpfiles.rules = [
      "d ${stateDir}/data 0755 firecrab firecrab -"
      "d ${stateDir}/images 0755 firecrab firecrab -"
      "d /etc/firecrab 0755 firecrab firecrab -"
    ];

    systemd.services.firecrab-helper = {
      description = "FireCrab privileged network helper";
      after = [ "network-pre.target" ];
      before = [ "firecrab-api.service" ];
      wants = [ "network-pre.target" ];
      wantedBy = [ "multi-user.target" ];
      path = commonPath;
      serviceConfig = {
        Type = "simple";
        User = "root";
        Group = "firecrab";
        RuntimeDirectory = "firecrab";
        RuntimeDirectoryMode = "0751";
        Environment = [
          "FIRECRAB_NET_HELPER_ALLOWED_UID=${toString config.users.users.firecrab.uid}"
          "FIRECRAB_NET_HELPER_SOCK=${helperSocket}"
          "PREFIX=${pkgs.firecrab}"
          "FIRECRAB_LIBDIR=${libDir}"
          "CONFDIR=/etc/firecrab"
          "UNITDIR=/etc/systemd/system"
        ];
        ExecStart = "${libDir}/firecrab-helper";
        Restart = "on-failure";
        RestartSec = 2;
        CapabilityBoundingSet = "CAP_NET_ADMIN CAP_NET_RAW CAP_NET_BIND_SERVICE CAP_SETUID CAP_SETGID CAP_KILL CAP_CHOWN";
        NoNewPrivileges = true;
        ProtectHome = true;
        ProtectSystem = "full";
        ReadWritePaths = [
          runtimeDir
          stateDir
          "/etc/firecrab"
          "/etc/systemd/system"
        ];
      };
    };

    systemd.services.firecrab-api = {
      description = "FireCrab HTTP API";
      after = [
        "firecrab-helper.service"
        "network-online.target"
      ];
      wants = [
        "firecrab-helper.service"
        "network-online.target"
      ];
      wantedBy = [ "multi-user.target" ];
      path = commonPath;
      serviceConfig = {
        Type = "simple";
        User = "firecrab";
        Group = "firecrab";
        WorkingDirectory = stateDir;
        Environment = [
          "FIRECRAB_BIND_ADDR=127.0.0.1:5523"
          "FIRECRAB_NET_HELPER_SOCK=${helperSocket}"
          "FIRECRAB_IMAGE_ROOT=${stateDir}/images"
          "FIRECRAB_STATIC_ROOT=${dashboardDir}"
          "FIRECRAB_CLI_BIN=${pkgs.firecrab}/bin/firecrab"
          "FIRECRAB_FIRECRACKER_BIN=${pkgs.firecracker}/bin/firecracker"
          "FIRECRAB_GUEST_CONSOLE_BIN=${libDir}/firecrab-guest-console"
          "FIRECRAB_CI_DEPLOY=1"
          "PREFIX=${pkgs.firecrab}"
          "FIRECRAB_LIBDIR=${libDir}"
          "DATADIR=${stateDir}"
        ];
        ExecStart = "${libDir}/firecrab-api";
        Restart = "on-failure";
        RestartSec = 2;
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectHome = true;
        ProtectSystem = "full";
        ReadWritePaths = [
          stateDir
          runtimeDir
        ];
      };
    };
  };
}
