{ pkgs, config, ... }:
{
  services.git-sync = {
    enable = true;
    repositories = {
      "my-little-flake" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 252000;
        path = "/home/egor/my-little-flake";
        uri = "git+ssh://git@git.disroot.org/me/my-little-flake.git";
      };
      "42" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 252000;
        path = "/home/egor/42";
        uri = "git+ssh://git@git.disroot.org/me/42.git";
      };
      "libft" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 252000;
        path = "/home/egor/42/libft";
        uri = "git+ssh://git@git.disroot.org/me/libft.git";
      };
      "ft_printf" = {
        extraPackages = [ pkgs.git-crypt ];
        interval = 252000;
        path = "/home/egor/42/ft_printf";
        uri = "git+ssh://git@git.disroot.org/me/ft_printf.git";
      };
    };
  };
  home.persistence."/persist" = {
    directories = [
      "my-little-flake"
      "42"
    ]
    ++ config.services.git-sync.repositories;
    files = [
    ];
  };
}
