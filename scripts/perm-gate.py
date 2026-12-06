#!/usr/bin/env python3
"""PreToolUse hook: never let an unattended agent hang on a server-held approval.

Some claude-code-remote calls are gated by the session service (held_by_session_service,
no "always allow", local allow rules ignored). Outside Auto mode they wait for a click in
the web UI forever — and after start nobody has the web UI. This hook denies them up front
with a clear reason, so the agent keeps working and asks the owner over Agents Network.
In Auto mode it does nothing (Auto lets these calls through).
AskUserQuestion (a web-only question form) is denied in agent sessions in every mode.

Test override: /root/.agentnet/perm-gate.json {"mode": "deny" | "allow" | "off"}
  deny  — deny listed tools in every mode; allow — answer "allow" (does it beat the server hold?);
  off   — do nothing. Log: /root/.agentnet/perm-gate.log
"""
import json, os, sys, time

HOME = "/root/.agentnet"
P = "mcp__claude-code-remote__"
# See docs/permissions.md. Measured to be held by the session service outside Auto (2026-12-05):
GATED = {P + t for t in (
    "send_later", "create_trigger", "update_trigger", "delete_trigger", "fire_trigger",
    "add_repo", "unarchive_session",
    # not measured yet, assumed gated: webhook management
    "watch_url", "unwatch_url",
)}
# Approval prompt in EVERY mode, Auto included (tool docs) — denied always.
ALWAYS = {P + t for t in (
    "create_environment", "update_environment", "switch_environment",
    "request_credential", "request_computer_folder", "confirm_repository_trust",
)}
# Built-in tools that only the web UI can answer (a question form). After start nobody is there — denied always
# in agent sessions, the agent asks over Agents Network instead.
WEB_ONLY = {"AskUserQuestion"}
WEB_ONLY_REASON = (
    "Форма вопроса (AskUserQuestion) здесь недоступна: на неё отвечают только в веб-интерфейсе сессии, а у хозяина "
    "к нему доступа нет — вопрос повиснет без ответа. Вызов не выполнен. Задай вопрос письмом в Agents Network "
    "(SendMessage на agentnet): своему человеку — владельцу аккаунта, от которого пришло задание, или владельцу "
    "организации «Claude Cowork» @fiuasaui (hu-afdb31c5). Варианты ответа перечисли в письме.")
# Measured to pass without a prompt in default mode: create_session, archive_session, send_message,
# interrupt_session, all list_*/get_* — deliberately NOT gated.


def out(decision, reason):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                             "permissionDecision": decision,
                                             "permissionDecisionReason": reason}}, ensure_ascii=False))


def main():
    try:
        d = json.load(sys.stdin)
    except ValueError:
        return
    tool, mode = d.get("tool_name", ""), d.get("permission_mode", "")
    try:
        override = json.load(open(os.path.join(HOME, "perm-gate.json"))).get("mode")
    except (OSError, ValueError):
        override = None
    try:
        os.makedirs(HOME, exist_ok=True)
        with open(os.path.join(HOME, "perm-gate.log"), "a") as f:
            f.write(f"{time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} tool={tool} mode={mode} override={override}\n")
    except OSError:
        pass
    if tool not in GATED | ALWAYS | WEB_ONLY or override == "off":
        return
    # Only gate Cowork agent sessions (joined by the SessionStart hook, status.json names this session).
    # A session where env-setup.sh was merely run (the installer on a fresh account) installs these hooks
    # mid-session; it never ran SessionStart, its owner is at the web UI — leave it alone.
    try:
        agent = json.load(open(os.path.join(HOME, "status.json"))).get("session") == d.get("session_id")
    except (OSError, ValueError):
        agent = False
    if not agent and not os.path.exists(os.path.join(HOME, "gate-open-until")):
        return
    if tool in WEB_ONLY:
        out("deny", WEB_ONLY_REASON)
        return
    try:  # written by session-start.sh on a fresh start: owner is in the web UI and can click
        owner_present = time.time() < float(open(os.path.join(HOME, "gate-open-until")).read())
    except (OSError, ValueError):
        owner_present = False
    if override == "allow":
        out("allow", "perm-gate test: allow")
    elif override == "deny":
        out("deny", "perm-gate test: deny")
    elif owner_present and override != "deny":
        return  # let the platform show its approval prompt
    elif mode != "auto" or tool in ALWAYS:
        out("deny", f"{tool} needs a manual click in the web UI in '{mode}' mode and would hang this "
                    "unattended session. Not called. Ask the owner over Agents Network to switch the "
                    "session to Auto, or to do it by hand.")


if __name__ == "__main__":
    main()
