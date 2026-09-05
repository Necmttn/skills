---
name: improve-loop
description: Ship backlog items sequentially within one session until the stated budget or backlog ends. Use for an improve loop without herdr panes.
---

# Improve Loop - surplus tokens → merged PRs

One orchestrator, no herdr panes. Each iteration ships one ticket end-to-end,
then re-checks the budget and picks the next.

## Sources (in order - first non-empty wins; user can name one)

1. **Follow-up issues:** `gh issue list --label follow-up --state open` - pre-scoped by fleet
   gates, already carry source chunk + suggested fix.
2. **Existing /improve plans:** `plans/README.md` (or `advisor-plans/`) with TODO status - run
   `improve reconcile` first so you don't build stale plans.
3. **Board cards:** the repo's kanban backlog column (apps repo: noktadev org project 2).
4. **Fresh audit - EXPLICIT OPT-IN ONLY:** run `improve quick` only when the user's invocation
   pre-authorized it ("audit if the backlog is dry") or after asking. Sources 1-3 empty WITHOUT
   that authorization = the loop is DONE - report dry and stop. Never `deep` inside the loop.
   (Without this rule the loop manufactures its own fuel: reviews file follow-ups, follow-ups
   are source #1, and "dry = done" can never fire.)

Skip tickets that are: design-ambiguous (need the human - label them `needs-decision` and move
on), device-verify-only, or blocked-by. The loop ships what is shippable unattended.

**Fleet safety:** before any merge to main, check for a live fleet (fleetboard `/state`, fallback
`docs/superpowers/fleet-runs/ACTIVE.md`). Fleet live → honor the `main-merge` claim exactly like a
fleet orchestrator (claim → rebase → root gate → squash-merge → release), or stop at the open PR
and let the fleet's queue land it. Never race a fleet to main.

## Per-ticket loop

1. **Scope** (you): read the ticket + cited code. Write a self-contained brief with
   exact files, current-state excerpts, repo conventions with an
   exemplar, machine-checkable done criteria, escape hatch ("if X, STOP and report"). The
   `improve` skill's plan template is the standard. One sentence scope pin: deliver what the
   ticket asks, nothing wider.
2. **Worktree:** `git worktree add .claude/worktrees/<ticket> -b fix/<ticket> origin/main` +
   the repo's install (fresh worktrees don't share node_modules).
3. **Route** with the enabled lanes in `~/.ax/fleet-routing.json`, plus any user override
   recorded for this run. Match the ticket to a work class, verify the selected engine is
   available, and run it in the worktree with a self-contained prompt. Keep one ticket in
   flight because this loop is serial. Parallel work belongs in `fleet-ship`.
4. **Gate** (you, never delegated): use a review engine different from the executor.
   Ask the reviewer to report every concrete finding, then triage severity. Run the repo's real gates from the worktree: typecheck 0,
   `bun run test:vitest` green, new tests actually load and run (a wrong-framework test file
   passes typecheck and runs 0 tests).
5. **Ship:** conventional commit → push branch → `gh pr create` "Fixes #<ticket>" (capture the
   printed PR URL, never hardcode a number) → merge per repo convention. UAT-relevant behavior
   → checkbox + PR link on the open `uat` issue (docs/playbooks/issue-labels.md contract).
6. **Housekeep:** remove the worktree, file any NEW concern the review surfaced as a
   `follow-up` issue (it becomes future loop fuel), one-line ledger append to the session notes.

## Pacing + stop conditions

- **Budget directive** ("+500k"): track spend; stop when remaining < ~60k (enough to finish,
  not start). No directive: iterate until the source list is empty or the user interrupts.
- **Unattended pacing:** `/loop` dynamic mode - after each ticket, ScheduleWakeup ~20-30 min
  (or immediately if a lane is idle and budget is fat).
- **Dry = done:** 2 consecutive picks yielding no shippable ticket → wrap up: report shipped
  PRs, filed follow-ups, skipped-with-reasons. Never pad the queue with invented work.
- **Escalate to fleet-ship** when ≥3 independent tickets are unblocked and the machine is free -
  panes parallelize what this loop serializes.
