# Permissions in cloud sessions: what blocks, and how we avoid dead sessions

Measured 2026-12-05 on clean probe sessions (environment `perm-lab`: no setup script, no hook, no Agents Network),
Sonnet 5.5, plus events of the main session. Re-measure when the platform changes.

## Two layers

1. **Local (inside the container)** — Claude Code itself: permission mode, `permissions.allow`, hooks.
   We control it fully (user-level `/root/.claude/settings.json`, written by `env-setup.sh`).
2. **Server (session service)** — some `claude-code-remote` calls are *held by the session service* until a
   human clicks in the web UI. Control request carries `held_by_session_service: true`,
   `suppress_always_allow_rule: true` → only **Allow once / Deny**, no "always allow" anywhere.
   Local allow rules, a hook answering `allow`, and settings `defaultMode: bypassPermissions` do **not** release it.
   It is held **before** input validation (bogus ids hang too). It never times out (watched 6+ min).

## Tool table

Mode "default" = what the web UI calls **Accept edits** (`permission_mode: default`).

| Tool | Accept edits | Auto | Source |
|---|---|---|---|
| Bash, Read/Edit/Write, Grep/Glob, WebFetch, Agent | passes (allow list) | passes* | probes |
| `list_triggers`, `get_trigger`, `list_repos`, `list_sessions`, `get_session`, `list_events`, `get_environment`, `list_environments`, `read_documentation` | passes | passes | probes + main session |
| `create_trigger` | **held** | passes with allow rule | lab probes |
| `update_trigger` | **held** | passes with allow rule | lab probe |
| `delete_trigger` | **held** | passes with allow rule | lab probe + main session |
| `fire_trigger` | **held** | passes with allow rule | lab probe |
| `send_later` | **held** | passes with allow rule | lab probe + perm-test |
| `add_repo` (even `read`) | **held** | passes with allow rule | lab probe |
| `unarchive_session` | **held** | passed | main session events 07:32 / 07:34 |
| `create_session`, `archive_session`, `send_message`, `interrupt_session` | passed in the web-started main session (default); **`send_message` was HELD in a child session in Accept edits** (2026-12-05 10:39) | passed | main session + statusline test |
| `create_environment`, `update_environment`, `switch_environment`, `request_credential`, `request_computer_folder`, `confirm_repository_trust` | approval prompt **in every mode, by design** | same | tool docs; create_environment observed |

\* Auto may still refuse a call by its own judgement (classifier); then the agent gets an error and continues — no hang.
Child sessions created via `create_session` only get a subset of remote tools (list/create/update/delete/fire
trigger, send_later, add_repo, list_repos); `create_session`/`archive_session`/`send_message` etc. exist only in
sessions started from the web.

Other facts:
- `create_session(permission_mode)` can't exceed the parent's mode; `auto` needs an Auto parent.
- A blocked session (`status_bucket: BLOCKED`, "Waiting on permission") is **rescued** by
  `interrupt_session` (the held call becomes "denied") + `send_message` with the next instruction. Verified.
- A PreToolUse hook answering **deny** stops the call locally, instantly, with our message — no hang. Verified.
  Agents do not switch the hook off when another session asks (they treat it as a bypass). Verified.

## Auto mode: classifier + allow rules (2026-12-05)

- Auto **never hangs** on the server hold. But its classifier may refuse a call ("Destructive or Unwanted
  Actions") — then the agent gets an error and goes on. Without allow rules it refused all 6 trigger/repo calls
  in clean probes (prompt looked like an unneeded action).
- **With allow rules for `mcp__claude-code-remote` (as `env-setup.sh` writes them) the same calls pass in Auto**
  — create/update/delete/fire_trigger, add_repo all reached the server (got its validation errors / succeeded).
- So the target setup = **Auto + our allow list**: the agent does everything itself without prompts. Only the
  environment tools still ask (by platform design) — perm-gate denies them so nothing hangs.
- **Control probe (neutral prompt, `own_initiative`, no owner framing) — same result.** All 6 calls (incl.
  send_later, which created a real reminder) show `permission_decision: {decision: accept, reason_type: rule,
  source: user_permanent}` in the session events: the **allow rule decides, the classifier is not even asked**.
  Without the rule: `reason_type: classifier` → often denied.
- An agent will not add allow rules to its own settings on request of a message it didn't get from a human
  (verified) — the rules must come from the environment setup.

## Decision (superseded 2026-12-06, see the correction below): start every agent in **Auto** (owner, 2026-12-05)

Auto is never worse than Accept edits and usually better:
- Everything in our allow list (Bash, files, web, `mcp__claude-code-remote` …) is decided **by the rule**, the
  classifier is not consulted — so Auto does not "randomly refuse harmless commands" for these tools.
- Scheduled-task calls, `send_later`, `add_repo`: Accept edits → **hang forever**; Auto + rule → **pass**.
- Anything not covered by a rule: Accept edits → may hang; Auto → classifier decides, worst case a **denial**
  (agent goes on) instead of a hang.
- Environment tools ask in every mode → perm-gate denies them in every mode, so no hang either way.
- Remaining risk: a call that still hangs. Rescue from another session: `interrupt_session` is enough (the owner
  can send the next message himself). Keep two sessions of the account alive so one can rescue the other.

How: in the web UI pick **Auto** when starting the session (Default environment with our setup script already
writes the allow rules). Accept edits stays supported (perm-gate + 15-min window) but is the fallback.

## Correction: Auto can be STRICTER than Accept edits (owner, 2026-12-06)

The 2026-12-05 decision above says "Auto is never worse". Field observation disproves it:
- In Auto the classifier sometimes **refuses harmless commands that Accept edits would simply run**. Example:
  the network's main agent asked a new Auto agent to download and install Claude Code / Blender — the auto
  classifier blocked it.
- Likely cause: our instructions arrive as **cross-session / Agents Network messages**, not as messages typed in
  the session chat. The classifier weighs actions against what the human asked *in the chat*; by design the owner
  rarely writes there (he writes through the network, even from his own account), so many requested actions look
  "not asked for".
- After one refusal it gets worse: the classifier (and the agent, having seen the denial) treat similar actions
  as refused — the session can become dead for a whole class of harmless tasks.
- Allow rules still decide for the tools they cover (see above); the risk is in calls or commands the
  classifier still judges.

So, for now:
- **Accept edits is the more reliable mode for ordinary work** (files, Bash): no classifier in the way.
  Its weak point: scheduled-task calls, `send_later`, `add_repo` ask the server (perm-gate denies them after the
  first 15 min, so nothing hangs, but they don't happen).
- **Plan: run two sessions per account** — one in Accept edits (does the work), one in Auto (rarely acts; owns the
  scheduled tasks and other server-gated calls, can rescue the other). Each mode covers the other's weak spot.
- Open question to test: whether an Auto refusal is lifted by the owner repeating the request in the session
  chat.

## AskUserQuestion is web-only (owner, 2026-12-06)

The built-in question form (AskUserQuestion) waits for an answer in the session's web UI — after start nobody is
there, so the agent hangs (seen: an agent asked whether to take an SSH job from filipp). perm-gate denies it in
agent sessions in every mode with a reason telling the agent to ask its owner or @fiuasaui over Agents Network.

## Algorithms to cut losses

1. **Hook `scripts/perm-gate.py` (installed):** outside Auto, deny every server-gated call with a reason →
   the agent never hangs; it tells the owner over Agents Network instead. In Auto it only denies the
   environment tools (they prompt in every mode). Exception: for 15 min after a fresh start
   (`SessionStart` with `source: startup`, written by `session-start.sh` to `/root/.agentnet/gate-open-until`)
   the hook lets the prompt through — the owner is in the web then. Verified: a container restart / wake of an
   existing session does **not** write the file (source is not `startup`), so the window opens only on a fresh start.
2. **Start unattended agents in Auto** (the default, see Decision above): with our allow rules the gated calls pass.
3. **Accept-edits agents: do the gated part while the owner is in the web.** The start message is typed in the
   web UI, so the first-turn ping schedule (2× `create_trigger`) is approved with two clicks right then.
   After that the agent needs no gated calls in normal life (pings, Agents Network, Bash — all ungated).
4. **Supervisor does the gated calls for others.** One Auto session (e.g. @george/george) creates/changes ping
   tasks for any agent of the account via `persistent_session_id`, so worker agents never call them.
5. **Supervisor rescues stuck sessions:** poll `list_sessions` for `BLOCKED` + "Waiting on permission" →
   `interrupt_session` → `send_message` "skipped X, continue / report to owner".
6. **Never archive an agent that must be woken** — the scheduler can't reach archived sessions.
