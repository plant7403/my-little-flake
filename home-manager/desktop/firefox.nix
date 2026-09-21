{
  pkgs,
  inputs,
  lib,
  ...
}:
{
  /*
    !!!
    https://wiki.nixos.org/wiki/Cheatsheet
    !!!
  */

  #imports = [ ./ffpwa.nix ];

  stylix.targets.librewolf = {
    enable = true;
    colorTheme.enable = true;
    # firefoxGnomeTheme.enable = true;
    profileNames = [ "default" ];
  }; # !!! remove it from here !!!

  /*
    xdg.portal = {
      enable = true;
      extraPortals = with pkgs; [
        xdg-desktop-portal-gtk
      ];
      config.common = {
        "org.freedesktop.impl.portal.FileChooser" = "gtk";
      };
    };
  */
  programs.librewolf = {
    enable = true;
    languagePacks = [
      "es-ES"
      "en-US"
    ];
    nativeMessagingHosts = with pkgs; [ pkgs.keepassxc ];
    policies = {
      SearchEngines = {
        Default = "qwant";
      };
    };
    profiles.default = {
      settings = { };

      extensions = {
        force = true;
        packages =
          with pkgs;
          with inputs.firefox-addons.packages.${pkgs.system};
          [
            darkreader
            ublock-origin
            libredirect
            keepassxc-browser
            #kde_connect
            auto-tab-discard
          ];
        settings = {
          "uBlock0@raymondhill.net".settings = {
            force = true;
            privateAllowed = true;
            settings = {
              force = true;
              selectedFilterLists = [
                "user-filters"
                "ublock-filters"
                "ublock-badware"
                "ublock-privacy"
                "ublock-unbreak"
                "ublock-quick-fixes"
                "easylist"
                "easyprivacy"
                "urlhaus-1"
                "plowe-0"

                # Cookies
                "ublock-cookies-easylist"
                "adguard-cookies"
                "ublock-cookies-adguard"
                "fanboy-cookiemonster"

                # Social
                "fanboy-social"
                "adguard-social"
                "fanboy-thirdparty_social"

                # Don't like it
                "easylist-chat"
                "easylist-newsletters"
                "easylist-notifications"
                "easylist-annoyances"
                "adguard-other-annoyances"
                "adguard-popup-overlays"
                "adguard-widgets"
                "ublock-annoyances"
              ];
            };
            permissions = [
              "alarms"
              "dns"
              "menus"
              "privacy"
              "storage"
              "tabs"
              "unlimitedStorage"
              "webNavigation"
              "webRequest"
              "webRequestBlocking"
              "<all_urls>"
              "http://*/*"
              "https://*/*"
              "file://*/*"
              "https://easylist.to/*"
              "https://*.fanboy.co.nz/*"
              "https://filterlists.com/*"
              "https://forums.lanik.us/*"
              "https://github.com/*"
              "https://*.github.io/*"
              "https://github.com/uBlockOrigin/*"
              "https://ublockorigin.github.io/*"
              "https://*.reddit.com/r/uBlockOrigin/*"
            ];
          };
          "keepassxc-browser@keepassxc.org".settings = {
            force = false;
            settings = {
              force = true;
              "autoReconnect" = true;
              "afterFillSorting" = "sortByMatchingCredentials";
              "afterFillSortingTotp" = "sortByRelevantEntry";
              "autoCompleteUsernames" = true;
              "autoFillAndSend" = true;
              "autoFillSingleEntry" = true;
              "autoFillRelevantCredential" = true;
              "autoFillSingleTotp" = true;
              "autoRetrieveCredentials" = true;
              "autoSubmit" = false;
              "bannerPosition" = 1;
              "checkUpdateKeePassXC" = 0;
              "clearCredentialsTimeout" = 10;
              "colorTheme" = "system";
              "credentialSorting" = "sortByGroupAndTitle";
              "debugLogging" = false;
              "defaultGroup" = "";
              "defaultPasskeyGroup" = "";
              "defaultPasswordManager" = true;
              "defaultGroupAlwaysAsk" = false;
              "downloadFaviconAfterSave" = true;
              "passkeys" = true;
              "passkeysFallback" = true;
              "redirectAllowance" = 1;
              "saveDomainOnly" = true;
              "showGettingStartedGuideAlert" = true;
              "showGroupNameInAutocomplete" = true;
              "showLoginFormIcon" = true;
              "showLoginNotifications" = true;
              "showNotifications" = true;
              "showOTPIcon" = true;
              "showTroubleshootingGuideAlert" = true;
              "useCompactMode" = false;
              "useMonochromeToolbarIcon" = false;
              "useObserver" = true;
              "usePredefinedSites" = true;
              "usePasswordGeneratorIcons" = true;
              # "sitePreferences" = [ ];
            };
            permissions = [
              "alarms"
              "dns"
              "menus"
              "privacy"
              "storage"
              "tabs"
              "unlimitedStorage"
              "webNavigation"
              "webRequest"
              "webRequestBlocking"
            ];
          };
          # "7esoorv3@alefvanoon.anonaddy.me".settings = {

          # };
        };
      };

      search = {
        force = true;
        default = "qwant";
        privateDefault = "qwant";
        order = [ "qwant" ];
        engines = {
          "ddg" = {
            name = "qwant";
            urls = [ { template = "https://lite.qwant.com/?q={searchTerms}&t=web"; } ];
            icon = "https://lite.qwant.com/favicon.ico";
            updateInterval = 24 * 60 * 60 * 1000;
            definedAliases = [ "@q" ];
          };
          "Startpage" = {
            urls = [ { template = "https://www.startpage.com/rvd/search?query={searchTerms}&language=auto"; } ];
            icon = "https://www.startpage.com/sp/cdn/favicons/mobile/android-icon-192x192.png";
            updateInterval = 24 * 60 * 60 * 1000; # every day
            definedAliases = [ "@s" ];
          };
          nix-packages = {
            name = "Nix Packages";
            urls = [
              {
                template = "https://search.nixos.org/packages";
                params = [
                  {
                    name = "type";
                    value = "packages";
                  }
                  {
                    name = "channel";
                    value = "unstable";
                  }
                  {
                    name = "query";
                    value = "{searchTerms}";
                  }
                ];
              }
            ];
            icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
            definedAliases = [ "@np" ];
          };

          nixos-wiki = {
            name = "NixOS Wiki";
            urls = [ { template = "https://wiki.nixos.org/w/index.php?search={searchTerms}"; } ];
            iconMapObj."16" = "https://wiki.nixos.org/favicon.ico";
            definedAliases = [ "@nw" ];
          };

          home-manager = {
            name = "Home-Manager";
            urls = [
              { template = "https://home-manager-options.extranix.com/?query={searchTerms}&release=master"; }
            ];
            iconMapObj."16" = "https://wiki.nixos.org/favicon.ico";
            definedAliases = [ "@hm" ];
          };

          nixpkgs-issues = {
            name = "nixpkgs-issues";
            urls = [
              {
                template = "https://github.com/NixOS/nixpkgs/issues?q=is%3Aissue%20state%3Aopen%20{searchTerms}";
              }
            ];
            iconMapObj."16" = "https://github.com/favicon.ico";
            definedAliases = [ "@ni" ];
          };

          sourcegraph = {
            name = "sourcegraph";
            urls = [
              {
                template = "https://sourcegraph.com/search?q=context:global+file:%5C.nix+{searchTerms}&patternType=keyword&sm=0";
              }
            ];
            iconMapObj."16" = "https://sourcegraph.com/favicon.ico";
            definedAliases = [ "@sg" ];
          };

          searxng = {
            name = "SearXNG (localhost)";
            urls = [ { template = "http://127.0.0.1:8888/search?q={searchTerms}"; } ];
            definedAliases = [ "@sx" ];
          };

          bing.metaData.hidden = true;
          google.metaData.alias = "@g";
        };
      };
      bookmarks = {
        force = true;
        settings = [
          {
            name = "42 Intra";
            url = "https://profile.intra.42.fr/";
          }
          {
            name = "Nix sites";
            #force = true;
            toolbar = true;
            bookmarks = [
              {
                name = "homepage";
                url = "https://nixos.org/";
              }
              {
                name = "wiki";
                tags = [
                  "wiki"
                  "nix"
                ];
                url = "https://wiki.nixos.org/";
              }
              {
                name = "search";
                tags = [
                  "search"
                  "nix"
                ];
                url = "https://search.nixos.org/";
              }
              {
                name = "cheatsheet";
                tags = [
                  "search"
                  "nix"
                ];
                url = "https://wiki.nixos.org/wiki/Cheatsheet";
              }
            ];
          }
          {
            name = "Pak Unity";
            toolbar = true;
            bookmarks = [
              {
                name = "pak academy";
                url = "https://pak.academy/";
              }
              {
                name = "git.pak.academy";
                url = "https://git.pak.academy/";
              }
              {
                name = "dash.pak.academy";
                url = "https://dash.pak.academy/";
              }
              {
                name = "passwords.pak.academy";
                url = "https://passwords.pak.academy/";
              }
              {
                name = "tasks.pak.academy";
                url = "https://tasks.pak.academy/";
              }
              {
                name = "expat food";
                url = "https://expat.food/";
              }
              {
                name = "dev expat food";
                url = "https://dev.expat.food/";
              }

            ];
          }
          {
            name = 42;
            toolbar = true;
            bookmarks = [
              {
                name = "Git Disroot";
                url = "https://git.disroot.org/me";
              }
            ];
          }
        ];
      };
    };
  };
  home.persistence."/persist" = {
    directories = [
      ".librewolf/"
    ];
    files = [
    ];
  };
}
