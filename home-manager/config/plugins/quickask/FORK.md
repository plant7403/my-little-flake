# QuickAsk — local fork (`inti/quickask`)

Vendored from `noctalia-dev/community-plugins/quickask` v0.3.0 (MIT, see
`LICENSE`). The only code change is in `lib/config.luau`: it accepts plain
HTTP for loopback hosts (`127.0.0.1`, `localhost`, `[::1]`), because the
OpenAI-compatible endpoint is the local `opencode-ip-rotator` proxy at
`http://127.0.0.1:8000`. Non-loopback endpoints still require HTTPS, exactly
as upstream enforces.

## Live configuration

Settings live in `home-manager/config/settings.toml`:

```toml
[plugin_settings."inti/quickask"]
endpoint = "http://127.0.0.1:8000/v1/chat/completions"
follow_up = true
model = "longcat-2.5-free"
provider = "openai-compatible"
```

The proxy does not authenticate requests, but QuickAsk always reads a bearer
token before sending. A dummy value is stored in the keyring under the exact
attributes the plugin uses:

```sh
secret-tool store --label='QuickAsk local proxy' \
  application quickask provider openai-compatible \
  endpoint http://127.0.0.1:8000/v1/chat/completions
```

The endpoint attribute must match the setting byte-for-byte, so changing the
URL requires a new keyring entry.

## Updating from upstream

1. Copy the new `plugin.toml`, `panel.luau`, `lib/`, `translations/`, and
   `LICENSE` over this directory.
2. Re-apply the loopback-HTTP change in `lib/config.luau` (search for
   `Local fork`).
3. Run `noctalia plugins lint home-manager/config/plugins/quickask`.
4. Compile-check with
   `luau-compile --null panel.luau lib/api.luau lib/credentials.luau lib/config.luau`.
5. Reload the shell and send one test question.
