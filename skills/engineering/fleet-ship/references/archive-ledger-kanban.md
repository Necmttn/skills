# Pane archives, teardown, ledger, and kanban

Before accepting completion or executing closure, verify [Durable task delivery](../../herdr-agent-orchestration/references/durable-delivery.md).
A local commit and report alone do not permit pane closure. Preserve a remote branch, draft PR, and committed recovery record.

## Read a pane (plain text)
```sh
SESSION=fleet-<epic>
herdr --session "$SESSION" agent read <name> --source visible --lines 30
herdr --session "$SESSION" agent get <name>   # JSON: .result.agent.agent_status and .result.agent.pane_id
ssh <host> 'herdr --session fleet-<epic> agent read <name> --source visible --lines 30'   # required form from another machine
```

## Archive a pane result before close (housekeeping)
```sh
# NAME is the bare local herdr target; REPORT_NAME is <machine-slug>/<chunk-id>.
# Every fleet resource lives in the run's session: H="herdr --session fleet-$EPIC" (remote: ssh <host> "$H ...").
# LEDGER=docs/superpowers/fleet-runs/$EPIC.jsonl; FLEET="bun $HOME/.claude/skills/fleet-ship/scripts/fleet.ts"
# 1. capture (name-addressed) → the git-tracked run archive (0.8: agent read prints plain text)
mkdir -p docs/superpowers/fleet-runs
{ echo "## $REPORT_NAME"; echo "PR #$PR · $COMMIT · gate: $VERDICT"; echo;
  $H agent read "$NAME" --source recent --lines 400; echo;
} >> "docs/superpowers/fleet-runs/$EPIC.md"
$FLEET log "$LEDGER" fleet.chunk.archived "$REPORT_NAME" pr="$PR" commit="$COMMIT"
git add "docs/superpowers/fleet-runs/$EPIC.md" "$LEDGER" && git commit -m "chore(fleet): archive $REPORT_NAME result"
# 2. THEN teardown (capture the worktree's ABSOLUTE path before removing it)
PID=$($H agent get "$NAME" | python3 -c 'import sys,json;print(json.load(sys.stdin)["result"]["agent"]["pane_id"])')
WT="$(cd ".claude/worktrees/$NAME" && pwd)"
$H pane close "$PID"; $FLEET log "$LEDGER" fleet.resource.closed "pane:$PID"
git worktree remove .claude/worktrees/$NAME --force; git branch -D feat/$NAME
# 3. DerivedData sweep - each Xcode build in a worktree mints ~/Library/Developer/Xcode/DerivedData/<App>-<hash>,
#    5-9GB per app; unswept they pile up (394GB / 80 dirs, live lesson 2026-07-17).
#    Match ONLY by exact WorkspacePath inside the removed worktree - never by app-name pattern
#    (concurrent fleets build the same app from other worktrees).
for p in ~/Library/Developer/Xcode/DerivedData/*/info.plist; do
  case "$(/usr/libexec/PlistBuddy -c 'Print :WorkspacePath' "$p" 2>/dev/null)" in
    "$WT"/*) rm -rf "$(dirname "$p")";;
  esac
done
```
Restore: `cat docs/superpowers/fleet-runs/$EPIC.md` (authority) + `$FLEET state $LEDGER`, or local
`herdr session attach fleet-$EPIC` while the session still exists; for a remote interactive re-entry use
`herdr --remote <host> --session fleet-$EPIC` (UI attach only, never a driving-command prefix).

## Teardown

```sh
fleet teardown <ledger.jsonl> --epic <epic> --session fleet-<epic> [--archive-dir docs/superpowers/fleet-runs] [--execute]
# fleet = bun ~/.claude/skills/fleet-ship/scripts/fleet.ts
```

| Flag | Meaning |
|---|---|
| `--epic <epic>` | Required archive filename stem. |
| `--session <name>` | The run's herdr session; every herdr call is prefixed with it, and it is stopped + deleted last. |
| `--archive-dir <dir>` | Capture destination; defaults to `docs/superpowers/fleet-runs`. |
| `--execute` | Archive and close exact ledger resources. Without it, the script only prints its dry-run plan and never calls herdr. |

The command reads `fleet.resource.minted` minus `fleet.resource.closed` (subject `<type>:<id>`), appends
`fleet.resource.closed` per reconciled resource and `fleet.run.teardown closed=<n>` after it verifies no
recorded pane or agent survives. Order: panes (capture first) → tabs → workspaces → survivors check →
session stop + delete. Re-running the dry-run against the last run's ledger is the teardown smoke test;
every resource should show `already-closed`.

## Ledger recipes (JSONL, CloudEvents 1.0 - see SKILL 'Ledger + state view')

```sh
LEDGER=docs/superpowers/fleet-runs/<epic>.jsonl
fleet state "$LEDGER" --live                                  # the per-wake view (fleet session from the ledger)
fleet state "$LEDGER" --tail 50                               # ledger-only, no server needed
jq -r 'select(.type|startswith("fleet.chunk.")) | [.time,.subject,.type,.data.gist//""] | @tsv' "$LEDGER"
jq -r 'select(.type=="fleet.resource.minted") | .subject' "$LEDGER" | sort > /tmp/m; \
  jq -r 'select(.type=="fleet.resource.closed") | .subject' "$LEDGER" | sort > /tmp/c; comm -23 /tmp/m /tmp/c   # still open
jq -c 'select(.subject=="<slug>/<chunk-id>")' "$LEDGER"      # one chunk's full history
```

Self-test: `cd ~/.claude/skills/fleet-ship/scripts && bun test` (34 tests: schema, ledger, fold/render, an in-memory `Herdr`, a fake `herdr` binary for the CLI adapter, and the `fleet` CLI end to end) plus `bunx tsc --noEmit`.

## Kanban (GitHub Project v2 via gh; needs `project` scope)
```sh
gh project create --owner <user> --title "<title>" --format json        # → number + id (PVT_…)
gh project field-list <num> --owner <user> --format json                # → Status field id + option ids
# add a card (draft) + set Status:
IID=$(gh project item-create <num> --owner <user> --title "<report-name>" --body "<wave·engine·branch·pane=<report-name>·PR>" --format json | jq -r .id)
gh project item-edit --id "$IID" --project-id <PVT_id> --field-id <STATUS_field_id> --single-select-option-id <option_id>
```
Move a card: re-run `item-edit` with the target Status option id (Todo→In Progress→Done). Dogfood findings
= new Todo cards linked (in body) to the chunk.
