// Stellar guard: destructive-command + secret-hygiene gate.
// Ports the repo secret-text ban (AGENTS.md) and envsitter-guard behavior
// into pi's tool_call lifecycle. Blocks with reasons, never silently.
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const DESTRUCTIVE_BASH: RegExp[] = [
  /\brm\s+[^|;]*-[a-z]*r[a-z]*f\s+(\/|~|\$HOME|\/\*)/,
  /\bmkfs(\.|$|\s)/,
  /\bdd\s+[^|;]*of=\/dev\//,
  />\s*\/dev\/sd[a-z]/,
  /:\(\)\s*\{\s*:\|:\s*&\s*\}\s*;/,
];

// Plaintext-secret paths: never written by an agent. SOPS YAML mutations go
// through the `sops` CLI; *.key material never touches the store.
const SECRET_WRITE: RegExp[] = [/\.env($|\.)/, /\.key$/, /\/run\/secrets\//, /secrets\.enc\.ya?ml$/];

// Secret values must never enter context (length/boolean checks only).
const SECRET_READ: RegExp[] = [/\/run\/secrets\//, /\.key$/];

export default function (pi: ExtensionAPI) {
  pi.on("tool_call", async (event) => {
    if (event.toolName === "bash") {
      const cmd = (event.input as { command?: string }).command ?? "";
      if (DESTRUCTIVE_BASH.some((re) => re.test(cmd))) {
        return {
          block: true,
          reason: "Blocked by stellar-guard: destructive command needs explicit user approval.",
          terminate: true,
        };
      }
    }
    if (event.toolName === "write" || event.toolName === "edit") {
      const p = (event.input as { path?: string }).path ?? "";
      if (SECRET_WRITE.some((re) => re.test(p))) {
        return {
          block: true,
          reason: "Blocked by stellar-guard: secrets live in sops/git-crypt, never plaintext files.",
        };
      }
    }
    if (event.toolName === "read") {
      const p = (event.input as { path?: string }).path ?? "";
      if (SECRET_READ.some((re) => re.test(p))) {
        return {
          block: true,
          reason: "Blocked by stellar-guard: secret values never enter context.",
        };
      }
    }
  });
}
