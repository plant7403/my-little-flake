{ inputs, ... }:
{
  imports = [ inputs.way-edges.homeManagerModules.default ];

  programs.way-edges = {
    enable = true;

    # Minimal starter config - daemon will run with no visible widgets.
    # Add widgets under `groups[].widgets[]`. See https://github.com/way-edges/way-edges/tree/master/doc
    # and example https://github.com/ogios/dots/blob/master/way-edges/config.kdl
    # Module writes `~/.config/way-edges/config.jsonc` as JSON (KDL examples need translation).
    settings = {
      groups = [
        # Example: top-center clock + right workspace indicator (niri)
        # Uncomment/adjust for your monitors (eDP-1 / HDMI-A-1 from noctalia config).
        # {
        #   name = "main";
        #   widgets = [
        #     {
        #       edge = "top";
        #       position = "center";
        #       layer = "top";
        #       # monitor = "eDP-1";
        #       widget = {
        #         type = "text";
        #         text = "way-edges";
        #         # For clock/workspace, use the upstream widget types:
        #         # type = "clock"; format = "%H:%M";
        #         # type = "workspace"; thickness = 25; length = "25%";
        #       };
        #     }
        #   ];
        # }
      ];
    };
  };
}
