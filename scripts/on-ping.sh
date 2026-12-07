#!/bin/bash
# Run by the agent after a keepalive ping (and after each finished hold). Prints ONE instruction line.
# Config: /root/.agentnet/awake.json  {"hold_min": 5, "until": <unix seconds>}
#   hold_min — after every ping keep the container awake this many minutes (0 = no hold)
#   until    — stay-awake window end (forever = 4102444800); 0 = no window
# Change it with scripts/awake.sh (see /root/.claude/CLAUDE.md).
F=/root/.agentnet/awake.json
MODE="${1:-ping}"            # ping = woken by schedule; hold-done = a hold sleep just finished
read -r HOLD UNTIL < <(python3 -c '
import json,sys
try: d=json.load(open(sys.argv[1]))
except Exception: d={}
print(int(d.get("hold_min",30)), int(d.get("until",0)))' "$F")
now=$(date +%s)
# worker up even if the container survived without SessionStart
curl -s -m 2 127.0.0.1:8791/ >/dev/null 2>&1 || (nohup bash "$(dirname "$0")/session-start.sh" </dev/null >/dev/null 2>&1 &)
if [ "$UNTIL" -gt "$now" ]; then
  left=$(( UNTIL - now )); [ "$left" -gt 3000 ] && left=3000
  echo "HOLD: run Bash with run_in_background=true: sleep $left — when it finishes run on-ping.sh hold-done again. End the turn with one word."
elif [ "$MODE" = "ping" ] && [ "$HOLD" -gt 0 ]; then
  echo "HOLD: run Bash with run_in_background=true: sleep $(( HOLD * 60 )) — when it finishes run on-ping.sh hold-done. End the turn with one word."
else
  echo "SLEEP_OK: end the turn with one word."
fi
