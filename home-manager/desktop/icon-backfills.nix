{ config, ... }:
{
  # Task 11 (stellar-5-track): backfill the launcher-visible Icon gaps from
  # the Task 10 audit. User-local entries win over system/store ones; store
  # originals stay untouched. Existing unmanaged files (awl, ddterm) are
  # safely backed up on first deploy via home-manager.backupFileExtension.
  #
  # Per-app provenance (all Icon values existence-checked BEFORE writing):
  # - nym-vpn: system desktop (hosts/stellar/nym.nix makeDesktopItem) ships no
  #   Icon= at all; the AppImage wrapper ships zero icons. Icon=airvpn is a
  #   VPN-related name proven in the ACTIVE theme rose-pine-dawn
  #   (gtk-dconf.nix / stylix) at 22/24/32/48/64px. CAVEAT: Exec pins the current
  #   nym-vpn-app store path — refresh this shadow on nym version bumps
  #   (long-term fix: add `icon` to the makeDesktopItem source instead).
  # - awl: local desktop pointed Icon at the ~/.local/share/icons DIRECTORY.
  #   Points now at the proven file anywherelan.png in that dir (pre-existing
  #   manual file, Exec target ~/Downloads/awl-tray verified present).
  # - ddterm: absolute Icon path dangles (extension dir not installed;
  #   extensions.nix:29 has ddterm commented out) and Exec/TryExec dangle
  #   with it. Shadow fixes Icon=utilities-terminal (proven 22-64px in
  #   rose-pine-dawn); Exec intentionally untouched (out of scope).
  # - bitwig: deliberately NOT shadowed — Bitwig Studio 6 is not installed in
  #   any live profile (no desktop linked under system/per-user apps dirs, no
  #   binary, absent from `nix profile list`; the /nix/store path is stale).
  #   A shadow would create a dead launcher for an uninstalled app.
  # Theme note: active icon theme stays rose-pine-dawn (stylix-owned; the
  # Task 10 Papirus suggestion is an OWNER decision, not acted on here).

  home.file.".local/share/applications/nym-vpn.desktop".text = ''
    [Desktop Entry]
    Categories=Network;Security
    Exec=/nix/store/ycfxhrikyjgvlmims2lmcyjxizm25i3s-nym-vpn-app-1.29.4/bin/nym-vpn-app -l %U
    Icon=airvpn
    MimeType=x-scheme-handler/nymvpn;x-scheme-handler/nym-vpn
    Name=NymVPN
    Terminal=false
    Type=Application
    Version=1.5
  '';

  home.file.".local/share/applications/awl.desktop".text = ''
    [Desktop Entry]
    # https://specifications.freedesktop.org/desktop-entry-spec/desktop-entry-spec-latest.html
    Name=Anywherelan
    GenericName=VPN
    Icon=${config.home.homeDirectory}/.local/share/icons/anywherelan.png
    Comment=Open source mesh VPN
    Exec="${config.home.homeDirectory}/Downloads/awl-tray"
    Version=1.0
    Type=Application
    Categories=Network;Utility;
    NoDisplay=false
    Terminal=false
    StartupNotify=false
  '';

  home.file.".local/share/applications/com.github.amezin.ddterm.desktop".text = ''
    # SPDX-FileCopyrightText: 2023 Pedro Sader Azevedo
    # SPDX-FileCopyrightText: 2023 Aleksandr Mezin <mezin.alexander@gmail.com>
    #
    # SPDX-License-Identifier: GPL-3.0-or-later

    [Desktop Entry]
    Type=Application
    Name[de]=ddterm
    Name[eo]=ddterm
    Name[es]=ddterm
    Name[fr]=ddterm
    Name[it]=ddterm
    Name[ko]=ddterm
    Name[pl]=ddterm
    Name[pt]=ddterm
    Name[ru]=ddterm
    Name[tr]=ddterm
    Name[zh_CN]=ddterm
    Name=ddterm
    # Translators: Search terms to find this application. Do NOT translate or localize the semicolons! The list MUST also end with a semicolon!
    Keywords[de]=shell;prompt;command;commandline;cmd;run;terminal;Eingabeaufforderung;Befehl;Befehlszeile;ausführen;
    Keywords[es]=shell;prompt;command;commandline;cmd;run;terminal;ejecutar;intérprete;solicitud;orden;instrucción;comando;
    Keywords[fr]=shell;prompt;invite;command;commande;commandline;cmd;run;exécuter;terminal;
    Keywords[it]=shell;prompt;comando;rigadicomando;cmd;esegui;terminale;
    Keywords[ko]=셸;프롬포트;커맨드;커맨드라인;명령프롬프트;실행;터미널;
    Keywords[pl]=shell;prompt;command;commandline;cmd;run;terminal;
    Keywords[pt]=shell;prompt;command;commandline;cmd;run;terminal;
    Keywords[ru]=оболочка;подсказка;команда;командная строка;cmd;запустить;терминал;
    Keywords[tr]=kabuk;istem;komut;komutsatırı;cmd;çalıştır;uçbirim;
    Keywords[zh_CN]=shell;提示;命令;命令行;cmd;运行;终端;
    Keywords=shell;prompt;command;commandline;cmd;run;terminal;
    Comment[de]=Ein Aufklapp-Terminal für die GNOME Shell
    Comment[es]=Otra extensión de terminal desplegable para GNOME Shell
    Comment[fr]=Une extension de terminal déroulant pour GNOME shell
    Comment[it]=Un'altra estensione del terminale a discesa per GNOME Shell
    Comment[ko]=GNOME Shell용 드롭다운 터미널 확장 기능
    Comment[pl]=Kolejny opuszczany terminal dla powłoki GNOME
    Comment[pt]=Outra extensão de terminal drop down para o GNOME Shell
    Comment[ru]=Еще одно расширение выпадающего терминала для GNOME Shell
    Comment[tr]=GNOME kabuğu için bir başka açılır/kapanır terminal eklentisi
    Comment[zh_CN]=GNOME Shell的另一个下拉式终端扩展
    Comment=Another drop down terminal extension for GNOME Shell
    Icon=utilities-terminal
    TryExec=/etc/profiles/per-user/inti/share/gnome-shell/extensions/ddterm@amezin.github.com/bin/com.github.amezin.ddterm
    Exec="/etc/profiles/per-user/inti/share/gnome-shell/extensions/ddterm@amezin.github.com/bin/com.github.amezin.ddterm"
    Categories=GNOME;GTK;System;TerminalEmulator;
    StartupWMClass=Com.github.amezin.ddterm
    StartupNotify=true
    DBusActivatable=true
    SingleMainWindow=true
    Actions=toggle;preferences;
    OnlyShowIn=GNOME;
    X-ExecArg=--

    [Desktop Action toggle]
    Name[de]=Umschalten
    Name[eo]=Baskuligi
    Name[es]=Alternar
    Name[fr]=Basculer
    Name[it]=Attiva/disattiva
    Name[ko]=토글
    Name[pl]=Przełącznik
    Name[pt]=Alterar
    Name[ru]=Переключатель
    Name[tr]=Aç/Kapat
    Name[zh_CN]=切换按钮
    Name=Toggle
    Exec=gapplication action com.github.amezin.ddterm toggle

    [Desktop Action preferences]
    Name[cs]=Předvolby…
    Name[de]=Einstellungen …
    Name[eo]=Agordoj…
    Name[es]=Ajustes…
    Name[fr]=Préférences…
    Name[it]=Preferenze…
    Name[ko]=설정…
    Name[nb_NO]=Innstillinger …
    Name[pl]=Preferencje…
    Name[pt]=Preferências…
    Name[ru]=Параметры…
    Name[tr]=Tercihler…
    Name[zh_CN]=首选项…
    Name=Preferences…
    Exec=gapplication action com.github.amezin.ddterm preferences
  '';
}
