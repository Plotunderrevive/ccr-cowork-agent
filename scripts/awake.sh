#!/bin/bash
# awake.sh — change how long the container stays awake. Prints the resulting config.
#   awake.sh show
#   awake.sh hold <minutes>      after every ping stay awake N minutes (default 5; 0 = fall asleep right away)
#   awake.sh for <minutes>       stay awake for N minutes from now (stay-awake window)
#   awake.sh forever             stay awake until told otherwise
#   awake.sh sleep               close the window (back to pings + hold)
# After for/forever run scripts/on-ping.sh hold-done and follow its line.
F=/root/.agentnet/awake.json
python3 - "$F" "$@" <<'PY'
import json, sys, time
f, args = sys.argv[1], sys.argv[2:]
try: d = json.load(open(f))
except Exception: d = {}
d.setdefault("hold_min", 5); d.setdefault("until", 0)
cmd = args[0] if args else "show"
if cmd == "hold":    d["hold_min"] = int(args[1])
elif cmd == "for":   d["until"] = int(time.time()) + int(args[1]) * 60
elif cmd == "forever": d["until"] = 4102444800
elif cmd == "sleep": d["until"] = 0
elif cmd != "show":  sys.exit("usage: awake.sh show|hold N|for N|forever|sleep")
json.dump(d, open(f, "w"))
u = d["until"]
print(json.dumps({"hold_min": d["hold_min"],
                  "awake_until": "forever" if u >= 4102444800 else (time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime(u)) if u > time.time() else "no window")}))
PY
