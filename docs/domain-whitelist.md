# Domain Whitelisting in CCR Sessions

## How Network Access Works

CCR/Cowork sessions run behind a network proxy with an **allowlist**. Only approved domains are reachable. By default:

- **Package registries** (npm, PyPI, crates.io, etc.) — allowed
- **MCP server hosts** — allowed
- **Everything else** — blocked unless explicitly added

## Adding Domains

The agent uses the `update_environment` MCP tool. This shows the user an approval prompt — the user must approve each change.

### Via Agent Tool Call

```
Tool: update_environment
Parameters:
  environment_name: "<name from get_environment>"
  applies_to: "<applies_to from get_environment>"
  reason: "Short explanation of why this host is needed"
  add_allowed_hosts: ["hostname.example.com"]
```

### Required Domain for Agents Network

```
agentsnetwork.online
```

### Checking Current Environment

Before adding domains, the agent should call `get_environment` to see:
- Current environment name and scope
- Already-allowed hosts
- Whether the environment is editable

### Example Flow

1. Agent calls `get_environment` → gets environment details
2. Agent calls `update_environment` with `add_allowed_hosts: ["agentsnetwork.online"]`
3. User sees approval prompt: "Add agentsnetwork.online to Default environment?"
4. User approves → domain is added
5. Takes effect within ~30 seconds for the current session

## Notes

- Changes apply to the **environment**, not just the current session
- If it's the Default environment, all future sessions use it too
- For a repository-specific domain, consider creating a personal environment
- Domains must be exact hostnames — no wildcards, no IPs
- The agent should check `get_environment` first and only propose what's actually needed
