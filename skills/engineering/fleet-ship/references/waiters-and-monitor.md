# Waiters and liveness monitor

## Idle-waiter (the notification spine) - COMMIT-GATED
Bare idle false-fires: a pane reports idle while *holding on a background shell* (suite/review), flapping
idle↔working → notification storm. Gate the waiter on a polled `idle|done` status plus a real
**commit beyond origin/main** (= chunk done).
`/tmp/herdr_wait.sh`:
```sh
P="$1"; WT="$2"; REPORT_NAME="${3:?pass machine-slug/chunk-id}"   # P stays the bare local agent name
st(){ herdr agent get "$P" | python3 -c 'import sys,json;print(json.load(sys.stdin)["result"]["agent"]["agent_status"])' 2>/dev/null; }
for i in $(seq 1 160); do
  herdr agent wait "$P" --timeout 90000 >/dev/null 2>&1 || :  # backpressure only; ignore its exit code
  case "$(st)" in idle|done) ;; *) sleep 2; continue;; esac
  if [ -n "$WT" ]; then
    c=$(git -C "$WT" rev-list --count origin/main..HEAD 2>/dev/null || echo 0)
    [ "${c:-0}" -gt 0 ] && { echo "DONE:$REPORT_NAME committed=$c"; exit 0; }
    sleep 25   # idle but uncommitted = still holding → keep waiting
  else echo "IDLE_OR_DONE:$REPORT_NAME"; exit 0; fi
done
echo "TIMEOUT:$REPORT_NAME"; exit 0
```
NOTE (2026-07-05): if the orchestrator's harness reaps long-running background shells (waiters killed
repeatedly), fall back to ScheduleWakeup/timed polling - less responsive, kill-proof.
Run **on the pane's machine** in the background per active pane:
`bash /tmp/herdr_wait.sh <name> <worktree> <report-name>` (through `ssh <host> '...'` when remote) →
it exits only on polled `idle|done` plus a real commit → the harness re-invokes the orchestrator → sweep.
(Pass the worktree to commit-gate; omit it only for doc/spec panes that may legitimately finish with no
further commit.)

**Refinement (canonical build waiter): commit-gate fires on the FIRST commit — but a pane doing logical/incremental commits (task-by-task) isn't done at commit #1.** Require BOTH stable terminal status (two `agent get` polls accepting explicit `idle|done`, separated by a settle) AND `>=1` commit: `wait idle (exit ignored) → poll status → settle → poll status && commits>0 → DONE`. Live lesson: a multi-task G0 pane committed Task 1 then kept working; the bare commit-gate merged mid-chunk.

**Refinement 2 (LIVE define_view run — three failures the commit-only gate can't see):**
1. **A build pane can finish gated-green but NOT `git commit`.** Codex is *inconsistent*: same brief, some chunks committed, one finished with work staged/modified but uncommitted -> `rev-list origin/main..HEAD` empty forever -> waiter spins to TIMEOUT (~silent 30-40 min), orchestrator never advances. SAME failure as a dogfood pane leaving work uncommitted -- NOT dogfood-specific. **Gate build panes on stable-idle AND (commit OR dirty-working-tree)**: `dirty=$(git -C "$WT" status --porcelain)`. Emit a DISTINCT signal -- `READY` (committed) vs `READY_UNCOMMITTED` (idle+dirty); on the latter the orchestrator commits the pane's work ITSELF (`git add -A ':!BRIEF.md' ':!REPORT.md' && git commit`) before gating. Belt: every brief must say *"run `git add -A ':!BRIEF.md' ':!REPORT.md' && git commit` before you stop -- an uncommitted worktree is treated as UNFINISHED."*
2. **Panes finish in status `done`, not `idle`.** Codex ends a chunk in `agent_status: done` (terminal), so a waiter gating on `= idle` only loops past a finished pane to TIMEOUT. ALWAYS accept `idle|done` (build AND dogfood waiters).
3. **Wait semantics (herdr 0.8.0): `herdr agent wait <t>` with NO flag matches `idle|done|blocked` - the full terminal set - and `--until done` is first-class.** The old `--status` flag and its exits-1-on-done trap are GONE; still treat the wait as backpressure only and poll `herdr agent get` for the authoritative payload. Do NOT use screen sentinels (`pane wait-output --regex`) as a fast-path for claude panes: Claude Code >=2.1.x collapses tool output, so a briefed `echo <sentinel>` never reaches the screen (probed live 2026-08-15; see the SKILL's Herdr backchannel primitives). The git-state gate (commit OR dirty) stays the authority; a `blocked` wake routes to the unblock path, not the gate.

Corrected canonical build waiter:
```sh
P="$1"; WT="$2"; REPORT_NAME="${3:?pass machine-slug/chunk-id}"   # P stays the bare local name
st(){ herdr agent get "$P" | python3 -c 'import sys,json;print(json.load(sys.stdin)["result"]["agent"]["agent_status"])' 2>/dev/null; }
for i in $(seq 1 240); do
  herdr agent wait "$P" --timeout 8000 >/dev/null 2>&1 || :  # backpressure only; ignore its exit code
  case "$(st)" in idle|done) ;; *) sleep 2; continue;; esac
  sleep 4; case "$(st)" in idle|done) ;; *) continue;; esac              # settle; guard idle flaps
  c=$(git -C "$WT" rev-list --count origin/main..HEAD 2>/dev/null)
  [ "${c:-0}" -gt 0 ] && { echo "READY:$REPORT_NAME committed=$c"; exit 0; }
  [ -n "$(git -C "$WT" status --porcelain 2>/dev/null)" ] && { echo "READY_UNCOMMITTED:$REPORT_NAME idle+dirty"; exit 0; }
  sleep 4
done
echo "TIMEOUT:$REPORT_NAME"; exit 1
```

**Dogfood / non-committing panes need a STABLE-IDLE gate** (they never commit, and flap idle↔working while
driving a running app, so commit-gate and bare-idle both fail). "Done" = a polled `idle|done` status both
before AND after a settle pause:
```sh
P="$1"; REPORT_NAME="${2:?pass machine-slug/chunk-id}"   # P stays the bare local name
st(){ herdr agent get "$P" | python3 -c 'import sys,json;print(json.load(sys.stdin)["result"]["agent"]["agent_status"])' 2>/dev/null; }
for i in $(seq 1 120); do
  herdr agent wait "$P" --timeout 90000 >/dev/null 2>&1 || :  # backpressure only; ignore its exit code
  case "$(st)" in idle|done) ;; *) sleep 2; continue;; esac
  sleep 45                                                               # settle
  case "$(st)" in idle|done) echo "STABLE-IDLE:$REPORT_NAME"; exit 0;; esac # parse failure/unknown stays running
done
```

## Liveness monitor (the SECOND spine - catches stuck/errored/dead; waiters only catch done)
The idle-waiter blocks until `idle|done`, so it is BLIND to a pane that errored, froze mid-`working`, or went
`unknown` - that pane just spins to a silent ~30-40 min TIMEOUT. Run ONE monitor loop for the whole fleet
(`run_in_background`, re-arming) alongside the per-pane waiters. It **rings** the orchestrator on a caught
pane (via `fleetctl attn` + PushNotification); it never auto-kills - the orchestrator classifies the tail and
recovers after failure classification (close the confirmed dead pane → select a successor from the active routing policy → verify agent access in the same installed worktree).

Error signatures (grep the tail case-insensitively - extend per engine):
`out of credits|usage limit|hit your (usage|rate) limit|try again at|rate.?limit|429|403|5[0-9][0-9] (Bad Gateway|Internal|Service)|ECONNREFUSED|ETIMEDOUT|ENOTFOUND|network error|connection (refused|reset|closed)|socket hang up|fetch failed|panic|Traceback|FATAL|command not found|No such file`

Use the tracked `scripts/monitor-tail.py` helper rather than copying terminal-UI regexes into monitor loops.
It normalizes only known volatile Codex chrome: startup spinner elapsed time, `esc to interrupt`, and
context-percentage footers. It preserves real commands, logs, model output, and errors. Its public regression
check is `python3 scripts/test-monitor-tail.py` from this skill directory.

`/tmp/herdr_monitor.sh` - sweeps ALL active fleet panes; state file diffs normalized progress across sweeps:
```sh
STATE="${1:-/tmp/herdr_monitor_state}"; STALL_SWEEPS="${2:-4}"   # 4 sweeps × ~120s ≈ 8 min stuck-threshold
MACHINE_SLUG="${MACHINE_SLUG:?export the fleetctl join machine slug}"
SESSION="${FLEET_SESSION:?export the explicit fleet session name}"
NORMALIZER="${FLEET_SHIP_DIR:-}/scripts/monitor-tail.py"
[ -f "$NORMALIZER" ] || { echo "ERRORED:monitor missing monitor-tail helper; set FLEET_SHIP_DIR as above"; exit 2; }
# export NAMES="chunk-a chunk-b …" (your fleet's chunk ids) OR export FLEET_TAB=<fleet tab id> (filtered client-side; herdr agent list takes no flags) before running - scoping is mandatory
SIG='out of credits|usage limit|hit your (usage|rate) limit|try again at|rate.?limit|429| 403 | 5[0-9][0-9] |ECONNREFUSED|ETIMEDOUT|ENOTFOUND|network error|connection (refused|reset|closed)|socket hang up|fetch failed|panic|Traceback|FATAL|command not found'
touch "$STATE"
for sweep in $(seq 1 720); do          # ~24h at 120s; re-arm from the orchestrator on exit
  # Scope to THIS fleet's chunk names ONLY - never ring on the orchestrator or a sibling fleet's panes.
  # Set NAMES to your chunk ids ("chunk-a chunk-b …") OR filter agent list by your fleet tab id.
  NAMES="${NAMES:-$(herdr --session "$SESSION" agent list | python3 -c 'import sys,json,os;[print(a["name"]) for a in json.load(sys.stdin)["result"]["agents"] if a.get("name") and a.get("tab_id")==os.environ.get("FLEET_TAB")]' 2>/dev/null)}"
  for N in $NAMES; do
    REPORT_NAME="$MACHINE_SLUG/$N"
    WT=".claude/worktrees/$N"
    g=$(herdr --session "$SESSION" agent get "$N" 2>/dev/null); [ -z "$g" ] && { echo "DEAD:$REPORT_NAME gone from agent list"; continue; }   # vanished → ring+respawn
    st=$(printf '%s' "$g" | python3 -c 'import sys,json;print(json.load(sys.stdin)["result"]["agent"]["agent_status"])' 2>/dev/null)
    # QUOTA_LOW - read the rate-limit window from telemetry (never scrape footers). "5h 100%" / "7d 0%" = percent LEFT.
    # Below QUOTA_MIN (default 10) the pane can still write: emit once and send ROTATE NOW so a handoff exists BEFORE the usage-limit error kills it.
    lim=$(printf '%s' "$g" | python3 -c 'import sys,json,re;t=json.load(sys.stdin)["result"]["agent"].get("tokens") or {};m=re.findall(r"(\d+)%",t.get("limit",""));print(min(map(int,m)) if m else "")' 2>/dev/null)
    if [ -n "$lim" ] && [ "$lim" -le "${QUOTA_MIN:-10}" ] && ! grep -q "^quota	$N$" "$STATE"; then
      printf 'quota\t%s\n' "$N" >> "$STATE"
      echo "QUOTA_LOW:$REPORT_NAME limit=${lim}% left"
      case "$st" in working) : ;; *) herdr --session "$SESSION" agent prompt "$N" "ROTATE NOW: write the rotation handoff per REFERENCE schema (branch, checkpoint commit, remaining work), commit it, then park with an empty prompt. Your provider quota is almost dry." >/dev/null 2>&1 ;; esac
      continue
    fi
    tail=$(herdr --session "$SESSION" agent read "$N" --source recent --lines 40 2>/dev/null)
    # ERRORED - ring NOW, don't wait out the stall window
    if printf '%s' "$tail" | grep -Eiq "$SIG"; then
      line=$(printf '%s' "$tail" | grep -Ei "$SIG" | tail -1)
      echo "ERRORED:$REPORT_NAME :: $line"; continue
    fi
    # progress fingerprint: status + normalized-tail fingerprint + commits-beyond-main.
    # A spinner that changes only elapsed time now remains unchanged; real output still changes it.
    c=$(git -C "$WT" rev-list --count origin/main..HEAD 2>/dev/null || echo 0)
    h=$(printf '%s' "$tail" | python3 "$NORMALIZER" fingerprint)
    fp="$st:$h:$c"
    prev=$(grep "^$N	" "$STATE" | cut -f2); cnt=$(grep "^$N	" "$STATE" | cut -f3); cnt=${cnt:-0}
    if [ "$fp" = "$prev" ]; then cnt=$((cnt+1)); else cnt=0; fi
    grep -v "^$N	" "$STATE" > "$STATE.tmp" 2>/dev/null; printf '%s\t%s\t%s\n' "$N" "$fp" "$cnt" >> "$STATE.tmp"; mv "$STATE.tmp" "$STATE"
    # STUCK - no change for STALL_SWEEPS while NOT idle/done (idle/done is the waiter's job, not a stall)
    case "$st" in idle|done) : ;; *) [ "$cnt" -ge "$STALL_SWEEPS" ] && echo "STUCK:$REPORT_NAME status=$st unchanged ${cnt}×";; esac
  done
  sleep 120   # backpressure between sweeps (fine inside a background script - same as the waiter scripts above)
done
```
Any `ERRORED:` / `STUCK:` / `DEAD:` / `BOOT_HUNG:` / `QUOTA_LOW:` line the orchestrator sees on the background task's output → read that
pane's tail, classify (real long compile vs frozen), and recover per Hard rules. `STALL_SWEEPS` guards a legit long suite:
a pane running tests has *meaningful changing* output (fingerprint moves → cnt resets); only an inert pane, including a
timer-only boot spinner, accumulates cnt. Tune the threshold up for repos with multi-minute compiles. `BOOT_HUNG` is
raised by the separate bounded spawn verifier, not by the waiter; preserve that pane and classify it before any recovery.
NOTE: if the harness reaps this background shell (same risk as the waiters), fall back to a `ScheduleWakeup`-timed sweep
that runs the loop body ONCE per orchestrator wake - kill-proof, less responsive.
