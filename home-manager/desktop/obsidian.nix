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

  home.persistence."/persist" = {
    # blocksort
    directories = [ ".config/obsidian" ];
  };
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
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
