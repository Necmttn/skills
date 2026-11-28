# Context, rotation, and steward mode

## Context hygiene (you, the orchestrator) - keep yourself clean + resumable
Your state lives in the **ledger + kanban + git**, NOT your context. So you survive compaction and a fresh
orchestrator can resume from those alone.
- **Per wake, re-derive from sources of truth** - FIRST `fleet state <ledger> --live`
  (one view: chunks, checklist, open items, orphans, action log), then `gh project item-list` and
  `git log` only for what the view cannot answer - do NOT trust memory, and do NOT scan panes.
- **Read pane *tails* only** (`agent read --lines 30`), never full transcripts. Never `cat` a subagent
  `.output` transcript into context.
- **Offload bulk to files:** diffs via `review-package`, pane reports + briefs as files, review verdicts
  returned terse. Read the *verdict*, not the diff.
- **Each wake is small + stateless:** render the view → gate (`/review-all`) → merge → move card → spawn
  next → append one ledger event (`fleet log`) → done. Don't accumulate; the board + ledger are the memory.
- **Prompt hygiene when parking (2026-07-10):** never leave unsubmitted draft text on your prompt line when
  you yield/idle - supervisors and humans steer you through that line, and a watchdog that finds text there
  must defer its message (live lesson: a starvation steering was correctly deferred for a full cycle because
  the orchestrator parked with a half-typed draft). Submit or clear before yielding.
- Spawn the *building* on panes; keep heavy reading/searching in **subagents** (they return conclusions,
  not file dumps), so your window holds coordination only - and those dispatches are mechanical, so they
  carry an explicit enabled model from the active routing file and user overrides.

## Orchestrator rotation — proactive, not incident-driven (2026-07-16)
Orchestrator main-loops were ~78% of a measured 2-week fleet spend (ax cost split) — cost per wake grows
with window size, so cap the window by ROTATING on schedule instead of riding to auto-compact (research +
sources: `docs/research/orchestrator-context-reduction.md` in the apps repo).
- **Triggers (single-condition each, never ANDed — the 954k livelock came from conjoined preconditions):**
  (a) ~70-75% of context window (leaves room to write the handoff BEFORE auto-compact can fire mid-handoff);
  (b) 4-6h of active wakes as a hard wall-clock ceiling; (c) any rotation-blocking cause observed 2 cycles
  in a row = incident, rotate now; (d) user says "rotate" — immediate.
- **Rotation is ONE atomic instruction:** write the handoff doc + commit + push + update the draft PR + verify the delivery receipt + park with an empty prompt — never
  a sequence a watchdog must observe from outside.
- **Handoff = pointers + fresh query results, never narrative summary** (schema in REFERENCE.md). The
  successor gets the same SOURCES the predecessor had (ledger path, kanban, agent list, event-log
  cursor + fallback signals file,
  steering overrides), not the predecessor's interpretation; the only prose section is Known-blockers.
- **Successor protocol:** treat every snapshot field as stale — re-run the command behind it; reconcile
  (orphan sweep) before spawning; re-arm waiters + monitor (process-local, never inherited); register on
  fleetboard as a new instance; only then read Known-blockers.
- Keep the handoff REFRESHED as part of parking (existing hard rule) so an unplanned death degrades into a
  planned rotation.

## Steward mode - on-demand per-machine orchestrator (skills#30; spec #24 + #6)
A **steward** is this skill's orchestrator run ON a non-primary machine: spawned when the Mac
orchestrator's scheduler assigns chunks to that machine (the steward is the assignment TARGET - the
placement interface/algorithm stays on the Mac and out of scope here), gone when its queue empties.
Idle machines run ONLY the heartbeat daemon - no idle steward stays resident.
- **Division of labor (spec #6, exact):** the **Mac orchestrator keeps** wave planning, chunk-to-machine
  placement, hold tagging, kanban/run-map upkeep, dogfood triggering, and the human interface. The
  **steward runs the FULL fleet-ship workflow locally** on its own machine: worktrees, pane spawn/brief,
  idle-waiters + the liveness monitor, the cross-model consensus gate (on its OWN machine, BEFORE
  claiming), and the merge (under the `main-merge` claim like any orchestrator - the Merge-under-claim
  flow, TTL'd + FIFO).
- **Locality is the point:** waiters, monitor loops, and gates ALWAYS run on the steward's own machine -
  NEVER held open over ssh (a held-open remote loop dies with the connection; that fragility is why
  steward mode exists). ssh from the Mac stays for one-shot reads/spawns only. The monitor's "whole
  fleet" scope reads per-machine in steward mode: each steward runs ONE monitor loop covering ITS panes.
- **Events, not cards:** the steward emits the lifecycle stages it owns (`ASSIGNED → … → MERGED`, always
  `--machine <slug>` - see Child→parent lifecycle events); `BUILT` is pane-pushed by the discipline
  block's SIGNAL STEP, so the steward emits BUILT itself ONLY on `READY_UNCOMMITTED` (never a duplicate);
  `DOGFOODED` stays Mac-emitted (dogfood triggering is a kept duty). The steward DOES file `follow-up`
  issues at its own gate triage (its gate, its findings); but the Mac reconciles kanban cards + run map
  from the event log on its wakes - a steward never edits cards or the map.
- **Hold tags honored (skills#33):** the hold tag arrives in the chunk's queue entry at assignment. The
  steward runs the held chunk's FULL workflow but follows Held chunks above: stop at `GATED`, bell with
  `<slug>/<chunk-id>` + verdict + link, `✋` pending the owner's answer; merge (under claim) only on
  approve, send back on reject. A chunk still awaiting its answer at rotation/exit is listed in the handoff.
- **Rotation - same policy, VERBATIM:** the Orchestrator-rotation triggers above apply to stewards
  unchanged (~70-75% context, 4-6h wall clock, 2 same-cause blocked cycles, user says rotate), and the
  same successor protocol holds - the successor steward re-derives from the board + local herdr state.
  ONE rotation policy; steward mode does not fork a second one.
- **Exit-on-empty:** queue empty → ledger-driven teardown-verify (Resource ledger rules) → write the
  rotation handoff (the REFERENCE schema, extended with machine slug + held-claim state) → confirm the
  last chunk's terminal lifecycle event is on the board → `fleetctl deregister` → park/exit.
- **Naming (#26 rules, unchanged):** local herdr names stay bare (`<chunk-id>`; the steward's own pane is
  `steward:<epic>`), tab `fleet:<epic>@<slug>`, and EVERY off-machine surface - events, ledgers, reports,
  attention/bell lines, archives, handoffs - says `<slug>/<chunk-id>`.
Spawn-on-assign contract + brief template: REFERENCE.md 'Steward brief'.
