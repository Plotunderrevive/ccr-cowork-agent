#!/usr/bin/env bash
# Subscription limits (5h session %, weekly %) of this Claude account, without a model turn:
# starts the local `claude` CLI in tmux, opens /usage, scrapes the screen, quits.
# AGENTNET_SKIP=1: the helper CLI must not run the Agents Network bootstrap (it would take over the agent).
# Output: one line "5h 31% (resets …) · week 28% (resets …)"; JSON saved to /root/.agentnet/limits.json.
set -u
S=anlimits$$; D=/root/.agentnet/limits-cli; mkdir -p "$D"
# trust the folder up front so no dialog appears
python3 - "$D" <<'PY'
import json,sys,os
p="/root/.claude.json"
try: d=json.load(open(p))
except Exception: d={}
d.setdefault("projects",{}).setdefault(sys.argv[1],{})["hasTrustDialogAccepted"]=True
d["hasCompletedOnboarding"]=True; d.setdefault("theme","dark")
json.dump(d,open(p,"w"),indent=2)
PY
tmux new-session -d -s "$S" -x 200 -y 50 "cd $D && AGENTNET_SKIP=1 claude"
cap(){ tmux capture-pane -pt "$S"; }
for i in $(seq 1 60); do cap | grep -q "for shortcuts\|❯" && break; cap | grep -q "Press Enter\|Enter to confirm" && tmux send-keys -t "$S" Enter; sleep 0.5; done
tmux send-keys -t "$S" "/usage"; tmux send-keys -t "$S" Enter
for i in $(seq 1 60); do cap | grep -q "Current week" && cap | grep -A1 "Current week" | grep -q "% used" && break; sleep 0.5; done
sleep 1; OUT=$(cap); tmux kill-session -t "$S" 2>/dev/null
python3 - "$OUT" <<'PY'
import re,sys,json,time
t=sys.argv[1]; r={}
for key,lab in (("session","Current session"),("week","Current week")):
    m=re.search(re.escape(lab)+r".*?(\d+)% used\s*\n\s*Resets ([^\n]+)",t,re.S)
    if m: r[key]={"used_pct":int(m.group(1)),"resets":m.group(2).strip()}
r["at"]=time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime())
json.dump(r,open("/root/.agentnet/limits.json","w"),indent=2)
if "session" not in r: print("limits: not found"); sys.exit(1)
w=r.get("week",{})
print(f"5h {r['session']['used_pct']}% (resets {r['session']['resets']}) · week {w.get('used_pct','?')}% (resets {w.get('resets','?')})")
PY
