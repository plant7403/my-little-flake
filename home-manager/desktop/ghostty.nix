{
  programs.ghostty = {
    clearDefaultKeybinds = false;
    enable = true;
    enableZshIntegration = true;
    # installVimSyntax = true;
    settings = {
      #theme = "catppuccin-mocha";
      # max_scrollback = 10000000
      font-size = 12;
      background = "ffffff";
      foreground = "ffffff";
      keybind = [
        #"ctrl+h=goto_split:left"
        #"ctrl+l=goto_split:right"
        "ctrl+z=close_surface"
        #"ctrl+d=new_split:right"
      ];
      quit-after-last-window-closed = true;
      quit-after-last-window-closed-delay = "15m";

      mouse-shift-capture = "true";

      # Transparency
      background-opacity = 0.5;
      # background-blur-radius = 0;
      link-previews = true;
      window-show-tab-bar = "never";
      alpha-blending = "native";
      # window-colorspace = "display-p3";
      window-padding-x = 15;
      window-padding-y = 15;
      window-padding-balance = true;
      # selection-clear-on-copy = true;
      notify-on-command-finish = "unfocused";
      notify-on-command-finish-action = "notify";
      # notify-on-command-finish-afte = "1h30m";
      key-remap = [
        # "ctrl=super"
        # "left_control=right_alt"
      ];
      app-notifications = [
        "no-clipboard-copy"
      ];

    };
    systemd.enable = true;
  };
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
