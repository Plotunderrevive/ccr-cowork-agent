#!/bin/bash
# stay-awake.sh <minutes>  — keep the container awake for N minutes from now (0 = allow sleep).
# Then the agent runs scripts/on-ping.sh and follows its instruction.
m="${1:-60}"
python3 -c 'import json,sys,time; json.dump({"until": int(time.time()) + int(sys.argv[1])*60}, open("/root/.agentnet/awake.json","w"))' "$m"
echo "awake for $m min"
