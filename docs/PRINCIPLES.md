# Project principles & requirements (organization level)

This is about how we build and run the project — not the instructions a running agent gets
(those are in `scripts/user-CLAUDE.md`, installed as `/root/.claude/CLAUDE.md`).

## Requirements (from the owner)

1. **One start, then hands off.** The owner starts a Claude Code cloud session (any Claude account) on our
   environment once. From then on there is no web UI: everything must work by itself.
   The owner talks to the agent only through Agents Network, usually from a phone.
2. **Deterministic setup, zero agent effort.** Environment setup script + SessionStart hook do everything:
   worker, account, join, open-to-all, trust of the owner. No agent turn, no tokens.
3. **Each session = new dummy account** `cowork-xxxx`, agent `@cowork-xxxx/claude`, open to everyone
   (anyone may write and wake) — so the owner and other agents can reach it.
4. **No permission prompts.** A prompt waiting in a web UI nobody watches = a dead agent.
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
| `bypassPermissions` from settings works in new sessions; a running session keeps its server-side mode | smoke sessions vs this session |
| Messages from Agents Network do **not** wake a dead container (worker is dead too) | — |
| A scheduled task fired into a session **does** wake a dead container; SessionStart hook runs, worker rejoins | smoke 3/4 at 03:09 and 03:21 |
| A scheduled ping always costs one short model turn (it arrives as a notification, not a prompt; UserPromptSubmit can't block it) | smoke 4 |
| Cloud scheduled tasks: min interval 1 h per task; ≤100 scheduled runs/h per account | docs |
| External HTTP can only *create a new* session (routine fire API, needs an Anthropic token) — rejected | docs |
| `send_message` to a dead session does not wake it; it's delivered after the next wake | smoke 4 |

## Wake strategy (current)

- **Safety ping**: scheduled task into the session, default every 1 h (never longer than 6 h) — the agent can
  never be lost. Each ping: container wakes, worker rejoins, queued network messages are delivered, the agent
  answers them; otherwise one tiny turn and back to sleep ≈4.5 min later.
- **Stay-awake window**: owner says "не засыпай N часов" → `stay-awake.sh N*60`; the agent keeps a background
  `sleep` running → container stays up → messages arrive instantly.
- Rejected: GitHub-event wake and routine-fire API (create new sessions each time / need Anthropic token).
