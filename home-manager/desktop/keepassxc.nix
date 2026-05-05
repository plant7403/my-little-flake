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
        #UpdateBinaryPath = false;
        UseCustomBrowser = true;
        CustomBrowserType = "Firefox";
        #CustomBrowserLocation = "librewolf";
        AllowLocalhostWithPasskeys = true;
        #CustomExtensionId = "Ds+Kxi99E8PV7sjkisTgnfTkxy8wxQrI3mGLKazeqms=";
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
      };
      KeeShare = {

      };
      Security.QuickUnlock = true;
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
