---
name: fleet-ship
description: Orchestrate parallel implementation across herdr panes for a backlog with independent chunks. Use when the user asks to ship multiple tasks as a fleet or run an unattended multi-agent build.
---

# Fleet Ship

Before accepting any completed task, read [Required tandem review](../herdr-agent-orchestration/references/tandem-review.md). This applies to every chunk, including copy, plans, and reports.

Before assignment, completion, rotation, or closure, read [Durable task delivery](../herdr-agent-orchestration/references/durable-delivery.md).
Workers publish their assigned branches and maintain draft PRs. The coordinator owns review and merge.

Run one fleet across isolated herdr panes. Plan dependency waves, route each chunk, review it, merge it, and verify it in use.

This file contains the shared contract. Read only the references required for the current phase or operating mode.

## Reference map

- Before task triage, child assignment, or recovery, read [task-control.md](references/task-control.md).

- Before connection checks, run registration, attention waits, or any merge, read [coordination-and-merge.md](references/coordination-and-merge.md).
- Before selecting engines, placing remote work, or processing lifecycle events, read [routing-and-placement.md](references/routing-and-placement.md). Treat [fleet-routing.json](fleet-routing.json) and recorded user overrides as the routing source of truth.
- Before creating the run map, starting a session, or assigning chunks, read [run-loop.md](references/run-loop.md).
- When writing pane briefs, read [pane-briefs.md](references/pane-briefs.md). When a lane has a special launch protocol, also read [lanes-and-launch.md](references/lanes-and-launch.md).
- While work runs, read [waiters-and-monitor.md](references/waiters-and-monitor.md) and [liveness-and-resources.md](references/liveness-and-resources.md).
- Before archiving, updating the ledger or kanban, or closing resources, read [archive-ledger-kanban.md](references/archive-ledger-kanban.md).
- Before dogfood or dead-pane recovery, read [dogfood-and-recovery.md](references/dogfood-and-recovery.md).
- For tandem or remote steward mode, read [tandem-and-steward.md](references/tandem-and-steward.md) and [resume-and-steward.md](references/resume-and-steward.md).
- Before rotation, read [rotation-and-sweep.md](references/rotation-and-sweep.md) and the rotation section in [resume-and-steward.md](references/resume-and-steward.md).
- When an unusual state creates doubt, read [invariants.md](references/invariants.md) before acting.

[REFERENCE.md](REFERENCE.md) remains a compatibility index for older callers.

## Start the run

1. Read the target repository instructions and the backlog source.
2. Triage each task. Record its output, acceptance, dependencies, conflicts, and focused children.
3. Verify the board connection and machine policy, register the fleet, and create its `fleet-<epic>` herdr session.
4. Create the run ledger and record the active routing policy and user overrides.
5. Render `fleet state <ledger> --live` before each wave. Spawn only ready chunks.

The run state lives in the ledger, fleetboard, git, and the run map. Rebuild state from these sources on each wake.
Use Fleetboard MCPHub tools for shared reads when available; use the joined machine's CLI identity for coordination writes.

## Shared chunk lifecycle

Each chunk moves through this sequence:

`ASSIGNED -> PLANNED -> BUILT -> IN_REVIEW -> GATED -> MERGED -> DOGFOODED`

- Give each build pane one isolated worktree and one focused brief.
- Require the pane to push its task branch, maintain its draft PR, and commit its recovery record.
- Verify the remote delivery receipt before accepting BUILT. Report actual gate results.
- Use both the completion waiter and the liveness monitor. A status change alone does not prove completion.
- Review with an engine different from the builder. The orchestrator resolves findings and owns the final gate.
- Merge only after the full review gate passes. Use the exclusive `main-merge` claim for rebase, root gate, merge, and push.
- Honor `hold:human` and `hold:central` tags at `GATED`. These tags are per-chunk exceptions to autonomous merge.
- Run tracer-bullet dogfood after each merge when the behavior can be exercised.

## Shared invariants

- Use one agent per worktree. Check current worktrees and active panes before each spawn.
- Never interrupt a working pane. Confirm an empty prompt before sending text.
- Use bare chunk names only on their local herdr server. Use `<machine>/<chunk>` on every shared record.
- Address remote servers through explicit `ssh <host> 'herdr ...'` commands.
- Record each resource when created. Close only exact resources recorded by this run.
- Archive a pane result before closing the pane. Closing destroys its transcript.
- Treat `idle`, `done`, waiter timeout, and wrapper exit as signals to inspect. Require git state, report output, and gate evidence.
- Keep repository scratch files out of commits. Add implementation paths explicitly or exclude `BRIEF.md` and `REPORT.md`.
- Run the complete verification matrix from the chunk plan. Run the repository root gate again under the merge claim.
- Preserve all user routing and hold decisions in the ledger so rotation cannot lose them.
- File unresolved review concerns when triaged. Add device-only checks to the current UAT issue.

## Completion

A fleet finishes only when all terminal chunks have a recorded outcome, all merged chunks have dogfood or a recorded limit, and all concerns have owners.

Then archive remaining pane results. Run ledger-based teardown. Verify that no owned resource remains. Deregister the fleet. Run the `wrap-up` skill last.
