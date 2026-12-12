# Standard default programs

The repo knowledge base is refreshed from this tree by
`home-manager/config/omp-knowledge-refresh.mjs`; `docs/` is included. This file
is the agent-facing registry: one canonical default per objective, plus other
programs that may coexist for the same objective.

| Objective | Canonical default | Other same-objective programs | Source of truth in this flake |
| --- | --- | --- | --- |
| Terminal | kitty | alacritty, ghostty, dropkitty | `home-manager/niri.nix` binds `Mod+T` to kitty; `home-manager/desktop/extensions.nix` sets the Cinnamon/Nemo terminal `exec` to alacritty |
| Shell | xonsh | bash (system default and tmux pane shell), zsh | `modules/nixos/xonsh.nix` sets xonsh as `inti`'s login shell; `home-manager/core/zsh.nix` keeps tmux panes on bash |
| Media player | vlc | mpv (video), tauon (music) | `home-manager/stellar.nix` installs `vlc` (and keeps `mpv`/`mpvpaper`); `home-manager/desktop/extensions.nix` sets `mediaPlayer` (`video/matroska`, `video/x-matroska`) to `vlc.desktop` |
| Torrent client | transmission | — | `home-manager/programs.nix` installs `transmission_4-gtk`; `home-manager/persist.nix` keeps `.config/transmission` |
| Web browser | librewolf | Brave Origin (installed via chromium module), headless Chromium (automation only) | `home-manager/desktop/extensions.nix` sets all `x-scheme-handler/*` and `text/html` handlers to `librewolf.desktop`; `home-manager/desktop/firefox.nix` owns librewolf; `home-manager/desktop/chromium.nix` owns Brave Origin |
Brave Origin is Brave's stripped-down, privacy-focused variant. The pinned
nixpkgs provides `pkgs.brave-origin` (1.99.56) with desktop IDs
`brave-origin.desktop` and `com.brave.Origin.desktop`; it is installed through
`programs.chromium` (`home-manager/desktop/chromium.nix`), not directly in
`home.packages`. It is an installable alternative, not the default: adding
it must not replace librewolf in XDG handlers or keybindings unless explicitly
asked. `pkgs.brave` is a separate, full Brave build.

## Compatibility rule

Adding another program for an objective does not change the canonical default.
Install the package, keep its desktop entry, and add it to the table above.
Only change the canonical default when explicitly asked, and update every
source-of-truth location in the same change: XDG handlers, keybindings, dconf
terminal `exec`, or the login shell. One MIME type or scheme gets exactly one
default handler; alternatives are not comma-joined into that handler.
