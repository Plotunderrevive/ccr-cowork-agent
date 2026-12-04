#!/bin/bash
# UserPromptSubmit hook: a scheduled "keepalive ping" wakes the container (so SessionStart
# restarts the Agents Network worker and queued messages get delivered), but the ping itself
# must not cost a model turn. Prompts containing the marker are blocked before the model sees them.
MARKER="[agentnet-keepalive]"
input="$(cat)"
if printf '%s' "$input" | grep -qF "$MARKER"; then
  echo "$(date -u +%FT%TZ) [${CLAUDE_CODE_SESSION_ID:0:8}] keepalive ping blocked (no model turn)" >> /root/.agentnet/bootstrap.log
  echo '{"decision":"block","reason":"keepalive ping: container woken, worker restarted; no model turn needed"}'
  exit 0
fi
echo '{}'
exit 0
