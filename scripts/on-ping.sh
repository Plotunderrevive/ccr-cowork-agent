#!/bin/bash
# Run by the agent when a scheduled keepalive ping wakes it. Prints one instruction line for the agent.
# Stay-awake window: /root/.agentnet/awake.json {"until": <unix seconds>} — the owner sets it by
# asking the agent ("не засыпай 2 часа") or with scripts/stay-awake.sh <minutes>.
# While the window is open the agent keeps a background `sleep` running, which keeps the container alive.
F=/root/.agentnet/awake.json
now=$(date +%s)
until=$(python3 -c 'import json,sys; print(int(json.load(open(sys.argv[1])).get("until",0)))' "$F" 2>/dev/null || echo 0)
# make sure the worker is up even if SessionStart did not run (e.g. container survived)
curl -s -m 2 127.0.0.1:8791/ >/dev/null 2>&1 || nohup bash "$(dirname "$0")/session-start.sh" </dev/null >/dev/null 2>&1 &
if [ "$until" -gt "$now" ]; then
  left=$(( until - now )); [ "$left" -gt 3000 ] && left=3000
  echo "STAY_AWAKE: start Bash with run_in_background=true: sleep $left; bash /root/ccr-cowork-agent/scripts/on-ping.sh — then end the turn with one word."
else
  echo "SLEEP_OK: nothing to do — end the turn with one word."
fi
