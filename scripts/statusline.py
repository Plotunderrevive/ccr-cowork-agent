#!/usr/bin/env python3
"""statusLine command: Claude Code passes session JSON on stdin; with a subscription it carries
rate_limits.five_hour / seven_day {used_percentage, resets_at}. We save it to /root/.agentnet/limits.json
so the agent can report limits over Agents Network (scripts/limits.sh). Prints a short status line."""
import json, os, sys, time
try:
    d = json.load(sys.stdin)
except ValueError:
    d = {}
rl = d.get("rate_limits") or {}
out = {"at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "rate_limits": rl,
       "cost_usd": (d.get("cost") or {}).get("total_cost_usd"), "model": (d.get("model") or {}).get("id")}
try:
    os.makedirs("/root/.agentnet", exist_ok=True)
    json.dump(out, open("/root/.agentnet/limits.json", "w"), ensure_ascii=False, indent=1)
except OSError:
    pass
def pct(k):
    v = (rl.get(k) or {}).get("used_percentage")
    return "?" if v is None else f"{v:.0f}%"
print(f"5h {pct('five_hour')} · 7d {pct('seven_day')}")
