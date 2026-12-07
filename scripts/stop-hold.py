#!/usr/bin/env python3
"""Stop hook: keep the container awake after every real turn via a background sleep chain.

An idle container dies ~4.5 min after the last activity; only a Claude Code background task
(Bash run_in_background) keeps it alive. A hook can't start such a task itself, so when the agent
ends a turn this hook answers "block" once with an instruction: start `sleep N` in the background,
then end the turn. N = turn_hold_min from /root/.agentnet/awake.json (default 30; 0 = off),
change with `awake.sh turn N`.

No block when:
- stop_hook_active (we already blocked this stop once) — no loops;
- the turn was started by a background event (<task-notification>: a finished hold sleep, a ping
  notice) — pings are handled by on-ping.sh, and re-holding after a finished hold would never end;
- a hold already running covers at least N-1 more minutes.
Log: /root/.agentnet/stop-hold.log
"""
import json, os, sys, time

HOME = "/root/.agentnet"
CFG = os.path.join(HOME, "awake.json")
UNTIL = os.path.join(HOME, "turn-hold-until")


def log(msg):
    try:
        with open(os.path.join(HOME, "stop-hold.log"), "a") as f:
            f.write(time.strftime("%Y-%m-%dT%H:%M:%SZ ", time.gmtime()) + msg + "\n")
    except OSError:
        pass


def last_user_text(path):
    """Text of the last user entry in the transcript that is not a tool result."""
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 400_000))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except OSError:
        return ""
    for line in reversed(lines):
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if e.get("type") != "user":
            continue
        c = (e.get("message") or {}).get("content")
        if isinstance(c, str):
            return c
        if isinstance(c, list):
            if any(isinstance(p, dict) and p.get("type") == "tool_result" for p in c):
                continue
            return " ".join(p.get("text", "") for p in c if isinstance(p, dict))
    return ""


def main():
    try:
        d = json.load(sys.stdin)
    except ValueError:
        return
    try:
        n = int(json.load(open(CFG)).get("turn_hold_min", 30))
    except (OSError, ValueError):
        n = 30  # 30-min default: matches the keepalive chain duration
    if n <= 0 or d.get("stop_hook_active"):
        return
    try:  # only Cowork agent sessions (see perm-gate.py): not the installer that just ran env-setup.sh
        if json.load(open(os.path.join(HOME, "status.json"))).get("session") != d.get("session_id"):
            return
    except (OSError, ValueError):
        return
    if "<task-notification>" in last_user_text(d.get("transcript_path", "")):
        log("skip: background event turn")
        return
    now = time.time()
    try:
        until = float(open(UNTIL).read())
    except (OSError, ValueError):
        until = 0
    if until - now >= (n - 1) * 60:
        log(f"skip: hold running {int(until - now)}s left")
        return
    # Check if a background sleep is already running (avoid spam)
    try:
        import subprocess
        r = subprocess.run(["pgrep", "-f", "^sleep [0-9]"], capture_output=True, timeout=5)
        if r.returncode == 0 and r.stdout.strip():
            log(f"skip: background sleep already running (pids: {r.stdout.decode().strip()})")
            return
    except Exception:
        pass
    open(UNTIL, "w").write(str(int(now + n * 60)))
    log(f"block: hold {n} min")
    print(json.dumps({"decision": "block", "reason":
        f"[stop-hold] Keep the container awake {n} min after this turn: run Bash with run_in_background=true: "
        f"sleep {n * 60}. Do not wait for it and do not report it; then end the turn with one word. "
        "When it finishes, just end that turn with one word."}))


if __name__ == "__main__":
    main()
