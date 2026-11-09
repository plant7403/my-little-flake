{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  appimageTools,
  makeDesktopItem,
  writeTextFile,
  xdg-utils,
  gtk3,
  glib,
  webkitgtk_4_1,
  libayatana-appindicator,
  openssl,
  dbus,
  libmnl,
  libnftnl,
  glibc,
}:

let
  # NymVPN switched to CalVer upstream (nymtech/nym-vpn-client, one release tag
  # per version carrying app AppImage and core tarball). Releases older than the
  # current one are refused by the daemon/app with "Update required!". Keep app
  # and core on the same release.

  nymVpnAppVersion = "2026.15.0";
  nymVpnCoreVersion = "2026.15.0";

  nymVpnAppSrc = fetchurl {
    url = "https://github.com/nymtech/nym-vpn-client/releases/download/nym-vpn-v${nymVpnAppVersion}/NymVPN_${nymVpnAppVersion}_amd64.AppImage";
    sha256 = "sha256-hZ7H+LVI5jzNuhTRH3HWS5aky8RVLyeUAtpB+gmmVDw=";
  };

  nymVpnAppContents = appimageTools.extract {
    pname = "nym-vpn-app";
    version = nymVpnAppVersion;
    src = nymVpnAppSrc;
  };

  nym-vpn-app = appimageTools.wrapAppImage {
    pname = "nym-vpn-app";
    version = nymVpnAppVersion;
    src = nymVpnAppContents;

    extraPkgs =
      pkgs: with pkgs; [
        xdg-utils
        gtk3
        glib
        webkitgtk_4_1
        libayatana-appindicator
      ];
  };

  nym-vpn-desktop = makeDesktopItem {
    name = "nym-vpn";
    desktopName = "NymVPN";
    exec = "${nym-vpn-app}/bin/nym-vpn-app -l %U";
    terminal = false;
    type = "Application";

    categories = [
      "Network"
      "Security"
    ];

    mimeTypes = [
      "x-scheme-handler/nymvpn"
      "x-scheme-handler/nym-vpn"
    ];
  };

  nym-vpn-core = stdenv.mkDerivation {
    pname = "nym-vpn-core";
    version = nymVpnCoreVersion;

    src = fetchurl {
      url = "https://github.com/nymtech/nym-vpn-client/releases/download/nym-vpn-v${nymVpnCoreVersion}/nym-vpn-core-v${nymVpnCoreVersion}_linux_x86_64.tar.gz";
      sha256 = "sha256-SkbS2fs9ytC8r3PvHrw7/PDyjq1M1TAEsM7QuMTgD80=";
    };

    sourceRoot = "nym-vpn-core-v${nymVpnCoreVersion}_linux_x86_64";

    nativeBuildInputs = [
      autoPatchelfHook
    ];

    buildInputs = [
      stdenv.cc.cc.lib
      glibc
      openssl
      dbus
      libmnl
      libnftnl
    ];

    installPhase = ''
      runHook preInstall
      mkdir -p $out/bin

      install -m755 nym-vpnd $out/bin/nym-vpnd
      install -m755 nym-vpnc $out/bin/nym-vpnc

      if [ -f nym-exclude ]; then
        install -m755 nym-exclude $out/bin/nym-exclude
      fi
      runHook postInstall
    '';

    meta = with lib; {
      description = "NymVPN daemon and CLI";
      homepage = "https://nym.com";
      platforms = [ "x86_64-linux" ];
      mainProgram = "nym-vpnd";
    };
  };

  nym-vpnd-polkit-policy = writeTextFile {
    name = "nym-vpnd-polkit-policy";
    destination = "/share/polkit-1/actions/com.nymvpn.vpnd.policy";

    text = ''
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE policyconfig PUBLIC
        "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
        "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">

      <policyconfig>
        <vendor>NymVPN</vendor>
        <vendor_url>https://nym.com</vendor_url>

        <action id="com.nymvpn.vpnd.unix-access">
          <description>Access NymVPN daemon</description>

          <message>
            Authentication is required to access the NymVPN daemon
          </message>

          <defaults>
            <allow_any>auth_admin</allow_any>
            <allow_inactive>auth_admin</allow_inactive>
            <allow_active>auth_self</allow_active>
          </defaults>
        </action>
      </policyconfig>
    '';
  };
in
{
  inherit
    nym-vpn-app
    nym-vpn-desktop
    nym-vpn-core
    nym-vpnd-polkit-policy
    ;
}
