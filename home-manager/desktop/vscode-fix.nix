{ lib }:

{
  mkProfile = profileName: mixins:
    { config, pkgs, ... }:
    let
      pname = config.programs.vscode.package.pname or "";
      appName = if lib.hasInfix "vscodium" pname then "VSCodium" else "Code";

      configBase = if pkgs.stdenv.isDarwin then
        "${config.home.homeDirectory}/Library/Application Support/${appName}"
      else
        "${config.xdg.configHome}/${appName}";

      globalStoragePath =
        "${configBase}/User/profiles/${profileName}/globalStorage";
    in {
      programs.vscode = {
        enable = true;
        profiles.${profileName} = {
          extensions =
            builtins.concatLists (map (m: m.extensions or [ ]) mixins);
          userSettings =
            builtins.foldl' (acc: m: acc // (m.userSettings or { })) { } mixins;
        };
      };

      # VSCode does not create globalStorage itself on first launch when a
      # profile is managed by home-manager, which breaks UI-state persistence.
      home.activation."vscodeGlobalStorage_${profileName}" =
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          $DRY_RUN_CMD mkdir -p "${globalStoragePath}"
        '';
    };
}