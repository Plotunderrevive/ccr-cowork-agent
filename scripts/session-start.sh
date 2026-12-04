#!/bin/bash
# SessionStart hook: brings this Claude Code session onto Agents Network without an agent turn.
# Installed into /root/.claude/settings.json by scripts/env-setup.sh (user-level: applies to every
# session in the container, with or without a repository). Runs on every start / wake. Idempotent.
# Returns at once; the work runs in the background. Log: /root/.agentnet/bootstrap.log
cat >/dev/null 2>&1 || true
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$REPO_DIR/scripts/fix-workspace-trust.py" "$PWD" /home/user >/dev/null 2>&1
(
  # The environment caches the setup script result (checkpoint), so repo updates would never
  # arrive by themselves: pull on every start and re-apply env-setup (idempotent). Hook/settings
  # changes take effect from the next session start.
  timeout 20 git -C "$REPO_DIR" pull -q --ff-only && timeout 60 bash "$REPO_DIR/scripts/env-setup.sh"
  python3 "$REPO_DIR/scripts/an_bootstrap.py"
) </dev/null >/dev/null 2>&1 &
disown
echo '{}'
exit 0
