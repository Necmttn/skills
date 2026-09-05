#!/usr/bin/env bash

# Start a Codex TUI pane and prove its argv turn actually ran.
# Run on the pane's herdr server; resolves monitor-tail.py beside itself.
#
# Usage: verify-codex-launch.sh --session <session> <name> <worktree> <anchor-pane> <report-name> <fleet-id> [extra codex args...]
#
# Everything after <fleet-id> is passed straight through to codex BEFORE the argv
# brief, so the caller supplies the lane's argv from ~/.ax/fleet-routing.json, e.g.
#   verify-codex-launch.sh --session fleet-lockin-prelaunch 019 "$WT" w22:p5 \
#     mac-necmttn/019 fleet-lockin-prelaunch \
#     -c 'model_reasoning_effort="medium"'
# Without it you inherit ~/.codex/config.toml, which is model_reasoning_effort="max"
# on this machine - wasteful on clear-spec mechanical chunks.

set -uo pipefail

usage() {
  cat >&2 <<'EOF'
Usage: verify-codex-launch.sh --session <session> <name> <worktree> <anchor-pane> <report-name> <fleet-id> [extra codex args...]
EOF
}

if [[ ${1:-} != "--session" || $# -lt 7 || -z ${2:-} ]]; then
  usage
  exit 2
fi

SESSION=$2; NAME=$3; WORKTREE=$4; ANCHOR_PANE=$5; REPORT_NAME=$6; FLEET_ID=$7
shift 7
CODEX_ARGS=("$@")

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
NORMALIZER=$SCRIPT_DIR/monitor-tail.py
INITIAL_DELAY_SECONDS=${CODEX_BOOT_INITIAL_DELAY_SECONDS:-10}
DEADLINE_SECONDS=${CODEX_BOOT_DEADLINE_SECONDS:-90}
POLL_SECONDS=${CODEX_BOOT_POLL_SECONDS:-5}
TRUST_TAIL_LINES=${CODEX_BOOT_TRUST_TAIL_LINES:-80}
# Was 40. A pane that boots and starts working immediately scrolls the turn token
# out of a short tail well inside the deadline -> false BOOT_HUNG + a false bell
# on a healthy pane (live 2026-07-21). Read enough scrollback to still see it.
TAIL_LINES=${CODEX_BOOT_TAIL_LINES:-400}

if [[ ! -f "$NORMALIZER" ]]; then
  echo "ERRORED:$REPORT_NAME missing monitor-tail helper: $NORMALIZER"
  exit 2
fi

# --- Trust detection -------------------------------------------------------
# codex only shows the Yes/No trust modal for an UNtrusted cwd. When the worktree
# (or any ancestor) is trust_level="trusted" in ~/.codex/config.toml there is no
# modal at all. The config check is only a hint. A config miss must still confirm
# the visible modal before it sends Enter.
codex_path_is_trusted() {
  local p=$1 cfg=${CODEX_HOME:-$HOME/.codex}/config.toml
  [[ -f $cfg ]] || return 1
  python3 - "$p" "$cfg" <<'PY'
import os
import sys
import tomllib

target = os.path.realpath(sys.argv[1])
try:
    with open(sys.argv[2], "rb") as handle:
        config = tomllib.load(handle)
except (OSError, tomllib.TOMLDecodeError):
    sys.exit(1)

projects = config.get("projects", {})
if not isinstance(projects, dict):
    sys.exit(1)

trusted = {
    os.path.realpath(path)
    for path, settings in projects.items()
    if isinstance(path, str)
    and isinstance(settings, dict)
    and settings.get("trust_level") == "trusted"
}
p = target
while True:
    if p in trusted:
        sys.exit(0)
    parent = os.path.dirname(p)
    if parent == p:
        break
    p = parent
sys.exit(1)
PY
}

codex_trust_modal_is_visible() {
  python3 -c '
import re
import sys

text = sys.stdin.read()
text = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", text)
text = " ".join(text.split())
required = (
    "Do you trust the contents of this directory?",
    "Working with untrusted contents comes with higher risk of prompt injection.",
    "Yes, continue",
    "No, exit",
)
sys.exit(0 if all(part in text for part in required) else 1)
'
}

TRUSTED=0
if codex_path_is_trusted "$WORKTREE"; then
  TRUSTED=1
fi

TURN_TOKEN="fleet-turn:$NAME:$(date +%s)"
ARGV_BRIEF="Read BRIEF.md and execute it fully [$TURN_TOKEN]"

if ! split=$(herdr --session "$SESSION" pane split "$ANCHOR_PANE" \
  --direction down --cwd "$WORKTREE" --no-focus); then
  echo "ERRORED:$REPORT_NAME Codex pane failed to split"
  bun ~/Projects/fleetboard/fleetctl.ts attn "$FLEET_ID" "$REPORT_NAME ERRORED: Codex pane failed to split" || :
  exit 1
fi
if ! PANE_ID=$(printf '%s' "$split" | python3 -c '
import json, sys
result = json.load(sys.stdin)["result"]
pane = result.get("pane", result)
pane_id = pane["pane_id"]
if not isinstance(pane_id, str) or not pane_id:
    raise ValueError("pane_id is empty")
print(pane_id)
'); then
  echo "ERRORED:$REPORT_NAME unable to resolve split pane"
  bun ~/Projects/fleetboard/fleetctl.ts attn "$FLEET_ID" "$REPORT_NAME ERRORED: unable to resolve split pane" || :
  exit 1
fi

if ! herdr --session "$SESSION" agent start "$NAME" --kind codex --pane "$PANE_ID" -- \
  --dangerously-bypass-approvals-and-sandbox "${CODEX_ARGS[@]}" "$ARGV_BRIEF"; then
  echo "ERRORED:$REPORT_NAME Codex pane failed to start"
  bun ~/Projects/fleetboard/fleetctl.ts attn "$FLEET_ID" "$REPORT_NAME ERRORED: Codex pane failed to start" || :
  exit 1
fi

if [[ $TRUSTED -eq 1 ]]; then
  echo "TRUSTED:$REPORT_NAME cwd is trust_level=trusted; skipping modal accept"
else
  sleep "$INITIAL_DELAY_SECONDS"
  visible=$(herdr --session "$SESSION" agent read "$PANE_ID" \
    --source visible --lines "$TRUST_TAIL_LINES" 2>/dev/null || :)
  if printf '%s' "$visible" | codex_trust_modal_is_visible; then
    if ! herdr --session "$SESSION" agent send-keys "$PANE_ID" Enter; then
      echo "ERRORED:$REPORT_NAME unable to accept visible Codex trust prompt"
      bun ~/Projects/fleetboard/fleetctl.ts attn "$FLEET_ID" "$REPORT_NAME ERRORED: unable to accept visible Codex trust prompt" || :
      exit 1
    fi
    echo "TRUST_PROMPT:$REPORT_NAME visible Codex trust prompt accepted"
  else
    echo "TRUST_PROMPT_ABSENT:$REPORT_NAME config has no trusted ancestor; no key sent"
  fi
fi

deadline=$(( $(date +%s) + DEADLINE_SECONDS ))
boot_ready=0
status=unknown
while [[ $(date +%s) -lt $deadline ]]; do
  agent=$(herdr --session "$SESSION" agent get "$NAME" 2>/dev/null || :)
  status=$(printf '%s' "$agent" | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["agent"]["agent_status"])' 2>/dev/null || printf unknown)
  # A fast chunk can be finished before the first poll; done/idle is valid proof.
  tail=$(herdr --session "$SESSION" agent read "$NAME" --source recent --lines "$TAIL_LINES" 2>/dev/null || :)
  if printf '%s' "$tail" | python3 "$NORMALIZER" past-boot --status "$status" --turn-token "$TURN_TOKEN"; then
    boot_ready=1
    break
  fi
  sleep "$POLL_SECONDS"
done

if [[ $boot_ready -ne 1 ]]; then
  echo "BOOT_HUNG:$REPORT_NAME status=$status no-argv-activity-after-${DEADLINE_SECONDS}s"
  bun ~/Projects/fleetboard/fleetctl.ts attn "$FLEET_ID" "$REPORT_NAME BOOT_HUNG: no argv activity after ${DEADLINE_SECONDS}s" || :
  # Preserve the pane for classification and recovery. Never auto-kill it.
  exit 1
fi

echo "BOOT_READY:$REPORT_NAME status=$status trusted=$TRUSTED"
