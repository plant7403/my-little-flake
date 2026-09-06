{
  # Colors are managed manually below (background/foreground/background-opacity),
  # so the stylix ghostty target stays off — same pattern as alacritty in
  # home-manager/stellar.nix. This keeps one transparency source (no stylix
  # opacity.terminal injection on top of the manual value).
  stylix.targets.ghostty.enable = false;

  programs.ghostty = {
    clearDefaultKeybinds = false;
    enable = true;
    enableZshIntegration = true;
    # installVimSyntax = true;
    settings = {
      #theme = "catppuccin-mocha";
      # max_scrollbapck = 10000000
      font-size = 12;
      background = "000000";
      foreground = "fafafa";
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
      # background-blur-radius = 0;
      link-previews = true;
      window-show-tab-bar = "never";
      # Single manual transparency source (matches alacritty opacity 0.5 in
      # home-manager/stellar.nix). Stylix opacity.terminal no longer applies
      # here since the stylix ghostty target is disabled above.
      background-opacity = 0.5;
      # native alpha blending + display-p3 forcing can intermittently stall the
      # GPU frame loop under the niri (Wayland) compositor, freezing the whole
      # window (visuals + input). Use linear blending + sRGB for stability.
      alpha-blending = "linear";
      window-colorspace = "srgb";
      window-padding-x = 15;
      window-padding-y = 15;
      window-padding-balance = true;
      # selection-clear-on-copy = true;
      notify-on-command-finish = "unfocused";
      notify-on-command-finish-action = "notify";
      desktop-notifications = true;
      minimum-contrast = 3;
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
