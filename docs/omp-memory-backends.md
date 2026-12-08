# omp memory backends

omp (`19.0.1`) exposes five `memory.backend` values; exactly one is live at a
time. The choice decides whether the agent gets *conversational recall* (what
was said in past turns), *project knowledge* (decisions and task shape), or
*nothing* — and it decides whether anything leaves the host.

Live setting on this host: **`mnemopi`** (`~/.omp/agent/config.yml`,
`memory: backend: mnemopi`), confirmed with `omp config list`.

## Comparison

| backend | storage | what it keeps | retrieval | auto recall | auto retain | leaves host |
|---|---|---|---|---|---|---|
| `off` | — | nothing | — | — | — | no |
| `local` | Markdown files | rolling session summary + append-only raw log | none (summary pasted in) | summary injected each turn | rollout summariser | no |
| `hindsight` | remote HTTP service | vector memories, mental models | server-side semantic | yes (per turn) | yes (per N turns) | **yes** |
| `mnemopi` | local SQLite + embeddings | facts, episodes, graph triples, preferences | BM25 + vector + rerank | yes (per turn) | yes (every N turns) | no (embeddings local) |
| `sharpshooter` | Markdown decision files | friction-triggered project decisions | none (background consolidation) | background | friction-gated | no |

## Config evidence (verified 2026-12-08)

Effective values from `omp config list`:

```
memory.backend            = mnemopi        (off|local|hindsight|mnemopi|sharpshooter)

mnemopi.autoRecall        = true
mnemopi.autoRetain        = true
mnemopi.retainEveryNTurns = 4
mnemopi.recallLimit       = 8
mnemopi.recallContextTurns= 6
mnemopi.recallMaxQueryChars = 8000
mnemopi.recallRelevance   = off             (auto|on|off)
mnemopi.injectionTokenLimit = 12000
mnemopi.polyphonicRecall  = true
mnemopi.enhancedRecall    = true
mnemopi.proactiveLinking  = true
mnemopi.noEmbeddings      = false
mnemopi.embeddingVariant  = en             (en|multilingual)
mnemopi.scoping           = per-project-tagged
mnemopi.llmMode           = smol           (none|smol|remote)
mnemopi.dbPath            = (not set)      → ~/.omp/agent/memories/mnemopi/mnemopi.db

hindsight.apiUrl          = http://localhost:8888
hindsight.autoRecall      = false
hindsight.autoRetain      = false
hindsight.retainEveryNTurns = 3
hindsight.recallMaxTokens = 1024
hindsight.mentalModelsEnabled = true

sharpshooter.intervalMinutes = 5
sharpshooter.injectionTokenLimit = 15000

memories.enabled          = false          # separate legacy store, stays off
```

Observed footprint of the live mnemopi store
(`~/.omp/agent/memories/mnemopi/`, 2026-12-08):

```
mnemopi.db            7.3 MB, WAL +789 KB
facts                  870
memoria_facts          905   (extraction pipeline view)
episodic_memory         58
memory_embeddings      261
consolidated_facts      12
triples                 13
graph_edges           2166
banks/                per-project (e.g. Call_Me_Maybe-*, Main-*, email-digest-*)
mnemopi.db.bak-2026-12-05   5.5 MB  (manual purge backup, must be reaped by hand)
```

Schema confirms the hybrid design: FTS5 tables (`fts_facts`, `fts_episodes`,
`fts_working`), `memory_embeddings`, `consolidated_facts`, `conflicts`,
`memory_validations`, and a graph (`graph_edges`, `triples`, `memoria_kg`).

**Verified collision:** `hindsight.apiUrl` points at `http://localhost:8888`,
and port `8888` on this host is already SearXNG (the `searxng.endpoint` value,
returning SearXNG HTML). Hindsight is not running here; selecting that backend
with the current settings would send memory calls to the search engine. Any
future hindsight switch must first move `apiUrl` to a port nothing else owns.

## local

Writes three files, nothing else:

- `memory_summary.md` — rolling summary of recent session(s).
- `learned.md` — durable lessons the summariser kept.
- `raw_memories.md` — append-only dump of what it saw.

**Strengths:** zero dependencies, fully offline, human-readable, trivially
backed up and diffable.

**Weaknesses:** no index and no query — if the summary omits it, recall misses
it. Detail lost from `memory_summary.md` is unrecoverable except by reading
`raw_memories.md` yourself. Summary is injected whole every turn, so it competes
with task context.

**Use when:** you want a written trace and conservative context use, and do not
need semantic recall.

**Failure modes:** summary drift (old facts summarised away), unbounded growth
of `raw_memories.md`, prompt bloat on long sessions.

## hindsight

Thin client over a vector-memory HTTP service; the *server* does embedding,
storage, ranking and "mental models" (named, updatable topic summaries). On
this host both auto paths are off, so even selected it would be inert.

**Strengths:** best semantic recall if you already run the service; mental
models avoid re-deriving recurring topics; survives across machines if the
service is shared.

**Weaknesses:** second process to run and version-match; memory payload leaves
the host; failure is silent (timeouts degrade to no recall).

**Use when:** a Hindsight/vector-memory service is already operated and
network egress of memory text is acceptable.

**Failure modes:** service down or wrong `apiUrl` → empty recalls with only a
debug log (as here: `:8888` is SearXNG); `bankId`/scoping mistakes leak one
project's memory into another; timeouts (`recallTimeoutMs 30s`,
`reflectTimeoutMs 120s`) stall turns; stale mental models.

## mnemopi  — active

Local SQLite memory with embeddings and LLM fact extraction. Every
`retainEveryNTurns` turns it extracts facts/episodes, embeds them, and on each
turn retrieves top-scoring memories under `injectionTokenLimit`. Search is
hybrid (BM25 + vector + rerank) and scoped per project with tags, so exact
identifiers and fuzzy meaning both retrieve.

**Strengths:** richest *local* conversational memory; no network egress;
per-project isolation via banks; automatic recall and retain already tuned
(`recallLimit 8`, 12k-token cap, polyphonic + enhanced recall); separate
`recall`/`retain`/`reflect`/`memory_edit` tools for explicit use.

**Weaknesses:** two SQLite databases to keep healthy (`agent.db` plus
`mnemopi.db` with WAL); per-project banks accumulate and go stale; extraction
cost/latency every 4 turns even on `smol`; recall can flood context with raw
transcript-style entries; fact stores can drift apart (905 `memoria_facts` vs
870 `facts`); `embeddingVariant` change invalidates existing vectors.

**Use when:** you want the agent to remember decisions, preferences and prior
work across sessions without leaving the machine. This is the current choice.

**Failure modes:** recall noise crowding the prompt (fix retrieval, not
backend — `skill://mnemopi-recall-noise-diagnosis`); WAL/DB growth from purge
backups; competing legacy store if `memories.enabled` is turned on; silent
quality drop after embedding-variant or model changes; cold start on a fresh
bank.

## sharpshooter

Friction-gated project decision capture, not conversational memory. Watches for
friction (repeat correction, confusion, blocked work), writes a decision file
per topic, and consolidates in the background every
`intervalMinutes` (live `5`).

**Strengths:** produces reviewable, human-authored-style decision docs; stops
re-litigating settled choices; low context cost between consolidations.

**Weaknesses:** only fires on detected friction; not a turn history; output can
age into contradiction without review; if no friction is detected, nothing is
written at all.

**Use when:** the goal is *"why did we decide X"* on disk, not chat recall.

**Failure modes:** silent no-op when friction heuristics miss; stale or
conflicting decision files; consolidation only every 5 minutes, so fresh
decisions are unavailable immediately.

## Cross-cutting failure modes

| symptom | likely cause | check |
|---|---|---|
| agent re-asks settled things | backend off, or recall budget too small | `memory.backend`, `mnemopi.recallLimit` |
| recall full of junk | retrieval noise, or two stores writing | `mnemopi.recallRelevance`, `memories.enabled` |
| memory calls fail silently | remote service down / wrong port | `hindsight.apiUrl`, listener on that port |
| recall suddenly worse | embeddings changed, bank reset, DB corruption | `mnemopi.embeddingVariant`, db size, `.bak` files |
| disk creeping up | WAL + purge backups | `du -sh ~/.omp/agent/memories/mnemopi` |
| project A's memory in project B | scoping/bank mismatch | `mnemopi.scoping`, `banks/` |

Only one backend is live; other backends' auto flags are inert but can ambush
a switch. Keep them off (`hindsight.autoRecall/autoRetain: false`,
`memories.enabled: false`) so switching backends does not silently enable a
second store.

## Choosing

- Debugging prompt size, or want no memory → `off`.
- Plain written trace, offline, no search → `local`.
- Already run a vector-memory server, accept egress → `hindsight`.
- Best local conversational memory with automatic recall/retain → `mnemopi`.
  **Current.**
- Capture and consolidate project decisions, not chat → `sharpshooter`.

## Verify live state

```bash
omp config list | grep -E 'memory\.backend|mnemopi\.|hindsight\.|memories\.enabled|sharpshooter\.'
ss -ltnp | grep -E ':(8888|8000)'        # who owns the hindsight endpoint port
du -sh ~/.omp/agent/memories/mnemopi     # db + WAL + backups
```

`omp config list` reads the live agent config (`~/.omp/agent/config.yml`), so
compare it against the tree before claiming a value is deployed. Per-backend
pitfalls for mnemopi are covered by `skill://mnemopi-recall-noise-diagnosis`.

## pi-knowledge (not a memory.backend)

`pi-knowledge` is an omp plugin / source-RAG index, not a `memory.backend`.
It sits on a different axis and complements the live mnemopi backend:

| | memory.backend (mnemopi) | pi-knowledge |
|---|---|---|
| remembers | conversation turns, decisions, retained facts | source content (files, dirs, URLs, PDFs) |
| store | `~/.omp/agent/memories/mnemopi/mnemopi.db` | `~/.omp/knowledge/` (+ models `~/.pi/knowledge/models/`) |
| query | `recall` / auto-injected memories | `knowledge_search`, `knowledge_symbol_search`, `knowledge_doctor` |
| freshness | per-turn retain/recall | explicit/index refresh (timer or manual) |

**Use together:** mnemopi recalls what happened; pi-knowledge looks up what the
sources actually say. One does not replace the other.

### Live wiring (this flake, verified 2026-12-08)

- Plugin installed declaratively (`home-manager/omp-knowledge.nix`), package
  `pi-knowledge 0.13.0`.
- KBs: `my-little-flake` (`/home/inti/my-little-flake`, directory, hybrid
  embeddings `multilingual-e5-small`) plus three small xontrib URL KBs
  (`xontrib-awesome`, `xontrib-ecosystem`, `xontrib-gothub`). Treat counts as a
  snapshot; the repo KB may be mid-refresh (`status=indexing` is normal).
- Refresh: `omp-knowledge-refresh.timer` (user, every 15 min, idle CPU/IO;
  skips while `nixos-rebuild-agent.service` is active/activating) runs
  `home-manager/config/omp-knowledge-refresh.mjs` with
  `PI_KNOWLEDGE_DIR=~/.omp/knowledge` and
  `PI_KNOWLEDGE_MODEL_CACHE_DIR=~/.pi/knowledge/models`.
- Persistence: `~/.omp` and `~/.pi` are persisted whole
  (`home-manager/persist.nix`), so the KB DB, vectors and model cache survive
  reboot without a dedicated persist entry.
- The refresh script excludes archive/secret/build trees from the repo KB
  (`.Trash-1000`, `.omo-archive`, `.omo`, `.sops.yaml`, `secrets`,
  `home-manager/secrets`, `.direnv`, `result`) and persists `exclude_paths`
  onto the KB. Healthy ready non-repo KBs (URL snapshots) are left alone; only
  broken/stuck ones are repaired.

### Limits / risks

- **Disk/RAM pressure:** repo refresh re-embeds and can peak ~1.7G RAM + swap on
  this box; `~/.omp/knowledge` and `~/.pi/knowledge/models` consume real disk
  (models ~465M, KB store ~53M on 2026-12-08) on an nvme-crypt volume already at
  ~98% use. Do not add large KBs until space is reclaimed.
- **Nix structure quality:** pi-knowledge has no tree-sitter-nix grammar, so
  `.nix` is indexed as plain text (weaker symbol/AST chunking than TS/Py/Go).
- **Not authoritative:** index can be stale or mid-run; confirm against live
  files for edits. SOPS files are encrypted, but exclude secret trees anyway to
  avoid indexing metadata.
- **No auto-declared URL KBs:** URL KBs present in the DB are not recreated by
  the refresh script; only the repo KB is auto-added when missing.

### Verify

```bash
systemctl --user status omp-knowledge-refresh.timer omp-knowledge-refresh.service --no-pager
sqlite3 ~/.omp/knowledge/knowledge.db \
  "select name,source_type,status,chunk_count,file_count,embedding_model from knowledge_bases;"
sqlite3 ~/.omp/knowledge/knowledge.db \
  "select name,json_extract(source_options,'$.exclude_paths') from knowledge_bases;"
du -sh ~/.omp/knowledge ~/.pi/knowledge/models
```
