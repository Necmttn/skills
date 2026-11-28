# Run setup and chunk loop

Before assignment or acceptance, read [Durable task delivery](../../herdr-agent-orchestration/references/durable-delivery.md).
Create each task branch and draft PR before unattended assignment. Verify its remote receipt before BUILT.

## Run map — wayfinder-inspired: ONE issue the human reads to understand the whole run
The kanban shows status and the archive holds detail, but neither answers "where is this effort and what
has been decided?" at a glance. Borrow the `wayfinder` skill's map (see that skill for the full pattern):
- **One GitHub issue per epic, labeled `fleet:map`** — an INDEX, never a store: **Destination** (1-2 lines,
  what shipped means), **Decisions so far** (one line per merged chunk: chunk name wrapping its PR link +
  a one-line gist; detail stays in the PR/archive — the map never restates it), **Not yet specified** (the
  fog), **Out of scope** (ruled out + why, so it never resurfaces). Update it in the same wake that merges
  + archives a chunk.
- **Refer by machine-qualified NAME everywhere** (extends the pane rule to chunks/cards/issues):
  `<machine-slug>/<chunk-id>` wraps links in the run map, cards, lifecycle entries, and human-facing
  reports; a bare chunk name or wall of bare `#42 #43` is ambiguous and illegible.
- **Frontier discipline:** express chunk dependencies as native GitHub blocked-by relations where available
  (falls back to a checklist on the map) so the tracker renders ready-vs-blocked visually. The frontier =
  open + unblocked + unclaimed chunks — the ONLY things a wave may spawn. **Claim-first:** assign the chunk
  issue/card to this fleet BEFORE spawning its pane (complements fleetboard claims; dedups concurrent
  orchestrators the same way wayfinder claims tickets by assignee).
- **Fog of war:** do NOT pre-slice unclear work into chunks at backlog time — park it in Not-yet-specified
  and graduate it into real chunks when merges sharpen the question (test: can you state the spec precisely
  NOW? — not "can you answer it"). Design/ambiguous chunks stay HITL: parallel-explore produces options
  marked AWAITING-DECISION → `✋` + bell; the fleet NEVER answers the human's side of a decision.

## Setup (once)
0. **Engine integrations installed on EVERY fleet machine+user:** `herdr integration status` - any lane
   engine showing `not installed` or a stale version → `herdr integration install claude codex grok pi`
   (see Herdr backchannel primitives). Without them, pane→agent binding and the token telemetry the
   waiters/monitor/tandem read are heuristic guesses. Remote: `ssh <host> 'herdr integration status'`.
   ALSO ensure the **pi.orchestrator herdr plugin** is linked + enabled (`herdr plugin list`; source
   `~/Projects/herdr-pi-orchestrator`) - it is the machine-wide event queue, the BLOCKED/DONE toasts,
   AND the transient-error **auto-retry** rung (see Liveness monitor). Tune it via
   `$(herdr plugin config-dir pi.orchestrator)/.env`.
1. A **backlog** with a wave-graph (chunks + deps + acceptance). None? build it with `superpowers:writing-plans`
   (after `superpowers:brainstorming` if the shape is unclear). Commit to main so every worktree pane reads it.
2. `herdr status` up. A **GitHub Project** board (`gh project create`) - see [REFERENCE.md](../REFERENCE.md).
3. Two notification spines (REFERENCE): one **idle-waiter** background task per active pane (catches *done*)
   AND one fleet-wide **liveness monitor** loop (catches *stuck/errored/dead*). Start the monitor when the
   first pane spawns; keep it running the whole fleet.

## Per-chunk loop
Each transition below emits its lifecycle stage to the event log (`fleetctl event <STAGE> …` - see
Child→parent lifecycle events): spawn=`ASSIGNED` · plan-approved=`PLANNED` · commit+report=`BUILT`
(pane-side, via its SIGNAL STEP) · cross-review-started=`IN_REVIEW` · consensus-pass=`GATED` ·
squash-merge=`MERGED` · tracer-report=`DOGFOODED`. **Mirror every transition to the ledger in the same
wake** - `fleet log <ledger> fleet.chunk.<stage> <slug>/<chunk-id> pane=<pane_id> engine=<kind>
pr=<url> commit=<sha> gist="<one line>"` (stage lowercase; only the fields that changed). The board
is the shared truth, the ledger is the offline one - `fleet state` reads the ledger, not the board.
1. **Map FIRST.** `fleet state <ledger> --live` + `git worktree list`. Never spawn into an occupied worktree or
   duplicate work a user/agent already started. (Live lesson: this bit us.)
2. **Worktree** (`superpowers:using-git-worktrees`): `git worktree add .claude/worktrees/<chunk> -b feat/<chunk> origin/main`
   **then `bun install` (or the repo's install) in the new worktree** - fresh worktrees don't share the root
   `node_modules`, and a pane may skip install → `Cannot find module @workbench/*` gate failures that look
   like code bugs but aren't. Do it at the orchestrator before spawning, so the pane + your gates both resolve.
3. **Spawn, engine-routed + NAMED, into the FLEET TAB.** At placement, bind the machine slug registered by
   `fleetctl join --name <slug>` and keep both identities: local herdr name `<chunk-id>`; external/reporting
   name `<slug>/<chunk-id>`. Spawn (0.8.0 two-step - see Herdr backchannel primitives): get a pane in the
   fleet tab cwd'd at the worktree - the fleet tab's fresh root pane for the first chunk
   (`tab create … --cwd <worktree>` returns the pane OBJECT `result.root_pane`; its id is `.result.root_pane.pane_id`), else `herdr pane split <a-fleet-tab-pane>
   --direction down --cwd <worktree> --no-focus` - then `herdr agent start <chunk-id> --kind <kind>
   --pane <pane_id> -- <engine args>` (`--kind` names the engine executable: claude|codex|grok|pi|…; the
   argv after `--` is its flags only). For a non-primary machine, execute the same commands there:
   `ssh <host> 'herdr pane split … && herdr agent start …'`.
   The remote agent NAME is still the bare chunk id; append `fleet.resource.minted pane:<pane_id>` (and
   `tab:<id>` for any tab you just created) plus `fleet.chunk.spawned` in this same wake (see 'Ledger +
   state view'); set its local pane label too
   (`ssh <host> 'herdr pane rename <pane_id> "▶ <chunk-id>"'` - see Sidebar legibility). Every later
   remote read/prompt/wait/rename/close follows the same host-explicit SSH form. Never use `herdr --remote` for
   driving; it is UI-attach only.
   Placement hierarchy (once per fleet run, not per chunk) - all of it inside the run's own session, so
   every command below is `herdr --session fleet-<epic> …` (remote: `ssh <host> 'herdr --session
   fleet-<epic> …'`): **session = the fleet run** (Setup step 7) → **workspace = `<epic>`**: a fresh
   session has NO workspaces, so mint one (`workspace create --cwd <repo> --label <epic>`; keep its id;
   `fleet.resource.minted workspace:<id>`) → **one fleet tab per machine**: `tab create --workspace
   <ws-id> --cwd <worktree> --label "fleet:<epic>" --no-focus` on primary, `"fleet:<epic>@<slug>"`
   elsewhere (`fleet.resource.minted tab:<id>`). Keep its `tab_id`, and spawn EVERY chunk pane into
   it. The human's default session is never touched - no 'tab 1' rule applies inside the fleet
   session. `herdr tab rename` retrofits.
   **Tab hygiene (live lesson - user caught both):** (a) run `herdr tab list --workspace <ws>` on the target
   server (through SSH when remote) BEFORE creating; reuse the expected `fleet:<epic>` or
   `fleet:<epic>@<slug>` tab instead of minting a duplicate; (b) `tab create` ships an empty root SHELL pane
   (`.result.root_pane.pane_id` in the create response - `root_pane` is an object, not an id; probed 2026-09-03) - in 0.8.0 that root pane is the FIRST chunk's spawn target
   (`agent start … --pane <root_pane>`), not waste; only close it when the tab pre-exists with agents and
   the root shell sits empty. Sweep `herdr pane list --workspace <ws>` on the same target (no stray `shell`
   panes in fleet tabs). Note a tab dies with its last pane - re-check `tab list` before reusing a stored id.
   Use the engine and complete arguments from the selected routing lane, plus any user override in the ledger.
   **Codex panes have an extra, bounded launch gate:** after accepting
   the trust modal, prove the unique argv-turn token appears in the **normalized** tail and substantive Codex
   activity follows it while status is `working|idle|done`; `working` and the echoed prompt alone are only
   boot activity, not proof that the brief ran. If the gate reaches its deadline, emit/ring `BOOT_HUNG` and
   leave the pane intact — do not arm its waiter and never auto-kill it. Run the bundled verifier in
   REFERENCE's “Codex pane launch protocol”. Pane spawned → emit `ASSIGNED`
   (`fleetctl event ASSIGNED --machine <slug> --chunk <chunk-id> --epic <epic> --gist "spawned <engine>"`).
4. **Brief.** For Codex, the argv pointer from the bounded verifier in step 3 is the first brief — do **not**
   re-send it; wait for `BOOT_READY` before any later steering. For other panes, deliver with
   `herdr agent prompt <chunk-id> "<pointer>"` (0.8.0: types AND submits in one call - the old
   `agent send` + `send-keys Enter` dance is gone; verify the prompt line is EMPTY first, the append trap
   in Hard rules still applies to a parked draft). **Brief-delivery gate (EVERY engine, not just codex -
   live incident 2026-08-15: an orchestrator died mid-send and its freshly spawned pane sat at Ctx 0,
   never briefed):** after delivering, confirm status flips to `working` (`agent prompt --wait --until
   working` does this in one call); a pane still idle on an empty prompt got NO brief - re-deliver
   (bounded, 2 tries) then ring. Never assume a sent brief arrived. A brief = **CONTEXT section** (varies per chunk:
   spec/bug/repro/files/constraints — write it as richly as you like) + DISCIPLINE BLOCK
   (fixed — copy it VERBATIM from REFERENCE.md, never freehand it)**. The block carries the whole chain:
   PLAN first (`superpowers:writing-plans`) → BUILD via `superpowers:subagent-driven-development` (TDD) →
   seam rule (point at `testing-anti-patterns.md`; a behavior-bearing chunk asserts the *observable effect
   at the real seam*, e.g. the repo's `e2e-*.test.ts` /rpc pattern — the goal actually appears — NOT that a
   mocked dispatch was called) → gates (CONCRETE commands, named: `bun run typecheck` 0,
   `verify:effect` 0, suites green) →
   **`git add -A ':!BRIEF.md' ':!REPORT.md' && git commit` before STOP, then report as
   `<slug>/<chunk-id>` with the verified remote SHA, draft PR URL, and committed recovery record; leave ready status and merge to the coordinator** (uncommitted worktree = UNFINISHED to the waiter). Claude
   panes get the skill NAMES (they
   have the Skill tool); codex/pi panes get the non-Claude variant with the discipline spelled out as text.
   **Live lesson (2026-07-02): a freehanded bug-fix brief had excellent context + a TDD sentence but never
   told the pane to plan or use subagent-driven development — rich context is NOT the discipline; ANY chunk
   shape (build, bug fix, refactor, spike) ends with the verbatim block.**
   **Skill availability + command triggering (2026-07-16, workbox lesson): a brief NEVER loads a skill by
   itself.** Skills resolve from the PANE's environment — `~/.claude/skills` of that machine+USER plus its
   installed plugins — not from the orchestrator's. Before any brief names a skill: (a) **probe the target
   env once per machine+user** (`ls ~/.claude/skills/<name>`; for a remote pane `ssh <target> 'ls
   ~/.claude/skills'` — the pane user's home, not yours) and cache the result in the ledger; (b) a named
   skill that's absent **silently degrades to prose** — the pane "sort of follows" the workflow with no
   gates loaded, which reads as compliance and isn't — so on a miss either sync skills to the box first or
   fall back to the non-Claude discipline variant (inline text works on every engine and every machine);
   (c) to **force-trigger** a skill/command in a claude pane, send the slash command as its OWN message
   (`agent prompt <chunk-id> "/skill-name <args>"`), never buried mid-paragraph, then `agent read`
   and confirm the command/skill banner appears before sending the follow-up context; plugin-namespaced
   skills (`superpowers:*`) additionally require that plugin installed under the pane's user — file-sync
   alone never provides them. Plan approved (the pane's written plan lands; AWAITING-DECISION design
   chunks: when the user's decision arrives) → emit `PLANNED`.
5. **Arm waiter + monitor.** For Codex, do this only after the bounded past-boot launch gate succeeds. Run the
   canonical background waiter from REFERENCE: `herdr agent wait <chunk-id> --timeout <ms>` (0.8.0: no
   flag = fires on `idle|done|blocked`, the full terminal set) supplies bounded backpressure, then
   `herdr agent get` payloads gate on `agent_status` in `idle|done` PLUS the commit-gate (a commit beyond
   `origin/main` or a dirty tree - status alone is never completion); `blocked` wakes route to the
   unblock path, not the gate. AND ensure the fleet **liveness monitor** loop is
   running (it sweeps this pane for stuck/errored/dead).
6. **Gate (orchestrator): CROSS-ENGINE CONSENSUS.** On idle, read the pane. Its commit and report should already emit `BUILT`. On `READY_UNCOMMITTED`, commit the pane's work and emit `BUILT`. Then run three passes:
   a. **Cross-engine review:** emit `IN_REVIEW`, then select a review-capable engine different from the builder. The reviewer reports every concrete finding with evidence. The orchestrator triages severity. A chunk never reviews or approves itself.
   b. **Reuse and simplicity pass:** reject hand-written code that an existing shared package owns. Mark unnecessary complexity for correction.
   c. `/review-all` → **seam check** (the
   `superpowers:requesting-code-review` task-reviewer rubric already asks *"tests verify real behavior, not
   mocks?"* — enforce it; heuristic: *delete the mock — if the test still passes, it tests the mock, not the
   code*; a behavior-bearing chunk with only mocked-dispatch tests is NOT done → send back) →
   `superpowers:receiving-code-review` judgment → one suitable fix agent, using the findings as its spec, for Critical/Important items →
   `superpowers:finishing-a-development-branch`.
   **Merge gate = consensus:** merge only when the cross-engine reviewer has zero unresolved must-fix AND the
   reuse pass is clean-or-fixed AND your judgment review passes. A capable third reviewer resolves builder-reviewer disagreement.
   Consensus pass → emit `GATED`. **Hold-tagged chunk: STOP here - the
   Held-chunks flow (bell + the owner's board answer) owns the merge decision.** Untagged (the default):
   merge **under the `main-merge` claim** - the ordered Merge-under-claim flow (claim/queue FIFO → rebase
   on main → LOCAL repo-root gate → squash-merge → emit `MERGED` → release); never merge outside it.
7. **Track + housekeep + FILE FOLLOW-UPS (2026-07-10, user rule).** Move the kanban card Todo→In Progress→Done; attach the PR. Append the chunk\u2019s decision line to the run map (see Run map). **Follow-up capture:** any concern a builder/reviewer/roaster raised that is NOT resolved within the chunk (fragile spot, "fix later", out-of-scope bug, deferred improvement) → file a repo issue labeled `follow-up` (title `[follow-up][<area>] <gist>`; body: source chunk, agent, what+why+suggested fix, severity) AT TRIAGE TIME, not batched, and link it from the card + run archive. **UAT capture (2026-07-22, user rule - repo contract in docs/playbooks/issue-labels.md):** any merged chunk whose behavior only a human on a real device/TestFlight build can confirm (widgets, Live Activities, push, entitlements, purchase flows, camera/mic, background modes, anything the dogfood pane cannot prove in sim) -> add concrete `- [ ]` verification steps + the PR link to the app's open `uat`-labeled issue, or create one (`--label uat --label device-verify`) when none is open; ONE `uat` issue per app per build window, extended not duplicated. The pre-ship human sweep is `gh issue list --label uat --state open` - a device-check ask that is not on a `uat` issue does not exist at build time. Sweeps: at every /review-all checkpoint scan recent chunk reports for un-filed concerns; before each final PR do a full-run sweep and list all follow-ups in the PR body under "Deferred concerns". Then **archive-then-close** the pane (see Housekeeping — NEVER close before archiving).
8. **Dogfood (tracer-bullet).** After a runtime-affecting merge, when test panes are quiescent, use the enabled
   `dogfood` lane from [fleet-routing.json](../fleet-routing.json). Run the app, exercise the chunk's new
   behavior + a core smoke, report → findings become **new kanban cards** linked to the chunk. Tracer
   report received → emit `DOGFOODED` (the chunk's final lifecycle stage).
9. **Fan out.** Spawn the next wave's *independent* chunks in parallel; sequence shared-file/reactor chunks.
