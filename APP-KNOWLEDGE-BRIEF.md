# Unified app knowledge and tracking

## Authorization and objective

The user explicitly requests: "spawn claude fable to plan and built this via subagents."
You are the Fable orchestrator. Plan, delegate implementation to subagents, integrate, test, and review a working result. Continue from planning into implementation without another approval round. Use separate file ownership or worktrees for concurrent builders. Keep the user informed in ASD-STE100 Simplified Technical English: short sentences, one idea each, active voice.

## Existing sources

- This repository's `kb-site/README.md`, `build.ts`, `SHIPPING.md`, `SOTA.md`, `EXPERIMENTS.md`, `REJECTIONS.md`, `IDEA-ROAST.md`, and `external/`. The existing HTML knowledge browser is generated at `kb-site/dist/index.html`.
- `/Users/necmttn/wiki/index.md` and `/Users/necmttn/wiki/playbook/apps.md`: accepted and candidate rules with stable IDs; related concept pages and verdicts. Treat the wiki as read-only input. Preserve source status and provenance.
- `/Users/necmttn/Projects/apps/docs/playbooks/`: new-app, app-store-submission, lockin-release-flow, growth, paywalls, analytics, launch readiness, and related guides.
- `/Users/necmttn/Projects/apps/docs/knowledge/`, especially Superwall synthesis.
- `/Users/necmttn/Projects/apps/apps/lockin-chinese/docs/APP_STORE_SUBMISSION.md` and `LAUNCH_CHECKLIST.md`; `/Users/necmttn/Projects/apps/templates/new-app/` checklist templates.
- Existing skills referenced by kb-site/build.ts. Reuse their procedures through references instead of creating competing copies.

## User requirements

Unify collected app knowledge, decisions, procedures, references, and shipping checks. Track each app independently. JSONL is the user's preferred structured storage. Markdown remains suitable for detailed prose.

One CLI must list apps/checks, show an individual checklist or item, compare apps, explain what to do and how, and expose references. Add safe edits for status, owner, notes, and evidence. The HTML browser and CLI use the same records.

Support online storage and updates so trusted people can contribute items and improve instructions. Git-backed private collaboration is the proposed first approach, not an already provisioned service. Implement a concrete, tested collaboration/sync path and contribution documentation. Keep content access explicit; local absolute paths alone cannot support collaborators. Prepare publishable content without copying the whole private wiki or secrets. Do not claim online availability until verified. If a specific remote or hosting choice needs owner input, finish the local implementation and publication preparation first, then state the precise remaining decision.

## Design constraints

1. Inventory sources and reconcile duplicate/conflicting requirements before seeding records. Record unresolved conflicts instead of silently choosing a rule.
2. Stable item IDs, revisioned definitions, source references, applicability, and cadence (initial setup versus every release).
3. Separate rule acceptance (`candidate`, `decided`, `verified`, `retired`) from app completion (`todo`, `in_progress`, `blocked`, `done`, `not_applicable`, or justified equivalents).
4. App completion binds to a requirement revision and release/build when relevant. Requirement changes expose stale evidence as needing review.
5. Evidence is required where a check claims verification. Never fabricate completion for existing apps; preserve dated historical evidence without implying it verifies a later build.
6. Human-readable errors for malformed JSONL, duplicate IDs, dangling references, and invalid transitions. Deterministic output and safe writes; a current-state JSONL model is sufficient because Git retains history.
7. Comparisons distinguish blocked, excluded, stale, and complete checks. CLI should also expose machine-readable output.
8. Keep source licensing and access boundaries from kb-site/external. Linked-only sources remain linked-only.

## Implementation conventions

Read applicable CLAUDE.md/AGENTS.md and existing package conventions. Use Bun. New scripts/CLI core should follow the owner's Effect v4 preference: Context.Service, Layers, Effect FileSystem/Path/Clock/process, and unstable/cli Command, with BunServices at the thin entry. Read relevant effect-solutions guides first. Reuse packages where feasible; inspect `/Users/necmttn/Projects/apps/docs/PACKAGES.md` before adding a package/helper. Use Vitest, not bun:test. Keep dependency additions proportionate.

This isolated checkout is `/Users/necmttn/Projects/necmttn-skills-wt/app-knowledge-tracking`, branch `feat/app-knowledge-tracking`. Bootstrap already ran with `bun install --ignore-scripts`; it generated a bun.lock from package-lock.json. Account for that deliberate bootstrap artifact before committing. The original skills checkout has unrelated edits; leave it untouched. If apps-repo edits are needed, create a separate worktree and bootstrap it first.

## Delivery

Write a reviewable plan, then build via subagents. Validate real CLI workflows, revision staleness, comparisons, collaboration conflict handling, and the HTML view. Provide a source inventory, migration notes, commands, test results, and exact local/online limitations. Commit task changes on the feature branch and prepare a reviewable PR if repository authorization permits. Do not merge, deploy, create a public repository, or publish private content without explicit authorization. User app-release gates remain intact.

Keep progress in a durable report in this worktree and notify the user in Herdr when the result is ready. This work is not complete at the plan stage.
