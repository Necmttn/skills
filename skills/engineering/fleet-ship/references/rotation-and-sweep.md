# Rotation handoff and wake sweep

## Rotation handoff schema (pointers + fresh queries — only Known-blockers is prose)
```markdown
# Handoff: <epic> - rotation N
## Goal (pointer, not restated)
Run-map issue: <url>
## State snapshot (as of <ts>, derived fresh - not memory)
<paste `fleet state <ledger> --live` output verbatim - chunks, checklist, open items, live, log tail>
- Machine: <slug> (role: primary orchestrator | steward - stewards always fill this)
- Ledger: <path> (session fleet-<epic>) - last event: "<verbatim>"
- Kanban: <url> - Todo:N InProgress:N Done:N
- Fleetboard claims held: <list|none> (steward: also claims just released at exit)
- Hold-tagged chunks left queued (never spawned - honor the hold): <list|none>
- Fleet-tab panes: <machine-slug>/<chunk-id> (<pane_id>): <status> each
- Event log: last reconciled seq <cursor> (from the ledger) - unreconciled lifecycle events since it
- Signals fallback file: <path> - unreconciled offline DONE|BLOCKED|ERROR lines
## In-flight per chunk (unmerged only)
- <machine-slug>/<chunk-id>: worktree, branch, pane <machine-slug>/<chunk-id> (<pane_id>), stage,
  waiter/monitor armed y/n
## Active steering overrides (must survive rotation)
## Open bell items / unresolved human asks
## Known blockers (ONLY freeform section)
## Resume checklist (successor's first 5 actions)
1. cat <ledger>  2. kanban query  3. herdr agent list  4. fleetctl heartbeat  5. reconcile in-flight vs 1-3
```
ONE schema, both roles: a steward's rotation handoff AND its exit-on-empty handoff use THIS schema - the
Machine + hold-tag lines are what a steward adds; triggers + successor protocol are the orchestrator's
verbatim (a successor steward re-derives from the board + local herdr state, same as any successor).
Full rationale + sources: `docs/research/orchestrator-context-reduction.md` (apps repo).

## Sweep checklist (each wake)
1. `herdr agent list` locally plus `ssh <host> 'herdr agent list'` per remote machine, and
   `git worktree list` on each target - map state.
2. For the woken pane: read → finished? gate (`/review-all` + judgment) → merge → move card → dogfood.
   Blocked? read the blocker, unblock.
3. Re-arm waiters for still-working panes; spawn next-wave independent chunks (engine-routed).
4. **Woken by an `ERRORED:`/`STUCK:`/`DEAD:` from the liveness monitor?** Read that pane's tail → classify
   (real long compile → re-arm, leave it; frozen/errored → close dead pane, re-spawn on fallback engine in the
   same worktree, re-arm waiter + monitor). Confirm the monitor loop is still running; re-arm it if reaped.
5. Update the ledger (`.superpowers/sdd/…progress.md`) - survives compaction; trust it + `git log` over memory.

## Vitest pool on this box
Do NOT pass `--pool=threads --poolOptions.threads.singleThread` to force worker-spawn under EAGAIN — it DISABLES vitest isolation, so jsdom/global state leaks across files and web suites throw false `found multiple elements` failures (verified on unmodified main). Use the DEFAULT run (isolated forks). If the box is EAGAIN-starved, reduce concurrency (fewer live panes) rather than singleThread.
