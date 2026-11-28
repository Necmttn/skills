# Pane brief patterns

Before writing a brief, read [Durable task delivery](../../herdr-agent-orchestration/references/durable-delivery.md).

## Pane briefs = CONTEXT section + DISCIPLINE BLOCK
Every brief has two parts. The **CONTEXT section** varies per chunk (spec, bug + repro, files, constraints,
preferred fix, invariants) - write it as richly as the chunk deserves. The **DISCIPLINE BLOCK** is FIXED -
copy the matching variant below verbatim onto the end of EVERY brief, whatever the chunk shape (build, bug
fix, refactor, spike). Live lesson (2026-07-02): a freehanded bug-fix brief had excellent context and even a
TDD sentence, but never told the pane to plan first or use subagent-driven development - the pane ran
unstructured. Rich context does not substitute for the block; the block is what makes panes run the chain.

### Verified task control

For a verified epic, prepend the task ID, session ID, unique attempt token, output keys, and access probe command.
Require the probe through the pane command tool before implementation and after resume.
Read [task-control.md](task-control.md) for the probe and lifecycle event fields.
The orchestrator records the results before `building`. A failed probe ends the implementation turn with a blocker report.

### Skill availability probe (run BEFORE choosing the brief variant)
A brief never loads a skill - the pane resolves skills from ITS OWN machine+user environment. Per
machine+user (once per fleet run, ledger-cached):
- probe: `ls ~/.claude/skills` locally, or `ssh <target> 'ls ~/.claude/skills'` for a remote pane
  (the PANE user's home). Plugin-namespaced skills (`superpowers:*`, `caveman:*`) need the plugin
  installed under that user - a file listing won't show them; check `claude plugins list` there if in doubt.
- every skill the Claude-variant block names must be present; ANY miss -> use the non-Claude variant
  (inline discipline) for that pane, or sync skills to the box first and re-probe.
- force-triggering a skill/command in a claude pane: send the slash command as its OWN message -
  `herdr agent prompt <name> "/skill-name <args>"` - then
  `agent read` to confirm the command/skill banner loaded before sending follow-up context. A skill
  named mid-paragraph in a long brief is advisory prose, not a trigger. For a remote pane, execute each
  of those commands separately as `ssh <host> 'herdr ...'`.
- failure mode this prevents (2026-07-16 workbox): a remote pane briefed with skill names it didn't
  have "followed along" without plan/TDD/verification gates - output looked compliant, wasn't.

### Discipline block - Claude panes (fable/opus/sonnet; they have the Skill tool - name the skills)
> SCOPE PIN: deliver exactly what the chunk spec asks, at the scope intended; if a better approach or an
> adjacent improvement exists, note it in ONE sentence in REPORT.md and continue as briefed - never widen,
> narrow, or transform the chunk.
> WORKFLOW (mandatory): FIRST invoke superpowers:writing-plans and write a short plan (decompose into tasks,
> name files+tests, sequence). THEN build with superpowers:subagent-driven-development - strict TDD per task,
> failing test FIRST (red), then green, then refactor. SEAM RULE (superpowers testing-anti-patterns.md): mock
> ONLY non-deterministic leaves (model/LLM, clock, net), NEVER the code path this chunk is named after; add
> one test asserting the real observable effect at the real seam, not that a mocked dispatch was called
> (delete-the-mock heuristic). SUBAGENT ROUTING (efficient-dispatch): every implementer/mechanical subagent
> you dispatch selects an explicit enabled model from the active routing policy and user overrides;
> select independent reviewers from the same policy. Preserve all review-only lane restrictions.
> WORKTREE GUARD: you and EVERY subagent you dispatch work ONLY in this worktree
> (pwd must match it before any git command); NEVER cd to or commit in the primary checkout - two live
> incidents (2026-07-04/05) had task subagents commit to main's checkout (recovered by cherry-pick + reset,
> uncommitted work at risk). Run gates FROM the worktree too (a gate run from the main checkout silently
> tests the wrong tree). GATES before done (concrete commands only - the verification meta-skill is retired): <repo gates,
> e.g. bun run typecheck 0, bun run verify:effect 0, named suites green - capture tsc's REAL exit code, never
> pipe it through tail/grep before checking $? (a piped exit masked a real TS error twice)>. Then run
> git add -A ':!BRIEF.md' ':!REPORT.md' && git commit
> (one conventional commit; worktree-root scratch files never ship - and an uncommitted worktree is treated
> as UNFINISHED), then publish and report as
> `<report-name>`: commit SHA + test summary + concerns. Push your assigned branch, update its draft PR,
> commit the recovery record, and verify the remote delivery receipt before STOP. The orchestrator owns review and merge. SIGNAL STEP (mandatory, LAST, even on failure):
> emit the lifecycle event - on DONE (work committed) run `bun ~/Projects/fleetboard/fleetctl.ts event
> BUILT --machine <machine-slug> --chunk <chunk-id> --gist "<one-line gist>"` (DONE maps to BUILT after the verified remote delivery receipt); on BLOCKED/ERROR there is no lifecycle stage - ring
> `bun ~/Projects/fleetboard/fleetctl.ts attn <fleet-id> "<report-name> BLOCKED|ERROR: <one-line gist>"`
> and write the detail + what you need into REPORT.md at the worktree root. FALLBACK only when the board
> is unreachable (the fleetctl command exits non-zero): append one line
> `date -Iseconds` + " <report-name> DONE|BLOCKED|ERROR <one-line gist>" to <signals-path>. Stopping
> without signaling means the orchestrator may never see your result.

### Discipline block - non-Claude panes (codex/pi; no Skill tool - same discipline spelled out)
> SCOPE PIN: deliver exactly what the chunk spec asks, at the scope intended; if a better approach or an
> adjacent improvement exists, note it in ONE sentence in REPORT.md and continue as briefed - never widen,
> narrow, or transform the chunk.
> WORKFLOW (mandatory): FIRST write a short plan before touching code (decompose into tasks, name files+tests,
> sequence). THEN strict TDD per task: write the failing test FIRST (<repo test framework note, e.g. vitest -
> import from "vitest", NO bun:test, no toStartWith>), run it and see it fail, make it pass, refactor. SEAM
> RULE: mock ONLY non-deterministic leaves (model/LLM, clock, net), NEVER the code path this chunk is named
> after; add one test asserting the real observable effect at the real seam, not that a mocked dispatch was
> called (if the test still passes with the mock removed, it tests nothing). Read CLAUDE.md for repo
> conventions. WORKTREE GUARD: work ONLY in this worktree; never cd to or commit in the primary checkout;
> run gates from the worktree. GATES before done: <repo gates, real exit codes - never pipe tsc through
> tail/grep before checking $?>. Then run git add -A ':!BRIEF.md' ':!REPORT.md' && git commit (one
> conventional commit; worktree-root scratch never ships - and an uncommitted worktree is treated as
> UNFINISHED), then publish and report as `<report-name>`: commit SHA + test
> summary + concerns.
> Push your assigned branch, update its draft PR, commit the recovery record, and verify the remote delivery receipt
> before STOP. The orchestrator owns review and merge. SIGNAL
> STEP (mandatory, LAST, even on failure): emit the lifecycle event - on DONE (work committed) run
> `bun ~/Projects/fleetboard/fleetctl.ts event BUILT --machine <machine-slug> --chunk <chunk-id> --gist
> "<one-line gist>"` (DONE maps to BUILT after the verified remote delivery receipt); on BLOCKED/ERROR there is no lifecycle stage - ring
> `bun ~/Projects/fleetboard/fleetctl.ts attn <fleet-id> "<report-name> BLOCKED|ERROR: <one-line gist>"`
> and write the detail + what you need into REPORT.md at the worktree root. FALLBACK only when the board
> is unreachable (the fleetctl command exits non-zero): append one line `date -Iseconds` + " <report-name>
> DONE|BLOCKED|ERROR <one-line gist>" to <signals-path>. Stopping without signaling means the orchestrator
> may never see your result.

## Build-pane brief template (one line - no newlines/apostrophes; deliver via `agent prompt`)
Example of CONTEXT + block fused for a standard build chunk; for other shapes (bug fix, refactor) write your
own context and append the block above.
> Act as a focused implementer for ONE chunk. Read <goal-brief path> (ship-style + chunk specs). Your
> chunk: local herdr name <ID>, external report name <report-name> - <objective>. You are ALREADY in the
> isolated worktree on branch <branch> off main; work
> here. FIRST write a short plan (decompose into tasks, name files+tests, sequence) - claude panes: use
> superpowers:writing-plans. THEN build test-first per task (red→green→refactor) - claude panes: use
> superpowers:subagent-driven-development. SEAM RULE: mock ONLY non-deterministic leaves (model/LLM, clock,
> net) - NEVER the code path this chunk is named after; if the behavior is user/agent-visible, add one test
> that asserts the real observable effect (e.g. a goal actually appears) at the real seam, not that a mocked
> dispatch was called (delete-the-mock heuristic: if the test still passes with the mock removed, it tests
> nothing). Gates before done: bun run typecheck exits 0, bun run
> verify:effect 0 errors, the <named> suites green. Keep <invariant, e.g. daemon-mode> unchanged. Then
> COMMIT your work on the branch, publish the delivery receipt, then report commit SHAs, a test
> summary, concerns, verified remote SHA, draft PR URL, and recovery record path. Push the assigned branch
> and update its draft PR before STOP. The orchestrator handles review and merge. Begin now.
