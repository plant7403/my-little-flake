import { homedir } from "node:os";
import { join } from "node:path";

const REPO = join(homedir(), "my-little-flake");
const NAME = "my-little-flake";
// Keep the KB's existing excludes and also exclude encrypted-secret trees and
// local build/shell artifacts if they appear. Paths are repo-relative.
const EXCLUDE = [
  ".Trash-1000",
  ".omo-archive",
  ".omo",
  ".sops.yaml",
  "secrets",
  "home-manager/secrets",
  ".direnv",
  "result",
];
const dist = join(homedir(), ".omp/plugins/node_modules/pi-knowledge/dist/src");
const { KnowledgeEngine } = await import(join(dist, "engine.js"));
const { getDefaultKnowledgeDir, updateKBSourceOptions } = await import(join(dist, "storage/sqlite.js"));

const log = (m) => console.log(`omp-knowledge-refresh: ${m}`);

const mergeExclude = (sourceOptionsRaw) => {
  let opts = {};
  try { opts = sourceOptionsRaw ? JSON.parse(sourceOptionsRaw) : {}; } catch {}
  const prev = Array.isArray(opts.exclude_paths) ? opts.exclude_paths.filter((x) => typeof x === "string") : [];
  const next = [...new Set([...prev, ...EXCLUDE])];
  const changed = next.length !== prev.length || next.some((x, i) => x !== prev[i]);
  return { opts: { ...opts, exclude_paths: next }, changed };
};

const engine = new KnowledgeEngine();
let code = 0;
try {
  await engine.initialize(getDefaultKnowledgeDir()); // service sets PI_KNOWLEDGE_DIR=~/.omp/knowledge

  let repo = engine.list().find((k) => k.name === NAME);
  if (!repo) {
    log(`"${NAME}" missing; adding ${REPO}`);
    const { chunkCount } = await engine.add(REPO, NAME, log, undefined, { exclude_paths: EXCLUDE });
    log(`added ${chunkCount} chunks`);
    repo = engine.list().find((k) => k.name === NAME);
  } else {
    // Persist exclude hygiene for future manual updates; only before an update run.
    const merged = mergeExclude(repo.source_options);
    if (merged.changed) {
      updateKBSourceOptions(engine.db, repo.id, JSON.stringify(merged.opts));
      log(`updated ${NAME} exclude_paths (${merged.opts.exclude_paths.join(", ")})`);
    }
  }

  const diagnostics = engine.diagnose();
  for (const kb of engine.list()) {
    const d = diagnostics.find((x) => x.kb_name === kb.name);
    if (!d) continue;

    if (kb.name === NAME) {
      if (d.status === "indexing" && !d.stuck_indexing) {
        log(`${NAME}: another process is indexing; skipping`);
      } else if (d.status === "ready" && d.stale_files.length === 0) {
        log(`${NAME}: no stale files; skipping`);
      } else {
        log(`${NAME}: updating (status=${d.status}, stale=${d.stale_files.length}, stuck=${d.stuck_indexing})`);
        const r = await engine.update(NAME, log);
        log(`${NAME}: updated ${JSON.stringify(r)}`);
      }
      continue;
    }

    // Non-repo KBs (e.g. URL snapshots) are not auto-added here. Only repair
    // broken/stuck states; do not refetch healthy URL snapshots on every timer.
    const broken = d.status !== "ready" || d.stuck_indexing;
    if (!broken) {
      log(`${kb.name}: ${kb.source_type} KB ready; leaving as snapshot`);
      continue;
    }
    if (d.status === "indexing" && !d.stuck_indexing) {
      log(`${kb.name}: indexing in progress; skipping`);
      continue;
    }
    log(`${kb.name}: repairing (status=${d.status}, stuck=${d.stuck_indexing})`);
    const r = await engine.update(kb.name, log);
    log(`${kb.name}: updated ${JSON.stringify(r)}`);
  }
} catch (e) {
  console.error(`omp-knowledge-refresh: ${e?.stack ?? e}`);
  code = 1;
} finally {
  await engine.dispose({ disposeModels: true });
}
process.exit(code);
