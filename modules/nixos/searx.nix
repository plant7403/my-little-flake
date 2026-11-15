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
    enable = lib.mkEnableOption "SearXNG localhost metasearch (keyless defaults + optional Brave/Exa API engines v2)";
  };

  config = lib.mkIf cfg.enable {
    # Secret lives in secrets/common.yaml as the pre-existing
    # `services.searx` entry (a 32-byte hex key, i.e. exactly the
    # `openssl rand -hex 32` this module wants). Referencing the existing
    # path avoids adding a new top-level `searx:` key — the reason this
    # module stayed gated from 2026-09-21 while nothing consumed it.
    # v2 API keys (optional — add when ready, then wire + flip engines below):
    #   searx:
    #     brave_api_key: <from api-dashboard.search.brave.com>
    #     exa_api_key: <from exa.ai dashboard>
    # Tavily is NOT a SearXNG engine (upstream PR #4221 closed unmerged) — skip it.
    sops.secrets."services/searx" = {
      sopsFile = ../../secrets/common.yaml;
      mode = "0440";
      owner = "searx";
      group = "searx";
    };
    # Once the API keys exist above, declare them the same way, e.g.:
    # sops.secrets."searx/brave_api_key" = {
    #   sopsFile = ../../secrets/common.yaml;
    #   mode = "0440";
    #   owner = "searx";
    #   group = "searx";
    # };

    # Env file for the searx module's envsubst ($VAR in settings -> /run/searx/settings.yml).
    # Store copy contains placeholders only, never the secret.
    sops.templates."searx-env" = {
      mode = "0400";
      owner = "searx";
      path = "/run/secrets/searx-env";
      content = ''
        SEARX_SECRET_KEY=${config.sops.placeholder."services/searx"}
      '';
      # v2: extend with these lines once the keys exist in common.yaml
      # (keep them commented — an uninterpolated $VAR would render empty):
      #   SEARX_BRAVE_API_KEY=<sops placeholder searx/brave_api_key>
      #   SEARX_EXA_API_KEY=<sops placeholder searx/exa_api_key>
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
          # Loopback-only, single-user instance with no reverse proxy in front.
          # The limiter's proxy path requires X-Forwarded-For/X-Real-IP and
          # answered every request with 429 ("X-Forwarded-For nor X-Real-IP
          # header is set!"); the limiter only protects public instances.
          limiter = false;
          public_instance = false;
          image_proxy = true;
        };
        search = {
          safe_search = 1;
          formats = [
            "html"
            "json"
          ];
          autocomplete = "duckduckgo";
        };
        # v2 API engines: SearXNG merges user entries by name over its defaults,
        # so these two stubs are purely additive. Both stay OFF (inactive = true)
        # until real keys are wired — empty api_key + inactive is ignored, so this
        # deploys safely keyless. After adding keys: uncomment the env lines above,
        # flip inactive to false.
        engines = [
          {
            name = "braveapi";
            engine = "braveapi";
            api_key = "$SEARX_BRAVE_API_KEY";
            results_per_page = 20;
            inactive = true;
          }
          {
            name = "exaapi";
            engine = "exaapi";
            shortcut = "exa";
            api_key = "$SEARX_EXA_API_KEY";
            results_per_page = 10;
            search_type = "auto"; # deep/deep-lite/deep-reasoning cost ~2x; research queries only
            content_mode = "highlights"; # token-efficient excerpts for agent consumption
            timeout = 5.0; # Exa auto p50 ~1.2s; default 3.0s is tight
            inactive = true;
          }
        ];
      };
      # No `limiterSettings`: the limiter is off above, and its `real_ip`
      # section is deprecated upstream (renamed to botdetection.trusted_proxies)
      # and only meaningful behind a proxy this host does not run.
    };

    # Persist SearXNG + its local redis across reboots (impermanence wipes /var/lib).
    environment.persistence."/persist".directories = [
      "/var/lib/searx"
      "/var/lib/redis"
    ];

    # Avoid race: searx-init reads the sops-rendered env file. The real unit is
    # sops-install-secrets.service (there is no `sops-nix.service` on this host,
    # so the previous ordering target was inert).
    systemd.services.searx-init.after = [ "sops-install-secrets.service" ];
  };
}
