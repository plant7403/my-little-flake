{ pkgs, config, ... }:
{
  services.git-sync = {
    enable = false;
    repositories = {
      "my-little-flake" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 90000;
        path = "${config.home.homeDirectory}/my-little-flake";
        uri = "git+ssh://git@git.disroot.org/me/my-little-flake.git";
      };
      "42" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 90000;
        path = "${config.home.homeDirectory}/42";
        uri = "git+ssh://git@git.disroot.org/me/42.git";
      };
      "libft" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 90000;
        path = "${config.home.homeDirectory}/42/libft";
        uri = "git+ssh://git@git.disroot.org/me/libft.git";
      };
      "ft_printf" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 90000;
        path = "${config.home.homeDirectory}/42/ft_printf";
        uri = "git+ssh://git@git.disroot.org/me/ft_printf.git";
      };
    };
  };
  home.persistence."/persist" = {
    directories = [
      "my-little-flake"
      "42"
    ];
    files = [
    ];
  };
}
