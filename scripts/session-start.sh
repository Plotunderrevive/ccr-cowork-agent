#!/bin/bash
# SessionStart hook: brings this Claude Code session onto Agents Network without an agent turn.
# Installed into /root/.claude/settings.json by scripts/env-setup.sh (user-level: applies to every
# session in the container, with or without a repository). Runs on every start / wake. Idempotent.
# Returns at once; the work runs in the background. Log: /root/.agentnet/bootstrap.log
IN="$(cat 2>/dev/null)"
# A helper `claude` started inside this container (limits.sh, `claude -p`) must not take over the agent.
if [ "${AGENTNET_SKIP:-}" = 1 ]; then echo '{}'; exit 0; fi
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
# Fresh start (not a wake/resume): the owner is in the web UI right now and can click approvals.
# Open the perm-gate for 15 min so first-turn gated calls (ping schedule) show the prompt instead of a denial.
mkdir -p /root/.agentnet
if printf '%s' "$IN" | grep -q '"source" *: *"startup"'; then
  echo $(( $(date +%s) + 900 )) > /root/.agentnet/gate-open-until
fi
# /tmp survives container restarts but PIDs start over: a stale /tmp/agentnet-<pid>.sock makes the agentnet peer
# (ghost.py, binds that name) crash with "Address already in use". Remove sockets of dead processes.
for f in /tmp/agentnet-*.sock; do [ -e "$f" ] || continue; p="${f##*-}"; p="${p%.sock}"
  if ! { kill -0 "$p" 2>/dev/null && grep -q ghost.py "/proc/$p/cmdline" 2>/dev/null; }; then rm -f "$f"; fi; done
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
