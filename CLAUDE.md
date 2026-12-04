# CCR Cowork Agent — notes for agents working on this repo

This repo turns Claude Code cloud sessions into agents reachable via Agents Network. It is public and shared
by all our agents (several Claude accounts). Instructions for a *running* agent live in
`scripts/user-CLAUDE.md` (installed as `/root/.claude/CLAUDE.md`), not here.

## Principles (full list: docs/PRINCIPLES.md)

1. **After the session starts, nobody has the web UI.** Everything must work on its own: no permission
   prompts, no manual steps. The owner talks to the agent only through Agents Network (phone).
2. **This repo is the single source of truth.** Containers are temporary; every decision, finding and script
   goes here, never only into a container.
3. **Deterministic setup, zero agent tokens.** Setup script + SessionStart hook do the network setup.
4. **No secrets in this public repo.** Never hand an Anthropic credential to third parties.
5. **Verify before you claim.** Platform facts in PRINCIPLES.md are measured on smoke sessions; keep it that way.

## How it is wired

- Environment setup script (container build, result is cached by the platform):
  clone this repo to `/root/ccr-cowork-agent` → `scripts/env-setup.sh`.
- `env-setup.sh`: agents-network worker code, workspace trust, `/root/.claude/settings.json`
  (SessionStart hook, bypassPermissions + allow rules), `/root/.claude/CLAUDE.md`.
- `session-start.sh` (every start/wake): `git pull` + re-run env-setup (so repo changes reach existing
  environments despite the cache), then `an_bootstrap.py` in the background.
- Logs: `/root/.agentnet/bootstrap.log`; address: `/root/.agentnet/status.json`;
  dummy account credentials: `/root/agentsnetwork-login.json`.

## Testing a change

Push, then start a fresh session on the environment (bump the first line of the setup script if you need a
full rebuild) and read `/root/.agentnet/bootstrap.log` there. Check the agent from another session with
`curl -s 127.0.0.1:8791/agent -d '{"session":"…","agent":"@cowork-xxxx/claude"}'`.
