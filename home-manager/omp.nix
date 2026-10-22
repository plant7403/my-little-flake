# omp (oh-my-pi, can1357 fork of pi) declarative wiring.
#
# Upstream flake provides programs.omp (homeManagerModules.default):
#   programs.omp.settings -> ~/.omp/agent/config.yml (writable copy, not symlink)
# Custom providers live in ~/.omp/agent/models.yml (NOT covered by the module),
# so models.yml ships as a home.file here — same split as pi.nix (settings.json
# managed, auth.json user state).
#
# Provider is local-proxy only (7 ids: dropped space-bunny-free, added
# minimax-m3.1-flash-free, see the "Drop 2026-10-22" note in the
# local-proxy block below): contextWindow per id measured from the local
# opencode registry (GET 127.0.0.1:3000/provider, limit.context) --
# neither /v1/models nor the upstream registry carries lengths. Default
# role is local-proxy/minimax-m3.1-flash-free (space-bunny-free went
# structurally unroutable 2026-10-22, see modelRoles.default below). See
# the local-proxy block for the matrix and bd my-little-flake-6goz.
{
  pkgs,
  inputs,
  config,
  ...
}:
{
  imports = [ inputs.omp.homeManagerModules.default ];

  # Shared Claude credential: the auth-broker owns the OAuth refresh token
  # (sole writer) and the auth-gateway fronts it to every agent on the
  # host. See home-manager/omp-auth-gateway.nix for the design and the
  # measured wire behaviour; the "claude-gw" provider in the models.yml
  # block below is the omp-side wiring.
  programs.ompAuthGateway.enable = true;

  programs.omp = {
    enable = true;
    settings = {
      # Every role the harness actually references. Before this, only
      # `default` was declared: scout/sonic (`@smol`), reviewer (`@slow`),
      # task.md (`@task`), cycleOrder [smol default slow], and the
      # --smol/--slow/--plan flags all fell back to default silently --
      # meaning scouting runs burned the 1M primary instead of a fast
      # flash model. Assignments below are all served ids (see matrix).
      modelRoles = {
        # Was "my-opencode/big-pickle" -- a local opencode instance on :8080 that
        # nothing binds (curl 000 in ~10ms, no listener). Repointed to
        # local-proxy/space-bunny-free (2026-10-16), then THAT id itself went
        # structurally unroutable -- proxy /health (2026-10-22) lists it under
        # models_unroutable: "served only by rotator-vm, not by 'opencode';
        # 'opencode' is the only provider this proxy can route a session
        # through". That is not a rate limit, so it never 429s and
        # retry.fallbackChains (429-only, see below) never fires -- a
        # primary-role call routed to it just hangs: measured `omp -p
        # --no-session "..."` timing out exit 124 after 120s, proxy log
        # "Session stream failed for 'space-bunny-free': session backend
        # refused the request (HTTP 500)". First repointed to
        # nemotron-3.5-super-vl-free, then re-repointed the same day to
        # minimax-m3.1-flash-free: nemotron itself 403'd live minutes into
        # this incident and already carries slow/advisor (below), so
        # stacking default/task/vision onto it too would trade one single
        # point of failure for another. minimax-m3.1-flash-free is GET
        # 127.0.0.1:3000/provider-confirmed: contextWindow 1000000,
        # reasoning true, image input true -- a genuinely distinct 1M-class
        # id. See the local-proxy block for the measured matrix and bd
        # my-little-flake-6goz.
        default = "local-proxy/minimax-m3.1-flash-free";
        # Fast path: scout + sonic agents, Ctrl+P cycle, --smol. Flash tier,
        # smallest window (200k) -- fits short scouting turns, never the
        # model you want holding a 500k session.
        smol = "local-proxy/mimo-v2.6-flash-free";
        # Depth path: reviewer agent, Ctrl+P cycle, --slow. 1M window holds
        # the whole diff under review. :high keeps review depth while the
        # session default drops to medium (see defaultThinkingLevel).
        slow = "local-proxy/nemotron-3.5-super-vl-free:high";
        # Architecture: --plan / --plan-yolo. CRITICAL DECISION ROLE -> Claude
        # through the local auth-gateway (broker owns the credential; no second
        # OAuth session involved). Planning is the one place where a wrong call
        # is expensive and the free tier's reasoning is the weakest link, so it
        # gets the good model. 1M window on both sides, so promoting it does
        # NOT shrink plan-mode sessions.
        #
        # Deliberately the ONLY routine role promoted to Claude: plan fires
        # per planning session, not per turn, which is what keeps total Claude
        # usage inside the Pro/Max limits. Do NOT promote `advisor` here -- it
        # is a second call EVERY turn and would burn the limit fastest.
        # If opus-level depth is ever wanted, swap to
        # claude-gw/anthropic/claude-opus-4-8:high (separate weekly cap).
        plan = "claude-gw/anthropic/claude-sonnet-5:high";
        # General worker (bundled `task` agent is `model: "@task"`, spawns *,
        # so EVERY delegated worker resolves through this): same class as
        # default, deliberately -- a worker that can't hold the session
        # context it was spawned from is a silent downgrade. Repointed off
        # the dead space-bunny-free id to minimax-m3.1-flash-free with
        # default (2026-10-22, see default's comment above for why not
        # nemotron).
        task = "local-proxy/minimax-m3.1-flash-free";
        # `omp commit`: diff summarization, low-context by construction.
        commit = "local-proxy/mimo-v2.6-flash-free:low";
        # Vision analysis (`read screenshot.png?q=...`): needs image input,
        # which every local-proxy model declares -- so this is a context
        # choice, not a capability one. 1M like default. Repointed off the
        # dead space-bunny-free id to minimax-m3.1-flash-free with
        # default/task (2026-10-22); registry-confirmed image:true.
        vision = "local-proxy/minimax-m3.1-flash-free";
        # Background titles/autolearn: cheapest flash id. `memory` resolves
        # through `@tiny` when unset; both pinned explicit so the Roles view
        # shows the full set instead of half-inherited aliases.
        tiny = "local-proxy/mimo-v2.6-flash-free";
        memory = "local-proxy/mimo-v2.6-flash-free";
        # Passive per-turn reviewer (--advisor / advisor.enabled=true below):
        # a second model call every turn. Review-shaped, hence spark:high.
        advisor = "local-proxy/nemotron-3.5-super-vl-free:high";
      };
      # Pin the Ctrl+P order (matches the built-in default): fast -> main ->
      # deep. Declared so an upstream default change can't silently reorder
      # the cycle onto a 200k model mid-session.
      cycleOrder = [
        "smol"
        "default"
        "slow"
      ];
      # Per-role 429 failover (retry.modelFallback=true, maxRetries=10).
      #
      # POLICY (owner 2026-10-22): local-proxy FIRST, Claude LAST. The proxy
      # tier is free/unlimited, so every chain exhausts it before spending a
      # single Claude token; Claude is the terminal entry in EVERY chain and
      # the only paid tier here. Chains stay inside the role's window class --
      # a 1M session failing over to a 200k model is a silent truncation,
      # worse than the 429 -- so:
      #   1M class    -> ... -> claude-gw/anthropic/claude-sonnet-5     (1M)
      #   flash class -> ... -> claude-gw/anthropic/claude-haiku-4-5    (200K)
      # claude-gw (not bare `anthropic`) is deliberate: it routes through the
      # auth-gateway, so the broker stays the sole credential owner and no
      # second OAuth session is involved.
      retry.fallbackChains = {
        default = [
          "local-proxy/longcat-2.5-preview-free"
          "local-proxy/nemotron-3.5-super-vl-free"
          "claude-gw/anthropic/claude-sonnet-5"
        ];
        task = [
          "local-proxy/longcat-2.5-preview-free"
          "local-proxy/nemotron-3.5-super-vl-free"
          "claude-gw/anthropic/claude-sonnet-5"
        ];
        slow = [
          "local-proxy/longcat-2.5-preview-free"
          "local-proxy/nemotron-3.5-super-vl-free"
          "claude-gw/anthropic/claude-sonnet-5"
        ];
        # plan's PRIMARY is already Claude, so the chain is the inverse: get
        # off the paid tier first, and only reach a Claude model again at the
        # very end -- via opus, whose weekly cap is tracked SEPARATELY from
        # sonnet's, so a sonnet cap trip does not dead-end the role.
        plan = [
          "local-proxy/longcat-2.5-preview-free"
          "local-proxy/nemotron-3.5-super-vl-free"
          "claude-gw/anthropic/claude-opus-4-8:high"
        ];
        vision = [
          "local-proxy/nemotron-3.5-super-vl-free"
          "local-proxy/longcat-2.5-preview-free"
          "claude-gw/anthropic/claude-sonnet-5"
        ];
        smol = [
          "local-proxy/deepseek-v4.1-flash-free"
          "local-proxy/nemotron-3.5-lightning-free"
          "claude-gw/anthropic/claude-haiku-4-5"
        ];
        commit = [
          "local-proxy/deepseek-v4.1-flash-free"
          "local-proxy/nemotron-3.5-lightning-free"
          "claude-gw/anthropic/claude-haiku-4-5"
        ];
        tiny = [
          "local-proxy/deepseek-v4.1-flash-free"
          "local-proxy/nemotron-3.5-lightning-free"
          "claude-gw/anthropic/claude-haiku-4-5"
        ];
        memory = [
          "local-proxy/deepseek-v4.1-flash-free"
          "local-proxy/nemotron-3.5-lightning-free"
          "claude-gw/anthropic/claude-haiku-4-5"
        ];
        # Per-turn role: stays on the free tier by design (see the plan-role
        # comment). Claude only if the whole proxy tier is rate-limited.
        advisor = [
          "local-proxy/longcat-2.5-preview-free"
          "claude-gw/anthropic/claude-sonnet-5"
        ];
      };
      # Full-power: "high" every turn (built-in default). Owner override
      # 2026-10-04: stop economizing, maximum reasoning depth session-wide;
      # slow/plan/commit carry explicit :high/:high/:low suffixes regardless.
      defaultThinkingLevel = "high";
      # Cost observability: per-turn tokens + wall time in the status line.
      display.showTokenUsage = true;
      display.showTurnTime = true;
      # Subagent model resolution: which subagent runs on which model, and the
      # badge proving it. Frontmatter already pins scout/sonic (@smol),
      # reviewer (@slow), task (@task); agentModelOverrides covers what
      # frontmatter does NOT: security-reviewer ships with NO model (inherits
      # default = the free 1M primary).
      #
      # security-reviewer gets the TOP Claude model on purpose (owner policy
      # 2026-10-22: "crucial decisions -> Claude, but not much"). It is the
      # ideal Claude consumer: invoked deliberately, rare, and the cost of a
      # missed finding is far higher than the token bill. opus-4-8 also has
      # its own weekly cap bucket, so this does not eat the sonnet budget the
      # `plan` role uses. Everything else stays on the free tier.
      # showResolvedModelBadge makes the resolved id visible per spawn, same
      # observability rationale as showTokenUsage above.
      # (maxConcurrency=32, maxRecursionDepth=2, batch=true kept: batch=true
      # is already the MC-DAG-shaped fan-out -- one call, { context,
      # tasks[] }, one subagent per item -- and 32-way matches the no-cap
      # lane convention.)
      task.agentModelOverrides = {
        security-reviewer = "claude-gw/anthropic/claude-opus-4-8:high";
      };
      task.showResolvedModelBadge = true;
      # Full-power delegation (owner override 2026-10-04, tokens no object):
      #   enableLsp: subagents get the lsp tool (definitions/references/
      #     diagnostics/rename) instead of grepping blind.
      #   enableEffort: expose per-spawn effort override on the task tool.
      #   eager=always: push delegable work to subagents at every opportunity
      #     (accepted by live omp -- throwaway-profile verified).
      #   prewalk: bundled `task` workers plan+start on their resolved model,
      #     then hand off to @smol at first edit (strong plans, cheap types).
      task.enableLsp = true;
      task.enableEffort = true;
      task.eager = "always";
      task.prewalk = true;
      # Plan persistence: plan.mode itself is native (enabled by default);
      # autosave=false by default means approved plans evaporate with the
      # session. true + this dir lands them in .omp/plans/ -- omp's own
      # continuity dir (moved here 2026-10-11 from the .omo/plans target the
      # opencode plugin used: .omo/ is opencode-plugin state omp does not
      # read). Cwd-relative resolves per project. defaultOnStartup stays
      # false: plan mode on demand, not forced. Integrator migrates any
      # existing .omo/plans/ files into .omp/plans/ on cutover.
      plan.autosave = true;
      plan.autosaveDir = ".omp/plans";
      # Rewind: checkpoint/rewind tools off by default. Cheap (no per-turn
      # cost, tools only) and the only native answer to "that turn went
      # sideways, take it back". Enabled.
      checkpoint.enabled = true;
      # Full-power session pipeline (owner override 2026-10-04):
      #   prewalk: strong model plans, commits todos, starts implementation,
      #     hands off to @smol at first edit. task.prewalk arms the bundled
      #     generic worker the same way (see task block).
      #   advisor: second model reviews every turn (role carries :high).
      #   compaction.experimentalContextManagement: persistent notes +
      #     searchable raw history across windows (midTurn/async/dropUseless
      #     already on by default, kept).
      #   lsp: diagnostics on edit + format on write, servers eager
      #     (lazy=false starts at session boot, not first use).
      #   approvalMode=yolo pinned explicit: all tiers auto-approved
      #     (built-in default, stated so the posture is visible).
      prewalk.enabled = true;
      advisor.enabled = true;
      # Advisor full-power: syncBacklog=1 (tightest catch-up -- pause main up
      # to 30s rather than let advice go stale; enum is off/1/3/5),
      # maxNotesPerUpdate 4->8 (accepts 1-32). immuneTurns stays 3: lowering
      # it multiplies interruptions, which is nagging, not power.
      advisor.syncBacklog = "1";
      advisor.maxNotesPerUpdate = 8;
      compaction.experimentalContextManagement = true;
      # Compaction full-power: enabled + methodOrder pinned explicit
      # (remote -> snapcompact -> handoff -> shake -> soft: model call first,
      # mechanical elision last -- already the default order, stated so a
      # default change can't silently reorder it). idleEnabled=true with a
      # 400k threshold (not the 200k default: on 1M windows 200k compacts
      # early); handoff docs persist to disk; 40k recent tokens kept verbatim
      # (not 20k). Thresholds stay auto (-1): they resolve from the measured
      # registry windows, which is exactly right. midTurn/async/dropUseless/
      # autoContinue/supersedeReads pinned explicit (all default-true).
      compaction.enabled = true;
      compaction.methodOrder = [
        "remote"
        "snapcompact"
        "handoff"
        "shake"
        "soft"
      ];
      compaction.idleEnabled = true;
      compaction.idleThresholdTokens = 400000;
      compaction.handoffSaveToDisk = true;
      compaction.keepRecentTokens = 40000;
      compaction.midTurnEnabled = true;
      compaction.dropUseless = true;
      compaction.asyncEnabled = true;
      compaction.autoContinue = true;
      compaction.supersedeReads = true;
      lsp.diagnosticsOnEdit = true;
      lsp.formatOnWrite = true;
      lsp.lazy = false;
      tools.approvalMode = "yolo";
      # Agent-side tracking: todo.* + goal.* defaults are already the beads
      # replacement (todo.enabled, todo.reminders, goal.enabled,
      # goal.continuationModes=[interactive] all true out of the box) -- no
      # pins needed. Session todos + reminders replace beads todos;
      # memories.enabled=true below (rollout summarizer alongside mnemopi).
      # Repo-level bd issues (AGENTS.md
      # mandate) are NOT migrated here -- separate owner decision.
      # Worktree base: where task-isolation copies, `github pr_checkout`, and
      # `omp worktree` checkouts live (MC worktree replacement). Unset =
      # ~/.omp/wt; pinned to the existing lane dir so agent trees land where
      # the repo already looks for them. Absolute (relative ignored).
      # OMP_WORKTREE_DIR env still overrides.
      worktree.base = "/home/inti/my-little-flake-worktrees";
      # Skills: no bridge key. omp scans ~/.agents/skills natively
      # (skills.enableAgentsUser defaults true, verified in the 18.2.7
      # binary), and every skill now deploys there via home-manager/skills.nix
      # (cutover 2026-10-11). The old skills.customDirectories bridge to
      # ~/.config/opencode/skills is gone with the opencode skill deploys.
      # enableSkillCommands=true (default) registers each as /skill:name.
      # Command bridge: repo ships opencode commands to
      # ~/.config/opencode/command/ (singular); omp reads
      # ~/.config/opencode/commands/ (plural). Dropped
      # commands.enableOpencodeUser on this cutover (2026-10-11): measured
      # no-op today -- repo ships the singular dir, omp reads the plural one,
      # omp's own binary default is false, and opencode is no longer the
      # daily driver. Project .opencode/commands/ still loads by default.
      # Browser: the playwright-MCP replacement on the omp side. browser.*
      # is the scripted-Chromium prelude (Puppeteer), enabled by default;
      # cdpUrl attaches it to the existing chromium-cdp listener on :9222
      # instead of launching a browser (same endpoint the opencode playwright
      # MCP uses). No new infrastructure.
      browser.cdpUrl = "http://127.0.0.1:9222";
      # Tool surface, on-purpose enables (all verified present in 18.2.7):
      #   github: gh 2.97.0 on PATH; op-based repo/issue/PR/diff/push dispatch
      #     replaces MC/gh-imperative flows. Off by default, enabled.
      #   ast_grep: structural search for codemods; text grep stays for bytes.
      #     Off by default, enabled (ast_edit already on).
      #   find: natural-language file search, judged by the judge role
      #     (falls back to default). On-demand tool call only, no per-turn
      #     cost; the local answer before reaching for librarian. Off by
      #     default, enabled.
      # Deliberately NOT enabled: eval.* already on (default); fetch,
      # web_search, exa already on (default -- exa needs EXA_API_KEY in the
      # omp process env, same key the opencode :3000 serve gets from
      # web.environmentFile); lsp on+lazy (default -- nix server mapping
      # unverified, harmless); ttsr on (default).
      github.enabled = true;
      astGrep.enabled = true;
      find.enabled = true;
      # Memory subsystem: FULL native stack (owner override 2026-10-04 --
      # tokens no object, most advanced setup; supersedes the backend=off pin).
      # backend=mnemopi: SQLite + embeddings, autoRecall/autoRetain on
      # (defaults), enhancedRecall (tiered query cache) + polyphonicRecall
      # (4-voice RRF fusion) + proactiveLinking (episodic-graph ingest at
      # store time). llmMode stays smol (default): memory-side synthesis runs
      # on the flash tier, which is tiering, not economizing. hindsight NOT
      # selected: needs a server on localhost:8888 that isn't running (would
      # be inert). Lemma MCP + bd stay as the cross-session complement, not
      # the replacement.
      memory.backend = "mnemopi";
      mnemopi.enhancedRecall = true;
      mnemopi.polyphonicRecall = true;
      mnemopi.proactiveLinking = true;
      # Full-power recall/retain shape (owner override 2026-10-04, tokens no
      # object): per-project-tagged = project-local writes plus global recall
      # visibility (widest). recallLimit 8->16, injection 5k->10k, retain
      # every 2nd turn (not 4th), 5 context turns in the recall query.
      # autoRecall/autoRetain pinned explicit (defaults true, stated so the
      # pipeline is visible). debug=true: backend-failure logging, no model
      # cost. llmMode stays smol (flash-tier synthesis = tiering).
      # embeddingVariant stays en (bge-base 768d): multilingual-e5-large
      # (1024d) rebuilds all stored embeddings on flip -- switch only if
      # non-English recall proves weak.
      mnemopi.scoping = "per-project-tagged";
      mnemopi.recallLimit = 16;
      mnemopi.injectionTokenLimit = 10000;
      mnemopi.retainEveryNTurns = 2;
      mnemopi.recallContextTurns = 5;
      mnemopi.autoRecall = true;
      mnemopi.autoRetain = true;
      mnemopi.debug = true;
      # Rollout summarizer alongside mnemopi: per-session pipeline whose
      # summaries inject at startup (complements, not duplicates, the
      # SQLite/graph store above). Full-power: injection 5k->10k shared cap,
      # 16 concurrent extractions (not 8), 128 rollouts per startup (not 64).
      # Time bounds untouched (30d age, 12h idle) -- recency, not economy.
      memories.enabled = true;
      memories.summaryInjectionTokenLimit = 10000;
      memories.stage1Concurrency = 16;
      memories.maxRolloutsPerStartup = 128;
      # Learn at every stop: capture turn + manage_skill/learn tools, plus
      # one private auto-continue capture turn (extra tokens, on purpose).
      # Native lessons land as managed skills.
      autolearn.enabled = true;
      autolearn.autoContinue = true;
      # Task fleet full-power (owner override 2026-10-04): batch/maxConcurrency
      # 32/maxRecursionDepth 2/maxEffort max pinned explicit (all defaults,
      # stated so the fan-out shape is visible). maxRuntimeMs=0 pinned:
      # no wall-clock kill on subagents (hangs surface via the loop guards,
      # not a timer). softRequestBudget 200->400: longer leash before the
      # wrap-up steering notice. agentIdleTtl 7min->15min: warm agents stay
      # resident longer (RAM cost, on purpose). agentPrewalk/agentAdvisor
      # untouched: global prewalk.enabled + advisor.enabled already cover
      # every worker; per-agent overrides add nothing. isolation stays OFF:
      # it is a workflow mode (worktree-per-subagent + auto-merge), not a
      # power knob -- separate owner decision.
      task.batch = true;
      task.maxConcurrency = 32;
      task.maxRecursionDepth = 2;
      task.maxEffort = "max";
      task.maxRuntimeMs = 0;
      task.softRequestBudget = 400;
      task.agentIdleTtlMs = 900000;
      # Todos full-power: eager=always (default leaves it to the model;
      # always pushes a list after the first message -- enum
      # default/preferred/always), remindersMax 3->5.
      todo.eager = "always";
      todo.remindersMax = 5;
      # Tools full-power: speculativeExecution runs discard-safe local reads
      # ahead of dispatch (pure latency win), 4 in flight (not 2).
      # maxTimeout=0 pinned: no tool timeout (hangs surface, not killed).
      # outputMaxColumns 768->2048: less ellipsis-truncation on wide lines
      # (1M windows absorb it). approvalMode=yolo already pinned above.
      tools.speculativeExecution.enabled = true;
      tools.speculativeExecution.maxInFlight = 4;
      tools.maxTimeout = 0;
      tools.outputMaxColumns = 2048;
      # Read inline: full results in the transcript instead of summary rows.
      read.toolResultPreview = true;
      # Display: cacheMissMarker shows prompt-cache misses per turn (the
      # observability companion to showTokenUsage/showTurnTime above).
      display.cacheMissMarker = true;
      # Context full-power: promotion tries a larger-context model on
      # overflow before compacting (no-op at 1M today -- no larger model
      # configured -- but free when one appears); branchSummary captures
      # abandoned /tree branch context; includeWorkspaceTree renders the
      # tree in the system prompt (waived cost: busts prompt caching when
      # files change -- owner override says don't economize).
      contextPromotion.enabled = true;
      branchSummary.enabled = true;
      includeWorkspaceTree = true;
      # Safety full-power: security native scan planning + security://
      # namespace on; secrets redaction on (obfuscates configured secrets,
      # redacts credential-shaped tokens before they reach providers).
      # vault stays OFF: needs the Obsidian CLI, which isn't installed --
      # enabling it yields a broken vault://, not more power.
      security.enabled = true;
      secrets.enabled = true;
      # lsp pinned explicit (default true, stated): the tool the
      # task.enableLsp hands to subagents.
      lsp.enabled = true;
      # Nix-managed binary (home-manager path): the upstream update check is
      # network + noise per startup, never actionable here.
      startup.checkUpdate = false;
      # Allowlist for the model PICKER (`getAvailableModels()` in the omp
      # bundle filters this list; explicit `--model` bypasses it). Before
      # 2026-10-22 this held local-proxy only, so the claude-gw provider
      # added by eed6e3f0 existed in models.yml but was INVISIBLE in
      # /model and Ctrl+P cycling -- and so was omp's direct `anthropic`
      # provider. A model outside this list answers "No model available
      # matching enabledModels (...) with usable credentials."
      #
      # claude-gw/*  = broker+gateway path (shared subscription, broker is
      #                the sole refresh writer). Preferred for Claude.
      # anthropic/*  = omp's DIRECT provider. It authenticates from the
      #                OAuth credential in ~/.omp/agent/agent.db, which is a
      #                SEPARATE login session for the same account -- NOT the
      #                broker's vault -- so new sessions should prefer
      #                claude-gw/*. Listed because the owner wants the direct
      #                path selectable and it is currently working.
      enabledModels = [
        "local-proxy/*"
        "claude-gw/*"
        "anthropic/*"
      ];
      startup.quiet = true;
    };
  };

  # Custom provider (see header). The proxy takes no auth, hence the dummy
  # key below rather than the unset MY_API_KEY (apiKey is
  # env-var-name-or-literal, resolved at request time).
  #
  # my-opencode was removed 2026-10-04. It pointed at the same stellar-local
  # ip-rotator proxy as local-proxy, with 5 ids duplicating local-proxy's --
  # 4 of them with DIVERGENT contextWindow values (sparks 1048576 here vs
  # 262144 there, mimo-v2.5 200000 vs 262144). Omp fuzzy-matches unqualified
  # names across providers, so the window governing a session depended on
  # resolution order: overstuff risk one way, premature compaction the other,
  # both silent. One provider, one value per id. Its 401-on-anthropic-route
  # history (bd my-little-flake-65er, my-little-flake-erh5) is moot: the
  # provider is gone, and local-proxy always used the openai route.
  home.file.".omp/agent/models.yml".text = ''
        providers:
          # claude-gw: Claude (Pro/Max subscription) via the local omp
          # auth-gateway. One login, shared by every agent on the host.
          #
          # WHY A GATEWAY AND NOT A SHARED ~/.claude CREDENTIALS FILE: the
          # Claude OAuth refresh token is SINGLE USE, so N agents each
          # refreshing it invalidate one another and force repeated browser
          # re-logins (anthropics/claude-code#24317). The auth-broker owns
          # the refresh token and is its only writer; the auth-gateway
          # resolves the credential per request. See
          # home-manager/omp-auth-gateway.nix for the full design and the
          # measured wire behaviour.
          #
          # apiKey via omp's own "!command" secret syntax (upstream:
          # "Provider apiKey values ... may start with ! to read a secret
          # from command stdout"): the gateway bearer is read at REQUEST
          # time from the 0600 token file, so it never enters the Nix
          # store (which is world-readable) and never lands in a file
          # another user can read. The command runs asynchronously with a
          # 10s timeout and its stdout is trimmed.
          #
          # The bearer must be an Authorization header, not x-api-key:
          # the gateway accepts ONLY `Authorization: Bearer` (an
          # x-api-key-only request gets 401 {"error":"unauthorized"}).
          # omp's anthropic-messages transport already sends
          # `Authorization: Bearer <apiKey>` -- measured against a local
          # mock server, which also showed NO x-api-key header -- so this
          # provider needs no extra header plumbing.
          #
          # models: DISCOVERED from the gateway's /v1/models (25 Anthropic
          # ids measured with a healthy credential) rather than hardcoded.
          # The gateway rebuilds its catalog every 15 minutes and
          # rescans credentials every 10 seconds, so Anthropic's roster
          # drifts; a hardcoded list here would be stale within hours --
          # exactly the failure mode the local-proxy list below
          # documents. Discovery also means a missing credential shows up
          # as an empty catalog rather than a stale list of dead ids.
          #
          # Use the QUALIFIED id form: claude-gw/anthropic/claude-opus-4-8.
          # A bare id also resolves, but a bare id that the gateway
          # cannot map to a credential answers "No credential available
          # for provider anthropic" -- a confusing error for a
          # perfectly healthy setup.
          claude-gw:
            baseUrl: "http://${config.programs.ompAuthGateway.gatewayBind}"
            api: anthropic-messages
            apiKey: "!cat $HOME/${config.programs.ompAuthGateway.tokenFile}"
            discovery:
              type: openai-models-list
            # Pinned ONLY the ids that retry.fallbackChains / modelRoles /
            # task.agentModelOverrides reference. Discovery above still
            # supplies the full roster; these exist for one reason: omp
            # validates fallback chains at start-up against the registry's
            # STATIC models, before discovered/cached models are merged, and
            # only defers while a provider is "idle". claude-gw is already
            # "cached" by then, so without these every chain entry warned
            # "references unknown model" (measured 2026-10-22 in an isolated
            # PI_CODING_AGENT_DIR: 10 warnings without, 0 with). Context and
            # output limits are the gateway's own /v1/models values. When a
            # pinned id is retired upstream, the chain entry is dead anyway --
            # update both together.
            models:
              - id: anthropic/claude-sonnet-5
                name: Claude Sonnet 5
                reasoning: true
                input: [text, image]
                contextWindow: 1000000
                maxTokens: 128000
              - id: anthropic/claude-haiku-4-5
                name: Claude Haiku 4.5
                reasoning: true
                input: [text, image]
                contextWindow: 200000
                maxTokens: 64000
              - id: anthropic/claude-opus-4-8
                name: Claude Opus 4.8
                reasoning: true
                input: [text, image]
                contextWindow: 1000000
                maxTokens: 128000

          # rotator-vm was removed 2026-10-03. It was the fourth duplicate of this
          # provider on this host, and every copy was broken differently:
          #   - this one: pointed at the local proxy on the anthropic wire format,
          #     which returns 401 for EVERY model (checked 2026-10-03: mimo-v2.5-free,
          #     big-pickle, space-bunny-free all 401 -- not model-specific).
          #   - its 4 models were a strict subset of local-proxy's, same baseUrl,
          #     so it shadowed working ids for no added capability.
          #   - the reason recorded for keeping it was FALSE. The old comment said
          #     "kept because `hermes --provider rotator-vm` depends on it", but
          #     hermes never reads this file: grep for `models\.yml` across
          #     hermes-agent-0.21.1/site-packages returns zero matches. hermes
          #     resolves providers from its own ~/.hermes/config.yaml.
          # Duplicated ids are not cosmetic -- with them, an unqualified model name
          # can resolve to whichever provider the parser picks first, and the
          # shadowed one may be the broken one. That is what got builder-proxy
          # deleted on 2026-10-02, for the same reason.
          # Verified before removal: 0 live omp processes pin a rotator-vm model.
          #   bd my-little-flake-65er, my-little-flake-5jvl.
          # builder-proxy was removed 2026-10-02. It pointed at the remote nix
          # builder c2r19s1 (100.64.0.18:8000 over Tailscale) and declared a model
          # list byte-identical to local-proxy below. That combination was a trap:
          #
          #  - `omp --model space-bunny-free` fuzzy-matches across providers, and
          #    with duplicate ids it could resolve to builder-proxy. An unqualified
          #    model name was not safe to use.
          #  - When c2r19s1 is offline the failure is SILENT. Packets are dropped,
          #    so the TCP connect hangs in SYN-SENT indefinitely: no HTTP status, no
          #    errorMessage in the session jsonl, no retry counter, no timeout. The
          #    agent just displays "Working..." forever while burning CPU. Observed
          #    7+ minutes on a one-line prompt.
          #  - c2r19s1 was offline ~17h at the 2026-10-02 removal, and its models
          #    duplicate local ones, so it bought no redundancy while guaranteeing
          #    a hang. STILL offline when re-probed 2026-10-07 (TCP connect to
          #    100.64.0.18:8000 times out, curl /health -> no response; silent
          #    SYN-SENT drop; the exact condition described above), so the
          #    restore condition below is still unmet. Do not restore on hope.
    # Restore only when the host is actually reachable, and namespace the ids
    # (e.g. builder-space-bunny-free) so they can never shadow local-proxy:
    #   git log -p -- home-manager/omp.nix | grep -n 'builder-proxy'
          # See bd my-little-flake-4c8b.

          # local-proxy: stellar-native ip-rotator pair (ip-rotator-proxy.nix,
          # 127.0.0.1:8000, same fork as the builder).
          #
      # Advertise ONLY ids the proxy serves, with windows from the ONLY source
      # that knows them: GET 127.0.0.1:3000/provider (local opencode registry,
      # connected providers), limit.context per id. Neither /v1/models nor the
      # upstream public registry (opencode.ai/zen/v1/models) carries lengths --
      # ids only -- so every window below is registry-measured, none guessed.
      # Measured 2026-10-17 (opencode 1.18.31 registry):
      #
      #   space-bunny-free                   1048576
      #   nemotron-3.5-super-vl-free         1048576
      #   longcat-2.5-preview-free           1000000
      #   nemotron-3.5-lightning-free          262144
      #   mimo-v2.6-flash-free                 200000
      #   deepseek-v4.1-flash-free             200000
      #   glm-5.3-flash-free                   200000
      #
      # Refresh 2026-10-17: zen retired two of yesterday's 9 free ids overnight
      # -- the catalog is now 9 again, not 12. muse-spark-1.3-contributor-free
      # and ll-alpha-free are gone from opencode.ai/zen/v1/models and answer
      # HTTP 410 Gone on two independent streaming samples, so they are removed
      # here rather than left advertising a dead id. The 1M review roles
      # (slow/plan/advisor/security-reviewer) move to nemotron-3.5-super-vl-free
      # (same 1048576 window) and the flash fallbacks to deepseek-v4.1.
      # glm-5.3-flash-free measured 200 PONG live this session and stays.
      #
      # Refresh 2026-10-16: added super-vl + deepseek-v4.1 + glm-5.3
      # (proxy-confirmed 200s). Removed ling-3.1-flash-free (in NO registry
      # anymore) and nemotron-3-ultra-free (zen dropped it; session answers
      # unanswered).
      # Deliberately NOT added, with probe evidence: beam-free (direct 403 +
      # session upstream 403, both paths measured), jev-1.13-free and
      # muse-spark-1.2-contributor-free (zen offers them but no connected
      # local provider routes them, direct path 403s). Re-probe before
      # adding any of the three -- 403s have cleared before (Oct-02 set).
          #
          # Corrections this implies over the previous list: the sparks were
          # 262144 (4x UNDER the true 1048576 -- every spark session compacted
          # prematurely); longcat and nemotron-3-ultra likewise 262144 vs a true
          # 1000000; mimo-v2.6 was 262144 vs a true 200000 (overstuff risk).
          # Dropped ids are not served at all: big-pickle, mimo-v2.5-free,
          # deepseek-v4-flash-free, muse-spark-1.2-contributor-free,
          # ling-3.0-flash-fin-free (superseded by ling-3.1-flash-free -- rename
          # confirmed: 3.0 absent from /v1/models, 3.1 advertised). A session
          # landing on a dropped id gets an opaque provider error at the prompt.
          #
          # Drop 2026-10-22: space-bunny-free went structurally unroutable --
          # proxy /health lists it under models_unroutable: "served only by
          # rotator-vm, not by 'opencode'; 'opencode' is the only provider
          # this proxy can route a session through". Unlike the zen-catalog
          # retirements above, this is not a rate limit, so it never 429s and
          # retry.fallbackChains (429-only) never fires -- a primary-role
          # call routed to it just hangs (measured: `omp -p --no-session`
          # exit 124 after 120s; proxy log: "Session stream failed for
          # 'space-bunny-free': session backend refused the request (HTTP
          # 500)"). modelRoles.default/task/vision (the three roles pinned
          # to it) first repointed to nemotron-3.5-super-vl-free, then
          # re-repointed the same day to minimax-m3.1-flash-free: nemotron
          # itself 403'd live minutes into this incident and also carries
          # slow/advisor below, so three of the five biggest roles
          # funneling through one currently-erroring id was a fresh single
          # point of failure, not a fix. minimax-m3.1-flash-free is GET
          # 127.0.0.1:3000/provider-confirmed (contextWindow 1000000,
          # reasoning true, image true) -- a genuinely distinct 1M-class
          # id, added to the models block below.
          #
          # Streaming history, kept because it recurs: the 2026-10-02 403s on
          # longcat/nemotron-ultra/nemotron-lightning were transient policy
          # refusals, cleared by 2026-10-03 (all three streamed 200, SSE deltas
          # parsed). 429s are transient rate limits that fail fast and loudly --
          # kept as the fallback tier. jev-1.13-free upstream-500s (proxy retries
          # 3x, ~30s, client times out first) stay excluded.
          # See bd my-little-flake-6goz.
          #
          # Catalog drift check 2026-10-08: the three ids named as retired in
          # mnry are absent from this list (the mentions above are the comment
          # recording that removal), and all four ids mnry called missing are
          # present. So the drift mnry reported is already resolved in this file
          # and no edit is warranted. Measured against the live proxy, which
          # advertised 6 of these 7 ids: muse-spark-1.3-contributor-free was
          # absent, but /health reported it `session:unanswered` -- a transient
          # verdict, not a retirement. Three confirmed ids (ling-3.1, mimo-v2.6,
          # longcat-2.5) had also flipped to unprobed within minutes of each
          # other, so the catalogue was mid-degradation when read. Deliberately
          # NOT pruned: server.py's own session_unavailable docstring records that
          # one transient fault must not retire a model's verdict, and pruning on
          # a single probe would do exactly that. Re-check when /health is quiet.
          #
          # mnry also asked for the list to be derived from GET /provider. That is
          # not expressible here: this module renders a static models.yml, and
          # nothing in a NixOS/home-manager activation can curl the opencode
          # registry. The achievable equivalent is the regeneration command
          # documented above, not a build-time read.
          #
          # maxTokens stays 4096 (NOT raised to registry output ceilings
          # 32K-943K): a live POST /v1/messages with max_tokens=65536 hung 120s
          # with zero bytes and wedged the control plane (backlog 45, journal
          # silent 4.5min -- bd my-little-flake-hawe). 4096 is the proven-200
          # ceiling; raise only after a large-cap probe returns 200.
          local-proxy:
            baseUrl: http://127.0.0.1:8000/v1
            api: openai-completions
            auth: none
            models:
              - id: minimax-m3.1-flash-free
                name: minimax-m3.1-flash-free
                reasoning: true
                input: [text, image]
                contextWindow: 1000000
                maxTokens: 4096
              - id: mimo-v2.6-flash-free
                name: mimo-v2.6-flash-free
                reasoning: true
                input: [text, image]
                contextWindow: 200000
                maxTokens: 4096
              - id: longcat-2.5-preview-free
                name: longcat-2.5-preview-free
                reasoning: true
                input: [text, image]
                contextWindow: 1000000
                maxTokens: 4096
              - id: nemotron-3.5-super-vl-free
                name: nemotron-3.5-super-vl-free
                reasoning: true
                input: [text, image]
                contextWindow: 1048576
                maxTokens: 4096
              - id: nemotron-3.5-lightning-free
                name: nemotron-3.5-lightning-free
                reasoning: true
                input: [text, image]
                contextWindow: 262144
                maxTokens: 4096
              - id: deepseek-v4.1-flash-free
                name: deepseek-v4.1-flash-free
                reasoning: true
                input: [text, image]
                contextWindow: 200000
                maxTokens: 4096
              - id: glm-5.3-flash-free
                name: glm-5.3-flash-free
                reasoning: true
                input: [text, image]
                contextWindow: 200000
                maxTokens: 4096
  '';

  # omp agent state (~/.omp sessions, config.yml rewrites, agent.db)
  # persists via home-manager/persist.nix aggregator (same pattern as .pi),
  # not here — keeps the single-home persist convention.

  # User-level MCP servers (~/.omp/agent/mcp.json). MCP server *definitions*
  # live ONLY in mcp.json (project .omp/mcp.json or this user file) -- there
  # is no `mcp.servers` config.yml key, only behavior keys
  # (mcp.enableProjectConfig/notifications/renderMarkdownResults). Mirrors
  # ~/.config/mcp/mcp.json, the set pi already runs daily: mcp-nixos (nix
  # options/packages, on PATH), context7 + playwright + lemma (npx-pinned),
  # sops-mcp (public age key only -- no secret). Playwright needs a CDP
  # listener on :9222 or its tools fail at call time, not at startup.
  home.file.".omp/agent/mcp.json".text = ''
    {
      "mcpServers": {
        "mcp-nixos": {
          "command": "mcp-nixos"
        },
        "context7": {
          "command": "npx",
          "args": ["-y", "@upstash/context7-mcp@4.0.4"]
        },
        "playwright": {
          "command": "npx",
          "args": [
            "-y",
            "@playwright/mcp@0.0.82",
            "--browser",
            "chromium",
            "--cdp-endpoint",
            "http://localhost:9222"
          ]
        },
        "lemma": {
          "command": "npx",
          "args": ["-y", "lemma-mcp@0.20.0"]
        },
        "sops-mcp": {
          "command": "sops-mcp",
          "env": {
            "SOPS_MCP_AGE_PUBLIC_KEY": "age1e7cxv78jqty3v8rxv7uzerz7eef0fyqj9wafg30thm20xa8lpyaq9sr3us"
          }
        }
      }
    }
  '';

  # Advisor -> bd wiring (owner request 2026-10-22): concerns the advisor
  # emits as <advisory severity="concern"|"blocker"> blocks (AGENTS.md
  # "Advisor" convention, WATCHDOG.md priorities) must not depend on the
  # primary agent remembering to self-police each turn -- measured
  # 2026-10-22: 0 bd issues from ~20 advisor transcripts despite the
  # convention being written. This hook subscribes to the "context" event
  # (fires before every LLM call with the full message list), regexes out
  # each concern/blocker <advisory>, and runs `bd create` for any not yet
  # seen (dedup: sha256 of the body in <cwd>/.omp/advisor-bd-filed.json,
  # because "context" resends the whole visible history every turn). bd
  # failures are caught and logged to .omp/advisor-bd-filed.errors.log,
  # never crash the session.
  #
  # Deployed user-level (~/.omp/agent/hooks/, same split as mcp.json/
  # models.yml): the project's .omp/hooks/ is gitignored (.gitignore:31),
  # so a file there exists on one machine only. config.yml has no hooks
  # key; omp auto-discovers "OMP native configs (.omp/.pi hooks/)".
  # JS uses string concatenation, not template literals, so Nix '' strings
  # need no ${ escaping.
  home.file.".omp/agent/hooks/advisor-to-bd.mjs".text = ''
    import { execFileSync } from "node:child_process";
    import { createHash } from "node:crypto";
    import fs from "node:fs";
    import path from "node:path";

    const ADVISORY_RE = /<advisory([^>]*)>([\s\S]*?)<\/advisory>/g;
    const ATTR_RE = /(\w[\w-]*)="([^"]*)"/g;
    const ACTIONABLE_SEVERITIES = new Set(["concern", "blocker"]);

    function parseAttrs(attrStr) {
      const attrs = {};
      let m;
      ATTR_RE.lastIndex = 0;
      while ((m = ATTR_RE.exec(attrStr))) attrs[m[1]] = m[2];
      return attrs;
    }

    function stateDir(cwd) {
      const dir = path.join(cwd, ".omp");
      try {
        fs.mkdirSync(dir, { recursive: true });
      } catch {
        // best-effort; a missing dir just means no dedup/error log this run
      }
      return dir;
    }

    function loadState(file) {
      try {
        return JSON.parse(fs.readFileSync(file, "utf8"));
      } catch {
        return {};
      }
    }

    function saveState(file, state) {
      try {
        fs.writeFileSync(file, JSON.stringify(state, null, 2));
      } catch {
        // best-effort
      }
    }

    function extractText(content) {
      if (typeof content === "string") return content;
      if (Array.isArray(content)) {
        return content
          .map(function (part) {
            return part && typeof part === "object" && typeof part.text === "string" ? part.text : "";
          })
          .join("\n");
      }
      return "";
    }

    function logError(dir, err) {
      try {
        const line = new Date().toISOString() + " " + String((err && err.message) || err) + "\n";
        fs.appendFileSync(path.join(dir, "advisor-bd-filed.errors.log"), line);
      } catch {
        // best-effort
      }
    }

    export default function (pi) {
      pi.on("context", async function (event, ctx) {
        const dir = stateDir(ctx.cwd);
        const stateFile = path.join(dir, "advisor-bd-filed.json");
        const state = loadState(stateFile);
        let changed = false;

        for (const msg of event.messages) {
          const text = extractText(msg.content);
          if (!text || !text.includes("<advisory")) continue;

          ADVISORY_RE.lastIndex = 0;
          let match;
          while ((match = ADVISORY_RE.exec(text))) {
            const attrs = parseAttrs(match[1]);
            const severity = attrs.severity;
            if (!ACTIONABLE_SEVERITIES.has(severity)) continue;

            const body = match[2].trim();
            if (!body) continue;

            const hash = createHash("sha256").update(body).digest("hex").slice(0, 16);
            if (state[hash]) continue;

            const titlePrefix = "[advisor:" + severity + "] ";
            const title = titlePrefix + body.replace(/\s+/g, " ").slice(0, 80);
            const priority = severity === "blocker" ? "1" : "2";
            const issueType = severity === "blocker" ? "bug" : "task";

            try {
              execFileSync(
                "bd",
                ["create", title, "--description", body, "-t", issueType, "-p", priority, "--json"],
                { cwd: ctx.cwd, stdio: ["ignore", "pipe", "pipe"], timeout: 15000 },
              );
              state[hash] = { severity: severity, filedAt: new Date().toISOString() };
              changed = true;
            } catch (err) {
              logError(dir, err);
            }
          }
        }

        if (changed) saveState(stateFile, state);
      });
    }
  '';

  # omp does NOT auto-discover hooks from ~/.omp/agent/hooks/ or
  # ~/.omp/agent/extensions/ (measured 2026-10-22: real `omp -p` session
  # carrying an <advisory severity="concern"> in the prompt, stub `bd` on
  # PATH -- 0 bd calls via both dirs, 1 call with an explicit `--hook`), and
  # config.yml has no hooks key. So the hook is injected at launch by a
  # PATH-shadowing wrapper (hiPrio beats the unwrapped binary programs.omp
  # installs; every launcher that resolves `omp` via PATH gets it).
  #
  # programs.omp.package is deliberately NOT overridden: the auth-broker and
  # auth-gateway systemd units execute config.programs.omp.package's
  # bin/omp (omp-auth-gateway.nix), and a hook flag on `omp auth-broker
  # serve` must not reach them. The wrapper passes every subcommand through
  # untouched (list = `omp --help` COMMANDS, 18.2.7). A subcommand added
  # upstream later and missing from this list would be launched with --hook
  # in front of it -- re-check the list when bumping the omp input.
  home.packages = [
    (pkgs.lib.hiPrio (
      pkgs.writeShellScriptBin "omp" ''
        case "''${1:-}" in
          acp|agents|auth-broker|auth-gateway|bench|browser-relay|cleanse|collab|commit|completions|compress|config|dry-balance|find|gallery|gc|git|grep|grievances|if-bench|images|install|join|models|plugin|ps|read|render|say|search|setup|share|shell|ssh|stats|stream|tiny-models|token|ttsr|update|usage|worktree)
            exec ${config.programs.omp.package}/bin/omp "$@"
            ;;
        esac
        exec ${config.programs.omp.package}/bin/omp --hook "$HOME/.omp/agent/hooks/advisor-to-bd.mjs" "$@"
      ''
    ))
  ];
}
