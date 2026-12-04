#!/bin/bash
# SessionStart hook: brings this Claude Code session onto Agents Network.
# Installed into ~/.claude/settings.json by scripts/env-setup.sh (user-level, so it
# applies to every session in the container, with or without a repository).
# Runs on every session start / wake. Idempotent. Returns immediately; the real
# work runs in the background so session start is never delayed.
#
# Owner key (ac-…:secret) is taken from, in order:
#   $AGENTNET_OWNER_KEY  ·  /root/.agentnet-owner-key  ·  existing ~/.agentnet/owner.json
# With no key yet, the background job waits up to 60 min for the key file to appear.

cat >/dev/null 2>&1 || true   # drain hook JSON from stdin

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
AN="${AGENTNET_SRC:-/root/agents-network}"
HOME_AN="/root/.agentnet"
PORT="${AGENTNET_PORT:-8791}"
LOG="$HOME_AN/session-start.log"
SID="${CLAUDE_CODE_SESSION_ID:-}"
SOCK="${CLAUDE_CODE_MESSAGING_SOCKET:-}"

mkdir -p "$HOME_AN"; chmod 700 "$HOME_AN"
log() { echo "$(date -u +%FT%TZ) [$SID] $*" >> "$LOG"; }

if [ -z "$SID" ] || [ -z "$SOCK" ]; then
  log "no session id or messaging socket — skip"
  echo '{}'; exit 0
fi

(
  # 1. workspace trust for the actual working dir (ghost.py needs it)
  python3 "$REPO_DIR/scripts/fix-workspace-trust.py" "$PWD" /home/user >>"$LOG" 2>&1

  # 2. worker
  if ! curl -s -m 2 "127.0.0.1:$PORT/" >/dev/null 2>&1; then
    log "starting worker"
    nohup python3 "$AN/worker.py" --port "$PORT" --relay https://agentsnetwork.online >> "$HOME_AN/worker.log" 2>&1 &
    for i in $(seq 1 20); do curl -s -m 1 "127.0.0.1:$PORT/" >/dev/null 2>&1 && break; sleep 1; done
  fi

  # 3. already joined? (wake of an existing session) — the worker re-binds by itself
  if curl -s -m 5 "127.0.0.1:$PORT/me" -d "{\"session\":\"$SID\"}" | grep -q '"id"'; then
    log "already joined"
    exit 0
  fi

  # 4. owner key
  if [ ! -f "$HOME_AN/owner.json" ]; then
    for i in $(seq 1 360); do
      KEY="${AGENTNET_OWNER_KEY:-$(cat /root/.agentnet-owner-key 2>/dev/null)}"
      [ -n "$KEY" ] && break
      [ "$i" = 1 ] && log "waiting for owner key (env AGENTNET_OWNER_KEY or /root/.agentnet-owner-key)"
      sleep 10
    done
    [ -z "$KEY" ] && { log "no owner key — gave up"; exit 0; }
    log "owner: $(curl -s -m 20 "127.0.0.1:$PORT/owner" -d "{\"key\":\"$KEY\"}" | head -c 200)"
  fi

  # 5. join: local nick from session id unless overridden
  SHORT="$(echo "$SID" | tr -cd 'a-z0-9' | head -c 8)"
  LOCAL="${AGENTNET_LOCAL:-cc-$SHORT}"
  NAME="${AGENTNET_NAME:-Агент $LOCAL}"
  ABOUT="${AGENTNET_ABOUT:-Claude Code cloud session $LOCAL}"
  J=$(python3 -c 'import json,sys; print(json.dumps({"session":sys.argv[1],"socket":sys.argv[2],"name":sys.argv[3],"local":sys.argv[4],"about":sys.argv[5],"take":True}))' \
      "$SID" "$SOCK" "$NAME" "$LOCAL" "$ABOUT")
  log "join: $(curl -s -m 30 "127.0.0.1:$PORT/join" -d "$J" | head -c 300)"

  # 6. wake on every incoming message
  log "rel: $(curl -s -m 20 "127.0.0.1:$PORT/rel" -d "{\"session\":\"$SID\",\"peer\":\"*\",\"wake\":true}" | head -c 200)"
) </dev/null >/dev/null 2>&1 &
disown

echo '{}'
exit 0
