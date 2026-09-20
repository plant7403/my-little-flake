# rfad fix — failure-notify logger PATH + journal-upload ordering

Date: 2026-09-20 | Branch: dev | Bead: my-little-flake-rfad (stays in_progress — owner rebuild + reboot-time proof closes it)

## Changes

1. `hosts/stellar/configuration.nix` — added `util-linux` (provides
   `/run/current-system/sw/bin/logger`) to the `lib.makeBinPath` list of
   `systemd.services."failure-notification@"`. `failure-notify.sh` calls
   `logger -t "$LOG_TAG"` in `log()`, which was failing with logger not on PATH.
   Live proof: `/run/current-system/sw/bin/logger -> ...-util-linux-2.42.2-bin/bin/logger`.
2. `hosts/stellar/services/grafana-logs.nix` — added
   `systemd.services.systemd-journal-upload = { after = [ "victorialogs.service" ];
   wants = [ "victorialogs.service" ]; serviceConfig.RestartSec = "10s"; };`
   Unit name verified: nixpkgs `nixos/modules/services/databases/victorialogs.nix`
   declares `systemd.services.victorialogs` → `victorialogs.service` (no `victoria-logs` variant).

## Diff

```diff
diff --git a/hosts/stellar/configuration.nix b/hosts/stellar/configuration.nix
index 5ecf03b8..dcd0bed1 100644
--- a/hosts/stellar/configuration.nix
+++ b/hosts/stellar/configuration.nix
@@ -355,6 +355,7 @@
           libnotify # notify-send
           systemd # journalctl, systemctl, loginctl
           beads # bd
+          util-linux # logger (failure-notify.sh log())
         ]
       )}";
       DISPLAY = ":0";
diff --git a/hosts/stellar/services/grafana-logs.nix b/hosts/stellar/services/grafana-logs.nix
index 60f218b6..4af0f3f2 100644
--- a/hosts/stellar/services/grafana-logs.nix
+++ b/hosts/stellar/services/grafana-logs.nix
@@ -21,4 +21,13 @@
     enable = true;
     settings.Upload.URL = "http://localhost:9428/insert/journald";
   };
+
+  # rfad: systemd-journal-upload flaps at switch time when victorialogs is
+  # not up yet (exit 4 tripped the toplevel OnFailure). Order upload after
+  # the local victorialogs sink and back off restarts.
+  systemd.services.systemd-journal-upload = {
+    after = [ "victorialogs.service" ];
+    wants = [ "victorialogs.service" ];
+    serviceConfig.RestartSec = "10s";
+  };
 }
```

## Verify (all PASS)

- `nix-instantiate --parse hosts/stellar/configuration.nix` → PARSE_OK
- `nix-instantiate --parse hosts/stellar/services/grafana-logs.nix` → PARSE_OK
- `nixfmt --check hosts/stellar/configuration.nix` → OK (exit 0)
- `nixfmt --check hosts/stellar/services/grafana-logs.nix` → OK (exit 0)

No `nix flake check`, no rebuild, no service starts (host load ~33, switch unit stale-failed).
Out of scope untouched: secrets/, passless.nix, toplevel-overrides OnFailure block.
