#!/usr/bin/env python3
"""Fix workspace trust for Claude Code --bg mode in CCR containers.

Claude Code stores workspace trust in ~/.claude.json under
projects."<path>".hasTrustDialogAccepted. Without this, `claude --bg`
refuses to start background tasks (like the Agents Network ghost receptor),
showing "Workspace not trusted" error.

In CCR containers there's no TTY to accept the trust prompt interactively,
but `-p` (print) mode skips it without saving. This script writes the trust
entry directly.
"""
import json, os

TRUST_PATH = os.path.expanduser("~/.claude.json")
WORKSPACE = "/home/user"

d = {}
if os.path.exists(TRUST_PATH):
    with open(TRUST_PATH) as f:
        d = json.load(f)

d.setdefault("projects", {}).setdefault(WORKSPACE, {})["hasTrustDialogAccepted"] = True

with open(TRUST_PATH, "w") as f:
    json.dump(d, f, indent=2)

print(f"[trust] Set hasTrustDialogAccepted=true for {WORKSPACE}")
