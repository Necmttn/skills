# Liveness, archives, and resource closure

## Liveness monitor - the SECOND spine (waiters catch *done*; the monitor catches *stuck/errored/dead*)
The idle-waiter only fires on `idle|done`. A pane that **errors** (network drop, `403 out of credits`, crash,
connection-refused, rate-limit, model API 5xx), **freezes** mid-`working`, or flickers to `unknown` NEVER
reaches idle → its waiter blocks to a **silent ~30-40 min TIMEOUT** and the chunk stalls invisibly while you
think it's building. Waiters alone are blind to this - so run ONE wall-clock monitor loop for the WHOLE fleet,
in parallel with the per-pane waiters. It RINGS; it does not auto-kill (classify via tail first - never kill a
genuinely-`working` pane).
1. **Sweep every ~2 min** (`run_in_background`, re-arming): `herdr agent list` → for each active fleet pane
   snapshot `{status, normalized-tail fingerprint, commits-beyond-main, dirty, tokens}` (`tokens` from
   `agent get` - `.limit` at or below `QUOTA_MIN` (default 10% left) = **QUOTA_LOW**: the monitor emits it
   once and sends the pane `ROTATE NOW` while it can still write, so a handoff exists BEFORE the
   `usage limit` error kills it; see Herdr backchannel primitives) and diff vs the last snapshot in a state
   file (survives orchestrator compaction - the monitor is stateless per wake, like the waiters).
2. **ERRORED** - tail matches an error signature (list in REFERENCE monitor script). **Rung 0 is
   AUTOMATED and already ran before you see it:** the pi.orchestrator plugin auto-retries transient
   errors (API stall/mid-stream drop/429/5xx/overloaded) up to PI_ORCH_RETRY_MAX times per pane -
   check its `state/events.jsonl` for `auto_retry`/`retry_exhausted`/`retry_fatal` records (2026-08-15,
   built from the live 2h Opus stall + never-briefed child incident). Ring immediately ONLY for:
   `retry_fatal` (quota/auth - needs respawn on a funded lane), `retry_exhausted`, or a signature the
   plugin missed (`fleetctl attn <fleet-id> "<machine-slug>/<chunk-id> errored: <line>"` +
   PushNotification on the user's Mac); don't wait out K sweeps.
3. **STUCK** - status + normalized-tail fingerprint + commit-count ALL unchanged for K sweeps (~6-10 min)
   while status ∉ `{idle,done}` → ring. The normalizer ignores only volatile terminal chrome (spinner elapsed
   time, `esc to interrupt`, context-% footer), so a boot spinner now goes stale while real commands, logs,
   model output, and errors still count as progress. Read the tail to classify: real long compile/suite
   (re-arm, leave it) vs frozen (recover). A pane legitimately on a background shell shows *changing*
   output/logs - a frozen one is inert.
4. **DEAD/gone** - pane vanished from `agent list` (crashed / user closed) but its chunk isn't merged → ring +
   re-spawn on the fallback engine in the SAME already-installed worktree.
5. **Recover a caught pane** via the Hard-rules credits/frozen path: close the dead pane → re-spawn
   use the active routing policy in the same worktree → verify access inside the successor session → re-arm BOTH its waiter and the monitor.
   Classify permission, authentication, network, runtime, and quota failures separately. Read [task-control.md](task-control.md) before recovery.
   A pane that died on a usage limit WITHOUT a handoff is rebuilt from its transcript on disk - follow
   REFERENCE 'Dead-pane rescue' (`bun scripts/session-handoff.ts <pane>` renders the brief from the codex
   rollout / claude project jsonl; successor in the same workspace; rename the corpse's tab MOVED).
6. **Distinct from the idle-waiter, not a replacement.** Waiter = "did it finish?" (git-state gate). Monitor =
   "is it still alive + progressing?" (liveness gate). Both run per active pane; a chunk is advanced only by the
   waiter's DONE/READY, rescued only by the monitor's STUCK/ERRORED/DEAD. See REFERENCE 'Liveness monitor'.

## Housekeeping — close done panes, KEEP their results (restorable)
A pane's scrollback/result is LOST on `herdr pane close` (herdr has no transcript export; only the *session* persists, and even that is not guaranteed re-attachable after close). So **capture before you close**, into a git-tracked run archive — the durable, restorable record of what each agent actually did.

Per completed attempt, after its commit and report, BEFORE closing:
1. **Capture the pane's final report:** `herdr agent read <name> --source recent --lines 400` → the report text (files, commit, test summary, concerns).
2. **Append to the run archive** (git-tracked → permanent, greppable, travels with the code): `docs/superpowers/fleet-runs/<epic>.md`, one section per chunk: `## <machine-slug>/<chunk-id>` + PR# + merge commit + gate verdict + test summary + the captured report + concerns. Commit it (part of the merge or a follow-up housekeeping commit). Link it on the kanban card.
3. **Verify the remote delivery receipt, then close the recorded idle pane:** `herdr --session fleet-<epic> pane close <pane_id>` (resolve id from the local bare name; use SSH when remote) + `fleet log <ledger> fleet.resource.closed pane:<pane_id>`. Keep its worktree and branch until merge and result verification. After merge, remove only owned worktrees with `git worktree remove`, then use `git branch -d` for verified merged branches. Continue with the **DerivedData sweep** (every Xcode build in a worktree mints a fresh `~/Library/Developer/Xcode/DerivedData/<App>-<hash>` dir, 5-9GB each; 80 leaked dirs = 394GB, live lesson 2026-07-17). Match by exact `WorkspacePath` inside the removed worktree - never by app-name pattern (concurrent fleets build the same app from other worktrees). See REFERENCE 'Archive a pane result before close' for the snippet. Last chunk of the run: rename the tab `fleet:<epic> ✓done` on primary or `fleet:<epic>@<slug> ✓done` on a non-primary machine (or close it).
4. **Restore** later: read `docs/superpowers/fleet-runs/<epic>.md` (the authority) and render the ledger
   (`fleet state docs/superpowers/fleet-runs/<epic>.jsonl`); use `herdr session attach fleet-<epic>` for
   a local live re-entry, or `herdr --remote <host> --session fleet-<epic>` for remote UI attach WHILE the
   session still exists (teardown deletes it); never use `--remote` to drive subcommands.
**Archive-then-close applies to ALL fleet-spawned panes: review, dogfood, fix, and supervisor panes included, not just chunk panes** (live lesson 2026-07-10: a spent cross-review pane + a gated-out chunk pane lingered unclosed; the rule read as chunk-only). A review pane's verdict goes into the run archive under the chunk it reviewed.
Do NOT let done panes pile up (they clutter the fleet tab + hold worktrees) — but never trade the result for the cleanup.
**Close at VERIFIED REMOTE RECEIPT+REPORT, not at merge (2026-07-13, user rule — 11 idle panes piled up waiting out a long review queue).**
A build pane's job ends when its branch and recovery record are pushed, its draft PR is current, and its report is captured; the WORKTREE + BRANCH are the durable
artifacts the gate/merge needs — the pane is not. As soon as the waiter fires READY, verify the delivery receipt and archive the accepted result before closing the pane; run cross-review/gates against the worktree, and only tear down the
worktree+branch after merge. Exception: a pane you expect to send back imminently (review already running, verdict
minutes away) may stay for ONE gate cycle — a send-back to a closed pane costs a fresh spawn in the same worktree with
the findings as the brief, which is acceptable and often cleaner (fresh context) than keeping N idle panes alive.
Idle panes with no live job are a defect: every fleet-tab pane must be `working` or awaiting an imminent send-back.

### Resource ledger + deterministic teardown (2026-07-16 — structure over sweep-rules)
Empty tabs/panes kept surviving runs DESPITE sweep duty + archive-then-close: those rules live in
orchestrator context and decay under compaction/rotation. Cleanup is therefore LEDGER-driven, never
memory-driven — the same law that already governs worktrees ("housekeep only what THIS run created,
tracked by exact path") extended to every herdr resource:
- **Mint = record.** Every command that mints a herdr resource - the session, `workspace create`,
  `tab create`, `pane split`, `agent start` - appends one event IN THE SAME wake, never batched:
  `fleet log <ledger> fleet.resource.minted <session|workspace|tab|pane|agent>:<id> label=<label>`.
  The empty root SHELL pane a `tab create` (and a `workspace create`) ships (`.result.root_pane.pane_id`) gets its own event until closed.
  No minted event = not yours = you may not close it. Closing appends `fleet.resource.closed <same subject>`.
- **Teardown reads the ledger, never the sidebar.** At run end (and before any rotation handoff):
  `fleet teardown <ledger> --epic <epic> --session fleet-<epic>` (dry-run: every open
  resource and its action), then add `--execute`. It archives-then-closes each pane by exact id, closes
  tabs and workspaces, verifies no recorded pane survives, THEN `session stop` + `session delete`
  fleet-<epic> - one stop removes every remaining surface - and appends `fleet.run.teardown closed=<n>`.
  VERIFY: `herdr session list` no longer shows `fleet-<epic>`. `fleetctl deregister` only AFTER that.

### Ledger + state view (2026-09-03 - the orchestrator reads ONE view, never scans panes)
The ledger is `docs/superpowers/fleet-runs/<epic>.jsonl`: JSON Lines, one **CloudEvents 1.0** record per
line (`specversion` `id` `source` `type` `time` `subject` `data`) - `jq`, DuckDB `read_json_auto`, and ax
all read it without a custom parser. The tooling is `scripts/fleet.ts` (Effect 4, `effect/unstable/cli`);
its `Herdr` service (`scripts/src/herdr/Herdr.ts`) is the seam: `HerdrCli` shells out to `herdr --session …`
today, a `HerdrSdk` layer over `@herdr/sdk` replaces it when the SDK ships, nothing above changes. Never hand-write a line; `fleet log <ledger> <type>
<subject|-> [key=value …]` mints id + time (ints and true/false are coerced, everything else is a string).
`source` defaults to `fleet/<epic>/<host>`; set `FLEET_SOURCE=fleet/<epic>/<slug>` once per machine.

**Epic mode (2026-09-04, spec `docs/specs/2026-09-04-fleet-graph-visibility-design.md`):** every `fleet` command also accepts an
**epic directory** `<FLEET_HOME>/<epic>` (default home `~/.fleet/<repo>`, an orphan-branch worktree created with
`fleet init <home> <epic> --repo <owner/name> --plan <path>`). The directory holds `graph.json` (chunks + deps +
conflicts + lane + hold, plan-only; validate with `fleet graph check <dir>`), one `ledger.<slug>.jsonl` per machine, and
`DECISIONS.md`. In epic mode `fleet log` REFUSES an illegal stage transition (exit 2, prints the allowed targets; `--force`
with `reason=` overrides and records `forced=true`), an unknown chunk id (`--adhoc` overrides), an unknown `step=` for
the stage (steps come from `scripts/workflow.json`), a bad `evidence=` (`verified|reported|asserted`), and `merged` on a
held chunk without `hold=approved`. New views: `fleet next <dir>` (the frontier - the ONLY chunks a wave may spawn),
`fleet status <dir> <chunk>` (put this line in every brief so the pane sees its stage, blockers, dependents, acceptance),
`fleet stats <dir>` (dwell per lane/stage, retries, causes). `fleet state <dir>` groups chunks by depth and adds `step` and
`blocked-by` columns. The single-file form `fleet <cmd> <ledger>.jsonl` still works unchanged for runs already in flight.

Type vocabulary (all `fleet.*`, the writer rejects anything else):
| type | subject | data |
|---|---|---|
| `run.started` · `run.teardown` | `<epic>` | `session` `runmap` `kanban` · `closed` |
| `policy.set` | policy name (`routing`, `steer`, `lane-file`) | `text` |
| `resource.minted` · `resource.closed` | `session:`/`workspace:`/`tab:`/`pane:`/`agent:` + id | `label` |
| `chunk.<stage>` (assigned spawned planned building built in_review gated merged dogfooded blocked error archived closed) | `<slug>/<chunk-id>` | `pane` `engine` `wt` `pr` `commit` `gist` - same keys `fleetctl event` posts |
| `attn.opened` · `attn.closed` | `<slug>/<chunk-id>` | `ask` |
| `cursor.advanced` | `fleetboard` | `events` `signals` |
| `note` | free | `text` |
**The view:** `fleet state <ledger> --live [--session fleet-<epic>] [--tail N]`
renders five blocks - header (epic, session, last action, malformed count, policies, cursor) · chunks
(stage, pane, LIVE status, engine, PR, age, gist; stage = last `chunk.*` event per subject) · checklist
(counts per stage + a `next:` line) · open items (attn, resources still minted) · live (orphan panes,
gone panes) · action log tail. Without `--live` it is ledger-only and works with no server up. A
malformed line is counted in the header and printed to stderr, never swallowed.
**Protocol - two rules:** the FIRST command of every wake is the view with `--live`; the LAST command of
every wake is one `fleet log` event. Read a pane tail only for a row the view flags (`gone`, `orphan`,
`blocked`, `error`). The rotation handoff pastes the view verbatim as its state snapshot.
**Commit cadence:** the ledger is git-tracked and append-only; commit it with the housekeeping commit
of each merge, not per line.
- **Run wrap-up LAST (invoke the `wrap-up` skill).** Teardown closes herdr resources and the session; wrap-up closes the
  RUN: one `follow-up`-labeled issue per unresolved concern in the run archive's REPORT sections (linked to
  the chunk's PR), UAT checkboxes appended to the scope's open `uat` issue (TestFlight build numbers to
  install, shipped flows to smoke on device, regressions to confirm dead - one live UAT issue per scope),
  then the closed/filed/kept report into the run map's final comment. A fleet run is not done at
  deregister - it is done when its loose ends are tickets and its human checks are queued.
- **Exact ids only** — never pattern-match labels (`fleet:*`) to find things to close; concurrent
  fleets share the namespace (same live lesson as the worktree cleanup regex).
- **Rotation-safe:** the handoff doc carries the view's `open resources` block; the successor inherits the
  teardown obligation with the resources and re-verifies them (`fleet state --live`) like every other
  snapshot field.
