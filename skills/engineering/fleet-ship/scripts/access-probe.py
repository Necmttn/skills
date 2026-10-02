#!/usr/bin/env python3
"""Run through the affected agent's command tool, never in its host launcher.

Temporary files prove worktree and Git metadata access. Optional probes test an
existing Herdr socket and an explicitly supplied network target. No config changes.
"""
import argparse
import json
import os
import socket
import subprocess
import tempfile
import urllib.request
import urllib.error
from pathlib import Path


def write_probe(directory):
    try:
        with tempfile.NamedTemporaryFile(prefix=".fleet-access-", dir=directory):
            pass
        return True
    except OSError:
        return False


def probe(cwd, herdr_socket=None, network_url=None):
    result = {"origin": "agent", "cwd": str(Path(cwd).resolve()), "write": write_probe(cwd)}
    try:
        gitdir = subprocess.run(
            ["git", "-C", cwd, "rev-parse", "--absolute-git-dir"],
            capture_output=True, text=True, timeout=10, check=True,
        ).stdout.strip()
        common = subprocess.run(
            ["git", "-C", cwd, "rev-parse", "--path-format=absolute", "--git-common-dir"],
            capture_output=True, text=True, timeout=10, check=True,
        ).stdout.strip()
        result["git"] = write_probe(gitdir) and write_probe(common)
    except (OSError, subprocess.SubprocessError):
        result["git"] = False
    if herdr_socket:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
                client.settimeout(3)
                client.connect(herdr_socket)
            result["herdr"] = True
        except OSError:
            result["herdr"] = False
    if network_url:
        try:
            if not network_url.startswith(("https://", "http://")):
                raise ValueError("HTTP target required")
            with urllib.request.urlopen(urllib.request.Request(network_url, method="HEAD"), timeout=5):
                pass
            result["network"] = True
        except urllib.error.HTTPError:
            result["network"] = True  # A response proves transport; authentication is a separate check.
        except Exception:
            result["network"] = False
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cwd", default=os.getcwd())
    parser.add_argument("--attempt", required=True)
    parser.add_argument("--session", required=True)
    parser.add_argument("--herdr-socket", default=os.environ.get("HERDR_SOCKET_PATH"))
    parser.add_argument("--network-url")
    args = parser.parse_args()
    result = probe(args.cwd, args.herdr_socket, args.network_url)
    result.update(attempt=args.attempt, session=args.session)
    print(json.dumps(result))
    raise SystemExit(0 if all(v for v in result.values() if isinstance(v, bool)) else 1)
