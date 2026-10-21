# Add your reusable NixOS modules to this directory, on their own file (https://nixos.wiki/wiki/Module).
# These should be stuff you would like to share with others, not your personal configurations.
{
  # List your module files here
  # my-module = import ./my-module.nix;
  compat-alias = import ./compat-alias.nix;
  niri = import ./niri.nix;
  impermanence = import ./impermanence.nix;
  tailscale = import ./tailscale.nix;
  steam = import ./steam.nix;
  sound = import ./sound.nix;
  yubikey = import ./yubikey.nix;
  web = import ./nginx.nix;
  authelia = import ./authelia.nix;
  # kde = import ./kde.nix;
  yggdrasil = import ./yggdrasil.nix;
  awww = import ./awww.nix;
  adb = import ./adb.nix;
  xonsh = import ./xonsh.nix;
  passless = import ./passless.nix;
  nix-builder-client = import ./nix-builder-client.nix;
  herdr = import ./herdr.nix;
  herdr-resume = import ./herdr-resume.nix;
  stylix = import ./stylix.nix;
  power = import ./power.nix;
  ultra-tty = import ./ultra-tty.nix;
  adv-tty = import ./adv-tty.nix;
  searx = import ./searx.nix;
  session-sandbox = import ./session-sandbox.nix;
  persist-backup = import ./persist-backup.nix;
  basic-gui = import ./basic-gui.nix;
  full-beautiful = import ./full-beautiful.nix;

  system = import ./system/system.nix;
  hardware = import ./system/hardware.nix;
  frameworks = import ./system/frameworks.nix;
  yoyoyo = import ./system/yoyoyo.nix;
  wireless-audit = import ./wireless-audit.nix;

}
