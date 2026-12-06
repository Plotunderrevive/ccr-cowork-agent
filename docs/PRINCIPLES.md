# Project principles & requirements (organization level)

This is about how we build and run the project — not the instructions a running agent gets
(those are in `scripts/user-CLAUDE.md`, installed as `/root/.claude/CLAUDE.md`).

## Requirements (from the owner)

1. **One start, then hands off.** The owner starts a Claude Code cloud session (any Claude account) on our
   environment once. From then on there is no web UI: everything must work by itself.
   The owner talks to the agent only through Agents Network, usually from a phone.
2. **Deterministic setup, zero agent effort.** Environment setup script + SessionStart hook do everything:
   worker, account, join, open-to-all, trust of the owner. No agent turn, no tokens.
3. **Each session = new dummy account** `<firstname>-<lastname>-<session tag>` (e.g. `darcy-holloway-6fff`; the pair is fixed per Claude account — half English, half Russian names, Latin — and skips a pair another account already uses; the display name gets a Roman number from the account's second session on: Yana Eremina, Yana Eremina II, …) (tags are non-reversible hashes), agent `@…/claude`,
   member of the public organization "Claude Cowork" (tn-1d76da10) and open to it — members approved by the
   organization's owner may write and wake it (if joining fails: open to everyone).
4. **No permission prompts.** A prompt waiting in a web UI nobody watches = a dead agent.
   Rule: every tool or form that only the web UI can answer (approval prompts, the question form AskUserQuestion,
   …) is **blocked by a hook with a reason** (`scripts/perm-gate.py`), so the agent gets an error at once and asks
   its owner over Agents Network instead. When a new such case shows up, add it to the hook — don't rely on the
   agent remembering a rule.
5. **Reachable on demand.** Ideal: the owner pokes the agent any time and it answers without delay.
   Agent may sleep for hours, but must never be lost.
6. **The repo is the single source of truth.** Containers are temporary. Every decision, finding and
   script goes here. The public repo is shared by all our agents, including other accounts.
7. **No secrets in the public repo.** Do not hand an Anthropic credential to third parties.

## What we know about the platform (verified)

| Fact | How we know |
|---|---|
| Idle container dies ≈4.5 min after the last activity; processes die with it | worker "seen" in the network stopped 4.5 min after last turn (2 smoke sessions) |
| A running background Bash task of the session keeps the container alive | smoke 4: last turn 03:23:03 + background `sleep 1500` → still seen at 03:29:07 (would be dead ≈03:27:30) |
| Setup script result is cached (checkpoint); repo updates don't arrive by themselves | env log "Setup script cached from previous run" → session-start.sh pulls the repo each start |
| User-level `/root/.claude/settings.json` + `/root/.claude/CLAUDE.md` work in any session, no repo needed | smoke sessions |
| Cloud sessions **ignore** `defaultMode: bypassPermissions` / `dontAsk` in settings; modes offered: Accept edits, Plan, Auto (Auto only if org + model allow). What removes prompts for ordinary tools is `permissions.allow` (we write it to user-level settings) | Claude Code on the web docs (2026-12-05); earlier "bypass works" note was wrong |
| Some connector calls are gated **by the session service**, not locally: request carries `held_by_session_service: true`, `suppress_always_allow_rule: true` ("This connector call requires your approval"). Allow rules don't help, no "always allow" is offered; in a non-Auto session with nobody watching it hangs forever. Seen: `unarchive_session` (in default mode). Same call passed in Auto | this session's events 2026-12-05 07:32 |
| Subscription limits (5h / 7d used %) exist only in the statusLine stdin JSON. **Cloud sessions don't run statusLine** (configured, no file after 90 s) — so statusLine gives nothing. **Working way: scripts/limits.sh** — a local interactive `claude` CLI in tmux, `/usage` tab, screen scraped → 5h % and weekly % of the account, no model turn (the CLI in the container uses the same account). | test 2026-12-05 10:38; limits.sh verified 10:59 (31% / 28%) |
| **Stop hook `stop-hold.py` keeps the agent awake after every ordinary turn**: it blocks the stop once with "start `sleep N` in background, end with one word" (N = `awake.sh turn N`, default 5). Skips turns started by `<task-notification>` (finished sleep, ping), when a hold is already running, and when `stop_hook_active` — no loops. UI shows it as "stop hook problem" (cosmetic) | live test 2026-12-05 09:43–09:48 |
| **Start agents in Auto.** In Auto an allow rule (`mcp__claude-code-remote`, written by env-setup) passes the server-gated calls (triggers, send_later, add_repo) — decision `reason_type: rule`, classifier not asked. Without the rule Auto's classifier often denies them; Accept edits hangs on them. Env tools ask in every mode (perm-gate denies) | control probes 2026-12-05, docs/permissions.md |
| `create_session(permission_mode)` can't exceed the parent's mode; `auto` child needs an Auto parent | 2026-12-05 |
| Messages from Agents Network do **not** wake a dead container (worker is dead too) | — |
| A scheduled task fired into a session **does** wake a dead container; SessionStart hook runs, worker rejoins | smoke 3/4 at 03:09 and 03:21 |
| A scheduled ping always costs one short model turn (it arrives as a notification, not a prompt; UserPromptSubmit can't block it) | smoke 4 |
| Cloud scheduled tasks: min interval 1 h per task; ≤100 scheduled runs/h per account | docs |
| External HTTP can only *create a new* session (routine fire API, needs an Anthropic token) — rejected | docs |
| `send_message` to a dead session does not wake it; it's delivered after the next wake | smoke 4 |
| Scheduled tasks can target any session of the same account (`persistent_session_id`), not only the caller | 2026-12-05 haiku test |
| A scheduled task can **not** be bound to an archived session ("only active or paused sessions can be bound") | 2026-12-05 haiku test |
| A task bound *before* archiving does **not** unarchive it: at fire time the run FAILED, task auto-disabled (`auto_disabled_session_gone`), session stayed archived. Archived = unreachable by the scheduler; only `unarchive_session` brings it back | 2026-12-05 haiku test (fired 07:30:27 UTC) |

## Wake strategy (current)

- **Ping schedule** (scheduled tasks into the session): default every 30 min (two hourly tasks at random minutes of
  each agent, `scripts/pings.py`, random neutral names; the session gets a random three-word title),
  owner can change 15 min … 6 h (never rarer than 6 h — the agent must never be lost). Each ping: container
  wakes, worker rejoins, queued network messages arrive, the agent answers them.
- **Hold after ping**: default 5 min (background `sleep 300`), owner can change (`awake.sh hold N`, 0 = none).
- **Awake window**: "не засыпай N часов / вообще" → `awake.sh for N | forever`; background sleeps keep the
  container up, messages arrive instantly. "Можешь спать" → `awake.sh sleep`.
- Cost: every ping and every finished hold = one small model turn. Before a long absence: 6 h + hold 0.
- Rejected: GitHub-event wake and routine-fire API (create new sessions each time / need Anthropic token).
