# Hand-maintained minimal GTK dconf config for Niri sessions.
#
# This file REPLACES the old 550-line dconf2nix GNOME dump (dconf.nix,
# deleted 2026-09-19 per owner "Nuke + migrate needed keys"). That dump
# carried settings for a desktop we no longer run (GNOME Shell / mutter /
# g-s-d); under Niri + Noctalia those keys are inert dead weight.
#
# What stays here is ONLY what GTK apps still read via GSettings at
# runtime under Niri:
# - org/gnome/desktop/interface: theming + font rendering. GTK3/4 apps
#   query gtk-theme, icon-theme, color-scheme, accent-color, cursor-size
#   and the font knobs directly. Values migrated verbatim from the old
#   dump (dconf.nix lines 64-78). Stylix owns the theme payloads
#   themselves; these dconf keys are the pointers GTK follows.
# - org/gtk/settings/file-chooser: GTK file-chooser dialog state
#   (visibility, sorting, geometry). Migrated verbatim from the old dump.
# - org/gtk/gtk4/settings/debug: inspector-warning flag. Kept so GTK4's
#   "inspector" nag stays silenced the way it was.
#
# What was deliberately DROPPED (and why):
# - org/gnome/desktop/input-sources (us,es,ru): Niri owns the keyboard
#   layout (programs.niri.settings.input.keyboard.xkb.layout =
#   "us,es,ru" in home-manager/niri.nix). GTK under Niri follows the
#   compositor keymap, not gsettings — keeping this would be a second,
#   unsynced source of truth.
# - org/gnome/desktop/peripherals/touchpad (speed 0.5): Niri owns the
#   touchpad (programs.niri.settings.input.touchpad in niri.nix:
#   tap, natural-scroll, accel-speed 0.65, adaptive). No GTK app reads
#   touchpad speed from dconf; that key fed gnome-settings-daemon only.
# - org/gnome/desktop/wm/*, org/gnome/mutter*: GNOME window manager /
#   compositor keys. Niri is the compositor; mutter is not running.
# - org/gnome/shell* (incl. favorite-apps, keybindings,
#   world-clocks, all extensions/*): GNOME Shell is not running.
#   Extension prefs (caffeine, copyous, gsconnect, vitals) belong to
#   uninstalled extensions (extensions.nix has them commented out).
# - com/github/amezin/ddterm: ddterm extension dir is not installed
#   (see icon-backfills.nix ddterm note); its prefs are inert.
# - org/gnome/settings-daemon/plugins/power: now owned by logind +
#   power.nix (owner decision 2026-09-19: never sleep on AC, may
#   suspend on battery). g-s-d power plugin does not run under Niri.
# - org/gnome/settings-daemon/plugins/media-keys + custom-keybindings
#   (ulauncher, ghostty): Niri binds own those launches now.
# - org/gnome/settings-daemon/plugins/housekeeping
#   (donation-reminder timestamp): GNOME housekeeping noise.
# - org/gnome/desktop/notifications* (per-app entries): GNOME
#   notification-center registry; Niri uses its own notification path.
# - org/gnome/tweaks (show-extensions-notice): GNOME Tweaks UI flag.
# - org/gnome/nemo/preferences migrated-gtk-settings: one-shot
#   migration marker for nemo under GNOME; Nemo's live prefs stay in
#   extensions.nix under org/nemo/preferences.
# - org/gtk/gtk4/settings/color-chooser: was already commented out in
#   the old dump; not migrated.
{ lib, ... }:

with lib.hm.gvariant;

{
  dconf.settings = {
    "org/gnome/desktop/interface" = {
      accent-color = "teal";
      color-scheme = "prefer-dark";
      cursor-size = 24;
      enable-animations = true;
      font-antialiasing = "rgba";
      font-hinting = "full";
      font-rendering = "automatic";
      font-rgba-order = "vbgr";
      gtk-theme = "adw-gtk3";
      icon-theme = "rose-pine-dawn";
      text-scaling-factor = 1.0;
      scaling-factor = 0;
    };

    "org/gtk/gtk4/settings/debug" = {
      inspector-warning = true;
    };

    "org/gtk/settings/file-chooser" = {
      date-format = "regular";
      location-mode = "path-bar";
      show-hidden = true;
      show-size-column = true;
      show-type-column = true;
      sidebar-width = 244;
      sort-column = "date";
      sort-directories-first = false;
      sort-order = "ascending";
      type-format = "catintiy";
      window-position = mkTuple [
        24
        21
      ];
      window-size = mkTuple [
        300
        300
      ];
    };
  };
}
