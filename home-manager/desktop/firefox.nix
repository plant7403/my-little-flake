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
    # colorTheme.enable = true;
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
    nativeMessagingHosts =
      with pkgs;
      with inputs.firefox-addons.packages.${pkgs.system};
      [
        keepassxc-browser
      ];
    profiles.default = {
      settings = {

      };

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
              "sitePreferences" = [ ];
            };
          };
          "7esoorv3@alefvanoon.anonaddy.me".settings = {

            youtube = {
              enabled = true;
              redirectType = "main_frame";
              frontend = "invidious";
              embedFrontend = "invidious";
              unsupportedUrls = "bypass";
              redirectOnlyInIncognito = false;
            };
            invidious = [

            ];
            materialious = [
              "https://app.materialio.us"
            ];
            piped = [
              "https://pipedapi-libre.kavin.rocks"
            ];
            pipedMaterial = [
              "https://piped-material.xn--17b.net"
            ];
            poketube = [
              "https://poketube.fun"
            ];
            cloudtube = [
              "https://tube.cadence.moe"
            ];
            lightTube = [
              "https://tube.kuylar.dev"
            ];
            tuboYoutube = [
              "https://tubo.media"
            ];
            viewtube = [
              "https://viewtube.io"
            ];
            ytify = [
              "https://ytify.pp.ua"
            ];
            youtubeMusic = {
              enabled = false;
              frontend = "hyperpipe";
              unsupportedUrls = "bypass";
              redirectOnlyInIncognito = false;
            };
            hyperpipe = [
              "https://hyperpipe.surge.sh"
            ];
            invidiousMusic = [

            ];
            twitter = {
              enabled = true;
              redirectType = "main_frame";
              unsupportedUrls = "bypass";
              frontend = "nitter";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            nitter = [
              "https://nitter.privacydev.net"
            ];
            chatGpt = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "duckDuckGoAiChat";
              redirectOnlyInIncognito = false;
            };
            bluesky = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "skyview";
              redirectOnlyInIncognito = false;
            };
            skyview = [
              "https://skyview.social"
            ];
            reddit = {
              enabled = true;
              frontend = "redlib";
              unsupportedUrls = "bypass";
              instance = "public";
              redirectOnlyInIncognito = false;
              redirectType = "main_frame";
            };
            libreddit = [

            ];
            redlib = [
              "https://safereddit.com"
              "https://redlib.orangenet.cc"
              "https://redlib.privacyredirect.com"
            ];
            teddit = [

            ];
            eddrit = [
              "https://eddrit.com"
            ];
            tumblr = {
              enabled = false;
              redirectType = "main_frame";
              unsupportedUrls = "bypass";
              frontend = "priviblur";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            priviblur = [
              "https://pb.bloat.cat"
            ];
            twitch = {
              enabled = false;
              redirectType = "main_frame";
              unsupportedUrls = "bypass";
              frontend = "safetwitch";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            safetwitch = [
              "https://safetwitch.drgns.space"
            ];
            twineo = [
              "https://twineo.exozy.me"
            ];
            tiktok = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "proxiTok";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            proxiTok = [
              "https://proxitok.pabloferreiro.es"
            ];
            offtiktok = [
              "https://www.offtiktok.com"
            ];
            instagram = {
              enabled = false;
              frontend = "proxigram";
              unsupportedUrls = "bypass";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            proxigram = [
              "https://ig.opnxng.com"
            ];
            imdb = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "libremdb";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            libremdb = [
              "https://libremdb.iket.me"
            ];
            bilibili = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "mikuInvidious";
              redirectOnlyInIncognito = false;
            };
            mikuInvidious = [

            ];
            pixiv = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "pixivFe";
              redirectOnlyInIncognito = false;
            };
            pixivFe = [
              "https://pixiv.perennialte.ch"
            ];
            liteXiv = [
              "https://litexiv.465321.best"
              "https://litexiv.bloat.cat"
            ];
            vixipy = [
              "https://vx.maid.zone"
            ];
            pixivViewer = [
              "https://pixiv.pictures"
            ];
            fandom = {
              enabled = false;
              unsupportedUrls = "bypass";
              instance = "public";
              frontend = "breezeWiki";
              redirectOnlyInIncognito = false;
            };
            breezeWiki = [
              "https://breezewiki.com"
            ];
            imgur = {
              enabled = false;
              redirectType = "main_frame";
              unsupportedUrls = "bypass";
              frontend = "rimgo";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            rimgo = [
              "https://rimgo.vern.cc"
            ];
            pinterest = {
              enabled = false;
              unsupportedUrls = "bypass";
              redirectType = "main_frame";
              frontend = "binternet";
              redirectOnlyInIncognito = false;
            };
            binternet = [
              "https://bn.bloat.cat"
            ];
            painterest = [
              "https://pt.bloat.cat"
            ];
            soundcloud = {
              enabled = false;
              redirectType = "main_frame";
              frontend = "tuboSoundcloud";
              unsupportedUrls = "bypass";
              redirectOnlyInIncognito = false;
            };
            tuboSoundcloud = [
              "https://tubo.media"
            ];
            soundcloak = [
              "https://soundcloak.fly.dev"
            ];
            bandcamp = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "tent";
              redirectOnlyInIncognito = false;
            };
            tent = [
              "https://tent.sny.sh"
            ];
            tekstowo = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "tekstoLibre";
              redirectOnlyInIncognito = false;
            };
            tekstoLibre = [
              "https://davilarek.github.io/TekstoLibre"
            ];
            genius = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "dumb";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            dumb = [
              "https://dm.vern.cc"
            ];
            intellectual = [
              "https://intellectual.insprill.net"
            ];
            medium = {
              frontend = "scribe";
              enabled = false;
              unsupportedUrls = "bypass";
              redirectOnlyInIncognito = false;
            };
            scribe = [
              "https://scribe.rip"
            ];
            libMedium = [
              "https://md.vern.cc"
            ];
            small = [
              "https://small.bloat.cat"
            ];
            freedium = [
              "https://freedium.cfd"
            ];
            quora = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "quetre";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            quetre = [
              "https://quetre.iket.me"
            ];
            github = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "gothub";
              redirectOnlyInIncognito = false;
            };
            gothub = [

            ];
            gitlab = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "laboratory";
              redirectOnlyInIncognito = false;
            };
            laboratory = [
              "https://lab.vern.cc"
            ];
            stackOverflow = {
              enabled = true;
              unsupportedUrls = "bypass";
              frontend = "anonymousOverflow";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            anonymousOverflow = [
              "https://code.whatever.social"
            ];
            reuters = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "neuters";
              redirectOnlyInIncognito = false;
            };
            neuters = [
              "https://neuters.de"
            ];
            snopes = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "suds";
              redirectOnlyInIncognito = false;
            };
            suds = [
              "https://sd.vern.cc"
            ];
            ifunny = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "unfunny";
              redirectOnlyInIncognito = false;
            };
            unfunny = [
              "https://uf.vern.cc"
            ];
            tenor = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "soprano";
              redirectOnlyInIncognito = false;
            };
            soprano = [
              "https://sp.vern.cc"
            ];
            knowyourmeme = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "meme";
              redirectOnlyInIncognito = false;
            };
            meme = [
              "https://mm.vern.cc"
            ];
            urbanDictionary = {
              enabled = true;
              unsupportedUrls = "bypass";
              frontend = "ruralDictionary";
              redirectOnlyInIncognito = false;
            };
            ruralDictionary = [
              "https://rd.vern.cc"
            ];
            goodreads = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "biblioReads";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            biblioReads = [

            ];
            wolframAlpha = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "wolfreeAlpha";
              redirectOnlyInIncognito = false;
            };
            wolfreeAlpha = [

            ];
            instructables = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "structables";
              redirectOnlyInIncognito = false;
            };
            structables = [
              "https://structables.private.coffee"
            ];
            destructables = [
              "https://ds.vern.cc"
            ];
            indestructables = [
              "https://indestructables.private.coffee"
            ];
            wikipedia = {
              enabled = true;
              unsupportedUrls = "bypass";
              frontend = "wikiless";
              redirectOnlyInIncognito = false;
            };
            wikiless = [

            ];
            wikimore = [
              "https://wikimore.private.coffee"
            ];
            waybackMachine = {
              enabled = true;
              unsupportedUrls = "bypass";
              frontend = "waybackClassic";
              redirectOnlyInIncognito = false;
            };
            waybackClassic = [
              "https://wayback-classic.net"
            ];
            pastebin = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "pasted";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            pasted = [
              "https://pasted.drakeerv.com"
            ];
            search = {
              enabled = false;
              frontend = "searxng";
              unsupportedUrls = "bypass";
              redirectGoogle = false;
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            searxng = [
              "https://nyc1.sx.ggtyler.dev"
            ];
            searx = [

            ];
            whoogle = [

            ];
            librey = [

            ];
            "4get" = [
              "https://4get.ca"
            ];
            websurfx = [
              "https://alamin655-spacex.hf.space"
            ];
            translate = {
              enabled = false;
              frontend = "simplyTranslate";
              unsupportedUrls = "bypass";
              instance = "public";
              redirectOnlyInIncognito = false;
            };
            simplyTranslate = [
              "https://simplytranslate.org"
            ];
            mozhi = [
              "https://mozhi.aryak.me"
            ];
            libreTranslate = [
              "https://libretranslate.com"
            ];
            translite = [
              "https://tl.bloat.cat"
            ];
            maps = {
              redirectType = "main_frame";
              enabled = false;
              frontend = "osm";
              unsupportedUrls = "bypass";
              redirectOnlyInIncognito = false;
            };
            osm = [
              "https://www.openstreetmap.org"
            ];
            meet = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "jitsi";
              redirectOnlyInIncognito = false;
            };
            jitsi = [

            ];
            sendFiles = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "send";
              redirectOnlyInIncognito = false;
            };
            send = [

            ];
            textStorage = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "privateBin";
              redirectOnlyInIncognito = false;
            };
            privateBin = [

            ];
            pasty = [
              "https://pasty.lus.pm"
            ];
            office = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "cryptPad";
              redirectOnlyInIncognito = false;
            };
            cryptPad = [
              "https://cryptpad.org"
            ];
            ultimateGuitar = {
              enabled = true;
              unsupportedUrls = "bypass";
              frontend = "freetar";
              redirectOnlyInIncognito = false;
            };
            freetar = [
              "https://freetar.de"
            ];
            baiduTieba = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "ratAintTieba";
              redirectOnlyInIncognito = false;
            };
            ratAintTieba = [
              "https://rat.fis.land"
            ];
            threads = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "shoelace";
              redirectOnlyInIncognito = false;
            };
            shoelace = [
              "https://shoelace.mint.lgbt"
            ];
            deviantArt = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "skunkyArt";
              redirectOnlyInIncognito = false;
            };
            skunkyArt = [
              "https://skunky.bloat.cat"
            ];
            geeksForGeeks = {
              enabled = true;
              unsupportedUrls = "bypass";
              frontend = "nerdsForNerds";
              redirectOnlyInIncognito = false;
            };
            nerdsForNerds = [
              "https://nn.vern.cc"
            ];
            ducksForDucks = [
              "https://ducksforducks.private.coffee"
            ];
            coub = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "koub";
              redirectOnlyInIncognito = false;
            };
            koub = [
              "https://koub.clovius.club"
            ];
            chefkoch = {
              enabled = false;
              unsupportedUrls = "bypass";
              frontend = "gocook";
              redirectOnlyInIncognito = false;
            };
            gocook = [
              "https://cook.adminforge.de"
            ];
            exceptions = {
              url = [

              ];
              regex = [

              ];
            };
            theme = "detect";
            popupServices = [
              "youtube"
              "tiktok"
              "imgur"
              "reddit"
              "quora"
              "translate"
              "maps"
            ];
            fetchInstances = "github";
            redirectOnlyInIncognito = false;
            troddit = [
              "https://www.troddit.com"
            ];
            ultimateTab = [
              "https://ultimate-tab.com"
            ];
            version = "3.2.0";
          };
        };
      };

      search = {
        force = true;
        default = "Startpage";
        privateDefault = "Startpage";
        order = [ "Startpage" ];
        engines = {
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
                name = "Libft";
                url = "https://localhost/";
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
