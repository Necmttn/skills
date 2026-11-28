# Operational invariants

## Hard rules (live-dogfood lessons)
- **One agent per worktree.** Map before spawning. **Never interrupt a `working` pane;** confirm an empty
  prompt line before any `agent prompt`.
- **Typed text APPENDS to whatever is on the prompt line (verified live 2026-07-17); NEVER prompt onto a
  non-empty line.** The 2026-07-10 "replaces" reading was wrong: under append, steering a pane that holds
  a parked draft CORRUPTS it by concatenation, which is what that incident actually showed. A bare
  `send-keys Enter` on a human-typed parked draft still cannot be trusted to submit it; verify status flips
  to `working` after EVERY submit, never assume. Correct parked-draft submit protocol (0.8.0 commands):
  (1) `agent read` to capture + log the draft, (2) `agent send-keys <t> Ctrl+U`, then fresh-read to confirm
  an empty prompt, (3) `agent prompt <t> "<full intended text>" --wait` and (4) confirm status flipped to
  `working`. Only then send your own steering as the next message.
- **Name everything locally; qualify everything externally.** `agent start <chunk-id>` — the herdr NAME is
  the bare chunk id, unique only inside that server's own agent table (never generic like `codex`: detected
  labels are also targets → ambiguous locally). ALL `herdr agent *` commands (get/read/prompt/wait/rename/
  focus/attach) accept that bare local NAME. Pane id is required ONLY for `herdr pane *`
  (send-text/send-keys/run/close/wait-output) — resolve on that server:
  `herdr agent get <chunk-id> | jq -r .result.agent.pane_id`. Every reference that leaves the machine —
  ledger, kanban card, run map, lifecycle/signal/monitor event, `fleetctl attn` line, run archive, rotation
  handoff, and report to the human — MUST use `<machine-slug>/<chunk-id>`. Human reports say
  `<machine-slug>/<chunk-id> (<pane_id>)`, never a bare name or pane id.
- **There is no cross-host herdr namespace.** Two servers may both have a bare agent named `sdk-migrate`;
  herdr detects no collision, so recording or driving bare `sdk-migrate` across machines can silently
  attribute work to the wrong pane. Prevention is the pair above: qualify every off-machine reference, and
  drive another server only as `ssh <host> 'herdr <subcommand> ...'`, with the host explicit at each call
  site. Never point a local client at a remote socket or write `herdr --remote <host> agent ...`;
  `--remote` only opens the interactive UI attach and is not composable with driving subcommands.
- **Four-level placement: session=fleet run · workspace=`<epic>` · tab=machine · pane=chunk.** Every
  fleet resource lives in the run's own herdr session `fleet-<epic>` (Setup step 7), never in the human's
  default session - so no fleet pane can land in an interactive tab, and one `session stop` ends the run.
  Inside it: one `<epic>` workspace, one `fleet:<epic>` tab on primary / `fleet:<epic>@<slug>` per
  non-primary machine, bare-named chunk panes in that tab. Prefix EVERY driving command with
  `--session fleet-<epic>`; the orchestrator's own pane is the only bare `herdr` target.
  **Retrofit/moves (dogfooded on a LIVE working codex pane — survives untouched):** `herdr pane move <pane_id>
  --tab <tab_id>` (existing tab) / `--new-tab --workspace <ws> --label TEXT` / `--new-workspace --label TEXT
  --tab-label TEXT` (creates workspace+tab+moves in one command; use `--no-focus`). CRITICAL: the pane_id
  CHANGES on move (wV:pC → w0:p1) but the agent NAME resolves seamlessly across it — one more reason waiters
  and every reference must target the NAME; any pane-id-addressed waiter dies silently on a move (re-arm by
  name).
- **Idle != done — and `done`, not `idle`, is how panes often END.** Codex chunks finish in status `done` (terminal); gate on polled `agent get` payloads in `idle|done`, never `= idle` alone (else the waiter loops past a finished pane to TIMEOUT). 0.8.0 retired the old workaround: `agent wait <t>` with no flag matches `idle|done|blocked`, and `--until done` is a first-class target - but the STATUS is still only the wake, never the gate. A pane can finish **gated-green but uncommitted** → gate on stable-idle AND (commit OR dirty tree); on idle+dirty the orchestrator commits the pane's work itself (`READY_UNCOMMITTED`). See REFERENCE 'Refinement 2'.
- **Idle != done (background-shell flap).** A pane reports idle/`done` while merely *holding on a background shell* (a test suite,
  a forked review). Gate on a REAL signal: a **commit beyond `origin/main`** + a final report/STOP - not bare
  idle. Make the waiter **commit-gated** (re-arm until a commit appears). Live lesson: a pane mid `+2292/-11510`
  with the suite running flapped `idle`→`working`, storming the naive idle-waiter.
- **Non-Claude panes miss repo conventions Claude Code auto-absorbs — point them at CLAUDE.md; the gate catches the rest.** Grok wrote
  `import from "bun:test"` + `toStartWith` in a vitest repo: **typecheck + verify:effect PASSED**, but the
  test file failed to load → 0 tests ran. So (a) name the repo's test framework + matcher set in the brief
  (e.g. "vitest, import from 'vitest', no bun:test/toStartWith"); (b) the orchestrator's gate must
  **actually run the new tests** - typecheck/verify alone pass over a non-loading or wrong-matcher test.
- **Gate completeness: enumerate the FULL verification matrix, per chunk, from the plan (2026-07-10).** A gate
  once ran only a boot test on a multi-scheme app and passed a chunk the plan gated on 4 schemes. The gate
  step must LIST what the plan's phase names (every scheme, every suite, sim build, screenshots) and check
  each off - "some test ran green" is not a gate.
- **Liveness = branch commits, not board deltas (2026-07-10).** Any monitor/waiter/watchdog deciding
  starved/stuck/unresponsive must check recent COMMITS on the fleet's branches before flagging - gh-closed
  deltas batch behind gate queues (a watchdog false-alarmed 6x in one night on that signal alone; adding a
  commits-alive check eliminated them).
- **A safety protocol must have AUTHORITY to cause its own preconditions (2026-07-10 rotation livelock).**
  The orchestrator context-rotation protocol required (fresh handoff) AND (idle + empty prompt) - the
  watchdog could only wait for both, they never aligned, and a human had to rotate manually at 954k ctx.
  When designing any monitor-triggered maneuver: every precondition needs either an action that CAUSES it
  (submit the blocking draft after logging it; order "checkpoint + park empty" as ONE atomic instruction)
  or a hard-ceiling override; freshness checks compare against content (newer than last state commit),
  never wall-clock windows; and 2 consecutive same-cause blocked cycles = an incident, not patience.
  Orchestrators: keep the handoff refreshed as part of PARKING, not as a favor when asked.
- **Green != correct — enforce SEAM discipline (define_view dogfood lesson).** A chunk shipped 31 green unit
  tests yet the feature hung in prod because they **mocked the dispatch (`CreateGoal`) — the behavior under
  test**; "green" meant "called the mock." The rules already existed (`testing-anti-patterns.md` + both review
  rubrics ask *"tests verify real behavior, not mocks?"*) — the miss was not wiring them into the fleet. So:
  (a) every brief names the seam rule + points at `testing-anti-patterns.md`; (b) the gate runs the seam check
  (delete-the-mock heuristic + task-reviewer rubric) and REJECTS behavior-bearing chunks whose tests mock their
  own dispatch; (c) such chunks carry a real-seam acceptance assertion (mock only non-deterministic leaves).
  UAT/dogfood is the backstop, not the primary catch.
- **Never close a pane before archiving its result.** `close` is where the transcript dies (no herdr export; session-attach not guaranteed post-close). Capture `agent read --source recent` → the git-tracked run archive (`docs/superpowers/fleet-runs/<epic>.md`) FIRST, then close. The archive — not the live pane — is the restorable record.
- **Housekeep ONLY worktrees THIS run created — never pattern-match names.** Same law for herdr panes/tabs - close from the ledger's `fleet.resource.minted` events (see Housekeeping: Resource ledger), never by label pattern. Track each worktree you `git worktree add` (by exact path) and remove only those. A broad `grep`/regex over `git worktree list` WILL catch other sessions' parked branches (live lesson: a cleanup regex removed byo-cloudflare/channels/fix-* worktrees from prior streams). Committed work survives on the branch (recreate with `git worktree add <path> <branch>`), but **uncommitted edits in someone's idle worktree are lost**. Before removing ANY worktree you didn't just create: confirm no live agent is cwd'd there AND it has no uncommitted changes (`git -C <wt> status --porcelain`).
- **Orchestrator gates the merge** - panes never auto-merge to main (checkpoint + avoid collisions).
- **Never brief `git add -A` while worktree-root scratch exists (live lesson - BRIEF.md/REPORT.md shipped to main twice).** Pane briefs and reports live at the worktree root; `add -A` commits them, the squash-merge lands them on main, and every later worktree "inherits" a stale brief. Fix: gitignore the scratch names (`/BRIEF.md`, `/REPORT.md`) in the repo once, AND write briefs with explicit `git add <paths>` or `git add -A ':!BRIEF.md' ':!REPORT.md'`. Gate check: the review diff must not contain the brief/report files.
- **Long briefs travel as files, not keystrokes (2026-07-10 API-drop lessons).** Spawning/briefing with a
  large prompt over `agent prompt` during API instability drops mid-stream and leaves half-briefed panes +
  stale drafts. Write the brief to the worktree as BRIEF.md and SEND A SHORT POINTER ("read BRIEF.md and
  execute"); same for any steering over ~10 lines.
- **Waiter timeout != stuck: verify liveness before acting (2026-07-10).** Commit-gated waiters time out
  under legitimately long chunks (a pane on task 8 with 8 commits got flagged twice). On waiter exit:
  check pane status + recent commits FIRST; alive -> re-arm with a longer timeout (or require heartbeat
  commits in the brief); only dead/commit-silent panes get the stuck treatment. An "API Error: Connection
  closed mid-response" tail + clean worktree = RECOVERABLE mid-turn drop: nudge the same pane, don't respawn.
- **A wrapper agent completing is NOT a review verdict (2026-07-10).** Review-wrapper subagents drop under
  API instability and can return without a verdict; the gate must check a verdict EXISTS, and on wrapper
  failure fall back to direct CLI (`codex review` / `grok` via Bash), logging the wrapper failure. Never
  count a wrapper's clean exit as a PASS.
- **Event-driven, not timed.** Canonical background waiters use `herdr agent wait` only for bounded
  backpressure; polled `agent get` status plus git state is the completion gate. `send_later`/
  `ScheduleWakeup` may be unavailable (no CCR session). If herdr can't track an engine's status, fall that
  chunk back to one it can (codex/claude). **Engines run out of credits/quota mid-run** (grok hit a
  `403: run out of credits`, pane frozen) - detect via a pane read, close the dead pane, and re-spawn the
  chunk on a compatible enabled engine from the active routing policy in the SAME already-installed worktree. Verify agent access before work resumes. Keep >1 lane funded.
  **The idle-waiter will NOT catch a frozen/errored pane** (it never goes idle) - the **liveness monitor** (above) is the
  proactive spine that catches it. Always run BOTH per active pane: the git-state waiter for *done*, the monitor for *stuck/errored/dead*.
- **Parallelize only within a wave where chunks don't share files.** **Verify "already done" claims**
  against current code before building (recent merges shift things).

See [REFERENCE.md](../REFERENCE.md) for brief templates, kanban `gh` commands, the waiter script, engine flags.

- Artifacts the owner may want to see again (prototypes, HTML concepts, demo bundles, review galleries) live in the repo and are committed before any report names them. A doc, brief, or handoff never points at `/tmp` or `/private/tmp`; a lane that reports such a path gets it copied into the repo by the orchestrator first.
