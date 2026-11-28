# Coordination, claims, and merge

## Multi-orchestrator coordination (MANDATORY - several fleets run this repo concurrently)
The registry is **fleetboard**. Use the deployed board through `~/Projects/fleetboard/fleetctl.ts`.
The CLI default is `https://fleetboard-v2.nokta-studio.workers.dev`; `--board` overrides
`FLEET_BOARD_URL`, which overrides that default. Local and remote machines use the same board.
The localhost POC is retired. Never restart it or direct agents to the Mac's port 7777.
Drive it with `bun ~/Projects/fleetboard/fleetctl.ts <register|heartbeat|claim|release|attn|event|events|deregister>`
- claim returns exit 1 + holder when a resource is taken. Heartbeat each orchestrator wake. If the
board is unreachable, record the exact command, URL, exit code, and error in
`docs/superpowers/fleet-runs/ACTIVE.md` in the target repo. This fallback records work;
it does not grant a distributed merge claim. Hold merges until the board claim is available.
Live lessons that forced this: a fleet rebased main under another fleet's staged merge; three merges
landed vitest-breaking test files; a port cleanup killed a sibling fleet's dev servers and a native
build mid-compile.
1. **Register on run start** (epic, status), **deregister on run end**, heartbeat between.
2. **Claims are exclusive, TTL'd + FIFO** (Fleetboard v2 Durable Object alarm; #15 owns the mechanics -
   this documents the protocol you follow, not the DO internals). A taken claim returns exit 1 + the
   holder + your FIFO queue position; the queue position is HONORED - your turn comes in order, never
   jump it or poll-race it. A claim whose TTL expires **auto-releases** - an expired holder has LOST the
   claim (mid-merge expiry: see Merge under claim). **Claim discipline is REQUIRED, not nice-to-have:**
   several gating machines merge this repo concurrently and the claim is the ONLY serialization.
   Resources: `main-merge` (only the holder merges/rebases main - the full flow is Merge under claim
   below; others hold their gated branches and wait their queue turn), `sim:<udid>` (boot a SEPARATE
   simulator per fleet - `xcrun simctl list devices available` then `boot`; never install/launch on a
   claimed sim), `ports:<app>` (better: run dev stacks from YOUR worktree so `scripts/worktree-ports.sh`
   + portless auto-offset - then no port claim is needed), `neon:<project>` (dev-DB migrations).
3. **Before killing anything shared** (kill-port-listeners, `just * kill`, pkill, sim uninstall):
   check the registry; if another fleet holds the claim, work around it or queue.
4. **Shared merge gate**: `bun run test:vitest` from the repo root must be green before ANY merge to
   main, whatever the fleet's own runner is (bun-runner-only gates shipped broken files three times).
5. **The bell - single attention surface**: when blocked on a human decision or a must-see finding,
   `fleetctl attn <fleet-id> "<one-line ask>"` (shows on the board + ntfy phone push) - plus
   PushNotification when running on the user's Mac. Never ring for routine progress; the user watches
   the board's attention list as the only inbox and expects silence otherwise.
   Read the user's answer through the attention event procedure below.
6. **Name your orchestrator pane/tab** (`herdr tab create --label "orchestrator:<epic>"`) so
   `herdr agent list` yields a truthful census.
7. **Start the run's own herdr session + open its ledger.** One session per fleet run, named
   `fleet-<epic>`. `herdr session list` first - reuse it if it is already running; otherwise start it
   headless: `nohup herdr --session fleet-<epic> server </dev/null >/dev/null 2>&1 &` (no `setsid` - macOS
   has none; probed 2026-09-03, the server survives the spawning shell), then poll
   `herdr --session fleet-<epic> agent list` until it answers (~2s). YOUR orchestrator pane stays in the
   default session (the human sees it without attaching; `session stop` can never kill it). From here on
   EVERY command that touches a fleet resource carries the prefix `herdr --session fleet-<epic> …`
   (remote: `ssh <host> 'herdr --session fleet-<epic> …'`; the same session name on every machine).
   The ledger is `docs/superpowers/fleet-runs/<epic>.jsonl` in the target repo, written ONLY through
   the `fleet` CLI - `fleet` below means `bun ~/.claude/skills/fleet-ship/scripts/fleet.ts` (TypeScript on
   Effect 4; `bun install` once in that `scripts/` dir; `alias fleet='bun ~/.claude/skills/fleet-ship/scripts/fleet.ts'`
   per shell) - see 'Ledger + state view'. First three events, in this order:
   `fleet log <ledger> fleet.run.started <epic> session=fleet-<epic> runmap=<url> kanban=<url>`,
   `fleet log <ledger> fleet.resource.minted session:fleet-<epic> label=fleet-<epic>`, and one
   `fleet.policy.set` per routing/steering rule in force (lane file version included).

### Connection and machine preflight

Prefer the `fleetboard` MCPHub tools for shared reads when available:
`fleetboard-status`, `fleetboard-machine`, `fleetboard-health`, `fleetboard-events`,
and `fleetboard-snapshot` (clients may render underscores instead of hyphens).
For current claims, FIFO queues, and attention, call snapshot with
`since: 9007199254740991` to omit event history. Discard its echoed cursor in this mode.
Use actual event sequence numbers for incremental event reads.
The MCP tools are read-only; registration, heartbeats, events, attention requests,
and claims still use the joined machine's CLI identity. A shared hub identity
cannot distinguish individual machine claim holders. Reconnect the MCP client
if its cached tool list predates this server. The CLI remains the read fallback.

Before registration or recovery, run `bun ~/Projects/fleetboard/fleetctl.ts status`.
Use its exit code to determine whether the board responds. An empty fleet list is not an outage.
If a request stalls, use a bounded read to separate connection failure from authentication failure:

```bash
curl --fail-with-body --show-error --max-time 15 "${FLEET_BOARD_URL:-https://fleetboard-v2.nokta-studio.workers.dev}/health"
```

If the CLI uses `--board`, use that same URL for this probe.
Check the local identity in `${XDG_CONFIG_HOME:-$HOME/.config}/fleetboard/machine` against the returned machine registry.
Check `state`, heartbeat age, `policy.allowedHours`, `policy.maxConcurrentPanes`,
`dynamic.inWindowNow`, and `dynamic.freeSlots` before assignment.
An active machine with no allowed hours or a zero task limit cannot receive scheduled work.
Report this as a policy block, not a connection failure. Preserve deliberate owner limits.
After an authorized policy correction, send `fleetctl machine heartbeat` and verify the returned capacity.
Use the existing machine token. Never print tokens or join a duplicate machine to bypass an error.
HTTP 401/403 requires an identity or authorization check; HTTP 404 requires a route/deployment check.

### Read attention answers

Before `fleetctl attn`, save the event cursor. Include `--chunk <bare-chunk-id>` and save
the returned attention `id`. Prefer MCP `fleetboard-events` with `since: <cursor>`
and `type: ATTENTION_ANSWERED`, or read `fleetctl events --since <cursor> --type ATTENTION_ANSWERED`
on each wake, or use `fleetctl watch` with the same cursor and type.
Accept only an event whose `payload.attentionId` equals that saved id; read `payload.answer`.
Persist the highest processed `seq` and the attention id in the run's recovery record.
The authenticated owner dashboard also exposes attention through `/dashboard/state`.
Public `/state` contains fleets and machines only; it cannot supply attention answers or claim ownership.
An empty event result means no matching answer yet, not approval or a board outage.

### Merge under claim - the ONLY way anything lands on main
Merge-worthiness = the FULL fleet-ship workflow passed WHEREVER the chunk ran (plan → cheap-lane build →
multi-agent review → feedback traced → final smart-model review - i.e. per-chunk-loop step 6's cross-model
consensus gate, UNCHANGED and referenced here, not redefined). Run that gate on YOUR OWN machine BEFORE
claiming - a claim held while you still review starves the queue. Passing the chain on ANY machine is
sufficient - NO central re-review. Central merge queue REJECTED (#6, verbatim): it "re-runs suites already
run, idles branches on one machine's availability, recreates the single-machine dependency" - that is why
the passing-workflow-on-any-machine model is used instead. The flow (ordered; no step skippable):
1. **Claim** `main-merge` - or take your FIFO queue position and wait your turn (do other work; never
   poll-race or jump the queue).
2. **Rebase** the gated branch on latest main (only the holder may touch main).
3. **Repo-root gate LOCALLY:** the repo's FULL root gate (`bun run test:vitest`-equivalent from the repo
   root, whatever the fleet's own runner - the Shared merge gate rule above) runs green on the MERGING
   machine, before the merge.
4. **Re-assert the claim, then squash-merge** to main. Step 3's local root gate can outrun the TTL, so at
   this irreversible instant re-verify the claim is STILL yours; merge + push ONLY under a live claim - if it
   expired, do NOT merge, drop to abort + re-queue below. (#15's DO fences the push so an expired holder's
   merge is rejected - naming the re-check point here; the enforcement is #15's.)
5. **Emit `MERGED`** (`fleetctl event MERGED --machine <slug> --chunk <chunk-id> …` - the lifecycle
   event; see Child→parent lifecycle events).
6. **Release** the claim.
**TTL expiry mid-merge: abort + re-queue, NEVER half-merge.** The expired claim auto-releases and the next
holder may touch main - so on expiry (or on noticing you have outlived the TTL): abort the in-flight
rebase/merge (`git rebase --abort` / `git merge --abort`; main stays untouched, your gated branch is
durable), re-enter the FIFO queue, and on reacquire restart from step 2 - main has moved. Steps 2-5 happen
ONLY while you verifiably hold the claim.
Hold-tagged chunks stop at GATED for the human before this flow - see Held chunks below (#33). Forward
pointers, out of scope here: chunk→machine placement stays on the Mac (#35); claim DO/alarm internals are
Fleetboard v2 (#15). This protocol is E2E-verified by the tracer bullet (skills#13), not a unit suite.

### Held chunks - hold:human stops at GATED (skills#33)
Autonomous merge on workflow pass is the DEFAULT - a hold is the named exception, never a new gate on
everything. The Mac scheduler tags `hold:human` (or `hold:central`) at ASSIGNMENT on exactly three chunk
classes: **reactor-subtle, security-critical, user-facing design** (tagging + placement are #35's - here
you only honor a tag that arrives). The tag travels in the chunk's queue entry; whoever runs the chunk
(steward or orchestrator) honors it per chunk:
1. Run the FULL per-chunk loop unchanged through the consensus gate → emit `GATED` (the lifecycle
   event) → **STOP. Do NOT claim `main-merge`.**
2. **Ring the bell:** `fleetctl attn <fleet-id> "<slug>/<chunk-id> <one-line gate verdict> <link>"` -
   machine-namespaced chunk id + gate verdict + a LINK the owner can open: today a PR/compare URL or the
   chunk's run-archive section; when the access-plane link surface lands (#11) the link upgrades to its
   artifact URL - forward pointer only, do not block on it.
3. Flip the pane label to `✋ <chunk-id>` (the existing needs-a-HUMAN glyph, already paired with
   `fleetctl attn`) - mirrored on the board's attention list per the sidebar invariant.
4. **Read the owner's answer for YOUR attention id** using the attention event procedure above. Two
   branches, both explicit:
   - **approve** → proceed to Merge under claim above, UNCHANGED (claim/FIFO → rebase → local root gate →
     squash-merge → `MERGED` → release).
   - **reject / changes** → SEND-BACK: re-open the chunk with the owner's findings as the brief - a fresh
     spawn in the SAME worktree (the Housekeeping send-back pattern), findings judged via
     `superpowers:receiving-code-review`; the chunk re-enters the loop at build and re-rings on its next
     `GATED`.
