{ pkgs, lib, ... }:
let
  fetchRelease =
    name: sha256:
    pkgs.fetchurl {
      url = "https://github.com/tejado/obsidian-gpgCrypt/releases/download/0.6.0/${name}";
      inherit sha256;
    };
  gpgCrypt = pkgs.stdenv.mkDerivation {
    pname = "obsidian-gpg-crypt";
    version = "0.6.0";
    src = fetchRelease "main.js" "sha256-Tc20ZeGJRNkQQUAFA9T8mzAISXSRFMNZcV3OrXO6m74=";
    manifest = fetchRelease "manifest.json" "sha256-Hvl4fpByxRv6Om73tvEhRrbEGFgLQsQGr13CGIV3Rr0=";
    styles = fetchRelease "styles.css" "sha256-7SXgd4y5JFAvrMIXY/6580ICl4T5GRQdOgZPz2yiaIo=";
    dontUnpack = true;
    installPhase = ''
      mkdir -p "$out"
      cp "$src" "$out/main.js"
      cp "$manifest" "$out/manifest.json"
      cp "$styles" "$out/styles.css"
    '';
  };
  piperVoice = pkgs.stdenv.mkDerivation {
    pname = "piper-voice-en-us-amy";
    version = "1.0.0";
    dontUnpack = true;
    installPhase = ''
      mkdir -p "$out"
      cp ${
        pkgs.fetchurl {
          url = "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/en/en_US/amy/medium/en_US-amy-medium.onnx";
          hash = "sha256-s6bke1e4x/vmoM4lGBYaUPWanN2KUINcAssCvdYgbBg=";
        }
      } "$out/en_US-amy-medium.onnx"
      cp ${
        pkgs.fetchurl {
          url = "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/en/en_US/amy/medium/en_US-amy-medium.onnx.json";
          hash = "sha256-laI+tNQpCdON9zu5rH9F9Zfb/N4tG/lSb96vVGaXfXc=";
        }
      } "$out/en_US-amy-medium.onnx.json"
    '';
  };
  piperEnv = pkgs.python3.withPackages (p: [ (p.toPythonModule pkgs.piper-tts) ]);
  piperCli = pkgs.writeShellScriptBin "piper-tts" ''
    exec ${piperEnv}/bin/python3 -m piper "$@"
  '';
  jsonFormat = pkgs.formats.json { };
  communityPlugins = [
    "obsidian-icon-folder"
    "homepage"
    "nldates-obsidian"
    "obsidian-link-embed"
    "realclaudian"
    "obsidian-admonition"
    "obshomepages"
    "gpg-crypt"
    "local-tts-reader"
    "voice"
    "note-narrator"
  ];
  gpgCryptSettings = {
    firstLoad = false;
    encryptAll = false;
    renameToGpg = false;
    foldersToEncrypt = [ "Archive" ];
    fileRecovery = "encrypted";
    compatibilityMode = false;
    backend = "wrapper";
    backendNative = {
      publicKeyPath = "public.asc";
      privateKeyPath = "private.asc";
    };
    backendWrapper = {
      executable = "/etc/profiles/per-user/inti/bin/gpg";
      recipient = "F7263E0249224DA0";
      trustModelAlways = true;
      compression = false;
      cache = false;
      showDecryptModal = true;
    };
    askPassphraseOnStartup = false;
    passphraseTimeout = 300;
    resetPassphraseTimeoutOnWrite = false;
  };
in
{

  programs.obsidian.enable = true;
  programs.obsidian.vaults.main = {
    enable = true;
    target = ".Secret/Main";
  };
  programs.obsidian.vaults.pak-unity = {
    enable = true;
    target = "Pak-Unity/Obsidian";
  };

  # piper-tts ships a binary also named `piper`, which collides with the
  # libratbag mouse GUI. Keep TTS reachable under an unambiguous name.
  home.packages = [ piperCli ];
  home.persistence."/persist" = {
    directories = [
      ".config/obsidian"
    ];
    files = [
    ];
  };

  home.file.".Secret/Main/.obsidian/plugins/gpg-crypt" = {
    source = gpgCrypt;
    recursive = true;
  };

  home.activation.obsidianEncryption = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.Secret/Main/.obsidian/plugins/gpg-crypt"
    install -m 600 ${jsonFormat.generate "community-plugins.json" communityPlugins} \
      "$HOME/.Secret/Main/.obsidian/community-plugins.json"
    install -m 600 ${jsonFormat.generate "gpg-crypt-data.json" gpgCryptSettings} \
      "$HOME/.Secret/Main/.obsidian/plugins/gpg-crypt/data.json"
  '';

  home.activation.obsidianOfflineTts = lib.hm.dag.entryAfter [ "obsidianEncryption" ] ''
    cfg="$HOME/.Secret/Main/.obsidian/plugins/local-tts-reader/data.json"
    if [ -f "$cfg" ]; then
      ${pkgs.jq}/bin/jq '
        .settings.offlinePreferred = true
        | .settings.piperPort = (.settings.piperPort // 5011)
        | .settings.kokoroDevice = (.settings.kokoroDevice // "auto")
        | .settings.kokoroThreads = (.settings.kokoroThreads // 4)
        | .settings.kokoroWeights = (.settings.kokoroWeights // "fast")
        | if .settings.engine == null then .settings.engine = "auto" else . end
      ' "$cfg" > "$cfg.tmp"
      chmod 600 "$cfg.tmp"
      mv "$cfg.tmp" "$cfg"
    fi
  '';

  systemd.user.services.piper-tts = {
    Unit.Description = "Local Piper TTS HTTP server";
    Service.ExecStart = "${piperEnv}/bin/python3 -m piper.http_server --host 127.0.0.1 --port 5011 --sentence-silence 0.2 --model ${piperVoice}/en_US-amy-medium.onnx --data-dir ${piperVoice}";
    Service.Restart = "on-failure";
    Install.WantedBy = [ "default.target" ];
  };
}

/*
  stylix.targets.obsidian.colors.override = {
      base08 = "ff0000";
      base08-hex-r = "ff";
      base08-dec-r = "0.996094";
      # ...
      red = "ff0000";
      # ...
      withHashtag = {
        base08 = "#ff0000";
        # ...
      };
  };
*/
/*
  programs.obsidian.defaultSettings.appearance = { };
  programs.obsidian.defaultSettings.app = { };
  programs.obsidian.defaultSettings.communityPlugins = [ ];
  programs.obsidian.defaultSettings.corePlugins = [ ];
  programs.obsidian.defaultSettings.cssSnippets = true;
  programs.obsidian.defaultSettings.extraFiles = true;
  programs.obsidian.defaultSettings.hotkeys = true;
  programs.obsidian.defaultSettings.themes = true;
*/
/*
   programs.obsidian.vaults.main.settings.appearance = ;
   programs.obsidian.vaults.main.settings.app = ;
*/
/*
  programs.obsidian.vaults.main.settings.communityPlugins.*.enable = true;
  programs.obsidian.vaults.main.settings.communityPlugins.*.pkg = true;
  programs.obsidian.vaults.main.settings.communityPlugins.*.settings = true;
*/
/*
  programs.obsidian.vaults.main.settings.corePlugins.*.enable = true;
  programs.obsidian.vaults.main.settings.corePlugins.*.name = true;
  programs.obsidian.vaults.main.settings.corePlugins.*.settings = true;
  programs.obsidian.vaults.main.settings.cssSnippets.*.enable = true;
  programs.obsidian.vaults.main.settings.cssSnippets.*.name = true;
  programs.obsidian.vaults.main.settings.cssSnippets.*.source = true;
  programs.obsidian.vaults.main.settings.cssSnippets.*.text = true;
  programs.obsidian.vaults.main.settings.extraFiles.<name>.source = true;
  programs.obsidian.vaults.main.settings.extraFiles.<name>.target = true;
  programs.obsidian.vaults.main.settings.extraFiles.<name>.text = true;
  programs.obsidian.vaults.main.settings.hotkeys.<name>.*.key = true;
  programs.obsidian.vaults.main.settings.hotkeys.<name>.*.modifiers = true;
  programs.obsidian.vaults.main.settings.themes.*.enable = true;
  programs.obsidian.vaults.main.settings.themes.*.pkg = true;
*/
