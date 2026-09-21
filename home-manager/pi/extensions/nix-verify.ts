// nix_verify tool: the repo's fast verification ladder as a pi tool.
// `nix-instantiate --parse` + `nixfmt --check` on each touched .nix file.
// Full `nix flake check` stays pre-rebuild only (12-15 min, owner gate).
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";
import { execFileSync } from "node:child_process";

function run(cmd: string, args: string[]): string {
  try {
    return execFileSync(cmd, args, { encoding: "utf-8", timeout: 120000 }).trim();
  } catch (err: unknown) {
    const e = err as { stdout?: unknown; stderr?: unknown; message?: string };
    const out = `${e.stdout ?? ""}${e.stderr ?? ""}`.trim();
    throw new Error(out || e.message || `${cmd} failed`);
  }
}

export default function (pi: ExtensionAPI) {
  pi.registerTool({
    name: "nix_verify",
    label: "Nix Verify",
    description:
      "Fast verification for touched .nix files: nix-instantiate --parse plus nixfmt --check. Run on every touched file before reporting Nix work done.",
    parameters: Type.Object({
      paths: Type.Array(Type.String(), { description: "Absolute paths to .nix files" }),
    }),
    async execute(_id, params, _signal, onUpdate) {
      onUpdate?.({ content: [{ type: "text", text: "Verifying Nix files..." }] });
      const lines: string[] = [];
      for (const p of params.paths) {
        run("nix-instantiate", ["--parse", p]);
        lines.push(`parse OK: ${p}`);
        try {
          run("nixfmt", ["--check", p]);
          lines.push(`fmt OK: ${p}`);
        } catch (e: unknown) {
          lines.push(`fmt FAIL: ${p}\n${(e as Error).message}`);
        }
      }
      return { content: [{ type: "text", text: lines.join("\n") }] };
    },
  });
}
