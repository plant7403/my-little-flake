{
  pkgs,
  config,
  lib,
  ...
}:
let
  inherit (pkgs.nix4vscode)
    forVscode

    forOpenVsx
    ;
  baseExtensions = [
    "pkief.material-icon-theme"
    "tonybaloney.vscode-pets"
    #"auricvex.flake-env"
    #"visbydev.folder-path-color"
    #"tomoki1207.pdf"
    "unthrottled.doki-theme"

    "mkhl.direnv"
    #"arrterian.nix-env-selector"

    "jnoortheen.nix-ide"

    #"1nvitr0.blocksort"

    #"phil294.git-log--graph"
    #"lang2hong.githd"

    #"mondersky.tabscolor"
    #"offensiveedge.regex-le"

    "jgclark.vscode-todo-highlight"
    "slysherz.comment-box"
    "1nvitr0.blocksort"
    #"file-icons.file-icons"
    "rylydou.sharp-icons"
    "shanemain.multi-root-pane-manager"

    "usernamehw.errorlens"
    "jnoortheen.xonsh"

    "alefragnani.project-manager"
    "huijbzhou.githd"

    # test
    #"iamkaf.amber-pet"

  ];
  baseExtensions-prev = [
    "castrogusttavo.symbols"
  ];
  baseExtensionsVS = [

  ];
  baseSettings = {
    ############################
    # VSCODIUM - BASE SETTINGS #
    # APPLIED TO EVERY PROFILE #
    ############################
    "editor.inlayHints.enabled" = "on";
    "editor.guides.indentation" = true;
    "editor.guides.bracketPairs" = true;
    "editor.wordWrap" = "off";
    "diffEditor.wordWrap" = "off";

    "explorer.compactFolders" = true;
    "explorer.decorations.badges" = true;
    "explorer.fileNesting.enabled" = false;
    "explorer.openEditors.sortOrder" = "fullPath";
    "explorer.sortOrder" = "type";

    "terminal.integrated.enableMultiLinePasteWarning" = "never";

    # "blockman.n33A01B2FromDepth0ToInwardForAllBackgrounds" = "10,0,0,1; none";
    #"editor.fontFamily" = "Operator Mono, Menlo, Monaco, 'Courier New', monospace";
    #"terminal.integrated.fontFamily" = "'Operator Mono', 'Inconsolata for Powerline', monospace";
    #"editor.fontSize" = 17;
    "editor.lineHeight" = 24.65;
    "editor.letterSpacing" = 0.5;
    "editor.fontWeight" = "400";
    "editor.fontLigatures" = true;
    "editor.cursorStyle" = "line";
    "editor.cursorWidth" = 5;
    "editor.cursorBlinking" = "solid";
    #"editor.renderWhitespace" = "all";

    "editor.snippetSuggestions" = "top";
    "workbench.startupEditor" = "newUntitledFile";
    "editor.glyphMargin" = true;
    "workbench.editor.enablePreview" = false;
    "explorer.confirmDragAndDrop" = false;
    "files.trimTrailingWhitespace" = true;
    "files.trimFinalNewlines" = true;
    "workbench.colorCustomizations" = {
      "editor.lineHighlightBorder" = "#4cd3081a";
      "editor.lineHighlightBackground" = "#e22d0031";
    };
    "workbench.iconTheme" = "material-icon-theme";

    "editor.formatOnSave" = true;
    "editor.formatOnPaste" = false;
    "window.newWindowProfile" = "Default";
    #"workbench.editor.limit" = 5;
    "git.enableSmartCommit" = true;
    "git.autofetch" = true;
    "git.confirmSync" = false;

    "explorer.confirmDelete" = false;

    "vscode-pets.petColor" = "black";
    "vscode-pets.petSize" = "large";
    "vscode-pets.position" = "explorer";
    #"workbench.colorTheme" = "Miku Code";
    #"vscode-pets.theme" = "forest";
    #"vscode-pets.throwBallWithMouse" = false;

    #"nixEnvSelector.nixFile" = null; # Path to the Nix config file
    #"nixEnvSelector.packages" = [ ]; # List packages using as -p nix-shell args
    "nixEnvSelector.args" = null; # Custom args string for nix-shell. EX: -A <something> --pure
    #"nixEnvSelector.nixShellPath" = null; # Custom path for nix-shell executable
    "nixEnvSelector.useFlakes" = true;
    "defaultUrl" = {
      value = ""; # "compressed.tracemonkey-pldi-09.pdf"
      kind = "OptionKind.VIEWER";
    };
    "files.autoSaveWhenNoErrors" = true;
    "files.autoSave" = "onFocusChange";
    "[nix]" = {
      "editor.defaultFormatter" = "jnoortheen.nix-ide";
    };
    "[jsonc]" = {
      "editor.defaultFormatter" = "vscode.json-language-features";
    };
    "terminal.integrated.stickyScroll.enabled" = false;
    "terminal.integrated.fontLigatures.enabled" = true;
    "terminal.integrated.fontFamily" = builtins.head config.fonts.fontconfig.defaultFonts.monospace;
    "workbench.editor.pinnedTabSizing" = "shrink";

    terminal.integrated.fontSize = "12";
  };

in
{
  programs.vscodium = {
    #mutableExtensionsDir = true;
    enable = true;
    package = pkgs.vscodium;
    profiles = {
      default = {
        extensions =
          forOpenVsx [

            # NixOS
            "jnoortheen.nix-ide"
            "v1hz.kdl"

            "signageos.signageos-vscode-sops"
            "jeff-hykin.better-nix-syntax"

            "coopmoney.nix-embedded-languages"

            #"folke.vscode-monorepo-workspace"
            #"moshfeu.compare-folders"
            #pinage404.nix-extension-pack

            #arrterian.nix-env-selector
          ]
          ++ forOpenVsx baseExtensions
          ++ forOpenVsx baseExtensions-prev
          ++ forVscode [ ]
          ++ forVscode baseExtensionsVS;

        userSettings = {
          "nix.enableLanguageServer" = true;
          "nix.serverPath" = "nil"; # or "nil"
          # LSP config can be passed via the ``nix.serverSettings.{lsp}`` as shown below.

          "nix.serverSettings" = {
            "nil" = {
              "diagnostics" = {
                "ignored" = [
                  "unused_binding"
                  "unused_with"
                ];
              };
            };
          };
          # "nix.hiddenLanguageServerErrors" = [
          # "  Code: -32603 "
          # ];
          "material-icon-theme.folders.color" = "#3974ff";
          "material-icon-theme.folders.theme" = "specific";
          "material-icon-theme.hidesExplorerArrows" = true;

        }
        // baseSettings;

      };
      HTML = {
        extensions =
          forOpenVsx [
            # NixOS
            #arrterian.nix-env-selector"
            "mkhl.direnv"
            # Core
            "ecmel.vscode-html-css"
            "antfu.browse-lite"
            #"hansuxdev.bootstrap5-snippets"

            "pranaygp.vscode-css-peek"
          ]
          ++ forOpenVsx baseExtensions
          ++ forOpenVsx baseExtensions-prev
          ++ forVscode [ ]
          ++ forVscode baseExtensionsVS;

        userSettings = {
          "browse-lite.chromeExecutable" = "chromiun";
        }
        // baseSettings;

      };
      Hugo = {
        extensions =
          forOpenVsx [
            # Themes

            "ahmadawais.shades-of-purple"

            #pinage404.nix-extension-pack
            "fivethree.vscode-hugo-snippets"
            "budparr.language-hugo-vscode"
            "rusnasonov.vscode-hugo"
            "unifiedjs.vscode-mdx"
            "astro-build.astro-vscode"
            "phoenisx.cssvar"
            #"arrterian.nix-env-selector"

            #arrterian.nix-env-selector
          ]
          ++ forOpenVsx baseExtensions
          ++ forOpenVsx baseExtensions-prev
          ++ forVscode [ ]
          ++ forVscode baseExtensionsVS;
        userSettings = {
          # Theme Setup.
          "workbench.colorTheme" = "Shades of Purple";

          # Formatting Optional.
          "editor.formatOnSave" = true;
          "prettier.eslintIntegration" = true;
          "eslint.run" = "onType";
          "editor.codeActionsOnSave" = {
            "source.fixAll.eslint" = true;
          };
          # MacOS Only Settings.
          "workbench.fontAliasing" = "auto";
          "terminal.integrated.macOptionIsMeta" = true;
          "workbench.statusBar.feedback.visible" = false;
          # The default syntax (TextMate) highlighter classifies many tokens as variables and these are now (since VSCode 1.43) resolved into namespaces, classes, parameters, and so on. This is called Semantic highlighting support for TypeScript and JavaScript. But many themes and language extensions seem broken with single-colored syntax. This came as a surprise to me. It's set `true` by default. I recommend disabling this for now.
          "editor.semanticHighlighting.enabled" = false;
          # SOP's highlight matching tag setting.
          "highlight-matching-tag.styles" = {
            "opening" = {
              "full" = {
                "highlight" = "rgba(165, 153, 233, 0.3)";
              };
            };
          };
          # SOP's Import Cost Extension Settings.
          "importCost.largePackageColor" = "#EC3A37F5";
          "importCost.mediumPackageColor" = "#B362FF";
          "importCost.smallPackageColor" = "#B362FF";
          "nixEnvSelector.useFlakes" = true;
        }
        // baseSettings;
      };
      Python = {
        extensions =
          forOpenVsx [
            "almenon.arepl"
            "astral-sh.ty"
            "auxislabs.python-uv-toolkit"

            "bellini666.pytest-language-server"
            "bellini666.pytest-language-server"
            "biglexj.miku-code"

            "charliermarsh.ruff"
            "christofkaufmann.dataframe-viewer"
            "cong.2d3d-debug"

            "detachhead.basedpyright"
            "franneck94.vscode-python-config"

            "guyskk.language-cython"
            "hbenl.vscode-test-explorer"
            "kaustubhpaturi.py-scope"
            "kevinrose.vsc-python-indent"
            "kyntrack.python-test"
            "littlefoxteam.vscode-python-test-adapter"
            "mkhl.direnv"
            "morningstart.ruff-helper"

            "ms-python.debugpy"

            "ms-python.python"
            "ms-vscode.test-adapter-converter"
            "ncbm.charming-completions"
            "njpwerner.autodocstring"
            "nopons.42next-header"
            "pomisoft.debug-console-plus"
            "rafaelha.pythoncpp-debug"
            "rafaelha.vscode-flamegraph"

            "sandeep-yadav.code-flow-navigator"
            "shalldie.background"

            "suraj1089.python-import-copier"
            "syntaf.vscode-pytest-runner"

            "tamasfe.even-better-toml"
            "thomashickman.python-docs-opener"
            "virgilsisoe.python-easy-print"
            "whoami730.cython-enhanced"
            "yipclara.copy-reference-jetbrains-pytest"
            # !!! "christofkaufmann.dataframe-viewer"
            # "ms-toolsai.jupyter-keymap"
            # "ms-toolsai.jupyter-renderers"
            # "ms-toolsai.jupyter"

            # "ms-toolsai.vscode-jupyter-cell-tags"
            # "ms-toolsai.vscode-jupyter-powertoys"
            # "ms-toolsai.vscode-jupyter-slideshow"

            # "yonatannethanel.python-inheritance-navigator" 3.10/3.11
            # qt
            # references
            # repl
            # tests
            # tools
            # visual
            #!!!

            #"astrapios.pythonrepl"
            #"ChristofKaufmann.dataframe-viewer"

            #"cilladev.python-reference-lens"
            #"cilladev.python-reference-lens"
            #"codinghub47.autowrap-python"

            #"ericsia.pythonsnippets3"
            #"fill-labs.dependi"

            #"formulahendry.code-runner"
            #"george-ogden.xray"
            #"george-ogden.xray"
            #"hbenl.vscode-test-explorer"
            #"howcasperwhat.mathjax-intellisense-python"

            #"hyunjin.pymap"
            #"io-github-oops418.nix-env-picker"
            #"kevinrose.vsc-python-indent"
            #"laike9m.cyberbrain"
            #"laike9m.cyberbrain"
            #"littlefoxteam.vscode-python-test-adapter"
            #"mistrybhaumik.python-facts-and-teacher"
            #"ms-python.autopep8"
            #"ms-python.black-formatter"
            #"ms-python.flake8"
            #"ms-python.isort"

            #"ms-python.mypy-type-checker"
            #"ms-python.pylint"
            #"ms-python.vscode-python-envs"
            #"ms-vscode.test-adapter-converter"
            #"ncbm.charming-completions"
            #"nisargshah.python-debug-visualizer"
            #"njqdev.vscode-python-typehint"
            #"prasadgk.pythoncodelens"
            #"prasadgk.pythoncodelens"
            #"python-beautifier.python-beautifier"
            #"signageos.signageos-vscode-sops"
            #"theqtcompany.qt-core"
            #"theqtcompany.qt-python"
            #"theqtcompany.qt-qml"
            #"theqtcompany.qt-ui"

            #"wesbos.theme-cobalt2"
            #"yonatannethanel.python-inheritance-navigator"

            #imports
            #Stuff

          ]
          ++ forOpenVsx baseExtensions
          ++ forOpenVsx baseExtensions-prev
          ++ forVscode [ ]
          ++ forVscode baseExtensionsVS;

        userSettings = {

          "[python]" = {
            "editor.defaultFormatter" = "charliermarsh.ruff";
          };
          "42header.email" = "egkuznet@student.42madrid.com";

          "42header.username" = "egkuznet";
          "AREPL.customCSS" =
            ".print { font-size: 12px; } .renderjson { font-size: 12px; line-height: initial; }";
          "AREPL.show_to_level" = 3;
          "AREPL.showFooter" = false;
          "AREPL.showGlobalVars" = true;
          "AREPL.showIcons" = true;
          "AREPL.skipLandingPage" = true;
          "AREPL.telemetry" = false;
          "AREPL.whenToExecute" = "onSave";
          "basedpyright.analysis.baselineFile" = "pyproject.py";
          "basedpyright.analysis.diagnosticMode" = "workspace";
          "basedpyright.analysis.exclude" = [
            "__pycache__"
            ".direnv/"
            ".mypy_cache"
            ".venv/"
            ".vscode/"
            "typings/"
          ];
          "basedpyright.analysis.ignore" = [
            "reportAny"
            "reportExplicitAny"
            "reportIgnoreCommentWithoutRule"
            "reportUnusedCallResult"
          ];

          "basedpyright.analysis.typeCheckingMode" = "strict";
          "basedpyright.analysis.useTypingExtensions" = true;
          "basedpyright.disableLanguageServices" = false;

          "basedpyright.importStrategy" = "useBundled";
          "black-formatter.args" = [
            "--line-length"
            "79"
          ];
          "debugpy.showPythonInlineValues" = true;
          "direnv.restart.automatic" = true;
          "editor.autoIndent" = "full";
          "editor.cursorSmoothCaretAnimation" = "on";
          "editor.fastScrollSensitivity" = 7;
          "editor.guides.indentation" = true;
          "editor.hover.delay" = 500;
          "editor.minimap.autohide" = "scroll";
          "errorLens.delayMode" = "new";
          "errorLens.followCursor" = "activeLine";
          "errorLens.followCursorMore" = 10;
          "jupyter.askForKernelRestart" = false;
          "pyScope.blockHighlightColor" = "175, 175, 275";
          "pyScope.blockHighlightOpacity" = 0.02;
          "pyScope.firstLastLineOpacity" = 0.03;
          "python.createEnvironment.contentButton" = "show";
          "python.languageServer" = "None";
          "python.locator" = "js";
          "python.useEnvironmentsExtension" = false;
          "python.venvPath" = ".venv";
          "pythonEasyPrint.prints.customStatement" = "print(\"{text}\")";
          "pythonEasyPrint.prints.customSymbol" = "";
          "pythonEasyPrint.prints.printToNewLine" = false;
          "pythonEasyPrint.prints.useDoubleQuotes" = true;
          "pythonIndent.keepHangingBracketOnLine" = true;
          "pythonIndent.useTabOnHangingIndent" = true;
          "rorLens.gutterIconsEnabled" = true;
          "ty.importStrategy" = "useBundled";
          "workbench.activityBar.compact" = true;
          "workbench.colorTheme" = "Miku Code Fusion";
          "workbench.editor.highlightModifiedTabs" = true;
          "workbench.editor.revealIfOpen" = true;
          #"basedpyright.analysis.inlayHints.callArgumentNamesMatching" = true;

        }
        // baseSettings;
      };
      C = {
        extensions =
          forOpenVsx [
            #"signageos.signageos-vscode-sops"
            "mkhl.direnv"

            "llvm-vs-code-extensions.vscode-clangd"
            "kylinideteam.kylin-clangd"
            "kylinideteam.cppdebug"
            "jeff-hykin.better-cpp-syntax"
            "13xforever.language-x86-64-assembly"
            "jbenden.c-cpp-flylint"
            "sr-team.vscode-clangd-codelens"
            "carlos-algms.make-task-provider"
            "unthrottled.doki-theme"
            "kylinideteam.kylin-debug"
            "mcu-debug.memory-view"

            "vadimcn.vscode-lldb"
            "farrese.midas"
            "webfreak.debug"

            #"arrterian.nix-env-selector"
            "mcu-debug.debug-tracker-vscode"
            "moosecasa.vscode-acutest-test-adapter"
            "kube.42header"
            "mariusvanwijk-joppekoers.codam-norminette-3"

          ]
          ++ forOpenVsx baseExtensions
          ++ forOpenVsx baseExtensions-prev
          ++ forVscode [
            #"keyhr.42-c-format"
          ]
          ++ forVscode baseExtensionsVS;
        userSettings = {

          # This is all that matters

          "workbench.colorTheme" = "fb25d871-4a7c-49f5-9426-1f7eb00c2699";

          "editor.renderWhitespace" = "all";

          /*
            "[c]" = {
                     "editor.defaultFormatter" = "keyhr.42-c-format";
                     "editor.defaultFormatter" = "keyhr.42-c-format";
                   };
          */
          "material-icon-theme.folders.color" = "#8695b7";
          "material-icon-theme.folders.theme" = "specific";
          "material-icon-theme.hidesExplorerArrows" = true;

          "nixEnvSelector.nixFile" = null; # Path to the Nix config file
          "nixEnvSelector.packages" = [ ]; # List packages using as -p nix-shell args
          "nixEnvSelector.args" = null; # Custom args string for nix-shell. EX: -A <something> --pure
          #"nixEnvSelector.nixShellPath" = null; # Custom path for nix-shell executable
          "clangd.arguments" = [
            "--malloc-trim"
          ];
          "outline.showFunctions" = true;
          "editor.suggest.showFunctions" = true;

          "42header.username" = "egkuznet";
          "42header.email" = "egkuznet@student.42madrid.com";
        }
        // baseSettings;
      };
      Bash = {
        extensions =
          forOpenVsx [

            "formulahendry.code-runner"

            "foxundermoon.shell-format"
            "jeff-hykin.better-shellscript-syntax"
            "mads-hartmann.bash-ide-vscode" # bash-language-server
            "rogalmic.bash-debug"
            "rpinski.shebang-snippets"
            "jeff-hykin.better-shellscript-syntax"
            "timonwong.shellcheck"

          ]
          ++ forOpenVsx baseExtensions
          ++ forOpenVsx baseExtensions-prev
          ++ forVscode [
            #"keyhr.42-c-format"
          ]
          ++ forVscode baseExtensionsVS;
        userSettings = {

          # This is all that matters
          "workbench.colorTheme" = "Halcyon";

          "editor.renderWhitespace" = "all";

          /*
            "[c]" = {
                     "editor.defaultFormatter" = "keyhr.42-c-format";
                   };
          */
          "material-icon-theme.folders.color" = "#8695b7";
          "material-icon-theme.folders.theme" = "specific";
          "material-icon-theme.hidesExplorerArrows" = true;

          "code-runner.executorMap" = {
            javascript = "node";
            php = "C:\\php\\php.exe";
            python = "python";
            perl = "perl";
            ruby = "C:\\Ruby23-x64\\bin\\ruby.exe";
            go = "go run";
            html = "\"C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe\"";
            java = "cd $dir && javac $fileName && java $fileNameWithoutExt";
            c = "cd $dir && gcc $fileName -o $fileNameWithoutExt && $dir$fileNameWithoutExt";
          };

          "shellcheck.enable" = true;
          "shellcheck.enableQuickFix" = true;
          "shellcheck.run" = "onType";
          "shellcheck.executablePath" = "";
          "shellcheck.exclude" = [

          ];
          "shellcheck.customArgs" = [

          ];
          "shellcheck.ignorePatterns" = {
            "**/*.csh" = true;
            "**/*.cshrc" = true;
            "**/*.fish" = true;
            "**/*.login" = true;
            "**/*.logout" = true;
            "**/*.tcsh" = true;
            "**/*.tcshrc" = true;
            "**/*.xonshrc" = true;
            "**/*.xsh" = true;
            "**/*.zsh" = true;
            "**/*.zshrc" = true;
            "**/zshrc" = true;
            "**/*.zprofile" = true;
            "**/zprofile" = true;
            "**/*.zlogin" = true;
            "**/zlogin" = true;
            "**/*.zlogout" = true;
            "**/zlogout" = true;
            "**/*.zshenv" = true;
            "**/zshenv" = true;
            "**/*.zsh-theme" = true;
          };
          "shellcheck.ignoreFileSchemes" = [
            "git"
            "gitfs"
            "output"
          ];
        }
        // baseSettings;
      };
    };
  };
  #home.file."Library/Application Support/VSCodium/User/settings.json".source = lib.mkForce (
  #  config.lib.file.mkOutOfStoreSymlink "/path/to/repo/path/inside/repo/vscode-settings.json"
  #);-

  home.persistence."/persist" = {
    directories = [
      ".config/VSCodium/User"
      ".local/state/VSCodium"
      ".vscode-oss"
      ".vscode-oss-shared"
    ];
    files = [
    ];
  };
}
