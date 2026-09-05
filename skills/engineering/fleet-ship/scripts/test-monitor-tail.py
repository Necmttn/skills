#!/usr/bin/env python3
"""Regression checks for the fleet monitor-tail helper's public CLI."""

from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path


SCRIPT = Path(__file__).with_name("monitor-tail.py")
LAUNCH_SCRIPT = Path(__file__).with_name("verify-codex-launch.sh")
TURN_TOKEN = "fleet-turn:chunk-71:1700000000"

BOOT_TAIL_A = """Starting MCP servers: sites-design-picker (12s elapsed)
• 12s elapsed • esc to interrupt
90% context left
"""
BOOT_TAIL_B = """Starting MCP servers: sites-design-picker (1m 12s elapsed)
• 1m 12s elapsed • esc to interrupt
89% context left
"""
ROTATING_SPINNER_A = "⠂ Starting MCP servers: sites-design-picker (1m 12s elapsed)\n"
ROTATING_SPINNER_B = "⠙ Starting MCP servers: sites-design-picker (1m 13s elapsed)\n"
MODEL_BRAILLE_A = "• The model rendered braille ⠋ as meaningful output.\n"
MODEL_BRAILLE_B = "• The model rendered braille ⠙ as meaningful output.\n"
CONTEXT_SENTENCE_A = "• I reduced orchestrator context by 40% with a smaller handoff.\n"
CONTEXT_SENTENCE_B = "• I reduced orchestrator context by 41% with a smaller handoff.\n"
ECHOED_PROMPT_TAIL = f"""Starting MCP servers: sites-design-picker (1m 12s elapsed)
› Read BRIEF.md and execute it fully [{TURN_TOKEN}]
"""
ECHOED_PROMPT_WITH_BOOT_CHROME_TAIL = f"""Starting MCP servers: sites-design-picker (1m 12s elapsed)
› Read BRIEF.md and execute it fully [{TURN_TOKEN}]
• 1m 12s elapsed • esc to interrupt
"""
REAL_OUTPUT_TAIL = f"""Starting MCP servers: sites-design-picker (1m 12s elapsed)
• 1m 12s elapsed • esc to interrupt
89% context left
Read BRIEF.md and execute it fully [{TURN_TOKEN}]
• I’ll inspect the brief and repository guidance first.
"""


def run(*args: str, stdin: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        input=stdin,
        text=True,
        capture_output=True,
        check=False,
    )


def fingerprint(text: str) -> str:
    result = run("fingerprint", stdin=text)
    assert result.returncode == 0, result.stderr
    return result.stdout.strip()


def past_boot(status: str, tail: str) -> subprocess.CompletedProcess[str]:
    return run("past-boot", "--status", status, "--turn-token", TURN_TOKEN, stdin=tail)


@dataclass(frozen=True)
class LaunchRun:
    process: subprocess.CompletedProcess[str]
    herdr_calls: list[list[str]]
    fleetboard_calls: list[str]


def launch_with_fake_herdr(*, trust_config: str, scenario: str = "ready") -> LaunchRun:
    with tempfile.TemporaryDirectory() as temporary_directory:
        temporary_path = Path(temporary_directory)
        argument_log = temporary_path / "herdr-arguments.jsonl"
        turn_brief = temporary_path / "turn-brief"
        fleetboard_log = temporary_path / "fleetboard-arguments"
        closed_log = temporary_path / "closed-panes"
        trust_accepted = temporary_path / "trust-accepted"
        date_state = temporary_path / "date-state"
        worktree = temporary_path / "worktree"
        worktree.mkdir()
        codex_home = temporary_path / "codex-home"
        codex_home.mkdir()
        if trust_config == "trusted-literal":
            (codex_home / "config.toml").write_text(
                f"[projects.'{temporary_path}']\ntrust_level = \"trusted\"\n",
                encoding="utf-8",
            )
        elif trust_config == "untrusted":
            (codex_home / "config.toml").write_text(
                "[projects.'/another/project']\ntrust_level = \"trusted\"\n",
                encoding="utf-8",
            )
        else:
            raise ValueError(f"unknown trust config: {trust_config}")

        fake_bin = temporary_path / "bin"
        fake_bin.mkdir()
        fake_herdr = fake_bin / "herdr"
        fake_herdr.write_text(
            """#!/usr/bin/env bash
python3 -c 'import json,os,sys; open(os.environ["HERDR_ARGUMENT_LOG"], "a", encoding="utf-8").write(json.dumps(sys.argv[1:]) + "\\n")' "$@"

if [[ ${1:-} != "--session" || -z ${2:-} ]]; then
  exit 64
fi
shift 2

case "${1:-} ${2:-}" in
  "pane split")
    printf '%s\n' '{"result":{"pane":{"pane_id":"pane-71"}}}'
    ;;
  "agent start")
    printf '%s' "${@: -1}" > "$HERDR_TURN_BRIEF"
    ;;
  "agent get")
    printf '%s\n' '{"result":{"agent":{"pane_id":"pane-71","agent_status":"working"}}}'
    ;;
  "agent read")
    token=$(cat "$HERDR_TURN_BRIEF")
    if [[ $HERDR_SCENARIO == trust-prompt* && ! -f $HERDR_TRUST_ACCEPTED ]]; then
      printf 'Do you trust the contents of this directory?\n'
      if [[ $HERDR_SCENARIO == "trust-prompt-wrapped" ]]; then
        printf 'Working with untrusted contents comes with higher risk of\n'
        printf '  prompt injection.\n'
      else
        printf 'Working with untrusted contents comes with higher risk of prompt injection.\n'
      fi
      printf '› 1. Yes, continue\n  2. No, exit\n'
    elif [[ $HERDR_SCENARIO == "timeout" ]]; then
      printf '› %s\n• 1s elapsed • esc to interrupt\n' "$token"
    else
      printf '› %s\n• I am executing the brief.\n' "$token"
    fi
    ;;
  "agent send-keys")
    touch "$HERDR_TRUST_ACCEPTED"
    ;;
  "agent close"|"pane close")
    printf '%s\n' "$*" >> "$HERDR_CLOSED_LOG"
    ;;
  *)
    exit 65
    ;;
esac
""",
            encoding="utf-8",
        )
        fake_herdr.chmod(0o755)
        fake_bun = fake_bin / "bun"
        fake_bun.write_text(
            """#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FLEETBOARD_ARGUMENT_LOG"
exit 0
""",
            encoding="utf-8",
        )
        fake_bun.chmod(0o755)
        fake_date = fake_bin / "date"
        fake_date.write_text(
            """#!/usr/bin/env bash
count=0
if [[ -f $HERDR_DATE_STATE ]]; then
  read -r count < "$HERDR_DATE_STATE"
fi
if (( count < 3 )); then
  printf '1000\n'
else
  printf '1001\n'
fi
printf '%s\n' "$((count + 1))" > "$HERDR_DATE_STATE"
""",
            encoding="utf-8",
        )
        fake_date.chmod(0o755)
        environment = {
            **os.environ,
            "PATH": f"{fake_bin}:{os.environ['PATH']}",
            "HERDR_ARGUMENT_LOG": str(argument_log),
            "HERDR_TURN_BRIEF": str(turn_brief),
            "HERDR_CLOSED_LOG": str(closed_log),
            "HERDR_TRUST_ACCEPTED": str(trust_accepted),
            "HERDR_DATE_STATE": str(date_state),
            "HERDR_SCENARIO": scenario,
            "FLEETBOARD_ARGUMENT_LOG": str(fleetboard_log),
            "CODEX_HOME": str(codex_home),
            "CODEX_BOOT_INITIAL_DELAY_SECONDS": "0",
            "CODEX_BOOT_DEADLINE_SECONDS": "1",
            "CODEX_BOOT_POLL_SECONDS": "0",
        }
        process = subprocess.run(
            [
                "bash",
                str(LAUNCH_SCRIPT),
                "--session",
                "fleet-session-71",
                "chunk-71",
                str(worktree),
                "anchor-pane-71",
                "machine/chunk-71",
                "fleet-71",
                "--model",
                "gpt-5.6-luna",
                "-c",
                'model_reasoning_effort="medium"',
            ],
            text=True,
            capture_output=True,
            check=False,
            env=environment,
        )
        calls = [json.loads(line) for line in argument_log.read_text(encoding="utf-8").splitlines()]
        fleetboard_calls = (
            fleetboard_log.read_text(encoding="utf-8").splitlines()
            if fleetboard_log.exists()
            else []
        )
        return LaunchRun(process, calls, fleetboard_calls)


def main() -> None:
    launch_syntax = subprocess.run(["bash", "-n", str(LAUNCH_SCRIPT)], text=True, capture_output=True, check=False)
    assert launch_syntax.returncode == 0, launch_syntax.stderr

    missing_session = subprocess.run(
        ["bash", str(LAUNCH_SCRIPT), "chunk-71", "/tmp/worktree", "anchor-pane-71", "machine/chunk-71", "fleet-71"],
        text=True,
        capture_output=True,
        check=False,
    )
    assert missing_session.returncode == 2
    assert "--session <session>" in missing_session.stderr

    trusted_launch = launch_with_fake_herdr(trust_config="trusted-literal")
    assert trusted_launch.process.returncode == 0, trusted_launch.process.stderr
    assert "BOOT_READY:machine/chunk-71 status=working trusted=1" in trusted_launch.process.stdout
    assert all(call[:2] == ["--session", "fleet-session-71"] for call in trusted_launch.herdr_calls)
    split_call = trusted_launch.herdr_calls[0]
    assert split_call[:8] == [
        "--session",
        "fleet-session-71",
        "pane",
        "split",
        "anchor-pane-71",
        "--direction",
        "down",
        "--cwd",
    ]
    assert split_call[-1] == "--no-focus"
    start_call = trusted_launch.herdr_calls[1]
    assert start_call[:9] == [
        "--session",
        "fleet-session-71",
        "agent",
        "start",
        "chunk-71",
        "--kind",
        "codex",
        "--pane",
        "pane-71",
    ]
    assert start_call[9:15] == [
        "--",
        "--dangerously-bypass-approvals-and-sandbox",
        "--model",
        "gpt-5.6-luna",
        "-c",
        'model_reasoning_effort="medium"',
    ]
    assert start_call[-1].startswith("Read BRIEF.md and execute it fully [fleet-turn:chunk-71:")
    assert not any(call[2:4] == ["agent", "send-keys"] for call in trusted_launch.herdr_calls)

    ordinary_launch = launch_with_fake_herdr(trust_config="untrusted")
    assert ordinary_launch.process.returncode == 0, ordinary_launch.process.stderr
    assert not any(call[2:4] == ["agent", "send-keys"] for call in ordinary_launch.herdr_calls)

    trust_prompt_launch = launch_with_fake_herdr(trust_config="untrusted", scenario="trust-prompt")
    assert trust_prompt_launch.process.returncode == 0, trust_prompt_launch.process.stderr
    trust_keys = [
        call
        for call in trust_prompt_launch.herdr_calls
        if call[2:4] == ["agent", "send-keys"]
    ]
    assert trust_keys == [["--session", "fleet-session-71", "agent", "send-keys", "pane-71", "Enter"]]
    visible_read = ["--session", "fleet-session-71", "agent", "read", "pane-71", "--source", "visible"]
    assert any(call[:7] == visible_read for call in trust_prompt_launch.herdr_calls)
    visible_index = next(i for i, call in enumerate(trust_prompt_launch.herdr_calls) if call[:7] == visible_read)
    key_index = trust_prompt_launch.herdr_calls.index(trust_keys[0])
    assert visible_index < key_index

    wrapped_prompt_launch = launch_with_fake_herdr(
        trust_config="untrusted",
        scenario="trust-prompt-wrapped",
    )
    assert wrapped_prompt_launch.process.returncode == 0, wrapped_prompt_launch.process.stderr
    wrapped_keys = [
        call
        for call in wrapped_prompt_launch.herdr_calls
        if call[2:4] == ["agent", "send-keys"]
    ]
    assert wrapped_keys == [["--session", "fleet-session-71", "agent", "send-keys", "pane-71", "Enter"]]

    timeout_launch = launch_with_fake_herdr(trust_config="trusted-literal", scenario="timeout")
    assert timeout_launch.process.returncode == 1
    assert "BOOT_HUNG:machine/chunk-71" in timeout_launch.process.stdout
    assert not any(call[2:4] in (["agent", "close"], ["pane", "close"]) for call in timeout_launch.herdr_calls)
    assert timeout_launch.fleetboard_calls, "the fake bun must intercept the timeout notification"

    raw_a = hashlib.sha256(BOOT_TAIL_A.encode()).hexdigest()
    raw_b = hashlib.sha256(BOOT_TAIL_B.encode()).hexdigest()
    assert raw_a != raw_b, "fixture must demonstrate the old raw-tail failure"

    boot_a = fingerprint(BOOT_TAIL_A)
    boot_b = fingerprint(BOOT_TAIL_B)
    assert boot_a == boot_b, "volatile spinner elapsed time must not count as progress"
    assert fingerprint(ROTATING_SPINNER_A) == fingerprint(ROTATING_SPINNER_B), "startup braille frames must not count as progress"
    assert fingerprint(MODEL_BRAILLE_A) != fingerprint(MODEL_BRAILLE_B), "model braille must remain meaningful"
    assert fingerprint(CONTEXT_SENTENCE_A) != fingerprint(CONTEXT_SENTENCE_B), "model prose about context must remain meaningful"
    assert fingerprint(REAL_OUTPUT_TAIL) != boot_b, "meaningful agent output must count as progress"

    assert past_boot("working", BOOT_TAIL_B).returncode != 0, "startup UI is not a running argv turn"
    assert past_boot("working", ECHOED_PROMPT_TAIL).returncode != 0, "an echoed argv prompt is not execution evidence"
    assert past_boot("working", ECHOED_PROMPT_WITH_BOOT_CHROME_TAIL).returncode != 0, "trailing boot chrome is not execution evidence"
    assert past_boot("working", REAL_OUTPUT_TAIL).returncode == 0, "substantive post-prompt Codex activity proves the turn began"
    assert past_boot("done", REAL_OUTPUT_TAIL).returncode == 0, "a quickly finished argv turn is past boot"
    assert past_boot("unknown", REAL_OUTPUT_TAIL).returncode != 0, "unknown status is not launch proof"

    print("monitor-tail and launch regression checks: PASS")


if __name__ == "__main__":
    main()
