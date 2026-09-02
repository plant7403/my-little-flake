{
  programs.keepassxc = {
    enable = true;
    autostart = true;
    settings = {
      #FdoSecrets.Enabled = true;
      Browser = {
        Enabled = true;
        CustomProxyLocation = null;
        ShowNotification = true;
        UnlockDatabase = true;
        UpdateBinaryPath = true;
        AllowLocalhostWithPasskeys = true;
      };
      General.ConfigVersion = 2;
      GUI = {
        AdvancedSettings = true;
        ApplicationTheme = "classic";
        CompactMode = false;
        HidePasswords = true;
        ColorPasswords = true;
        ShowTrayIcon = true;
        MinimizeToTray = true;
        MinimizeOnStartup = true;
        MinimizeOnClose = true;
        MinimizeOnLock = false;
      };
      KeeShare = { };
      Security = {
        QuickUnlock = true;
        LockDatabaseIdleScreen = true;
        IdleTimeout = 30;
      };
      SSHAgent.Enabled = true;
    };
  };
  home.persistence."/persist" = {
    directories = [
      ".config/keepassxc"

      ".mozilla/native-messaging-hosts/"
      ".librewolf/native-messaging-hosts/"

    ];
    files = [
      ".cache/keepassxc/keepassxc.ini"
    ];
  };
}
