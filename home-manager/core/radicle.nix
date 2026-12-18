{
  programs = {
    radicle.enable = true;
    radicle.settings.node.alias = "stellar";
    radicle.settings.node.listen = [ "127.0.0.1:58776" ];
    #programs.radicle.settings.publicExplorer
    radicle.uri.rad.browser.enable = true;
    #programs.radicle.uri.rad.browser.preferredNode
    #radicle.uri.rad.zeditor.enable = true;
    #programs.radicle.uri.rad.zeditor.extension
    radicle.uri.web-rad.browser = "brave-origin.desktop";
    radicle.uri.web-rad.enable = true;
  };
  services.radicle = {
    #services.radicle.node.args
    node.enable = true;
    /*
      node.environment = {
        RUST_BACKTRACE = "full";
      };
    */
    node.lazy.enable = true;
    node.lazy.exitIdleTime = "30min";
  };
  home.persistence."/persist" = {
    directories = [
      ".radicle"
    ];
    files = [
    ];
  };
}
