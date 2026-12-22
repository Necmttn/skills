# Fleet graph record and pane implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Git, GitHub, and herdr observations repair the fleet ledger, then publish the same folded run as a validated dagr v3 document and a Git-trailer log.

**Architecture:** Add narrow Effect services for Git, GitHub, and dagr. Keep reconciliation and dagr projection pure. The CLI reads Git first, adds optional GitHub and herdr facts, appends only new verified events, and then refreshes the dagr document. Git trailers are the only commit parser input. The fleet home remains the run record, and `fleet init` gives each code checkout a local `.dagr` link to that record.

**Tech Stack:** Bun, TypeScript 5.9 strict, `effect` 4.0.0-rc.112, `@effect/platform-bun`, `bun:test`, Git, GitHub CLI, herdr 0.8, and herdr-dagr contract v3.

**Spec:** `docs/specs/2026-09-04-fleet-graph-visibility-design.md`, sections 8, 9, 15, and rollout chunk 2 in section 16. Also close the implementation gap in [issue #95](https://github.com/Necmttn/skills/issues/95).

## Global constraints

- Work only in `/Users/necmttn/Projects/necmttn-skills/.claude/worktrees/fleet-graph-record` on branch `spec/fleet-graph-record`. The primary checkout contains unrelated user changes.
- This plan implements rollout chunk 2 only. GitHub issue and project sync, the epic-branch migration, and the know-how board stay out of scope.
- Scripts root: `skills/engineering/fleet-ship/scripts`.
- Run tests with `bun run --cwd skills/engineering/fleet-ship/scripts test`.
- Run type checks with `bun run --cwd skills/engineering/fleet-ship/scripts typecheck`.
- Never use `bun --cwd <dir> run test`. That command can print help and exit without running tests.
- Baseline on commit `65820f0` is 111 passing tests in 16 files. The type check is clean.
- Use the existing Effect style: `Context.Service`, `Layer`, `Effect.gen`, tagged errors, and platform `FileSystem`.
- Keep pure modules free of `Bun`, `process`, `node:fs`, network calls, and child processes.
- Keep runtime globals in live adapters, `fleet.ts`, or `src/cli/epic.ts`.
- Keep `exactOptionalPropertyTypes` and `noUncheckedIndexedAccess` clean. Do not add non-null assertions to production code.
- Exit 0 means success. Exit 1 means an external command or validation failed. Exit 2 means invalid input.
- Reconciliation is different from other commands. Each external source failure prints a warning, skips that source, and still exits 0.
- The Git source always runs before GitHub. The herdr source runs only with `--live`.
- Parse commit trailers only with `git interpret-trailers --parse`. Do not search commit prose with a regular expression.
- A Git-proven fact always has `evidence=verified`.
- A second reconciliation over unchanged sources appends no events.
- Dagr output uses `"dagr": 3`. Do not copy the plugin sample's older `"dagr": 1` value.
- Resolve dagr in this order: `$DAGR_BIN`, `dagr` on `PATH`, then `$HERDR_PLUGIN_ROOT/bin/dagr`.
- Write `run.json.tmp`, validate that file, and rename it atomically. A failed check must keep the old `run.json`.
- If no dagr binary resolves, publish the file and print one warning.
- The tested plugin version is `herdr-dagr 0.3.1` at commit `52991f9a95a2b8c11518ed66f9530d938c1ba254`.
- Keep legacy single-ledger commands working.
- Commit after every task with the listed conventional message. Do not push.

## File structure

Create:

- `scripts/src/git/Git.ts`, `GitCli.ts`, `GitTest.ts`, and `GitCli.test.ts`.
- `scripts/src/github/GitHub.ts`, `GitHubCli.ts`, `GitHubTest.ts`, and `GitHubCli.test.ts`.
- `scripts/src/reconcile/Reconcile.ts`, `Reconcile.test.ts`, `run.ts`, and `run.test.ts`.
- `scripts/src/dagr/Contract.ts`, `project.ts`, `project.test.ts`, `Dagr.ts`, `DagrCli.ts`, `DagrTest.ts`, `publish.ts`, and `publish.test.ts`.
- `scripts/src/dagr/fixtures/demo.run.json`.
- `scripts/src/dagr/fixtures/forge-web-smoke.graph.json`.
- `scripts/src/render/log.ts` and `log.test.ts`.

Modify:

- `scripts/src/cli/epic.ts` for `log.md` and dagr-directory paths.
- `scripts/fleet.ts` for `reconcile`, `dagr`, `render log`, automatic dagr refresh, init linking, and epic-directory teardown.
- `scripts/fleet.test.ts` for public CLI tests.
- `scripts/src/teardown.test.ts` only if its option fixture changes.
- `skills/engineering/fleet-ship/SKILL.md` for the plugin, wake order, trailer contract, merge recipe, and epic-directory teardown.
- `skills/engineering/fleet-ship/REFERENCE.md` for both discipline blocks and exact command recipes.

Plan artifact:

- `docs/superpowers/plans/2026-09-04-fleet-graph-record.md` is the execution checklist. An executor can change only its checkbox state.

---

### Task 1: Git trailer reader

**Files:**

- Create: `skills/engineering/fleet-ship/scripts/src/git/Git.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/git/GitCli.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/git/GitTest.ts`
- Test: `skills/engineering/fleet-ship/scripts/src/git/GitCli.test.ts`

**Interfaces:**

```ts
export interface GitCommit {
  readonly sha: string;
  readonly subject: string;
  readonly committedAt: string;
  readonly trailers: Readonly<Record<string, ReadonlyArray<string>>>;
}

export class GitCommandFailed extends Data.TaggedError("GitCommandFailed")<{
  readonly args: ReadonlyArray<string>;
  readonly exitCode: number;
  readonly output: string;
}> {}

export class Git extends Context.Service<Git, {
  readonly commits: (ref: string) => Effect.Effect<ReadonlyArray<GitCommit>, GitCommandFailed>;
  readonly repoRoot: Effect.Effect<string, GitCommandFailed>;
  readonly gitPath: (name: string) => Effect.Effect<string, GitCommandFailed>;
}>()("fleet/Git") {}
```

- [ ] **Step 1: Write an adapter test against a real temporary Git repository**

Create a repository with two empty commits. Disable hooks for each test commit with `-c core.hooksPath=/dev/null`.

Use this message for the second commit:

```text
feat(web): add D1 store

Fleet-Epic: demo
Fleet-Chunk: mbp/b3-d1-store
Fleet-Attempt: 2
Fleet-Gate: PASS
Fleet-Evidence: verified
Fleet-Issue: #31
```

The test must assert:

```ts
expect(commits).toHaveLength(2);
expect(commits[0]).toMatchObject({
  subject: "feat(web): add D1 store",
  trailers: {
    "Fleet-Epic": ["demo"],
    "Fleet-Chunk": ["mbp/b3-d1-store"],
    "Fleet-Attempt": ["2"],
    "Fleet-Gate": ["PASS"],
    "Fleet-Evidence": ["verified"],
    "Fleet-Issue": ["#31"],
  },
});
expect(await repoRoot).toBe(realpathSync(repo));
expect(await gitPath("info/exclude")).toBe(join(repo, ".git", "info", "exclude"));
```

Also commit a body line `Fleet-Chunk appears in prose` without a trailer separator. Assert that the line does not enter `trailers`.

- [ ] **Step 2: Run the test and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/git/GitCli.test.ts
```

Expected: FAIL because `./GitCli.ts` does not exist.

- [ ] **Step 3: Define the service and test layer**

`GitTest.layer` takes a map from ref name to commits. It also accepts fixed `repoRoot` and `gitPaths` values.

Expose a mutable `calls: Array<string>` beside the layer. Record `commits <ref>`, `repoRoot`, and `gitPath <name>`.

Do not let reconciliation tests spawn Git.

- [ ] **Step 4: Implement the live adapter**

The adapter constructor is `GitCli.layer(cwd: string)`.

Run this log command:

```bash
git log --first-parent --format=%H%x1f%s%x1f%cI%x1f%B%x1e <ref>
```

Split only on the control separators from the format. For each body, run:

```bash
git interpret-trailers --parse
```

Send the complete body on stdin. Parse each returned line at the first colon. Trim the key and value. Accumulate duplicate keys in source order.

Use separate commands for:

```bash
git rev-parse --show-toplevel
git rev-parse --git-path info/exclude
```

Resolve a relative `--git-path` result against `cwd`. Trim one final newline from scalar command output.

Map spawn failures and nonzero exits to `GitCommandFailed`. Include the command arguments and combined output.

Use this parsing core:

```ts
const trailerRecord = (text: string): Readonly<Record<string, ReadonlyArray<string>>> => {
  const out: Record<string, Array<string>> = {};
  for (const line of text.split("\n")) {
    const colon = line.indexOf(":");
    if (colon < 1) continue;
    const key = line.slice(0, colon).trim();
    const value = line.slice(colon + 1).trim();
    (out[key] ??= []).push(value);
  }
  return out;
};

const records = stdout
  .split("\x1e")
  .map((record) => record.trimStart())
  .filter((record) => record.length > 0)
  .map((record) => {
    const [sha = "", subject = "", committedAt = "", ...body] = record.split("\x1f");
    return { sha, subject, committedAt, body: body.join("\x1f") };
  });
```

For each `records` entry, obtain `trailers` from a separate `interpret-trailers` call before returning `GitCommit`.

- [ ] **Step 5: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/git/GitCli.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0. The adapter test proves that prose is not parsed as trailers.

- [ ] **Step 6: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/src/git
git commit -m "feat(fleet-ship): read structured git trailers"
```

---

### Task 2: Pure reconciliation planner

**Files:**

- Create: `skills/engineering/fleet-ship/scripts/src/reconcile/Reconcile.ts`
- Test: `skills/engineering/fleet-ship/scripts/src/reconcile/Reconcile.test.ts`

**Interfaces:**

```ts
export interface PullRequestFact {
  readonly number: number;
  readonly url: string;
  readonly state: "OPEN" | "CLOSED" | "MERGED";
  readonly headRefName: string;
  readonly mergedAt: string | null;
}

export interface ReconcileFacts {
  readonly integration: ReadonlyArray<GitCommit> | null;
  readonly main: ReadonlyArray<GitCommit> | null;
  readonly pullRequests: ReadonlyArray<PullRequestFact> | null;
  readonly livePanes: ReadonlySet<string> | null;
}

export const eventsForReconcile: (input: {
  readonly graph: Graph;
  readonly events: ReadonlyArray<FleetEvent>;
  readonly facts: ReconcileFacts;
  readonly slug: string;
  readonly source: string;
  readonly now: Date;
}) => ReadonlyArray<FleetEvent>;

export const normalizeIssue: (
  repo: string,
  value: string | null,
) => string | null;
```

Use `null` to mean “source unavailable.” Use an empty collection to mean “source succeeded and found nothing.”

- [ ] **Step 1: Write the failing table tests**

Build one graph with chunks `a` through `e`. Give them these current states:

- `a` is `gated`.
- `b` is `built` and has `branch=feat/b`.
- `c` is `in_review` and has `branch=feat/c`.
- `d` is `building` with `pane=w1:p4` and an open `pane:w1:p4` resource.
- `e` is `building` with `pane=w1:p5`, but its pane resource is already closed.

Supply these facts:

- The integration log has a commit for `mbp/a` with `Fleet-Issue: #31`.
- GitHub has one open PR for `feat/b`.
- GitHub has one closed, unmerged PR for `feat/c`.
- The live pane set contains neither `w1:p4` nor `w1:p5`.
- The main log has the epic landing commit.

Assert the exact event sequence:

```ts
expect(events.map(({ type, subject, data }) => ({ type, subject, data }))).toEqual([
  {
    type: "fleet.chunk.merged",
    subject: "mbp/a",
    data: { commit: "merge-a", pr: "Necmttn/ax#31", evidence: "verified" },
  },
  {
    type: "fleet.run.landed",
    subject: "demo",
    data: { commit: "land-demo", pr: "Necmttn/ax#90", evidence: "verified" },
  },
  {
    type: "fleet.chunk.in_review",
    subject: "mbp/b",
    data: { pr: "https://github.com/Necmttn/ax/pull/32", evidence: "verified" },
  },
  {
    type: "fleet.chunk.error",
    subject: "mbp/c",
    data: {
      pr: "https://github.com/Necmttn/ax/pull/33",
      reason: "pr-closed",
      evidence: "verified",
    },
  },
  {
    type: "fleet.chunk.error",
    subject: "mbp/d",
    data: { pane: "w1:p4", reason: "pane-gone", evidence: "verified" },
  },
]);
```

Assert that `e` has no event. A closed `fleet.resource.closed` record proves that its pane ended intentionally.

- [ ] **Step 2: Add boundary tests**

Add these tests before implementation:

- A commit for another `Fleet-Epic` does nothing.
- A commit with an unknown `Fleet-Chunk` does nothing.
- A GitHub `MERGED` PR does nothing because Git owns merge proof.
- An open PR advances only `built` to `in_review`.
- A closed PR errors only `in_review` or `gated`.
- `livePanes=null` never creates a pane error.
- An existing `error reason=pane-gone` does not repeat.
- A landing commit requires `Fleet-Epic`, `Fleet-Gate: PASS`, and no `Fleet-Chunk`.
- `Fleet-Issue: #31` becomes `Necmttn/ax#31`. A full URL or `owner/repo#31` stays unchanged.

Append the first result to the original events. Call `eventsForReconcile` again with identical facts. Assert `[]`.

- [ ] **Step 3: Run the tests and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/reconcile/Reconcile.test.ts
```

Expected: FAIL because `./Reconcile.ts` does not exist.

- [ ] **Step 4: Implement Git observations first**

For each integration commit:

1. Read only values in `commit.trailers`.
2. Require `Fleet-Epic` to equal `graph.epic`.
3. Read the last `Fleet-Chunk` value.
4. Convert its final path segment to a graph id with the existing `bareId` helper.
5. Skip unknown ids and chunks already at `merged` or later.
6. Emit `fleet.chunk.merged` with the full trailer subject, commit SHA, normalized issue reference, and verified evidence.

For the main log, select the newest commit that has the matching epic, `Fleet-Gate: PASS`, and no chunk trailer. Emit `fleet.run.landed` only when the folded state has no landing.

Start with a copy of `input.events`. Fold that copy before each source. Append each planned event to the copy before evaluating the next source.

Use one event constructor so all derived events have the same source and time:

```ts
const working = [...input.events];
const planned: Array<FleetEvent> = [];
const current = () => fold(working);
const add = (
  type: FleetEvent["type"],
  subject: string,
  data: Record<string, unknown>,
) => {
  const event = makeEvent({
    type,
    subject,
    data,
    source: input.source,
    now: input.now,
  });
  planned.push(event);
  working.push(event);
};

const values = (commit: GitCommit, key: string): ReadonlyArray<string> =>
  commit.trailers[key] ?? [];
const lastValue = (commit: GitCommit, key: string): string | null =>
  values(commit, key).at(-1) ?? null;
```

Return `planned`. Do not mutate `input.events` or `input.facts`.

- [ ] **Step 5: Implement the two GitHub observations**

Derive a chunk branch from `state.data.branch` when it is a nonempty string. Otherwise use `feat/<chunk-id>`.

For an `OPEN` PR:

- Match `headRefName` to the derived branch.
- Emit `chunk.in_review` only when the folded stage is `built`.

For a `CLOSED` PR whose `mergedAt` is null:

- Emit `chunk.error reason=pr-closed` only from `in_review` or `gated`.

Ignore `MERGED` PRs and closed PRs with `mergedAt`. Git must prove those merges.

- [ ] **Step 6: Implement the live pane observation**

Inspect only graph chunks with an active folded stage. Read the pane from `state.data.pane`.

Emit `reason=pane-gone` only when all these facts are true:

1. A pane id exists.
2. `state.resources` still contains `pane:<id>`.
3. `livePanes` is available.
4. The pane id is absent from `livePanes`.
5. The current error is not already `reason=pane-gone`.

This rule distinguishes a crash from the skill's intentional COMMIT+REPORT pane close.

- [ ] **Step 7: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/reconcile/Reconcile.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0.

- [ ] **Step 8: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/src/reconcile
git commit -m "feat(fleet-ship): derive verified reconciliation events"
```

---

### Task 3: GitHub adapter and reconciliation runner

**Files:**

- Create: `skills/engineering/fleet-ship/scripts/src/github/GitHub.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/github/GitHubCli.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/github/GitHubTest.ts`
- Test: `skills/engineering/fleet-ship/scripts/src/github/GitHubCli.test.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/reconcile/run.ts`
- Test: `skills/engineering/fleet-ship/scripts/src/reconcile/run.test.ts`
- Modify: `skills/engineering/fleet-ship/scripts/fleet.ts`
- Test: `skills/engineering/fleet-ship/scripts/fleet.test.ts`

**GitHub interface:**

```ts
export class GitHubCommandFailed extends Data.TaggedError("GitHubCommandFailed")<{
  readonly args: ReadonlyArray<string>;
  readonly exitCode: number;
  readonly output: string;
}> {}

export class GitHub extends Context.Service<GitHub, {
  readonly pullRequests: (
    repo: string,
  ) => Effect.Effect<ReadonlyArray<PullRequestFact>, GitHubCommandFailed>;
}>()("fleet/GitHub") {}
```

- [ ] **Step 1: Write the GitHub adapter test**

Put a fake `gh` executable first on `PATH`. It must record arguments and return this JSON:

```json
[
  {
    "number": 32,
    "url": "https://github.com/Necmttn/ax/pull/32",
    "state": "OPEN",
    "headRefName": "feat/b",
    "mergedAt": null
  },
  {
    "number": 33,
    "url": "https://github.com/Necmttn/ax/pull/33",
    "state": "CLOSED",
    "headRefName": "feat/c",
    "mergedAt": null
  }
]
```

Assert the decoded result and this exact argument list:

```text
pr list --repo Necmttn/ax --state all --limit 1000 --json number,url,state,headRefName,mergedAt
```

Add tests for malformed JSON and exit 7. Both cases must produce `GitHubCommandFailed`.

- [ ] **Step 2: Run the adapter test and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/github/GitHubCli.test.ts
```

Expected: FAIL because `./GitHubCli.ts` does not exist.

- [ ] **Step 3: Implement the GitHub service, live layer, and recorded layer**

`GitHubCli.layer` runs only the command in Step 1. Validate every record before returning it. Reject missing numbers, URLs, branch names, unknown states, and non-string `mergedAt` values.

`GitHubTest.make(records)` returns `{ layer, calls }`. The test layer must support a configured `GitHubCommandFailed` result.

- [ ] **Step 4: Write runner tests with all external layers**

The runner interface is:

```ts
export const reconcile = (input: {
  readonly graph: Graph;
  readonly events: ReadonlyArray<FleetEvent>;
  readonly slug: string;
  readonly source: string;
  readonly live: boolean;
  readonly now: Date;
  readonly warn: (line: string) => Effect.Effect<void>;
}): Effect.Effect<
  { readonly appended: number; readonly events: ReadonlyArray<FleetEvent> },
  PlatformError,
  Git | GitHub | Herdr | Ledger
>;
```

Test these cases:

- Git returns integration and main commits. GitHub returns two recorded PRs. Herdr returns live panes. Assert Git calls precede the GitHub call.
- `live=false` does not call `Herdr.agents.list`.
- Each external service fails alone. Assert one warning, no failed exit, and facts from the other sources still append.
- The second call with the same layers appends zero records.
- A pane removed intentionally with `fleet.resource.closed` does not become an error.

Use `GitTest`, `GitHubTest`, `HerdrTest`, an in-memory or temporary `Ledger` layer, and a captured warning array.

- [ ] **Step 5: Implement the runner in source order**

The runner does this exact sequence:

1. Fold the input events.
2. Call `Git.commits(graph.integration_branch)`. Catch `GitCommandFailed`, warn with prefix `fleet-reconcile: git <ref> failed:`, and use `null`.
3. Call `Git.commits("main")` with the same failure behavior.
4. Call `GitHub.pullRequests(graph.repo)`. Warn and use `null` on failure.
5. Call `Herdr.agents.list` only when `live` is true. Convert results to pane ids. Warn and use `null` on failure.
6. Call `eventsForReconcile` with the input events and all available facts.
7. Append returned events in order through `Ledger`.
8. Return the appended count and events.

Never pass an external failure to the caller. File-system append failures remain real command failures.

Use one helper for optional external facts:

```ts
const optionalSource = <A, E, R>(
  label: string,
  effect: Effect.Effect<A, E, R>,
): Effect.Effect<A | null, never, R> =>
  effect.pipe(
    Effect.catch((error) =>
      input.warn(`fleet-reconcile: ${label} failed: ${describeExternal(error)}`)
        .pipe(Effect.as(null)),
    ),
  );
```

Call this helper sequentially inside `Effect.gen`. Do not use `Effect.all` because Git must finish before GitHub starts.

Append with:

```ts
const ledger = yield* Ledger;
for (const event of derived) {
  yield* ledger.append(event);
}
return { appended: derived.length, events: derived };
```

- [ ] **Step 6: Add the public CLI command**

Add:

```text
fleet reconcile <epic-dir> [--live] [--session <name>]
```

The command must:

- Require `graph.json`.
- Read every `ledger.*.jsonl` through `loadRun`.
- Use `slugOf()` and source `fleet/<epic>/<slug>`.
- Use the folded session unless `--session` overrides it.
- Provide `GitCli.layer(process.cwd())`, `GitHubCli.layer`, `HerdrCli.layer(session)`, and `ledgerLayerFor(dir)`.
- Print `reconciled: <n> event(s)\n`.
- Exit 0 when Git, GitHub, or herdr is unavailable.

Add `reconcileCommand` before the root command declaration and add it to `Command.withSubcommands`.

Update the file's opening usage comment and root description when each new command lands. Keep every displayed positional name equal to the real command definition.

- [ ] **Step 7: Add public seam tests**

Extend the `fleet` test helper with an optional `cwd`. Use a real temporary Git repository for Git facts and a fake `gh` for PR facts.

Test:

1. `fleet reconcile <dir>` appends `chunk.merged` with `evidence=verified` from a trailer commit.
2. The second identical command prints `reconciled: 0 event(s)` and does not change ledger line count.
3. A missing `gh` prints a warning but exits 0.
4. `--live` with a fake herdr list appends `reason=pane-gone`.
5. A directory without `graph.json` exits 2.

- [ ] **Step 8: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/github/GitHubCli.test.ts src/reconcile/run.test.ts fleet.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0.

- [ ] **Step 9: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/src/github \
  skills/engineering/fleet-ship/scripts/src/reconcile \
  skills/engineering/fleet-ship/scripts/fleet.ts \
  skills/engineering/fleet-ship/scripts/fleet.test.ts
git commit -m "feat(fleet-ship): reconcile git github and pane facts"
```

---

### Task 4: Pure dagr v3 projection

**Files:**

- Create: `skills/engineering/fleet-ship/scripts/src/dagr/Contract.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/dagr/project.ts`
- Test: `skills/engineering/fleet-ship/scripts/src/dagr/project.test.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/dagr/fixtures/demo.run.json`
- Create: `skills/engineering/fleet-ship/scripts/src/dagr/fixtures/forge-web-smoke.graph.json`

**Public interface:**

```ts
export const projectDagr = (input: {
  readonly graph: Graph;
  readonly state: RunState;
  readonly events: ReadonlyArray<FleetEvent>;
  readonly workflow: Workflow;
  readonly generatedAt: Date;
  readonly orchestratorPane: string | null;
}): DagrDocument;
```

- [ ] **Step 1: Define only the contract fields this producer writes**

Use readonly TypeScript interfaces in `Contract.ts`. Do not add a second runtime schema because `dagr check` is the admission check.

The document types must support this exact shape:

```ts
export type DagrTaskState =
  | "queued" | "working" | "review" | "blocked" | "done"
  | "failed" | "rejected" | "canceled" | "settled_unverified";

export type DagrAttemptState =
  | "queued" | "working" | "done" | "failed"
  | "rejected" | "settled_unverified" | "lost";

export interface DagrDocument {
  readonly dagr: 3;
  readonly run: {
    readonly id: string;
    readonly title: string;
    readonly started_at: string;
    readonly orchestrator?: { readonly pane?: string; readonly agent?: string };
  };
  readonly generated_at: string;
  readonly projects: ReadonlyArray<{
    readonly id: string;
    readonly title: string;
    readonly parent?: string;
    readonly owner?: string;
    readonly note?: string;
  }>;
  readonly tasks: ReadonlyArray<DagrTask>;
  readonly events: ReadonlyArray<DagrEvent>;
}

export interface DagrTask {
  readonly id: string;
  readonly title: string;
  readonly kind: string;
  readonly owner?: string;
  readonly project?: string;
  readonly state: DagrTaskState;
  readonly deps: ReadonlyArray<string>;
  readonly inputs?: ReadonlyArray<string>;
  readonly unblock?: string;
  readonly note?: string;
  readonly criteria?: string;
  readonly attempts: ReadonlyArray<DagrAttempt>;
}

export interface DagrAttempt {
  readonly id: string;
  readonly n: number;
  readonly cause: {
    readonly type: "initial" | "sent_back" | "gate_failed" | "followup" | "superseded";
  };
  readonly actor?: string;
  readonly model?: string;
  readonly locator?: { readonly pane?: string; readonly agent?: string };
  readonly state: DagrAttemptState;
  readonly started_at?: string;
  readonly ended_at?: string;
  readonly outcome?: {
    readonly result: "done" | "failed" | "rejected" | "settled_unverified";
    readonly evidence: "verified" | "reported" | "heuristic" | "asserted";
    readonly receipt?: string;
    readonly reason?: string;
  };
  readonly progress?: { readonly done?: number; readonly total?: number; readonly note?: string };
  readonly liveness?: {
    readonly prompt_acknowledged?: boolean;
    readonly last_output_at?: string;
    readonly queued_input?: number;
  };
}

export interface DagrEvent {
  readonly at: string;
  readonly type: "attempt_started" | "attempt_settled" | "promoted" | "directive" | "message_resolved" | "note";
  readonly task?: string;
  readonly attempt?: string;
  readonly actor?: string;
  readonly verb?: "reject" | "unblock" | "answer" | "rule";
  readonly by?: string;
  readonly detail?: string;
}
```

Optional keys must be absent, not set to `undefined`.

- [ ] **Step 2: Write the golden projection test**

Use `FIXTURE_GRAPH` and `RETRY_EVENTS.slice(0, 11)`. The slice ends at the passing `gated` event. Compare `projectDagr` to parsed JSON in `fixtures/demo.run.json`.

The golden document must prove all of these facts:

- `dagr` is 3.
- Run id is `demo` and `started_at` comes from `fleet.run.started`.
- `run.orchestrator.pane` uses the explicit `orchestratorPane` argument.
- Top-level project `lane/design` contains child project `chunk/w1-ui`.
- The child project owner is `mbp`.
- The chunk summary task is `chunk/w1-ui`.
- Workflow tasks use ids such as `chunk/w1-ui/building/tdd-red`.
- The chunk summary has two derived attempts.
- Attempt models come from `engine` and locators come from `pane`.
- The final real attempt outcome has `asserted` evidence from its `built` event.
- The human-held, gated chunk becomes `blocked` with `unblock: "owner"`.
- A conflict appears in the summary task note, not in `deps`.
- The final root task is `gate/demo/land` with `kind: "gate"`.

Do not generate the expected file by serializing current output. Write the expected JSON from the mapping below, then make implementation satisfy it.

Also add this small historical smoke graph. It is not the full chunk 3 retrofit:

```json
{
  "version": 1,
  "epic": "forge-web",
  "repo": "Necmttn/forge-interviews",
  "plan": {
    "path": "docs/superpowers/plans/2026-09-03-forge-web-plan.md",
    "sha": "historical-smoke"
  },
  "integration_branch": "main",
  "chunks": [
    {
      "id": "a1-schemas",
      "title": "Shared schemas",
      "kind": "impl",
      "lane": "mechanical",
      "deps": [],
      "acceptance": "Historical merge event is visible."
    },
    {
      "id": "a3-store-interface",
      "title": "Store interface",
      "kind": "impl",
      "lane": "mechanical",
      "deps": ["a1-schemas"],
      "acceptance": "Historical merge event is visible."
    },
    {
      "id": "b3-d1-store",
      "title": "D1 store",
      "kind": "impl",
      "lane": "judgment",
      "deps": ["a1-schemas", "a3-store-interface"],
      "acceptance": "Historical merge event is visible."
    }
  ]
}
```

- [ ] **Step 3: Add mapping tests before implementation**

Add focused tests for:

1. No recorded `step` events produce only the chunk summary task.
2. One recorded step materializes every step in `workflow.json`.
3. `verify` maps to task kind `test`. Other kinds stay unchanged.
4. Subjects map `mbp/a` to owner `mbp`.
5. Stage mapping is exact:

```ts
expect(stageState("assigned")).toBe("queued");
expect(stageState("spawned")).toBe("queued");
expect(stageState("planned")).toBe("working");
expect(stageState("building")).toBe("working");
expect(stageState("built")).toBe("review");
expect(stageState("in_review")).toBe("review");
expect(stageState("gated")).toBe("review");
expect(stageState("merged")).toBe("done");
expect(stageState("dogfooded")).toBe("done");
expect(stageState("archived")).toBe("done");
expect(stageState("closed")).toBe("done");
expect(stageState("blocked")).toBe("blocked");
expect(stageState("error")).toBe("failed");
```

6. Graph dependencies point to dependency chunk summary tasks.
7. Workflow tasks form one internal sequence.
8. The summary task keeps its graph dependencies after workflow tasks appear.
9. The first workflow task also carries graph dependencies.
10. The final gate inputs every leaf chunk summary task.
11. An open attention item supplies the blocked task's `unblock` text.
12. A waiting human hold supplies `unblock: "owner"`.
13. A missing pane on an errored chunk creates a `lost` attempt.
14. Closed and opened attention events become ordered `directive` events with `verb: "unblock"`.
15. `FLEET_ORCH_PANE` precedence is implemented by the caller, while the pure projector uses its explicit argument.

Start the implementation with these pure helpers:

```ts
export const stageState = (stage: string | null): DagrTaskState => {
  if (stage === "assigned" || stage === "spawned" || stage === null) return "queued";
  if (stage === "planned" || stage === "building") return "working";
  if (stage === "built" || stage === "in_review" || stage === "gated") return "review";
  if (stage === "merged" || stage === "dogfooded" || stage === "archived" || stage === "closed") return "done";
  if (stage === "blocked") return "blocked";
  if (stage === "error") return "failed";
  return "queued";
};

const kindFor = (kind: Chunk["kind"]): string =>
  kind === "verify" ? "test" : kind;

const ownerFor = (subject: string | null): string | null => {
  if (!subject) return null;
  const parts = subject.split("/");
  return parts.length > 1 ? parts.slice(0, -1).join("/") : null;
};
```

- [ ] **Step 4: Run the tests and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/dagr/project.test.ts
```

Expected: FAIL because `./project.ts` does not exist.

- [ ] **Step 5: Implement stable ids and project hierarchy**

Use these ids without variation:

| Object | ID |
|---|---|
| Lane project | `lane/<lane>` |
| Chunk project | `chunk/<chunk-id>` |
| Chunk summary task | `chunk/<chunk-id>` |
| Workflow task | `chunk/<chunk-id>/<stage>/<step>` |
| Final gate | `gate/<epic>/land` |
| Real attempt | `chunk/<chunk-id>·a<n>` |
| Synthetic step attempt | `<workflow-task-id>·a1` |
| Synthetic summary attempt | `chunk/<chunk-id>·a<next>` |

Emit lane projects in first graph appearance order. Emit each chunk project immediately after its lane exists.

Use these titles:

- Run: `fleet: <epic>`.
- Lane project: `<lane> lane`.
- Chunk project and summary task: `<id>: <chunk title>`.
- Workflow task: `<stage>: <step>`.
- Final gate: `land <epic>`.

The chunk project note is `stage=<stage> step=<step>`. Omit the step fragment when no step exists.

Derive the owner from the subject segment before the final slash. Omit owner when no ledger subject exists.

- [ ] **Step 6: Implement the chunk summary task**

The summary task is always present. It owns:

- The chunk's mapped `kind`.
- The chunk's current mapped state.
- The owner.
- Acceptance text in `criteria`.
- All derived chunk attempts.
- A note `conflicts: <sorted ids>` when conflicts exist.
- Graph dependencies in all states.

Build conflict notes from `conflictsOf(graph)`. This makes a one-sided declaration visible on both chunk summaries.

When a human-held chunk reaches `gated` without `hold=approved`, override summary state to `blocked` and set `unblock` to `owner`.

When folded stage is `blocked`, set `unblock` to the matching open attention ask. Use `orchestrator` if no ask exists.

Map real attempts as follows:

| Fleet attempt | Dagr attempt |
|---|---|
| `n` | same `n` and stable id |
| `cause` | same cause type |
| owner slug | `actor` |
| `engine` | `model` |
| `pane` | `locator.pane` |
| open | `working` |
| terminal `built` | `done` |
| terminal `error` | `failed` |
| `started`, `ended` | `started_at`, `ended_at` |
| terminal evidence | `outcome.evidence` |

For an open real attempt, also set `locator.agent` to the chunk's bare id and `liveness.prompt_acknowledged=true`. The `building` ledger event proves that the pane accepted work.

For `done`, set `outcome.result=done`. Use commit, PR, or gate text from folded data as `receipt`, in that order.

For `failed`, set `outcome.result=failed` and use `state.data.reason` as the reason.

When the summary state requires an attempt but the fold has none, add synthetic attempt `a1`:

- `working` gets a working attempt with `locator.agent` and `prompt_acknowledged=true`.
- `review` gets a done attempt with an asserted outcome.
- `done` gets a done attempt with folded evidence or asserted evidence.
- `failed` gets a lost attempt.

Queued and blocked summary tasks do not need a synthetic attempt.

When summary state is `failed` and the latest real attempt is not failed or lost, append a synthetic lost attempt. Use the next 1-based number.

Give each synthetic terminal attempt equal `started_at` and `ended_at` values. Use chunk state time, then run start time, then `generatedAt`.

Use this real-attempt state mapping:

```ts
const attemptState = (attempt: Attempt): DagrAttemptState => {
  if (attempt.ended === null) return "working";
  return attempt.terminal === "error" ? "failed" : "done";
};

const evidenceFor = (
  value: string | null,
): "verified" | "reported" | "heuristic" | "asserted" =>
  value === "verified" || value === "reported" || value === "asserted"
    ? value
    : "asserted";
```

Do not emit `outcome` for `working` or `lost` attempts. Emit it for every `done` or `failed` attempt.

- [ ] **Step 7: Implement workflow step tasks**

Flatten workflow stages in this fixed order:

```ts
const WORKFLOW_STAGE_ORDER = [
  "planned", "building", "in_review", "gated", "merged", "dogfooded",
] as const;
```

Materialize all template steps only after the chunk has at least one valid ledger `step` event. Until then, emit only the summary task.

Find the current cursor with these rules:

1. An explicit current step wins.
2. `built` points to the final `building` step.
3. A stage in the template points to its first step.
4. `archived` and `closed` place the cursor after every step.
5. `assigned` and `spawned` place the cursor before every step.
6. `blocked` and `error` use `ChunkState.interrupted` to select the underlying stage.

Tasks before the cursor are `done`. The cursor task uses the mapped chunk state. Tasks after the cursor are `queued`.

Each completed step gets one synthetic done attempt. Use the matching step event time when available. Otherwise use the chunk state time. Set evidence to `asserted`.

A current `working` step gets one working attempt with the recorded pane and a populated liveness object. A current `review` step gets one done, asserted attempt. A failed current step gets one lost attempt.

A blocked current step uses the same `unblock` value as the chunk summary. This keeps `dagr check --strict` free of W205.

Give every synthetic terminal step attempt equal start and end times. Use its matching event time, then chunk state time, then `generatedAt`.

The first workflow task depends on each dependency chunk's summary task. Every later workflow task depends on its preceding workflow task.

The summary task keeps graph dependencies only. A merged summary cannot wait on later dogfood steps.

- [ ] **Step 8: Implement run and directive projection**

Set:

- `run.id` and title from `graph.epic`.
- `run.started_at` from the first `fleet.run.started` time. Use the earliest event time next, then `generatedAt`.
- `generated_at` from the explicit `generatedAt` argument, rounded to ISO seconds.
- `run.orchestrator.pane` from the explicit argument when present.

Omit `run.orchestrator` when the pane value is absent. A session name is not an agent locator.

The final root gate has:

- Dependencies and inputs equal to graph leaves' summary task ids.
- `queued` state while any input is not done.
- `review` state when every input is done but `state.landed` is absent.
- `done` state when `state.landed` exists.
- A synthetic done attempt for review state, because dagr strict check rejects review without an attempt.
- A verified done attempt with PR or commit receipt after landing.

Set the final gate owner to `orchestrator`. Give each synthetic gate attempt valid equal start and end timestamps.

Project `fleet.attn.opened` and `fleet.attn.closed` events to dagr `directive` events. Use `verb: "unblock"`, `by` from the fleet event source, the matching chunk summary task, and details prefixed `opened:` or `closed:`.

Sort projected events by `at`. Preserve ledger order for equal timestamps.

- [ ] **Step 9: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/dagr/project.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: the golden comparison passes and all commands exit 0.

- [ ] **Step 10: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/src/dagr
git commit -m "feat(fleet-ship): project fleet state to dagr v3"
```

---

### Task 5: Atomic dagr validation and CLI publication

**Files:**

- Create: `skills/engineering/fleet-ship/scripts/src/dagr/Dagr.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/dagr/DagrCli.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/dagr/DagrTest.ts`
- Create: `skills/engineering/fleet-ship/scripts/src/dagr/publish.ts`
- Test: `skills/engineering/fleet-ship/scripts/src/dagr/publish.test.ts`
- Modify: `skills/engineering/fleet-ship/scripts/fleet.ts`
- Test: `skills/engineering/fleet-ship/scripts/fleet.test.ts`

**Service interface:**

```ts
export type DagrCheck = "checked" | "missing";

export class DagrCheckFailed extends Data.TaggedError("DagrCheckFailed")<{
  readonly binary: string;
  readonly exitCode: number;
  readonly output: string;
}> {}

export class Dagr extends Context.Service<Dagr, {
  readonly check: (path: string) => Effect.Effect<DagrCheck, DagrCheckFailed>;
}>()("fleet/Dagr") {}
```

- [ ] **Step 1: Write publisher tests**

Use a temporary directory and `DagrTest`.

Test all three outcomes:

1. A successful check sees `run.json.tmp`, then `run.json` contains the new formatted JSON and no temp file remains.
2. A missing binary publishes the file and calls the warning callback once.
3. A failed check returns `DagrCheckFailed`, preserves an existing `run.json` byte-for-byte, and removes `run.json.tmp`.

The publisher interface is:

```ts
export const publishDagr = (
  path: string,
  document: DagrDocument,
  warn: (line: string) => Effect.Effect<void>,
): Effect.Effect<void, PlatformError | DagrCheckFailed, FileSystem.FileSystem | Dagr>;
```

- [ ] **Step 2: Run publisher tests and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/dagr/publish.test.ts
```

Expected: FAIL because `./publish.ts` does not exist.

- [ ] **Step 3: Implement the live dagr resolver**

`DagrCli.layer` checks candidates in this order:

1. Nonempty `process.env.DAGR_BIN`.
2. `Bun.which("dagr")`.
3. `join(process.env.HERDR_PLUGIN_ROOT, "bin", "dagr")` when the root exists.

Skip a candidate that does not exist. Return `missing` when none resolves.

For a resolved binary, run:

```bash
<binary> check <path> --strict --json
```

Exit 0 returns `checked`. Any other exit becomes `DagrCheckFailed` with combined output.

`DagrTest.make("checked" | "missing" | DagrCheckFailed)` returns `{ layer, calls }`.

- [ ] **Step 4: Implement atomic publication**

Create the parent directory. Serialize with two-space indentation and one final newline.

Write to `<path>.tmp`. Call `Dagr.check(tmp)`. On `missing`, warn:

```text
fleet-dagr: dagr binary not found; published without strict validation
```

Rename the temporary file to the final path only after `checked` or `missing`.

Use `Effect.onError` to remove the temporary file when an operation fails. Use `FileSystem.remove(tmp, { force: true })`. Never remove the existing final file.

Use this operation order:

```ts
export const publishDagr = (path, document, warn) =>
  Effect.gen(function* () {
    const fs = yield* FileSystem.FileSystem;
    const dagr = yield* Dagr;
    const tmp = `${path}.tmp`;
    yield* fs.makeDirectory(dirname(path), { recursive: true });
    yield* fs.writeFileString(tmp, JSON.stringify(document, null, 2) + "\n");
    const result = yield* dagr.check(tmp);
    if (result === "missing") {
      yield* warn("fleet-dagr: dagr binary not found; published without strict validation");
    }
    yield* fs.rename(tmp, path);
  }).pipe(
    Effect.onError(() =>
      Effect.gen(function* () {
        const fs = yield* FileSystem.FileSystem;
        yield* fs.remove(`${path}.tmp`, { force: true });
      }),
    ),
  );
```

Add explicit parameter and return types from the public interface. The code above fixes the order and cleanup behavior.

- [ ] **Step 5: Add a reusable CLI refresh helper**

In `fleet.ts`, add `refreshDagr(dir, orchestratorPane?)`. It must:

1. Call `loadRun(dir)`.
2. Call `loadWorkflow`.
3. Resolve pane as explicit argument, then `process.env.FLEET_ORCH_PANE`, then the event stream.
4. Call `projectDagr` with the loaded graph, state, events, workflow, and current time.
5. Call `publishDagr(run.paths.dagr, document, stderr)`.

For the event fallback, replay resource events. Select an open `pane:<id>` minted with exact `role=orchestrator`. Clear it on its matching close event.

Do not infer the orchestrator from a label substring. The exact `role=orchestrator` field is the ledger contract.

- [ ] **Step 6: Add `fleet dagr`**

Command:

```text
fleet dagr <epic-dir> [--orchestrator-pane <pane-id>]
```

Require a graph and publish `<epic-dir>/.dagr/run.json`. Print:

```text
dagr: <absolute path>
```

Provide `DagrCli.layer` at the root program layer.

- [ ] **Step 7: Refresh dagr after every epic-mode log and reconciliation**

After an epic-mode `fleet log` appends its event, call `refreshDagr` once. Legacy single-file mode does not publish.

After `fleet reconcile` appends all planned events, call `refreshDagr` once. Do not refresh after every individual reconciliation event.

If strict validation fails, return exit 1. The ledger append remains durable, and the old `run.json` remains visible.

- [ ] **Step 8: Add public CLI tests**

Tests must cover:

- `fleet dagr <dir>` writes contract v3.
- `FLEET_ORCH_PANE` appears in `run.orchestrator.pane`.
- A fake successful `DAGR_BIN` receives `check <tmp> --strict --json`.
- A fake failing `DAGR_BIN` makes the command exit 1 and preserves the old file.
- A missing binary warns but exits 0.
- Epic-mode `fleet log` changes `run.json`.
- Legacy `fleet log <file.jsonl>` does not create a sibling `.dagr`.
- `fleet reconcile` refreshes once after all new events.

- [ ] **Step 9: Run the installed plugin validator**

Run the validator against the checked-in golden file:

```bash
/Users/necmttn/.config/herdr/plugins/github/herdr-dagr-bd0ed2fe5515/bin/dagr \
  check skills/engineering/fleet-ship/scripts/src/dagr/fixtures/demo.run.json \
  --strict --json
```

Expected: `[]` and exit 0.

- [ ] **Step 10: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/dagr/publish.test.ts fleet.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0.

- [ ] **Step 11: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/src/dagr \
  skills/engineering/fleet-ship/scripts/fleet.ts \
  skills/engineering/fleet-ship/scripts/fleet.test.ts
git commit -m "feat(fleet-ship): publish validated dagr state"
```

---

### Task 6: Link the code checkout to the fleet dagr directory

**Files:**

- Modify: `skills/engineering/fleet-ship/scripts/src/cli/epic.ts`
- Modify: `skills/engineering/fleet-ship/scripts/fleet.ts`
- Test: `skills/engineering/fleet-ship/scripts/fleet.test.ts`

- [ ] **Step 1: Extend epic paths**

Add:

```ts
export interface EpicPaths {
  readonly dir: string;
  readonly epic: string;
  readonly graph: string;
  readonly decisions: string;
  readonly ledger: string;
  readonly dagrDir: string;
  readonly dagr: string;
  readonly log: string;
}
```

Set `dagrDir` to `<epic-dir>/.dagr`, `dagr` to `<dagrDir>/run.json`, and `log` to `<epic-dir>/log.md`.

- [ ] **Step 2: Write init tests before changing the command**

Create a real temporary Git repository for every init test. Extend the `fleet` test helper to pass that repository as `cwd`.

Assert:

1. `fleet init` creates `<epic-dir>/.dagr`.
2. `<repo-root>/.dagr` is a symbolic link to the absolute epic `.dagr` directory.
3. `git rev-parse --git-path info/exclude` names a file containing one exact `.dagr` line.
4. A second init keeps one exclude line and the same link.
5. An existing link to another epic exits 2 and does not replace it.
6. An existing regular file or directory at `<repo-root>/.dagr` exits 2 and does not replace it.
7. Existing graph and decisions files remain unchanged.

Do not run an init test from the skills worktree. It must not create `.dagr` in the developer checkout.

- [ ] **Step 3: Run the focused test and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test fleet.test.ts
```

Expected: FAIL because current init does not create or link `.dagr`.

- [ ] **Step 4: Implement the idempotent link**

During `fleet init`:

1. Get `repoRoot` and `gitPath("info/exclude")` from `Git`.
2. Create `paths.dagrDir`.
3. Set `repoLink = join(repoRoot, ".dagr")`.
4. Try `FileSystem.readLink(repoLink)`.
5. If it is a link, resolve its target against the link's parent and require it to equal `paths.dagrDir`.
6. If it is not a link but `FileSystem.exists(repoLink)` is true, return `UsageError`.
7. If it does not exist, call `FileSystem.symlink(paths.dagrDir, repoLink)`.
8. Read the Git exclude file.
9. Append `.dagr\n` only when no trimmed line equals `.dagr`.

Error text for a conflicting path:

```text
<repo>/.dagr already exists and does not point to <epic>/.dagr
```

Do not remove, replace, or rename a conflicting path.

Use this comparison and exclude update:

```ts
const target = resolve(dirname(repoLink), existingLink);
if (target !== paths.dagrDir) {
  return yield* new UsageError({
    message: `${repoLink} already exists and does not point to ${paths.dagrDir}`,
  });
}

const oldExclude = (yield* fs.exists(excludePath))
  ? yield* fs.readFileString(excludePath)
  : "";
const lines = oldExclude.split("\n").map((line) => line.trim());
if (!lines.includes(".dagr")) {
  const separator = oldExclude === "" || oldExclude.endsWith("\n") ? "" : "\n";
  yield* fs.writeFileString(excludePath, `${oldExclude}${separator}.dagr\n`);
}
```

Create the exclude file parent directory before writing. Preserve all existing bytes before the appended line.

- [ ] **Step 5: Provide Git to init**

The root CLI program already provides `GitCli.layer(process.cwd())` for reconciliation. Reuse that layer. Do not run a second `git rev-parse` implementation in `fleet.ts`.

- [ ] **Step 6: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test fleet.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0.

- [ ] **Step 7: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/src/cli/epic.ts \
  skills/engineering/fleet-ship/scripts/fleet.ts \
  skills/engineering/fleet-ship/scripts/fleet.test.ts
git commit -m "feat(fleet-ship): link code checkouts to dagr state"
```

---

### Task 7: Render the durable Git trailer log

**Files:**

- Create: `skills/engineering/fleet-ship/scripts/src/render/log.ts`
- Test: `skills/engineering/fleet-ship/scripts/src/render/log.test.ts`
- Modify: `skills/engineering/fleet-ship/scripts/fleet.ts`
- Test: `skills/engineering/fleet-ship/scripts/fleet.test.ts`

**Pure interface:**

```ts
export const renderGitLog = (
  graph: Graph,
  commits: ReadonlyArray<GitCommit>,
): string;
```

- [ ] **Step 1: Write exact output tests**

Provide:

- One ordinary commit for `mbp/a`.
- One merge commit for `mbp/a` with gate, evidence, and issue trailers.
- One landing commit with no chunk.
- One commit for another epic.
- The same merge commit twice.

Assert this complete output:

```markdown
# Fleet log: demo

Generated from Git trailers. Do not edit.

## mbp/a - feat(core): first change

- Commit: `1111111`
- Time: 2026-09-04T08:00:00Z
- Attempt: 1

## mbp/a - feat(core): merge a

- Commit: `2222222`
- Time: 2026-09-04T09:00:00Z
- Attempt: 1
- Gate: PASS
- Evidence: verified
- Issue: Necmttn/ax#31

## run/demo - feat(core): land demo

- Commit: `3333333`
- Time: 2026-09-04T10:00:00Z
- Gate: PASS
- Evidence: verified
- Issue: Necmttn/ax#90
```

Also assert:

- The other epic is absent.
- Duplicate SHA values render once.
- Records sort by `committedAt` and then SHA.
- A missing optional trailer omits its line.
- `#31` uses the same issue normalization as reconciliation.
- The result ends in one newline.

- [ ] **Step 2: Run the test and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/render/log.test.ts
```

Expected: FAIL because `./log.ts` does not exist.

- [ ] **Step 3: Implement the pure renderer**

Filter on exact `Fleet-Epic` values. Do not inspect commit body text.

Use the last value for single-value trailers. Render a chunk heading when `Fleet-Chunk` exists. Otherwise render `run/<epic>`.

Use the first seven SHA characters for display, but retain full SHA values in reconciliation events.

Deduplicate by full SHA before sorting.

Build each section with one pure formatter:

```ts
const last = (commit: GitCommit, key: string): string | null =>
  commit.trailers[key]?.at(-1) ?? null;

const section = (graph: Graph, commit: GitCommit): string => {
  const chunk = last(commit, "Fleet-Chunk");
  const owner = chunk ?? "run/" + graph.epic;
  const lines = [
    `## ${owner} - ${commit.subject}`,
    "",
    `- Commit: \`${commit.sha.slice(0, 7)}\``,
    `- Time: ${commit.committedAt}`,
  ];
  const fields = [
    ["Attempt", last(commit, "Fleet-Attempt")],
    ["Gate", last(commit, "Fleet-Gate")],
    ["Evidence", last(commit, "Fleet-Evidence")],
    ["Issue", normalizeIssue(graph.repo, last(commit, "Fleet-Issue"))],
  ] as const;
  for (const [label, value] of fields) {
    if (value) lines.push(`- ${label}: ${value}`);
  }
  return lines.join("\n");
};
```

Join the fixed header and sections with two newlines. Add one final newline.

- [ ] **Step 4: Add the CLI command**

Add:

```text
fleet render log <epic-dir>
```

The command must:

1. Require a valid graph.
2. Call `Git.commits("--all")` so unmerged chunk commits and merge commits are available.
3. Render with `renderGitLog`.
4. Write `log.md.tmp`.
5. Rename it to `log.md`.
6. Print `log: <absolute path>\n`.

Unlike reconciliation, this explicit command must exit 1 when Git fails. It must keep the previous `log.md` when the read fails.

- [ ] **Step 5: Add public seam tests**

Use a temporary Git repository with trailer commits.

Assert that:

- `fleet render log <dir>` writes only matching epic commits.
- A second run produces the same bytes.
- An invalid Git repository exits 1 and keeps an old `log.md`.

- [ ] **Step 6: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test src/render/log.test.ts fleet.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0.

- [ ] **Step 7: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/src/render \
  skills/engineering/fleet-ship/scripts/fleet.ts \
  skills/engineering/fleet-ship/scripts/fleet.test.ts
git commit -m "feat(fleet-ship): render log from git trailers"
```

---

### Task 8: Accept an epic directory in teardown

**Files:**

- Modify: `skills/engineering/fleet-ship/scripts/fleet.ts`
- Test: `skills/engineering/fleet-ship/scripts/fleet.test.ts`

**Issue:** [#95](https://github.com/Necmttn/skills/issues/95)

- [ ] **Step 1: Write failing compatibility tests**

Add:

1. A dry run against an epic directory with resources split across `ledger.mac.jsonl` and `ledger.linux.jsonl`. Assert both appear.
2. An execute test at the runner seam. Assert `fleet.run.teardown` appends to the current `ledger.<slug>.jsonl`.
3. A legacy `.jsonl` invocation with `--epic demo` still works.
4. An epic-directory invocation can infer the epic from the directory basename when `--epic` is absent.
5. A legacy `.jsonl` invocation without `--epic` exits 2.

- [ ] **Step 2: Run the focused test and verify red**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test fleet.test.ts
```

Expected: the epic-directory cases fail because teardown provides `ledgerLayer(ledger)` directly.

- [ ] **Step 3: Change only the ledger selection seam**

Rename the positional argument from `ledger` to `target` and its help name to `epic-dir-or-ledger`.

Make `--epic` optional. Resolve:

```ts
const paths = isLedgerFile(target) ? null : epicPaths(target, slugOf());
const epicName = Option.getOrNull(epic) ?? paths?.epic ?? null;
if (!epicName) {
  return yield* new UsageError({
    message: "--epic is required with a legacy ledger file",
  });
}
```

Provide `ledgerLayerFor(target)` to `teardown`. This gives an epic directory all-machine reads and current-machine appends.

Keep `--archive-dir`, the archive file format, resource close order, dry-run default, and legacy behavior unchanged. Do not redesign teardown in this task.

- [ ] **Step 4: Update help and error text**

Use:

```text
fleet teardown <epic-dir-or-ledger> [--epic <epic>] [--session <name>] [--archive-dir <dir>] [--execute]
```

Change “ledger does not exist” to “ledger or epic dir does not exist.”

- [ ] **Step 5: Run focused and full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test fleet.test.ts
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0.

- [ ] **Step 6: Commit**

```bash
git add skills/engineering/fleet-ship/scripts/fleet.ts \
  skills/engineering/fleet-ship/scripts/fleet.test.ts
git commit -m "fix(fleet-ship): teardown from an epic directory"
```

---

### Task 9: Put trailers and the dagr pane into the fleet instructions

**Files:**

- Modify: `skills/engineering/fleet-ship/SKILL.md`
- Modify: `skills/engineering/fleet-ship/REFERENCE.md`

- [ ] **Step 1: Add the exact trailer contract to both discipline blocks**

Add the same short contract to the Claude and non-Claude blocks:

```text
TRAILER CONTRACT: Every fleet commit and PR body must end with
Fleet-Epic: <epic>
Fleet-Chunk: <slug>/<chunk-id>
Fleet-Attempt: <n>
Use separate git commit -m paragraphs. Do not put these keys only in REPORT.md.
```

Replace each bare commit command with:

```bash
git add -A ':!BRIEF.md' ':!REPORT.md'
git commit -m "<conventional subject>" \
  -m "Fleet-Epic: <epic>" \
  -m "Fleet-Chunk: <slug>/<chunk-id>" \
  -m "Fleet-Attempt: <n>"
```

Tell builders to copy the same three trailer lines to the PR body. The orchestrator later adds the merge-only trailers.

- [ ] **Step 2: Add the merge trailer recipe**

At the irreversible merge step, require these six trailers in the squash commit body:

```text
Fleet-Epic: <epic>
Fleet-Chunk: <slug>/<chunk-id>
Fleet-Attempt: <n>
Fleet-Gate: PASS
Fleet-Evidence: verified
Fleet-Issue: #<issue>
```

Give the exact GitHub CLI form:

```bash
gh pr merge "$PR" --squash \
  --subject "$SUBJECT" \
  --body "$(git interpret-trailers --if-exists replace --if-missing add \
    --trailer "Fleet-Epic: $EPIC" \
    --trailer "Fleet-Chunk: $REPORT_NAME" \
    --trailer "Fleet-Attempt: $ATTEMPT" \
    --trailer "Fleet-Gate: PASS" \
    --trailer "Fleet-Evidence: verified" \
    --trailer "Fleet-Issue: #$ISSUE" </dev/null)"
```

Immediately read the landed commit with `git show -s --format=%B <sha> | git interpret-trailers --parse`. Abort housekeeping if a required key is missing.

Add the epic landing contract: matching `Fleet-Epic`, `Fleet-Gate: PASS`, `Fleet-Evidence: verified`, and `Fleet-Issue`, with no `Fleet-Chunk`.

- [ ] **Step 3: Add reconciliation to the wake protocol**

Change the first commands of every epic-mode wake to:

```bash
fleet reconcile "$EPIC_DIR" --live
fleet state "$EPIC_DIR" --live
```

State that Git runs first. GitHub supplies only open and closed PR facts. Herdr supplies pane existence only with `--live`.

State that warnings do not stop a wake. The source is skipped, and the next wake tries again.

- [ ] **Step 4: Add dagr setup and open instructions**

Next to the pi.orchestrator plugin setup, add:

```bash
herdr plugin install aemrebarut/herdr-dagr
herdr plugin list --json
```

After `fleet init`, verify:

```bash
fleet dagr "$EPIC_DIR"
test -L "$REPO_ROOT/.dagr"
test -f "$EPIC_DIR/.dagr/run.json"
```

From the fleet tab, open the pane with:

```bash
herdr plugin action invoke open-dagr --plugin herdr-dagr
```

Explain that the plugin reads `.dagr/run.json` from its current code repository. It does not inherit the fleet tab environment.

- [ ] **Step 5: Add the end-of-wake record commands**

After the wake's final `fleet log`, which refreshes dagr automatically, run:

```bash
fleet dagr "$EPIC_DIR"
fleet render log "$EPIC_DIR"
```

Add `"$EPIC_DIR/log.md"` to the next fleet-home housekeeping commit. Keep `"$EPIC_DIR/.dagr/"` ignored.

Every orchestrator pane mint must log `role=orchestrator`:

```bash
fleet log "$EPIC_DIR" fleet.resource.minted "pane:$PANE_ID" \
  label=orchestrator role=orchestrator
```

- [ ] **Step 6: Replace teardown examples**

Use epic mode as the primary form:

```bash
fleet teardown "$EPIC_DIR" --session "fleet-$EPIC" --execute
```

Keep the legacy `<ledger.jsonl> --epic <epic>` form in one compatibility note.

- [ ] **Step 7: Add the fixed `log.md` format**

Document the headings from Task 7. State that `log.md` is derived and must never be edited by hand.

State that `git interpret-trailers --parse` is the only parser. A prose line that looks similar does not count.

- [ ] **Step 8: Verify the instruction diff**

Run:

```bash
rg -n "Fleet-Epic|Fleet-Chunk|Fleet-Attempt|Fleet-Gate|Fleet-Evidence|Fleet-Issue" \
  skills/engineering/fleet-ship/SKILL.md \
  skills/engineering/fleet-ship/REFERENCE.md
rg -n "fleet reconcile|fleet dagr|fleet render log|open-dagr|herdr-dagr|role=orchestrator" \
  skills/engineering/fleet-ship/SKILL.md \
  skills/engineering/fleet-ship/REFERENCE.md
rg -n "fleet teardown <ledger>|fleet teardown \\"\\$LEDGER\\"" \
  skills/engineering/fleet-ship/SKILL.md \
  skills/engineering/fleet-ship/REFERENCE.md
```

Expected:

- Both instruction files contain all six trailer keys.
- Both files contain the new runtime commands.
- The final search returns only the labeled legacy compatibility note.

- [ ] **Step 9: Run full gates**

Run:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: all commands exit 0.

- [ ] **Step 10: Commit**

```bash
git add skills/engineering/fleet-ship/SKILL.md \
  skills/engineering/fleet-ship/REFERENCE.md
git commit -m "docs(fleet-ship): require trailers and dagr wake flow"
```

---

### Task 10: Run the chunk 2 tracer and final gates

**Inputs:**

- Historical ledger: `/Users/necmttn/Projects/forge-interviews/docs/superpowers/fleet-runs/forge-web.jsonl`
- Historical plan: `/Users/necmttn/Projects/forge-interviews/docs/superpowers/plans/2026-09-03-forge-web-plan.md`
- Smoke graph: `skills/engineering/fleet-ship/scripts/src/dagr/fixtures/forge-web-smoke.graph.json`
- Installed binary: `/Users/necmttn/.config/herdr/plugins/github/herdr-dagr-bd0ed2fe5515/bin/dagr`

- [ ] **Step 1: Run the exact automated gates**

Run from the skills worktree:

```bash
bun run --cwd skills/engineering/fleet-ship/scripts test
bun run --cwd skills/engineering/fleet-ship/scripts typecheck
```

Expected: every test passes and the type check exits 0.

- [ ] **Step 2: Validate the golden dagr document with the installed binary**

Run:

```bash
/Users/necmttn/.config/herdr/plugins/github/herdr-dagr-bd0ed2fe5515/bin/dagr \
  check skills/engineering/fleet-ship/scripts/src/dagr/fixtures/demo.run.json \
  --strict --json
```

Expected: `[]` and exit 0.

- [ ] **Step 3: Build a disposable forge-web projection**

Create one temporary directory and record its printed path:

```bash
SMOKE_ROOT="$(mktemp -d)"
SMOKE_EPIC="$SMOKE_ROOT/forge-web"
mkdir -p "$SMOKE_EPIC"
cp skills/engineering/fleet-ship/scripts/src/dagr/fixtures/forge-web-smoke.graph.json \
  "$SMOKE_EPIC/graph.json"
cp /Users/necmttn/Projects/forge-interviews/docs/superpowers/fleet-runs/forge-web.jsonl \
  "$SMOKE_EPIC/ledger.mac.jsonl"
DAGR_BIN=/Users/necmttn/.config/herdr/plugins/github/herdr-dagr-bd0ed2fe5515/bin/dagr \
  bun skills/engineering/fleet-ship/scripts/fleet.ts dagr "$SMOKE_EPIC"
```

Expected:

- The command exits 0.
- It writes `$SMOKE_EPIC/.dagr/run.json`.
- The file uses contract v3.
- It contains the three real forge-web chunk ids and their historical states.

- [ ] **Step 4: Check and snapshot the forge-web projection**

Run:

```bash
/Users/necmttn/.config/herdr/plugins/github/herdr-dagr-bd0ed2fe5515/bin/dagr \
  check "$SMOKE_EPIC/.dagr/run.json" --strict --json
/Users/necmttn/.config/herdr/plugins/github/herdr-dagr-bd0ed2fe5515/bin/dagr \
  view "$SMOKE_EPIC/.dagr/run.json" --snapshot --compact --width 140
```

Expected:

- The check prints `[]`.
- The snapshot shows mechanical and judgment lane projects.
- It shows `a1-schemas`, `a3-store-interface`, and `b3-d1-store`.
- Dependency rails reach the final `gate/forge-web/land` task.
- Completion evidence remains visible as asserted for the historical ledger.

- [ ] **Step 5: Open the herdr-dagr pane**

Verify the installed plugin:

```bash
herdr plugin list --json | jq -e \
  '.result.plugins[] | select(.id == "herdr-dagr" and .enabled == true)'
```

From `$SMOKE_EPIC` in the fleet tab, run:

```bash
(cd "$SMOKE_EPIC" && herdr plugin action invoke open-dagr --plugin herdr-dagr)
```

Visually confirm the same lanes, chunk dependency chain, states, evidence, and final gate from Step 4.

Close only the pane created by this action. Remove only the recorded `$SMOKE_ROOT` directory after the check. Do not use a name pattern.

- [ ] **Step 6: Prove reconcile idempotence at the public seam**

In the temporary Git fixture from `fleet.test.ts`, run `fleet reconcile` twice.

Record:

- First appended count.
- Second appended count of zero.
- Ledger line count after each call.
- One merge event with full commit SHA, normalized PR reference, and verified evidence.

This can be a test assertion. Do not use the live forge-web repository because its old commits predate the trailer contract.

- [ ] **Step 7: Inspect the final diff for scope and placeholders**

Run:

```bash
git status --short
git diff --check origin/main...HEAD
git diff --stat origin/main...HEAD
git diff --name-only origin/main...HEAD
rg -n "TODO|TBD|placeholder|similar to|implement later" \
  skills/engineering/fleet-ship/scripts/src/git \
  skills/engineering/fleet-ship/scripts/src/github \
  skills/engineering/fleet-ship/scripts/src/reconcile \
  skills/engineering/fleet-ship/scripts/src/dagr \
  skills/engineering/fleet-ship/scripts/src/render/log.ts \
  skills/engineering/fleet-ship/SKILL.md \
  skills/engineering/fleet-ship/REFERENCE.md
```

Expected:

- The diff contains only files named in this plan.
- `git diff --check` prints nothing.
- The placeholder scan prints nothing.
- No `BRIEF.md` or `REPORT.md` file is tracked.

- [ ] **Step 8: Check every acceptance row**

| Requirement | Proof |
|---|---|
| Every fleet commit and PR body has base trailers | Both discipline blocks and their tests or exact searches |
| Merge commits have all six trailers | Merge recipe and post-merge parser check |
| Git parsing uses `interpret-trailers` | Git adapter test with trailer-like prose |
| Git merge facts reconcile offline | Pure and CLI tests |
| GitHub supplies only two PR facts | Recorded response tests |
| Herdr runs only with `--live` | Runner call test |
| External source failure does not fail a wake | One failure test per source |
| Reconcile is idempotent | Two-run line-count test |
| Dagr uses contract v3 | Golden file and strict check |
| Dagr writes atomically | Failed-check preservation test |
| Missing dagr warns and still publishes | Publisher test |
| `fleet log` refreshes dagr | CLI test |
| `fleet init` makes the safe local link | Real temporary repository test |
| Git conflicts remain notes | Golden projection test |
| Human holds name the owner unblock | Golden projection test |
| `log.md` comes only from trailers | Exact renderer test |
| Teardown reads every machine ledger | Epic-directory test |
| forge-web is visible in herdr-dagr | Snapshot and pane tracer |

- [ ] **Step 9: Prepare the implementation report**

Report:

- Worktree and branch.
- Commit list.
- Full test count and type-check result.
- Dagr strict-check output.
- Forge-web snapshot and pane result.
- Reconcile first and second appended counts.
- Any warning or unresolved concern.

The PR body must include `Closes #95`. Do not close issues 67, 83, or 84 in this chunk.

---

## Completion boundary

Chunk 2 is complete only when all ten tasks are committed, every automated gate is green, the strict dagr check is clean, and the forge-web tracer is visible.

Do not start rollout chunk 3 from this plan. Chunk 3 needs a separate plan for GitHub sync, issue hierarchy, and the epic merge model.
