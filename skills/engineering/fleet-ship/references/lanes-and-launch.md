# Engine lanes and pane launch

## Machine names and shared identity

Keep three identifiers distinct:

- `NAME=<chunk-id>` is the bare, server-local herdr agent name.
- `REPORT_NAME=<machine-slug>/<chunk-id>` identifies the chunk on shared records.
- `FLEET_TAB_LABEL=fleet:<epic>` on the primary machine and `fleet:<epic>@<slug>` elsewhere.

Use the bare name only on the server that owns the agent. Use the report name in ledgers, cards, maps, events, attention items, archives, handoffs, and user reports.

Drive a remote server by running the complete command there:

```bash
ssh "$HOST" 'herdr --session fleet-<epic> agent read <chunk-id>'
```

Keep the host explicit on each remote call. The `herdr --remote` option opens the interactive interface. It does not drive remote commands.

## Select a lane

Read [fleet-routing.json](../fleet-routing.json) at run start and after any routing instruction. Its enabled lane records supply the work match, engine, and launch arguments.

Before assignment, verify the engine and arguments on the target machine. For required review, follow [the tandem contract](../../herdr-agent-orchestration/references/tandem-review.md): prefer independent Argon; if unavailable or ineligible, use a frontier Codex/Astra or Claude Opus/Fable reviewer from a different engine. Lightweight fallback does not qualify. Record an unavailable lane and select another enabled lane for the same work class. Preserve explicit user overrides in the run ledger.

The routing file owns model aliases and effort settings. This reference does not copy them.

## Locate bundled scripts

Set `FLEET_SHIP_DIR` to the directory containing the fleet skill:

```bash
export FLEET_SHIP_DIR="$PWD/skills/engineering/fleet-ship"
test -f "$FLEET_SHIP_DIR/scripts/verify-codex-launch.sh" || exit 2
```

Use the installed skill directory when the source checkout is unavailable.

## Codex pane launch

An untrusted working directory can show a trust prompt before the first task. Text sent during that prompt can terminate or corrupt the turn.

Pass the brief pointer and a unique token in the initial launch arguments. Then run the bundled verifier before sending more input:

```bash
SESSION=fleet-<epic>
NAME=<chunk-id>
WORKTREE=<worktree>
ANCHOR_PANE=<pane-id-in-the-fleet-tab>
REPORT_NAME=<machine-slug>/<chunk-id>

bash "$FLEET_SHIP_DIR/scripts/verify-codex-launch.sh" \
  --session "$SESSION" \
  "$NAME" "$WORKTREE" "$ANCHOR_PANE" "$REPORT_NAME" <fleet-id> \
  <arguments from the selected routing lane>
```

The session and anchor pane are required. The verifier never selects the default session.

Use `herdr --session "$SESSION" tab list` or `tab get` to confirm the target fleet tab. Select one pane in that tab as `ANCHOR_PANE`.

The verifier splits a pane below the anchor. It starts Codex in the new pane with the selected routing arguments.

The verifier parses the Codex TOML configuration to detect trusted path ancestors. A configuration miss does not prove that a prompt exists.

The verifier sends `Enter` only after the visible pane contains the complete Codex trust prompt. An ordinary prompt receives no input.

The verifier requires substantive activity after the initial prompt. `BOOT_READY` permits later input. `BOOT_HUNG` requires inspection and fallback. It leaves the pane open for inspection.

For a remote pane, run the verifier on the pane server. Quote each dynamic argument before it enters the remote command.

Use headless execution when later steering is unnecessary. A headless process can finish with uncommitted changes, so the normal completion gate still checks commits or a dirty worktree.

## Launch completion

Finish the launch phase only when:

- the pane belongs to the intended fleet session, workspace, and tab;
- the selected engine uses the recorded routing arguments;
- the initial brief is complete;
- the agent reports active work or a valid terminal result;
- the waiter and monitor can address the agent by its local name.
