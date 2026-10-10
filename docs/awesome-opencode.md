# awesome-opencode — Ecosystem Map

> Curated reference from [awesome-opencode](https://github.com/awesome-opencode/awesome-opencode).
> Fetched: 2026-09-03 — ~227 entries across 6 categories.

---

## 1. Official (4)

| Name | URL | What |
|------|-----|------|
| opencode | https://github.com/anomalyco/opencode | base TUI+CLI agent |
| opencode-sdk-js | https://github.com/anomalyco/opencode-sdk-js | build plugins/UIs |
| opencode-sdk-go | https://github.com/anomalyco/opencode-sdk-go | Go SDK |
| opencode-sdk-python | https://github.com/anomalyco/opencode-sdk-python | Python SDK |

---

## 2. Plugins (136)

All installable via `opencode.json: "plugin": [...]`.

### A. Mega-harnesses / Orchestration — pick 1

| Name | URL | What |
|------|-----|------|
| Oh My Opencode | https://github.com/code-yeongyu/oh-my-opencode | background agents + LSP/AST/MCP + Claude-Code compat |
| **Oh My Opencode Slim** | https://github.com/alvinunreal/oh-my-opencode-slim | slim: Explorer/Oracle/Librarian/Designer, fewer tokens ⭐ |
| FlowDeck | https://github.com/DVNghiem/FlowDeck | 25 agents / 24 skills / 17 commands / SDD safety |
| hiai-opencode | https://github.com/HiAi-gg/hiai-opencode | 12-agent model + MCP/LSP |
| CrewBee | https://github.com/CrewBeeLab/CrewBee | reusable Agent Teams, single↔multi-agent |
| Workspace | https://github.com/kdcokenny/opencode-workspace | 16-component orchestration bundle |
| Ensemble | https://github.com/hueyexe/opencode-ensemble | parallel agents + peer messaging + worktrees |
| **Mission Control** | https://github.com/nigel-dev/opencode-mission-control | tmux worktrees + DAG plans + merge-train ⭐ |
| Swarm | https://github.com/zaxbysauce/opencode-swarm | architect→review→test→security gates |
| Swarm Plugin | https://github.com/joelhooks/opencode-swarm-plugin | lightweight swarm coordination |
| arise | https://github.com/bluelovers/opencode-arise | token-efficient Solo-Leveling orchestrator |
| Background Agents | https://github.com/kdcokenny/opencode-background-agents | async delegation + context persistence |
| Background | https://github.com/zenobi-us/opencode-background | background process mgmt |
| Pocket Universe | https://github.com/spoons-and-mirrors/pocket-universe | resilient async subagents |
| Subtask2 | https://github.com/spoons-and-mirrors/subtask2 | `/commands` → orchestration |
| Dynamic Workflows | https://github.com/Suraj1235/open-dynamic-workflows | daemon + adversarial verification |
| Open Conclave | https://github.com/martinzokov/open-conclave | multi-agent debate → consensus |
| Micode | https://github.com/vtemian/micode | brainstorm→plan→implement + worktrees |
| bmad-workflow | https://github.com/Alex-stack-cell/opencode-bmad-workflow | BMAD Agile: PM/arch/dev/QA |
| GoopSpec | https://github.com/hffmnnj/opencode-goopspec | 5-phase Plan/Research/Specify/Execute/Accept |
| ForLoop Planner | https://github.com/forloop-cc/forloop-opencode-plugin-planner | plan→build→test→deploy |
| Froggy | https://github.com/smartfrog/opencode-froggy | Claude-Code-style hooks + agents |

### B. Memory / Context / RAG

| Name | URL | What |
|------|-----|------|
| Agent Memory | https://github.com/joshuadavidthomas/opencode-agent-memory | Letta-style self-editable memory |
| **Harness Memory** | https://github.com/smc2315/harness-memory | auto-capture + 4-layer activation, ~73% tokens ⭐ |
| Honcho | https://github.com/plastic-labs/opencode-honcho | cloud/self-host long-term memory |
| Lemma | https://github.com/xenitV1/lemma | local JSONL, 20 MCP tools |
| **Magic Context** | https://github.com/cortexkit/opencode-magic-context | background compression + cross-session ⭐ |
| Opencode Mem | https://github.com/tickernelz/opencode-mem | vector-DB + web UI + auto-capture |
| oc-mnemoria | https://github.com/one-bit/oc-mnemoria | shared hive-mind (Rust, BM25+semantic) |
| Claude Memory | https://github.com/kuitos/opencode-claude-memory | Claude-Code-compatible paths |
| Simple Memory | https://github.com/cnicolov/opencode-plugin-simple-memory | git-committable memory |
| short-term-memory | https://github.com/andrejtonev/opencode-short-term-memory | periodic summarization |
| **OpenCodeRAG** | https://github.com/MrDoe/OpenCodeRAG | tree-sitter 19 langs, LanceDB, Ollama/OpenAI ⭐ |
| Dynamic Context Pruning | https://github.com/Tarquinen/opencode-dynamic-context-pruning | prune obsolete tool outputs |
| Context Analysis | https://github.com/IgorWarzocha/Opencode-Context-Analysis-Plugin | token usage analysis |
| Agent Skills (JDT) | https://github.com/joshuadavidthomas/opencode-agent-skills | dynamic skills loader |
| Manage Skills | https://github.com/Randroids-Dojo/ManageSkills | modal wizard install/remove/update |
| Openskills | https://github.com/numman-ali/openskills | alt skills manager |
| Worktree Memory Sync | https://github.com/Edison-A-N/opencode-worktree-memory-sync | copies memory to new worktrees |
| With Context MCP | https://github.com/boxpositron/with-context-mcp | project markdown notes MCP |
| kibi | https://github.com/Looted/kibi | branch-scoped repo knowledge |

### C. Auth / Providers / Models

| Name | URL | What |
|------|-----|------|
| Antigravity Auth | https://github.com/NoeFabris/opencode-antigravity-auth | free Gemini/Anthropic via Antigravity |
| Antigravity Multi-Auth | https://github.com/theblazehen/opencode-antigravity-multi-auth | multi-account rotation |
| Gemini Auth | https://github.com/jenslys/opencode-gemini-auth | Google-account Gemini plan |
| OpenAI Codex Auth | https://github.com/numman-ali/opencode-openai-codex-auth | ChatGPT Plus/Pro OAuth → Codex |
| OpenHax Codex | https://github.com/open-hax/codex | OAuth for Plus/Pro |
| Kilo Auth | https://github.com/JungHoonGhae/opencode-kilo-auth | Kilo Gateway |
| Omniroute Auth | https://github.com/Alph4d0g/opencode-omniroute-auth | Omniroute + auto model fetch |
| CCS Sync | https://github.com/JasonLandbridge/opencode-ccs-sync | Claude-Code-Switch → opencode |
| LiteLLM | https://github.com/yuseferi/opencode-litellm | auto-discovers LiteLLM proxy |
| Models Discovery | https://github.com/yuhp/opencode-models-discovery | discovers OpenAI-compat models |
| Provider Alias | https://github.com/baranwang/opencode-provider-alias | aliases + models.dev hydration |
| liter-llm | https://github.com/xberg-io/plugins | universal client for 143 providers |
| Adaptive Thinking | https://github.com/ian-pascoe/opencode-adaptive-thinking | agents switch reasoning-effort live |
| Optimal Temps | https://github.com/Lyapsus/opencode-optimal-model-temps | preferred sampling temps |
| Model Announcer | https://github.com/ramarivera/opencode-model-announcer | injects current model name |
| Morph Fast Apply | https://github.com/JRedeker/opencode-morph-fast-apply | 10.5k tok/s edits |

### D. Planning / Review / Quality

| Name | URL | What |
|------|-----|------|
| BRHP | https://github.com/ZanzyTHEbar/brhp | persistent planning + TUI sidebar |
| Plan Manager | https://github.com/yurihbm/opencode-plan-manager | minimalist kanban |
| Roadmap | https://github.com/IgorWarzocha/Opencode-Roadmap | strategic roadmap + multi-agent |
| open-plan-annotator | https://github.com/ndom91/open-plan-annotator | Google-Doc-style plan annotation |
| Plannotator | https://github.com/backnotprop/plannotator | visual plan review + Obsidian |
| opencode-review | https://github.com/sun-praise/opencode-review | idle auto-review + auto-fix |
| Workaholic | https://github.com/RoderickQiu/opencode-workaholic | blocks premature "done" |
| Semantic Anchors | https://github.com/JensGrote/opencode-semantic-anchors | BLOCK/WARN contracts |
| Ralph Wiggum | https://github.com/Th0rgal/opencode-ralph-wiggum | self-correcting iterative loops |
| Agent Identity | https://github.com/gotgenes/opencode-agent-identity | self-identity + attribution |
| OpenSpec plugin | https://github.com/Octane0411/opencode-plugin-openspec | architecture planning/spec |
| Ignore | https://github.com/lgladysz/opencode-ignore | pattern-based ignores |
| Safety Net | https://github.com/kenryu42/claude-code-safety-net | catches destructive git/fs |
| Envsitter Guard | https://github.com/boxpositron/envsitter-guard | blocks `.env*` reads/edits |
| Log Sanitizer | https://github.com/errhythm/opencode-log-sanitizer | redacts JWT/bcrypt/base64 |
| Snippets | https://github.com/JosXa/opencode-snippets | `#snippet` inline expansion |
| PR Signature | https://github.com/arttttt/opencode-pr-signature | AI model signature on PRs |
| GitHub Release | https://github.com/amestsantim/opencode-github-release | semver releases + notes |

### E. Tokens / Cost / Observability

| Name | URL | What |
|------|-----|------|
| **Token Tracker** | https://github.com/eserete/opencode-token-tracker | per-response toast, zero-config ⭐ |
| Token Monitor | https://github.com/Ainsley0917/opencode-token-monitor | budgets/trends/charts + export |
| Tokenscope | https://github.com/ramtinJ95/opencode-tokenscope | token/cost analysis |
| Quota | https://github.com/slkiser/opencode-quota | quota toasts + slash commands |
| mystatus | https://github.com/vbgate/opencode-mystatus | one-command quotas |
| Usage Monitor | https://github.com/Mark1708/opencode-usage-monitor | TUI sidebar quotas |
| Throughput | https://github.com/Howardzhangdqs/opencode-throughput | TTFT/TPS/latency/cost |
| Telemetry | https://github.com/agostinilabsrl/opencode-telemetry | SQLite cross-session + CLI |
| otel plugin | https://github.com/DEVtheOPS/opencode-plugin-otel | OTLP/gRPC → Datadog/Honeycomb/Grafana |
| System Prompt Logger | https://github.com/tlinhart/opencode-system-prompt-logger | logs system prompt pre-LLM |
| Sessions | https://github.com/malhashemi/opencode-sessions | session mgmt + collab |
| Handoff | https://github.com/joshuadavidthomas/opencode-handoff | focused handoff prompts |
| WakaTime | https://github.com/angristan/opencode-wakatime | WakaTime tracking |
| **opencode-snip** | https://github.com/VincentHardouin/opencode-snip | `snip` prefix cuts 60-90% CLI tokens ⭐ |

### F. UX / Notifications / Voice / Fun

| Name | URL | What |
|------|-----|------|
| Notify | https://github.com/kdcokenny/opencode-notify | native OS notifications |
| ~~Simple Notify~~ | https://github.com/Yusuzhan/opencode-simple-notify | near-zero-dep notifier; **removed 2026-10-10** (owner asked for no desktop notifications) |
| ntfy.sh | https://github.com/lannuttia/opencode-ntfy.sh | push via ntfy.sh |
| Slack Notifier | https://github.com/Wangmerlyn/vibe-coding-slack-notifier | Slack DMs |
| ul-event | https://gitee.com/ulthon/ul-opencode-event | SMTP/DingTalk/Feishu |
| Host Notify Bridge | https://github.com/Zaradacht/opencode-host-notify-bridge | devcontainer→host alerts |
| Autotitle | https://github.com/pawelma/opencode-autotitle | two-phase AI session titles |
| Smart Title | https://github.com/Tarquinen/opencode-smart-title | AI titles |
| TTS | https://github.com/StefanoChiodino/opencode-tts | speaks responses on idle |
| Smart Voice Notify | https://github.com/MasuRii/opencode-smart-voice-notify | ElevenLabs/Edge/SAPI voice |
| Agents Sidebar | https://github.com/Mark1708/opencode-agents-sidebar | browse agents in TUI |
| Agent Tmux | https://github.com/AnganSamadder/opencode-agent-tmux | auto tmux panes + cleanup |
| Canvas | https://github.com/mailshieldai/opencode-canvas | interactive canvases |
| Visualizer | https://github.com/psinetron/opencode-visualiser | 2D pixel office from logs |
| personality | https://github.com/joostvanwollingen/opencode-personality | configurable moods |
| quotes | https://github.com/aerovato/opencode-quotes-plugin | inspirational quotes |
| Warcraft | https://github.com/pantheon-org/opencode-warcraft-notifications | Warcraft sounds |
| bell example | https://gist.github.com/ahosker/267f375a65378bcb9a867fd9a195db1e | minimal terminal bell |
| ascii | https://github.com/d3vv3/opencode-ascii | Unicode→ASCII |
| UNMOJI | https://codeberg.org/bastiangx/opencode-unmoji | strips all emojis |
| update notifier | https://github.com/tim-hilde/opencode-update-notifier | update toasts |
| Synced | https://github.com/iHildy/opencode-synced | sync config across machines |
| Zellij Namer | https://github.com/24601/opencode-zellij-namer | syncs Zellij name |
| Subagent Reporter | https://github.com/raisbecka/opencode-subagent-output | pipes events to stdout |

### G. Dev-Env / Integrations / Tools

| Name | URL | What |
|------|-----|------|
| **Direnv** | https://github.com/simonwjackson/opencode-direnv | loads direnv (Nix flakes!) ⭐ |
| Devcontainers | https://github.com/athal7/opencode-devcontainers | multi-branch devcontainers |
| Worktree | https://github.com/kdcokenny/opencode-worktree | zero-friction worktrees |
| **Command Inject** | https://github.com/shihyuho/opencode-command-inject | auto-injects Makefile/npm/skills ⭐ |
| Hooks Plugin | https://github.com/romain325/opencode-hooks-plugin | Claude-Code hooks → opencode |
| Chromium Browser | https://github.com/DJOCKER-FACE/opencode-chromium-browser-plugin | Chrome/Edge automation |
| GPT Imagegen | https://github.com/yuji-hatakeyama/opencode-gpt-imagegen | gpt-image-2 via ChatGPT sub |
| Google AI Search | https://github.com/IgorWarzocha/Opencode-Google-AI-Search-Plugin | native Google AI Mode |
| Crawlberg | https://github.com/xberg-io/plugins | scrape/crawl URLs→JSON/MD |
| HTML→MD | https://github.com/xberg-io/plugins | lossless HTML→MD |
| Xberg | https://github.com/xberg-io/plugins | 97+ doc format extraction |
| Tree-sitter Pack | https://github.com/xberg-io/plugins | 300+ langs |
| Ejentum | https://github.com/ejentum/ejentum-mcp | reasoning/code/memory MCP |
| Xquik | https://github.com/Xquik-dev/x-twitter-scraper | X/Twitter MCP (20 tools) |
| Research Papers | https://github.com/saim-x/opencode-research-papers | arXiv + OpenAlex |
| Dodo Payments | https://github.com/dodopayments/dodo-agent-plugin | billing skills + 2 MCPs |
| TypeUI | https://www.typeui.sh/docs/guides/opencode | design skills/prompts |
| Pilot | https://github.com/athal7/opencode-pilot | daemon polling GitHub/Linear |
| OrgX | https://github.com/useorgx/orgx-opencode-plugin | OrgX Work Graph |
| **Beads Plugin** | https://github.com/joshuadavidthomas/opencode-beads | `/bd-*` for Beads tracker ⭐ |
| Shell Strategy | https://github.com/JRedeker/opencode-shell-strategy | non-TTY instructions ⭐ |
| toon-config | https://github.com/mmynsted/opencode-toon-config-plugin | TOON instead of MD |
| Plugin Template | https://github.com/zenobi-us/opencode-plugin-template | CI generator |

---

## 3. Themes (7) — `opencode.json: theme`

| Name | URL | What |
|------|-----|------|
| Ayu Dark | https://github.com/postrednik/opencode-ayu-theme | Ayu Dark + gold accent |
| Charcoal | https://github.com/VyomJain6904/charcoal-theme | pure grayscale #0d0d0d |
| **Lavi** | https://github.com/b0o/lavi/tree/main/contrib/opencode | soft purple + Nix/home-manager ⭐ |
| Moonlight | https://github.com/brunogabriel/opencode-moonlight-theme | cool moonlight |
| Light Themes (21) | https://github.com/fatihtoprakk/opencode-light-themes | largest light pack |
| Poimandres | https://github.com/ajaxdude/opencode-ai-poimandres-theme | Poimandres port |
| VS Code Themes | https://github.com/regen45t/opencode-vscode-themes | all built-in VSCode themes |

---

## 4. Agents (9) — `agent: {}` / `.opencode/agent/`

| Name | URL | What |
|------|-----|------|
| Agentic | https://github.com/Cluster444/agentic | modular structured-dev agents |
| Claude Subagents | https://github.com/VoltAgent/awesome-claude-code-subagents | production subagents reference |
| **deliberation** | https://github.com/antonbabenko/deliberation | 7 experts multi-model + consensus ⭐ |
| Gem Team | https://github.com/mubaidr/gem-team | self-learning spec-driven |
| **NERV** | https://github.com/juanmanueldaza/nerv | SDD scaffold + 9 subagents ⭐ |
| Opencode Agents | https://github.com/darrenhinde/opencode-agents | configs/prompts/plugins bundle |
| Python Expert | https://github.com/amrahman90/python-expert-agent | Python-specific agent pack |
| Redstone | https://github.com/BackGwa/Redstone | Minecraft plugin dev |
| server-manager | https://github.com/workdocyeye/server-manager | non-blocking dev servers |

---

## 5. Projects (64) — standalone, not `plugin[]`

### Session/TUI

| Name | URL | What |
|------|-----|------|
| Agent of Empires | https://github.com/njbrake/agent-of-empires | tmux+worktree+Docker TUI |
| Sidebar | https://github.com/arnavpisces/opencode-sidebar | tmux sidebar+search+sound |
| Session Manager | https://github.com/GNITOAHC/opencode-session | view/prune/orphans |
| Sessions | https://github.com/malhashemi/opencode-sessions | tracker |
| OC Manager | https://github.com/kcrommett/oc-manager | metadata TUI |
| OC Context | https://github.com/hungthai1401/occtx | context switcher |
| History Search | https://github.com/joeyism/opencode-history-search | keyword/regex/fuzzy |
| Chat Export | https://github.com/jjserenity/opencode-chat-export | MCP→MD+cost |

### GUI/Mobile/Remote

| Name | URL | What |
|------|-----|------|
| **OpenChamber** | https://github.com/btriapitsyn/openchamber | web+desktop+VSCode+worktrees ⭐ |
| OpenWork | https://github.com/different-ai/openwork | Cowork alt |
| Deck | https://github.com/cofy-x/deck | Docker+noVNC+IM |
| CodeWalk | https://github.com/verseles/codewalk | Flutter, STT |
| Mobile | https://github.com/dzianisv/opencode-mobile | F-Droid |
| P4OC | https://github.com/theblazehen/P4OC | Android+terminal |
| Web | https://github.com/kcrommett/opencode-web | browser |
| Telegram Bot | https://github.com/grinev/opencode-telegram-bot | phone tasks |
| Kimaki | https://github.com/remorses/kimaki/ | Discord |
| Open Dispatch | https://github.com/bobum/open-dispatch | Slack/Teams/Discord |
| RedCode | https://github.com/JiaHuiRed/RedCode | fork TUI+GUI+MCP |
| Vim | https://github.com/leohenon/opencode-vim | Vim-mode |
| Neovim | https://github.com/NickvanDyke/opencode.nvim | editor-aware |
| NextProb | https://github.com/NextProb/nextprob | Electron notebook |
| Octto | https://github.com/vtemian/octto | brainstorm UI |

### Proxies/Gateways

| Name | URL | What |
|------|-----|------|
| CLI Proxy API | https://github.com/router-for-me/CLIProxyAPI | multi-CLI compat |
| Codex Proxy | https://github.com/unluckyjori/Codex-Proxy-Server | Codex local |
| Gemini→API | https://github.com/gzzhongqi/geminicli2api | Gemini→OpenAI |
| Qwen Proxy | https://github.com/aptdnfapt/qwen-code-oai-proxy | Qwen→OpenAI |
| **Universal LLM Proxy** | https://github.com/Mirrowel/LLM-API-Key-Proxy | load-balance 75+ providers ⭐ |

### Memory/RAG/Knowledge

| Name | URL | What |
|------|-----|------|
| **Beads** | https://github.com/steveyegge/beads | task tracker + viewer ⭐ |
| supamem | https://github.com/dzmitrys-dev/supamem/ | Qdrant hybrid RRF MCP |
| SwarmVault | https://github.com/swarmclawai/swarmvault | MD wiki+graph+FTS |
| Hipocampo | https://github.com/carrasquelalex1/hipocampo | PG+pgvector+Gemini |
| Vestige | https://github.com/samvallad33/vestige | local MCP memory |
| kanban | https://github.com/qrafty-ai/opencode-kanban | terminal Kanban |
| **Vibe Kanban** | https://github.com/BloopAI/vibe-kanban | parallel AI Kanban ⭐ |

### Sandbox/Safety/Agent Infra

| Name | URL | What |
|------|-----|------|
| **brood-box** | https://github.com/stacklok/brood-box | microVM+egress ⭐ |
| bx | https://github.com/holtwick/bx-mac | macOS sandbox-exec |
| **jailoc** | https://github.com/seznam/jailoc | Docker Compose+DinD ⭐ |
| Cupcake | https://github.com/eqtylab/cupcake | OPA/Rego policy |
| A2A | https://github.com/Intelligent-Internet/opencode-a2a | A2A protocol |
| SwarmClaw | https://github.com/swarmclawai/swarmclaw | multi-agent runtime |
| Open Agent | https://github.com/Th0rgal/openagent | systemd-nspawn + Next.js |
| hcom | https://github.com/aannoo/hcom | cross-terminal msg |
| GolemBot | https://github.com/0xranx/golembot | unified CLI+IM |
| Cowork agent | https://github.com/MekaretEriker/opencode-agent-for-cowork | Claude→OpenCode router |
| AgentDeals | https://github.com/robhunter/agentdeals | free-tier finder |
| dotfiles | https://github.com/saqibameen/agent-dotfiles | one rules → 6 agents |
| harness | https://github.com/ar27111994/agent-harness | asset lifecycle CLI |
| Comfanion | https://github.com/Comfanion/workflow | analyst/PM/arch/dev + Jira |
| OpenSpec | https://github.com/Fission-AI/OpenSpec | spec mgmt |
| OCX | https://github.com/kdcokenny/ocx | ShadCN-model pkg mgr |
| handoff-p2p | https://github.com/Eldorado-ling/opencode-handoff-p2p | P2P via GitHub inbox |

### Cost/CI/Utils

| Name | URL | What |
|------|-----|------|
| agenttrace | https://github.com/luoyuctl/agenttrace | Bubble Tea cost/health |
| OpenTab | https://github.com/hamidi-dev/opentab | spend by month/project |
| Tokscale | https://github.com/junhoyeo/tokscale | multi-agent token CLI |
| Monitor Share | https://github.com/Shlomob/ocmonitor-share | usage monitor |
| Actions | https://github.com/Svtter/opencode-actions | CI: PR/arch/spec |
| eval-harness | https://github.com/nano-step/eval-harness | skill drift detector |
| Skills tracker | https://github.com/malhashemi/opencode-skills | skills tracker |
| DDEV | https://github.com/JUVOJustin/opencode-ddev | DDEV wrapper |
| Profile Router | https://github.com/leolaurindo/opencode-profile-router | per-path auth isolation |
| MCP Voice | https://github.com/shantur/mcp-voice-interface | browser voice |
| Handy | https://github.com/cjpais/Handy | OSS STT |
| Unship | https://github.com/mbenhard/unship | compare AI UI variants |

---

## 6. Resources (7) — configs & guides

| Name | URL | What |
|------|-----|------|
| **kickstart.opencode** | https://github.com/orionpax1997/kickstart.opencode | heavily-commented starter ⭐ |
| Config Starter | https://github.com/jjmartres/opencode | agents/commands/skills preconfigured |
| Coding Agent Orchestration | https://github.com/evermeer/CodingAgentOrchestration | multi-agent handbook |
| Akephalos | https://github.com/sunnja69/akephalos | portable context/memory via Git |
| RunAPI MCP | https://github.com/runapi-ai/mcp | models/pricing + media MCP |
| GoTTY | https://github.com/sorenisanerd/gotty | CLI→web app |
| Debug Log | https://github.com/awesome-opencode/awesome-opencode/discussions/19 | troubleshooting log dump |

---

## Customization Cheat-Sheet

| Config field | Relevant plugins/tools |
|---|---|
| `plugin` | All section 2 |
| `theme` | Section 3 |
| `agent`/`command` | FlowDeck/GoopSpec/BMAD/NERV/deliberation |
| `skill` | Agent Skills (JDT)/Manage Skills/Openskills |
| `mcp` | Ejentum/liter-llm/Crawlberg/Xberg/RunAPI/AgentDeals |
| `permission` | Envsitter/Cupcake/Safety Net/Anchors |
| `instructions` | Shell Strategy/kickstart/Akephalos/toon-config |
| `provider`/`model` | Section 2C + Universal Proxy/LiteLLM |

### Recommended stacks

**Minimal daily driver:** Oh My Opencode Slim + Direnv + Command Inject + Token Tracker + Notify + Worktree + Harness/Magic Context + kickstart.opencode as reference

**Safety-hardened:** Envsitter Guard + CC Safety Net + Semantic Anchors/Cupcake + Log Sanitizer

**Full SDD harness:** FlowDeck or Mission Control + NERV/OpenSpec + eval-harness + deliberation for review
