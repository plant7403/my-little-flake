// Fast session switching: ctrl+1..ctrl+9 jumps to nth most-recent session.
// Managed in my-little-flake: home-manager/opencode/session-number-switch.js
// Wired via xdg.configFile + programs.opencode.tui.plugin in home-manager/opencode.nix.
// NOTE: ctrl+number needs a terminal with kitty keyboard protocol (ghostty/kitty/wezterm)
// to distinguish ctrl+1 from plain 1. If it doesn't fire, enable kitty-protocol in terminal.

const SESSION_LIMIT = 50;
const FETCH_TIMEOUT_MS = 5000;

function asRecord(value) {
  return value && typeof value === "object" ? value : undefined;
}

function numberValue(value) {
  return typeof value === "number" ? value : undefined;
}

function sessionArray(value) {
  if (Array.isArray(value)) return value;
  const result = asRecord(value);
  if (!result || result.error) return undefined;
  if (Array.isArray(result.data)) return result.data;
  const data = asRecord(result.data);
  if (Array.isArray(data?.sessions)) return data.sessions;
  if (Array.isArray(data?.items)) return data.items;
  return undefined;
}

function withTimeout(promise, timeoutMs) {
  let timer;
  const timeout = new Promise((resolve) => {
    timer = setTimeout(() => resolve(undefined), timeoutMs);
  });
  promise.then(
    () => timer && clearTimeout(timer),
    () => timer && clearTimeout(timer),
  );
  return Promise.race([promise, timeout]);
}

async function fetchRecentSessions(api) {
  let result;
  try {
    result = await withTimeout(api.client.session.list({ roots: true, limit: SESSION_LIMIT }), FETCH_TIMEOUT_MS);
  } catch {
    return [];
  }
  const data = sessionArray(result);
  if (!data) return [];
  return data
    .map((value) => {
      const s = asRecord(value);
      if (!s || typeof s.id !== "string") return undefined;
      const parentID = s.parentID ?? s.parentId;
      if (typeof parentID === "string" && parentID.trim()) return undefined;
      const time = asRecord(s.time);
      const created = numberValue(time?.created) ?? numberValue(s.created) ?? 0;
      const updated = numberValue(time?.updated) ?? numberValue(s.updated) ?? created;
      return { id: s.id, updated, created };
    })
    .filter(Boolean)
    .sort((a, b) => b.updated - a.updated || b.created - a.created);
}

async function switchToIndex(api, index) {
  const sessions = await fetchRecentSessions(api);
  const target = sessions[index];
  if (!target) {
    api.ui.toast({ message: `No session at slot ${index + 1}`, variant: "warning", duration: 2000 });
    return;
  }
  const current = api.route.current;
  const currentID = current?.name === "session" ? current.params?.sessionID : undefined;
  if (currentID === target.id) return;
  try {
    api.route.navigate("session", { sessionID: target.id });
  } catch {
    api.ui.toast({ message: "Failed to switch session", variant: "error", duration: 2500 });
  }
}

export default {
  id: "session-number-switch",
  tui: async (api) => {
    const indices = [0, 1, 2, 3, 4, 5, 6, 7, 8];
    const commands = indices.map((i) => ({
      name: `session.switch.${i + 1}`,
      desc: `Switch to recent session ${i + 1} (ctrl+${i + 1})`,
      run() {
        void switchToIndex(api, i);
      },
    }));
    const bindings = indices.map((i) => ({
      key: `ctrl+${i + 1}`,
      cmd: `session.switch.${i + 1}`,
    }));
    const offCommands = api.keymap.registerLayer({ commands });
    const offBindings = api.keymap.registerLayer({ bindings });
    api.lifecycle.onDispose(() => {
      try {
        offBindings?.();
      } catch {}
      try {
        offCommands?.();
      } catch {}
    });
  },
};
