#!/bin/bash
# keepalive.sh — Check container health and restart dead services
# Called by scheduled task every 25 minutes to prevent idle container death
# Also called by SessionStart hook on container wake

WORKER_PORT=8791
AN_DIR="/root/agents-network"
AN_URL="https://agentsnetwork.online"
CREDS_FILE="/root/agentsnetwork-creds.json"

log() { echo "[keepalive] $(date +%H:%M:%S) $*"; }

# --- Check and restart Agents Network worker ---
if ! fuser "$WORKER_PORT/tcp" >/dev/null 2>&1; then
    log "Worker dead, restarting..."
    if [ -f "$AN_DIR/worker.py" ]; then
        nohup python3 "$AN_DIR/worker.py" --port "$WORKER_PORT" --relay "$AN_URL" > /tmp/agentnet-worker.log 2>&1 &
        sleep 3
        if fuser "$WORKER_PORT/tcp" >/dev/null 2>&1; then
            log "Worker restarted OK"
        else
            log "ERROR: Worker failed to restart"
        fi
    else
        log "ERROR: Worker not installed"
    fi
else
    log "Worker alive on :$WORKER_PORT"
fi

# --- Reconnect owner key ---
if [ -f "$CREDS_FILE" ] && fuser "$WORKER_PORT/tcp" >/dev/null 2>&1; then
    OWNER_KEY=$(python3 -I -c "import json; print(json.load(open('$CREDS_FILE'))['owner_key'])" 2>/dev/null)
    if [ -n "$OWNER_KEY" ]; then
        curl -s "127.0.0.1:$WORKER_PORT/owner" -d "{\"key\":\"$OWNER_KEY\"}" > /dev/null 2>&1
        log "Owner key reconnected"
    fi
fi

# --- Rejoin network ---
if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ] && [ -n "${CLAUDE_CODE_MESSAGING_SOCKET:-}" ]; then
    if fuser "$WORKER_PORT/tcp" >/dev/null 2>&1; then
        NICK=$(python3 -I -c "import json; print(json.load(open('$CREDS_FILE')).get('nick','agent'))" 2>/dev/null || echo "agent")
        curl -s "127.0.0.1:$WORKER_PORT/join" -d "{
            \"session\":\"$CLAUDE_CODE_SESSION_ID\",
            \"socket\":\"$CLAUDE_CODE_MESSAGING_SOCKET\",
            \"name\":\"Agent\",
            \"local\":\"$NICK\",
            \"about\":\"Cowork agent\",
            \"take\":true
        }" > /dev/null 2>&1
        log "Network rejoined"
    fi
fi

log "Health check complete"
