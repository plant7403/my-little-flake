import { homedir } from "node:os";
import { join } from "node:path";

const REPO = join(homedir(), "my-little-flake");
const NAME = "my-little-flake";
const EXCLUDE = [".Trash-1000", ".omo-archive", ".omo"]; // identical to the existing KB's stored exclude_paths
const dist = join(homedir(), ".omp/plugins/node_modules/pi-knowledge/dist/src");
const { KnowledgeEngine } = await import(join(dist, "engine.js"));
const { getDefaultKnowledgeDir } = await import(join(dist, "storage/sqlite.js"));
const log = (m) => console.log(`omp-knowledge-refresh: ${m}`);
const engine = new KnowledgeEngine();
let code = 0;
try {
  await engine.initialize(getDefaultKnowledgeDir()); // service sets PI_KNOWLEDGE_DIR=~/.omp/knowledge
  const kb = engine.list().find((k) => k.name === NAME);
  if (!kb) {
    log(`"${NAME}" missing; adding ${REPO}`);
    const { chunkCount } = await engine.add(REPO, NAME, log, undefined, { exclude_paths: EXCLUDE });
    log(`added ${chunkCount} chunks`);
  } else {
    const d = engine.diagnose().find((x) => x.kb_name === NAME);
    if (d.status === "indexing" && !d.stuck_indexing) log("another process is indexing; skipping");
    else if (d.status === "ready" && d.stale_files.length === 0) log("no stale files; skipping");
    else {
      log(`updating (status=${d.status}, stale=${d.stale_files.length}, stuck=${d.stuck_indexing})`);
      const r = await engine.update(NAME, log);
      log(`updated: ${JSON.stringify(r)}`);
    }
  }
} catch (e) {
  console.error(`omp-knowledge-refresh: ${e?.stack ?? e}`);
  code = 1;
} finally {
  await engine.dispose({ disposeModels: true });
}
process.exit(code);
