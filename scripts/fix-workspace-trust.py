#!/usr/bin/env python3
"""Fix workspace trust for Claude Code --bg mode in CCR containers.

Claude Code stores workspace trust in ~/.claude.json under
projects."<path>".hasTrustDialogAccepted. Without this, `claude --bg`
refuses to start background tasks (like the Agents Network ghost receptor).
In CCR containers there's no TTY to accept the prompt, so we write it directly.

Usage: fix-workspace-trust.py [DIR ...]   (default: /home/user)
"""
import json, os, sys

TRUST_PATH = os.path.expanduser("~/.claude.json")
dirs = [os.path.abspath(p) for p in sys.argv[1:]] or ["/home/user"]

d = {}
if os.path.exists(TRUST_PATH):
    try:
        with open(TRUST_PATH) as f:
            d = json.load(f)
    except ValueError:
        d = {}

for w in dirs:
    d.setdefault("projects", {}).setdefault(w, {})["hasTrustDialogAccepted"] = True

tmp = TRUST_PATH + ".tmp"
with open(tmp, "w") as f:
    json.dump(d, f, indent=2)
os.replace(tmp, TRUST_PATH)
print(f"[trust] hasTrustDialogAccepted=true for {', '.join(dirs)}")
