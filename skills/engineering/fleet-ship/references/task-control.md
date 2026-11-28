# Task control and access recovery

The task ID stays the same when a session changes. The graph holds the plan. The ledger holds results.

## Triage before assignment

1. Record the task's acceptance and required output keys, such as `commit`, `report`, or `pr`.
2. Select the repository, lane, and model from the active routing policy and user overrides.
3. Split independent work into focused children. Each child names `parent`. Use `deps` for execution order.
4. Validate the graph. Run `bun scripts/fleet.ts graph check <epic-dir>`.
5. Read `bun scripts/fleet.ts tasks <epic-dir>` and `next <epic-dir>` before assignment.

The task view shows queued children and unfinished children. An idle parent does not mean its children finish.
The orchestrator starts ready children and reviews their results. This version does not start sessions automatically.

## Enable verified control for a new run

Set `"control": "verified"` in `graph.json`. Existing ledgers retain their mode. Start a new epic for migration.

Each chunk can add these fields:

```json
{
  "parent": "parent-id",
  "outputs": ["commit", "report"],
  "required_access": ["write", "git", "herdr", "network"]
}
```

Select only required access. The default requires worktree writes and Git metadata writes.
Create a new unique `attempt` token per session. Record `session` with all lifecycle events after assignment.
Keep the same subject for one task. The token, not a pane name, identifies the attempt.

## Prove access inside the affected session

After launch, resume, or recovery, run this through the affected agent's command tool:

```sh
python3 <skill-dir>/scripts/access-probe.py --cwd <worktree> --attempt <token> --session <session-id>
```

Add `--herdr-socket <path>` when required. Add `--network-url <required-service-url>` when required.
The probe creates and removes temporary files in the worktree and Git metadata directory.
It tests socket connection and the supplied HTTP target when specified. Omitted tests do not prove access.

Record the returned keys with `fleet log <epic-dir> fleet.access.probed <machine/task> key=value ...`.
Boolean results use `true` or `false`. Quote values with spaces. The probe output has `origin=agent`.
Record `spawned`, then the probe, then `building`. `building` requires passing results for this attempt and session.

A host launcher test does not prove agent access. A launch flag does not prove effective runtime policy.
`BOOT_READY` proves the launch turn runs. It does not prove access.

## Recovery

Record `blocked` with one reason: `permission`, `auth`, `network`, `runtime`, `quota`, `dependency`, or `human`.
Record failure details in `detail`. Preserve commits, reports, worktree paths, and the original attempt events.

For an access failure, repair the selected runtime policy and repeat the probe inside that session.
Resume `building` only after a newer passing probe. Repeated permission failure does not justify model escalation.
When a session is dead, confirm the old pane stops before replacement. Keep the worktree and task ID.
The coordinator records `blocked reason=runtime` with the old attempt identity and observed failure before replacement.
Attempt tokens prevent accidental stale reports. They do not authenticate a writer with ledger access.
The new attempt supplies `supersedes=<old-token>` and `replacement_reason=<detail>`.
Resume from `blocked` or `error` through `building`. A new attempt requires a new passing probe.
A superseded attempt cannot report completion. A human hold does not permit session replacement.

Freeze graph edits during a lifecycle write. Every coordinator and pane uses the CLI directory target.
Direct ledger-file writes inside a verified epic are refused, including file symlinks.

Verified writes use an exclusive `.write-lock` directory for validation and append on one shared filesystem.
A second writer receives an error and can retry after the first command finishes.
After a crash, verify that the writer stops before removing its lock. Never remove a live writer's lock.
Separate machine copies need fleetboard claims and one coordinator. This lock does not provide distributed consensus.

## Review and completion

`built` requires every configured output key. Verify paths and commit contents before accepting the report.
Record `in_review commit=<sha>` for the actual worktree commit. Record the same commit on `gated` and `merged`.
After a change, run verification and review again. The ledger refuses a gate based on the previous review.
Check `git rev-parse HEAD` immediately before logging the gate and merge. A caller-supplied SHA is not a Git query.
For a human hold, record `hold=approved approval_commit=<reviewed-sha>` only after the owner's approval.
A parent cannot merge while a child remains unfinished. Queued and closed-before-merge children remain unfinished.

Archive the completed attempt's report before closing its idle pane. Keep the worktree until review and merge finish.
Honor the existing resource ledger and exact ownership checks for cleanup.

Completion requires accepted task outputs, review of the current commit, and a recorded result for every child.
The permission-reset source remains an external investigation. This control detects failed access; it does not repair Codex.
