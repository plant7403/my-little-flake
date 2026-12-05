# Sherpr setup guide (upstream reference)

Vendored copy of <https://github.com/thejiajun/sherpr/blob/main/docs/setup.md>
(retrieved 2026-11-15). Upstream app repo: <https://codeberg.org/alevui/sherpr>.
Companion docs live next to it upstream: `threat-model.md`, `troubleshooting.md`,
`release.md`, and `tool/pairing/README.md`.

---

# Setup guide

From a fresh install to a live fleet dashboard. Estimated time: a few minutes, most of it
on the workstation side.

Companion docs: [threat-model.md](threat-model.md) (what the security model does and does
not cover) · [troubleshooting.md](troubleshooting.md) (when something in here fails).

## What you need

- **On your phone**: Sherpr (Android; iOS is planned).
- **On the workstation / server** ("the host"):
  - [Herdr](https://github.com/ogulcancelik/herdr) running, with its Unix socket
    (e.g. `/run/user/1000/herdr.sock`),
  - an SSH server you can reach from the phone, with public-key auth enabled,
  - a stdio↔socket bridge helper — `socat` (recommended), or `nc` with Unix-socket
    support (details below).

There is no cloud, no account, and no third-party relay: the app talks straight to your
machine over SSH.

## 1. Install the app

**F-Droid is the intended primary distribution channel, but the app (v0.2.7) is not yet
published there.** Until it is, either build from source (see the
[README](../README.md#building-from-source)) or download a signed release APK from the
[Releases page](https://codeberg.org/alevui/sherpr/releases) and install it in place. Each
release ships an APK plus its SHA-256; see [release.md](release.md) for how to verify the
signature before installing.

## 2. Prepare the host

### Herdr and its socket

Herdr must be running for the user you will SSH in as. Find the socket path — you will need
it when pairing:

```sh
# typical locations
ls /run/user/$(id -u)/herdr.sock
```

The socket is local and unauthenticated by design; it never needs to be (and never should
be) exposed to the network. The app reaches it through SSH only.

### SSH server

A standard `sshd` is all you need. The app authenticates with an ed25519 key it generates
on-device during pairing — password auth is never used. Make sure public-key auth is
enabled (it is by default on virtually every distro).

### Bridge helper

Over the SSH session the app runs a small one-shot command that pipes stdio to Herdr's
Unix socket. On first connect it probes the host (`command -v herdr socat nc`) and picks
the first available helper, in this order:

1. `socat` — `socat -t0 - UNIX-CONNECT:<path>` (the recommended, battle-tested option),
2. `nc -U <path>` — needs a netcat with Unix-socket support (OpenBSD netcat has it,
   GNU netcat does not),
3. `herdr` CLI — `herdr stdio --socket <path>` (last resort: this subcommand does not
   exist in herdr 0.7.1; it is kept in case a future release grows one).

If none is present, install `socat`:

```sh
# Debian/Ubuntu
sudo apt install socat
# Arch
sudo pacman -S socat
# Fedora
sudo dnf install socat
```

## 3. Pair the phone with the host

### With the pairing helper (recommended)

On the host, run the `herdr-mobile-pair` helper from this repo — see
[`tool/pairing/README.md`](../tool/pairing/README.md) for installation and usage. It
prints a QR code / pairing payload with the connection details and installs the app's
public key into `~/.ssh/authorized_keys` for you.

In the app: **Hosts ▸ +** and point the camera at the QR code. Scanning is fully FLOSS —
frames from the standard camera plugin decoded by a pure-Dart port of ZXing, **not** the
usual Google ML Kit plugin — so it works identically in the F-Droid build. The camera
permission is requested the first time the scanner opens; declining it is fine (the
scanner explains and steps aside rather than erroring).

No camera, permission declined, or the terminal QR won't focus? **Paste the pairing
code** the helper prints into the paste box instead — a QR code is just its text
payload, and both paths are identical from there.

### Manual entry (fallback)

Tap **‹ enter manually ›** and fill in the same fields the pairing code carries:

| Field | Meaning | Example |
|---|---|---|
| label | display name (optional, defaults to host) | `workbox` |
| host | hostname or IP | `192.0.2.4` |
| port | SSH port | `22` |
| user | SSH username | `you` |
| socket path | Herdr's Unix socket on the host | `~/.config/herdr/herdr.sock` |

The socket path comes **pre-filled with Herdr's default location**
(`~/.config/herdr/herdr.sock`) — the leading `~/` is resolved **on the host** at connect
time, so the default works as-is for most setups. Only change it if
`herdr status server` on the host reports a different path (e.g.
`/run/user/1000/herdr.sock`).

### Install the app's key

Pairing generates a **fresh ed25519 keypair on the phone**. The private half goes
straight into the platform keystore and never leaves the device; the success screen
shows the **public** half. If the pairing helper did not already install it, append it
on the host yourself:

```sh
echo 'ssh-ed25519 AAAA… herdr-mobile' >> ~/.ssh/authorized_keys
```

Each paired host gets its own key. Removing a host deletes its key; re-pairing generates
a new one.

## 4. First connect and host-key pinning (TOFU)

The app connects automatically once a host is paired (and on every launch after that).
On the **first successful connection** it records the host's SSH key — this is
**trust-on-first-use (TOFU)** pinning:

- The pinned key is visible in **Hosts ▸ (your host) ▸ host-key**, so you can compare it
  against `ssh-keyscan` output or `/etc/ssh/ssh_host_*_key.pub` on the host if you want
  to verify the first connection out-of-band.
- On **every later connection** the presented key must match the pin. A mismatch is
  treated as a possible machine-in-the-middle: the connection is refused, a loud
  security warning is shown, and there is deliberately **no "connect anyway" button**.
- If you legitimately reinstalled the host and its SSH key really changed, remove the
  host in the app and pair it again (see
  [troubleshooting](troubleshooting.md#host-identity-changed-hostverificationfailed)).

## 5. Notifications

The app raises a notification when an agent goes **blocked** or **done**. All of it is
built on-device from the live SSH event stream — there is **no push provider, no
companion app, no cloud** anywhere in this path (see the
[threat model](threat-model.md#notifications-nothing-leaves-the-device)).

- **While the app is in the foreground with a live connection**, notifications work out
  of the box: the app watches Herdr's event stream directly and raises **local
  notifications**. Tapping one deep-links straight to the pane's terminal, reconnecting
  first if the session dropped.
- On Android 13+ the app asks for the notification permission the first time a
  connection goes live. If you declined, re-enable it in
  Android Settings ▸ Apps ▸ Sherpr ▸ Notifications.
- **Backgrounded app — the background watch (opt-in).** Enable
  **Settings ▸ Notifications ▸ Keep watching in background** and, whenever you
  background the app with a live session, an Android **foreground service** holds the
  app process — and with it the SSH session and the alert pipeline — alive behind a
  persistent, silent notification ("watching *host*"). Blocked/done alerts keep
  arriving from live data exactly as in the foreground. The trade-off is stated right
  in the settings UI: a persistent notification plus some battery — which is why it is
  **off by default**.
- The watch is **bounded**: if the connection drops in the background and cannot be
  re-established within a few minutes, the app stops retrying (no battery burn all
  night against a downed host) and the persistent notification flips to
  "disconnected — open Sherpr to reconnect". Foregrounding the app re-dials
  automatically.
- For the watch to survive long, exclude the app from battery optimization (Android
  Settings ▸ Apps ▸ Sherpr ▸ Battery ▸ Unrestricted). The settings section shows your
  current standing and deep-links to that screen — the app never auto-prompts.

## 6. Voice dictation (optional)

Voice is **off until you configure it**, in **Settings ▸ Voice** (the section lives
inline on the Settings screen). Dictated text is always **inserted into the input field
for review — never sent automatically**.

### On-device (private, offline)

1. Settings ▸ Voice ▸ Engine ▸ **On-device**.
2. Pick a model and tap **get**. Models are downloaded on first use from a pinned
   Hugging Face URL and verified against a pinned SHA-256 checksum — they are never
   bundled in the APK:

   | Model | Size | Notes |
   |---|---|---|
   | `tiny` / `tiny.en` | ~74 MB | fastest, lowest accuracy — good first download |
   | `base` / `base.en` | ~141 MB | recommended default |
   | `small` / `small.en` | ~465 MB | best accuracy that is still phone-viable |

   `.en` variants are English-only and slightly more accurate at the same size.
3. Audio is processed entirely on the phone. Nothing leaves the device.

The mic permission is requested the first time you tap the 🎙 button.

### Remote Whisper server (optional)

If your phone struggles with on-device inference, or you already host a transcription
server, point the app at it: Settings ▸ Voice ▸ Engine ▸ **Remote server**, then
**Remote server…**:

- **Base URL** — **HTTPS is enforced**. This is a plain HTTPS call, independent of the
  Herdr SSH connection and possibly a different machine entirely; reach the server
  however it resolves for you — typically over a VPN such as **WireGuard**, or a public
  HTTPS endpoint.
- **Protocol** — OpenAI-compatible `POST /v1/audio/transcriptions` (the default; works
  with Speaches/faster-whisper-server, LocalAI, whisper.cpp server in OpenAI mode, …) or
  whisper.cpp's native `/inference`.
- **Bearer token** — optional; stored in the platform keystore, never in the settings
  database.
- **Certificate pin** — for self-signed certs on a LAN, pin the certificate's SHA-256.
- **Test** — round-trips a short clip and shows the latency before you commit.
- **Fallback → on-device** — if the server is unreachable and a local model is
  installed, dictation falls back to the on-device engine instead of failing.

Privacy trade-off (also stated in-app): in remote mode your audio **is** sent — to *your*
server only, never a third party. See the
[threat model](threat-model.md#remote-whisper-data-path) for the full data path.

## 7. Multiple hosts

You can pair and connect to **several Herdr hosts at once** — a work VPS and a home
workstation, say. Pair each one the usual way (§3); they all appear under **Hosts**, and
each has its own key, its own host-key pin, and its own **"connect on launch"** toggle
(**Hosts ▸ a host**) so you decide which ones dial in automatically at startup.

- **The top-bar `herdr ▸ host` switcher focuses one host at a time.** Focusing a host
  doesn't disconnect the others — they stay **live in the background**. The fleet
  dashboard and the navigator drawer show the *focused* host's workspace/agent tree;
  switch hosts from the top bar to bring another one to the front. If the focused host
  drops, the app auto-refocuses to another live host.
- **The Attention tab is fleet-wide.** Blocked and done agents from *every* connected
  host are merged into one urgency-sorted list, and the nav-bar badge is a **combined
  count** across all hosts — so something needing you on a background host still surfaces.
- **The background watch stays scoped to the focused host only** (§5) — that is the
  lowest-battery choice; other hosts are not kept alive while the app is backgrounded.

With a single host paired, everything looks and behaves exactly as if multi-host didn't
exist.

## 8. Creating workspaces and sessions

The fleet **`+`** button opens a menu for creating work on the focused host:

- **New workspace** — a short form with a **name** and a **folder** (working directory).
  Leave a field empty for Herdr's default; the folder takes an absolute path, and a
  leading `~/` **expands on the host**. The new workspace opens where you asked, with the
  name you chose.
- **New session** — opens a **workspace picker**: choose any open workspace to start a
  new session (tab) in it, or pick **＋ new workspace…** to create a workspace (same form
  as above) and start the session there. The new session shows up in the fleet
  immediately.

**Not yet done (honest gaps):** creating an individual **pane** inside a tab
("split pane") and **starting an agent** from the phone are visible menu entries but are
still **TODO stubs** — they pop a "not implemented yet" notice. Start those from the
Herdr host directly for now; they'll open in the app as soon as they exist.

## 9. Appearance, terminal, and app lock (optional)

A few more knobs live under **Settings**:

- **Settings ▸ Appearance** — pick a theme family: **Black Glass** (the default
  black-glass + neon look), **Catppuccin Mocha**, or **Tokyo Night**.
- **Settings ▸ Terminal** — the terminal's **scrollback** line-cap (how much history it
  keeps).
- **Settings ▸ Security ▸ App lock** — an optional **biometric / device-credential** gate
  over the app UI, on launch and on return after a timeout you choose (immediately /
  1 min / 5 min). It gates the *UI*, not the SSH keys, and the live session keeps running
  behind it — see the [threat model](threat-model.md#app-lock-settings--security) for
  exactly what it does and does not protect.
