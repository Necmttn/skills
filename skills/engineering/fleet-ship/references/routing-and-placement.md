# Skills, routing, placement, and events

## Skills this composes (the chain - invoke these, don't reinvent)
- **Drive panes:** `herdr-agent-orchestration` (read FIRST - `agent list/read/prompt/wait`, `pane send-keys/wait-output`, `agent start --kind --pane`).
- **Plan:** mechanical chunks → `superpowers:writing-plans` only. Design/ambiguous chunks in *autonomous*
  fleet mode → **parallel design-exploration** (`superpowers:dispatching-parallel-agents` / `design-an-interface`:
  N independent *lens* subagents → 1 synthesizer → an options doc + recommendation, **marked AWAITING-DECISION**).
  Interactive `superpowers:brainstorming` interviews the user - only run it when YOU/the user drive it live, never
  in an unattended pane. (Parallel-explore generates options; it does NOT replace the user's decision.)
- **Build:** `superpowers:subagent-driven-development` (runs `superpowers:test-driven-development` +
  `superpowers:using-git-worktrees` internally). **Seam discipline:** its `testing-anti-patterns.md` is the authority — mock only non-deterministic *leaves* (model/LLM, clock, net), NEVER the code path the test is named after.
- **Review:** use simplification, correctness, and adversarial checks with independent reviewers selected by the active routing policy; plus
  `superpowers:requesting-code-review` / `superpowers:receiving-code-review` for the judgment on findings.
- **Route dispatches:** `efficient-dispatch` - every Agent-tool dispatch (orchestrator or Claude pane) is
  classified mechanical-vs-judgment and mechanical ones carry an explicit cheap `model:`; `ax dispatches`
  measures the inherit rate afterwards.
- **Finish:** run the repo's CONCRETE gates by name (`bun run typecheck` 0, `verify:effect` 0, suites green)
  → `superpowers:finishing-a-development-branch` (PR) → orchestrator merges → `commit` conventions.
- **Dogfood:** `dogfood` (+ `verify` / `run` to launch the app).
- **Wrap up the run:** `wrap-up` - run-end closure AFTER teardown-verify: follow-up tickets for every
  unresolved REPORT.md concern and gate-waived finding, UAT checklist items for what shipped, safe-only
  residue cleanup, closed/filed/kept report.

Panes with skill invocation can load these skills directly. Other panes receive the plan-first,
test-first, and gate discipline in their brief. The orchestrator always owns review and finish.

## Engine routing

At fleet start and after any routing instruction, read [fleet-routing.json](../fleet-routing.json). The installed copy can also appear at `~/.ax/fleet-routing.json`.

Use this precedence:

1. A user instruction recorded in the run ledger.
2. The enabled lanes in the routing file.
3. A compatible installed engine with the same work class when the selected engine is unavailable.

Verify that each selected engine and its launch arguments work on the target machine before assignment. For required review, follow [the tandem contract](../../herdr-agent-orchestration/references/tandem-review.md): prefer independent Argon, then an eligible frontier Codex/Astra or Claude Opus/Fable reviewer if unavailable. Lightweight fallback never satisfies review. Record an unavailable lane and the fallback. Keep the same worktree when a failed gate requires a stronger lane.

Route from each lane's `match`, current capacity, and the chunk risk. Use an independent engine for review. The orchestrator owns review triage and merge decisions.

Do not convert old model rankings or dated model aliases into policy. The routing file and current user instructions own those choices.

### Placement - after lane selection: (chunk, lane) → (machine slug, steward assignment) (skills#35)
Lane selection above picks WHAT engine runs a chunk; placement picks WHERE. The **Mac orchestrator** - and
only it, placement is a kept duty (#6 point 6) - composes per chunk:
**chunk → lane (engine, resolution order above) → machine (registry match) → steward assignment.**
- **Pinned contract (the stable interface):** inputs `(chunk, lane)` → outputs `(machine slug, steward
  assignment incl. hold tags)`. The slug is the machine id minted by `fleetctl join --name <slug>`; the
  assignment lands in that machine's queue on the fleetboard - the steward is the assignment TARGET
  (Steward mode below, skills#30), or the Mac orchestrator runs the chunk itself when the target machine
  is the Mac (a Mac-local chunk has no separate steward) - with any hold tags attached to the queue entry.
- **Machine match = registry match (#5 schema), all tiers:** **engines-with-account** (the lane's engine
  authed there AND its quota pool owner-consented) · **static** (capability vs the chunk's declared needs)
  · **dynamic** (in-window now, free slot, not stale) · **policy** (owner limits honored).
- **`~/.ax/fleet-routing.json` stays engine-policy-only (#5 point 4):** lanes never name machines - NO
  machine-qualified lanes, NO lane×machine cross-product file. Machines live in the registry; engine
  policy lives in the lane file; the two meet only here, at placement.
- **Hold tagging happens HERE - at assignment, on the Mac orchestrator (#6 points 5-6):** the three held
  classes (reactor-subtle, security-critical, user-facing design) get `hold:human` (or `hold:central`)
  attached to the assignment; whoever runs the chunk honors the tag per Held chunks above (skills#33).
- **Placement algorithm - filter-then-priority (deliberately dumb v1, resolved in skills#10):** WHICH
  eligible machine wins among registry-match survivors is decided by two deterministic passes over the
  registry fields (#5 schema). **Hard filters - a machine must pass ALL:** machine `state === "active"`
  (drop pending/stale) · the lane's engine is authed on the machine **AND** owner-consented per the
  machine's per-engine consent policy (default `owner-only` on machines the operator doesn't own - see gap
  below) · **capability match** of the chunk's declared `needs` (scheduler-declared at wave planning,
  default none -> every machine passes) against the static tier (e.g. an Xcode-needing chunk requires
  non-null `xcodeVersion` and/or the required `simRuntimes` entry) · `inWindowNow` (window FILTER only -
  never place out-of-window; the graceful close/drain + hard grace cap is steward RUNTIME behavior spec'd in
  skills#10 point 3, not yet landed in Steward mode - follow-up) · `freeSlots > 0` · a chunk flagged long/judgment is filtered OUT of
  `preemptible === true` machines. **Priority among survivors (first differing key wins, fully
  reproducible):** pinned (`policy.preemptible === false`) before preemptible -> warm worktree/cache for the
  repo (**skipped when the signal is absent** - no registry field carries it today, a v1 no-op; see gap) ->
  most `freeSlots` -> alphabetical machine slug. **No migration after placement.** Mid-chunk account-dry
  raises the existing escalation and `BLOCKED: quota` stops further placement of that engine on that machine
  for the run. Rejected for v1 (all learnable later from the event log): scoring, quota-remaining
  weighting, latency-aware placement. This is the policy resolved in skills#10; like the rest of the fleet
  protocol, placement is E2E-verified by the tracer bullet (skills#13), not a unit suite.
- **Registry gaps this v1 degrades around (documented, not invented - follow-up candidates):** (1) the
  policy tier carries no `enginesPolicy` per-engine consent field yet (skills#10 spells it `engines_policy`) - the authed-AND-consented filter is
  specified but reads `owner-only` on non-owned machines until that field lands; (2) no per-repo
  warm-worktree/cache signal exists - that priority tier is a no-op today; (3) chunks carry no declared
  `needs` capability channel beyond the scheduler's default-none - capability match passes every machine
  until chunks declare `needs`. All three degrade gracefully now and keep the algorithm executable from
  today's fields.

## Sidebar legibility — the herdr sidebar IS the human's status board
The user reads the sidebar to know *what needs me* vs *what's fine* — an unnamed pane, a duplicate
workspace label, or a stale label is a housekeeping DEFECT (live audit 2026-07-16: 6 of 8 agents unnamed,
two workspaces both labeled "apps" — illegible). Two independent surfaces, verified live:
**agent NAME = server-local addressing** (waiters/commands target it — set once to the bare chunk id,
NEVER rename mid-run)
and **pane LABEL = display** (`herdr pane rename <pane_id> "<glyph> <chunk-id>"` — safe to change freely;
name-addressing survives it). The slug minted by `fleetctl join --name <slug>` is the machine id: keep
local herdr names/labels bare, but write `<slug>/<chunk-id>` on every surface that leaves that machine.
- **On spawn** every fleet pane gets BOTH: local agent name = `<chunk-id>` AND local pane label
  `▶ <chunk-id>`. The enclosing tab identifies a non-primary machine: `fleet:<epic>@<slug>`; keep
  `fleet:<epic>` on the primary machine.
- **Status glyphs (fixed vocabulary, update the label at every transition):**
  `▶` building · `⏳` built, queued for gate · `🔎` under review/gate · `✋` needs a HUMAN decision
  (always paired with `fleetctl attn`) · `❌` errored/stuck (monitor caught). No ✅ glyph — a finished pane
  is archived-then-closed, so "done" lives on the kanban + run archive, never as sidebar clutter.
- **Tab label carries live counts** for at-a-glance triage: `herdr tab rename <fleet-tab>
  "fleet:<epic> ▶3 ⏳1 ✋1"` on primary or `"fleet:<epic>@<slug> ▶3 ⏳1 ✋1"` elsewhere — refresh on
  each wake.
- **The invariant the user relies on:** everything visible is working or queued; `✋`/`❌` means "needs me"
  (mirrored on the fleetboard attention list); everything else is fine by construction.
- **The fleet lives in its own session, so the default sidebar shows only your orchestrator tab.** The
  human watches the run with `herdr session attach fleet-<epic>` in a second terminal (or
  `herdr --remote <host> --session fleet-<epic>` for another machine). The sidebar keys (`prefix+.`
  next agent), herdr-bar and `agent list` never cross sessions - which is exactly why the human's
  interactive session stays clean. Say so in the run map so nobody hunts for panes in the wrong session.
- **Sweep duty (every wake):** reconcile every fleet pane's label against its true state, refresh tab
  counts, and archive+close any pane whose job ended. Unnamed/mislabeled panes in a fleet tab: fix on sight.

## Tandem orchestrator

For unattended runs, use the enabled `tandem` lane from [fleet-routing.json](../fleet-routing.json). Skip it for short attended runs unless the user requests it.

The tandem pane is read-only and advisory. It checks the orchestrator pane, ledger, board, active waiters, monitor, and recent branch commits. It reports missed completions, dead monitoring, stale claims, and blocked rotation.

The primary orchestrator keeps all merge, gate, and resource authority. A tandem finding does not change state by itself.

## Child→parent lifecycle events — panes PUSH on stop; the signals file is only the offline fallback
Polling alone (waiter + monitor) babysits panes but gives a child NO way to tell the parent "done" or
"stuck" — if the waiter dies (harness reap, orchestrator compaction/rotation) the pane finishes silently
and becomes an ORPHAN (live complaint 2026-07-16). So every pane also PUSHES a durable record the
orchestrator reads on every wake, independent of any live waiter. That record is a **lifecycle event on
the fleetboard event log** (append-only, machine-attributed via the machine token, survives pane AND
orchestrator death); the local `/tmp/fleet-<epic>.signals` file is kept ONLY as the offline fallback for
when the board is unreachable:
- **Lifecycle vocabulary (spec-fixed 7 stages; the board rejects anything else):**
  `ASSIGNED → PLANNED → BUILT → IN_REVIEW → GATED → MERGED → DOGFOODED`. Emit with
  `bun ~/Projects/fleetboard/fleetctl.ts event <STAGE> --machine <slug> --chunk <chunk-id> --epic <epic>
  --gist "<one-line>"` — auth is the machine token minted by `fleetctl join`; the chunk id is stored
  BARE (`--machine` is what scopes it — never prefix the id itself, or reads and waiters filtering by the
  bare id silently match nothing); a bad stage exits non-zero listing the valid stages.
- **At fleet start** record the event cursor in the ledger (last `seq` from `fleetctl events --since 0`,
  or the cursor the ledger already holds) AND still set the fallback file
  `SIGNALS=/tmp/fleet-<epic>.signals` (one per run): one event carries both -
  `fleet log <ledger> fleet.cursor.advanced fleetboard events=<seq> signals=$SIGNALS`.
- **Every brief ends with the SIGNAL STEP** (in the discipline block): on STOP — done, blocked, OR
  errored — the pane pushes its lifecycle event: DONE (work committed) →
  `fleetctl event BUILT --machine <slug> --chunk <chunk-id> --gist "<gist>"`; BLOCKED/ERROR have no
  lifecycle stage → ring `fleetctl attn <fleet-id> "<slug>/<chunk-id> BLOCKED|ERROR: <gist>"` PLUS the
  in-herdr toast `herdr notification show "<slug>/<chunk-id> BLOCKED" --sound request` (works from any
  pane - see Herdr backchannel primitives), and put the
  detail (what's wrong, what you need) in REPORT.md at the worktree root. FALLBACK only when the board is
  unreachable (the fleetctl command exits non-zero): append one line
  `date-time <machine-slug>/<chunk-id> DONE|BLOCKED|ERROR <one-line gist>` to $SIGNALS. A pane that can
  still run a shell can always signal, even when its engine can't finish the chunk.
- **Every orchestrator wake reads the EVENT LOG first** — `fleetctl events --since <cursor>` (filter
  `--machine <slug>` / `--chunk` as needed) — and reconciles BEFORE trusting waiters: BUILT → gate it
  (even if the waiter never fired); a BLOCKED/ERROR attention item → read REPORT.md, unblock or re-spawn;
  then advance the cursor in the ledger (`fleet.cursor.advanced`). THEN read each machine's $SIGNALS (remote via
  `ssh <host> 'cat <signals-path>'`) as the fallback path — lines from board-unreachable panes — and
  reconcile them the same way; any evented/signaled pane still open after its chunk closed =
  archive+close now.
- **Orphan sweep (every wake):** the `live` block of `fleet state --live` does the cross-check for you
  (`orphan pane` = live pane with no chunk event; `gone` = chunk whose pane vanished before a terminal stage) -
  a pane whose chunk is already merged/abandoned, or that appears in the event log (or fallback $SIGNALS)
  but has no live waiter, is an orphan: archive-then-close it and re-arm whatever should have caught it.
- Events COMPLEMENT the two spines: waiter = fast wake on done; monitor = liveness; the **event log = the
  durable truth** that survives both dying ($SIGNALS is only its offline shadow). A chunk may only be
  considered lost if all of these are silent AND the worktree shows no commits.

### Herdr backchannel primitives - 0.8.0 delta (probed live 2026-08-15; protocol 19)
Herdr 0.8.0 renamed the driving surface and added real child→parent primitives. Old commands in briefs or
waiters FAIL as unknown subcommands - use the new forms everywhere:
| gone (0.7) | 0.8.0 replacement |
|---|---|
| `agent send <t> "<text>"` + `pane send-keys <t> Enter` | `agent prompt <t> "<text>"` - types AND submits in one call; add `--wait [--until <status>] --timeout <ms>` to also block until the turn settles (a non-working target must show a state change within 5s or it returns `agent_prompt_stalled`) |
| `agent start <name> --cwd .. --workspace .. --tab ..` | create the pane first (`tab create --workspace <ws> --cwd <dir>` root pane, or `pane split <pane> --cwd <dir> --no-focus`), then `agent start <name> --kind <claude\|codex\|grok\|pi\|…> --pane <pane_id> -- <extra argv>` |
| `herdr wait output\|agent-status` | `pane wait-output <pane> (--match TEXT\|--regex PAT) [--timeout MS]` and `agent wait <t> [--until <status> …]` |
| `agent wait --status idle` + the never-request-`done` workaround | `agent wait <t>` with NO flag matches `idle\|done\|blocked` - exactly the terminal set; `--until done` is first-class. The exit-code trap is gone; the commit-gate on top stays |
| `agent read` returns JSON (extract `.result.read.text`) | `agent read` / `pane read` print TEXT directly |
Verified capabilities to build on (each probed on a live pane):
- **Engine integrations (install once per machine+user - Setup step 0):** `herdr integration install
  claude codex grok pi`. Each engine's own hook (SessionStart) reports its SESSION IDENTITY to the pane's
  server - `agent get` then shows `agent_session.source: herdr:claude` + the real session id, so
  pane→agent binding is authoritative, not guessed. The hook no-ops outside herdr panes (guarded on
  `HERDR_ENV=1`). `herdr integration status` shows drift after engine updates; re-install on drift.
- **Every pane knows its own address:** `HERDR_ENV=1`, `HERDR_PANE_ID`, `HERDR_SOCKET_PATH` sit in every
  pane's env - a child (or any script it runs) can always reach the server about ITSELF, e.g.
  `herdr notification show "<slug>/<chunk-id> BLOCKED" --sound request` to toast the human in herdr the
  moment it blocks (ALONGSIDE `fleetctl attn`, never instead), and `pane report-agent "$HERDR_PANE_ID" …`
  for SHELL panes (dev servers, log tails, monitors) to label themselves for `agent wait`/the sidebar.
- **Wake = authoritative status transition; payload = REPORT.md + fleetboard event.** The waiter spine is
  `agent wait <name> --timeout <ms>` (fires on idle|done|blocked) + the commit-gate; the pane's gist
  travels via its SIGNAL STEP (`fleetctl event`/`attn`) and REPORT.md - NEVER via screen text.
- **Screen-scraping sentinels are DEAD for claude panes (probed):** Claude Code ≥2.1.x COLLAPSES tool
  output - a briefed `echo FLEET-SIGNAL…` ran fine but the screen showed only "Ran 1 shell command", and
  the armed `pane wait-output --regex '^FLEET-SIGNAL…'` timed out. `pane wait-output` stays useful only
  for raw shell panes (build logs, dev servers) and engines proven to print output verbatim.
- **`pane report-agent` cannot override a live agent pane (probed):** herdr's own detection holds pane
  authority; a foreign `--source` report neither changes `agent_status` nor surfaces its `--message`.
  Do not design agent-pane signals on it.
- **Per-pane telemetry - READ it, never scrape it:** `agent get <name>` exposes `.result.agent.tokens`:
  `context` = context fill (e.g. `⛁ 7% (74k)`), `limit` = rate-limit window (e.g. `5h 71%`). Tandem's
  rotation trigger and the monitor's quota-dry early warning (the grok `403 out of credits` class) read
  THIS field instead of grepping pane footers.
