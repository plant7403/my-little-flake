{
  config,
  lib,
  ...
}:
let
  cfg = config.modules.searx;
in
{
  options.modules.searx = {
    enable = lib.mkEnableOption "SearXNG localhost metasearch (no API keys v1)";
  };

  config = lib.mkIf cfg.enable {
    # Secret lives in secrets/common.yaml (user-managed via `sops secrets/common.yaml`):
    #   searx:
    #     secret_key: <openssl rand -hex 32>
    sops.secrets."searx/secret_key" = {
      sopsFile = ../../secrets/common.yaml;
      mode = "0440";
      owner = "searx";
      group = "searx";
    };

    # Env file for the searx module's envsubst ($VAR in settings -> /run/searx/settings.yml).
    # Store copy contains placeholders only, never the secret.
    sops.templates."searx-env" = {
      mode = "0400";
      owner = "searx";
      path = "/run/secrets/searx-env";
      content = ''
        SEARX_SECRET_KEY=${config.sops.placeholder."searx/secret_key"}
      '';
    };

    services.searx = {
      enable = true;
      redisCreateLocally = true;
      environmentFile = config.sops.templates."searx-env".path;
      settings = {
        server = {
          bind_address = "127.0.0.1";
          port = 8888;
          secret_key = "$SEARX_SECRET_KEY";
          limiter = true;
          public_instance = false;
          image_proxy = true;
        };
        search = {
          safe_search = 1;
          autocomplete = "duckduckgo";
        };
      };
      limiterSettings = {
        real_ip = {
          x_for = 1;
          ipv4_prefix = 32;
          ipv6_prefix = 48;
        };
        botdetection = {
          ip_limit = {
            filter_link_local = true;
            link_token = true;
          };
        };
      };
    };

    # Avoid race: searx-init reads the sops-rendered env file.
    systemd.services.searx-init.after = [ "sops-nix.service" ];
  };
}
