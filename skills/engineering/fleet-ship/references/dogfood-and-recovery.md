# Dogfood and dead-pane recovery

## Dogfood (tracer-bullet) brief
> Dogfood ONE merged chunk on latest main. Build + run the app (start its datastore, daemon, web). Exercise
> <the chunk's new behavior> end-to-end + a core-flow smoke; capture repro evidence (screenshots/steps). Use
> the dogfood skill. Report as <report-name> with a structured findings list (what worked, what broke,
> repro). Do NOT fix - the orchestrator triages findings into kanban cards. If the local stack will not
> come up cleanly, that IS the top finding - report it.

Spawn dogfood panes on **sonnet** (`claude --model sonnet --dangerously-skip-permissions`); opus for
reactor-subtle merges; never fable (scoping/planning/review only).
Run dogfood only when test/build panes are quiescent (shared ports/DB collide).
> GATE dogfood panes on the REPORT FILE, not pane status: brief them to write findings to a known path (e.g. scratchpad/dogfood-output/report.md); the waiter polls for that file's existence. herdr status for app-driving panes flickers to `unknown` and breaks status-based waiters (a real 'stuck' — the loop went blind while the dogfood was actually done).

## Dead-pane rescue - the pane died on a usage limit and no handoff exists
Live case 2026-09-05: five codex panes stopped mid-task with `You've hit your usage limit ... try again at
<date>`; Claude had quota. A dead pane cannot write its handoff, so the successor rebuilds state from the
**transcript on disk** - it is the handoff carrier and it survives the pane.
- Codex: `~/.codex/sessions/YYYY/MM/DD/rollout-*-<session-id>.jsonl`; session id = `agent_session.value`
  from `herdr agent get <pane>`. Claude: `~/.claude/projects/<cwd-slug>/<session-id>.jsonl` (lanes need
  `CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1`, or the child pane saves no transcript).
- Also readable while the pane exists: `herdr agent read <pane> --source recent-unwrapped --lines 600`.
  A secret the owner pasted into the dead pane lives there - the successor reads it, never echoes it.
1. Classify from the tail: finished its turn (report lost only) vs died mid-task (rescue). `tokens.limit`
   on the dead engine tells you which engines are dry; pick a successor engine that is not.
2. Render the brief with the tracked tool - it does the transcript archaeology for you:
   `bun scripts/session-handoff.ts <pane|name|session-id> --out ~/.cache/herdr-rescue/<name>.md`
   (goal = first user message, every later user message = the steering, files edited, commands run,
   last assistant message = what it believed, LIVE git state = what is true, secrets redacted by
   pattern). Append the hard rules from the original brief and the remaining steps if you know them.
3. Spawn the successor in the SAME workspace and SAME worktree: `herdr tab create --workspace <ws>
   --cwd <wt> --label rescue:<name>-<engine>` -> `herdr agent start rescue-<name> --kind <engine>
   --pane <root_pane> -- <bypass flag>` (names: lowercase, digits, `-`, `_` only - a `.` is rejected) ->
   clear the trust prompt (`agent send-keys <n> Down Enter`) -> `agent prompt <n> "Read <brief> and
   execute it. You replace a pane that ran out of usage; reconstruct state from the transcript first."`
4. Rename the dead pane's tab `<label> MOVED -> rescue-<name> (<pane>)` so nobody prompts the corpse;
   close it only after the successor has read everything it needs (archive rule applies).
5. Re-arm the waiter and the monitor on the successor. Prevention is the `QUOTA_LOW` rung above: a pane
   asked to ROTATE at 10% left writes its own handoff and this section is never needed.
