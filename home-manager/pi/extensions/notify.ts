// Settle notification: dbus ping when the agent goes idle.
// Mirrors opencode-simple-notify. Best-effort: silently ignored headless.
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { execFile } from "node:child_process";

export default function (pi: ExtensionAPI) {
  pi.on("agent_settled", async (_event, ctx) => {
    const dir = ctx.cwd.split("/").slice(-2).join("/");
    execFile("notify-send", ["pi", `settled — ${dir}`], () => undefined);
  });
}
