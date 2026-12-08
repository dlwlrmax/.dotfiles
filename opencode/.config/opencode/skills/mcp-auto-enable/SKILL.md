---
name: mcp-auto-enable
description: Check the MCP server list (opencode mcp list) for servers a task needs but that are disabled, then enable them the safe way. Use when starting work that involves PoE builds/gear (pob), real-browser control (browse), ERP tasks/orders/roles (erp), MySQL queries (mysql), browser testing (playwright), or Figma design files (figma) — or when a tool call fails with a missing/disconnected MCP namespace, or the user asks to enable/disable an MCP server.
---

# MCP auto-enable

Disabled-by-default is the setup's design: global config holds templates
(`"enabled": false`), session state lives in `.opencode/opencode.json`
(gitignored, hot-reloads on save). Never edit the live global
`~/.config/opencode/opencode.jsonc` to satisfy a session need.

## Flow

1. **Inventory**: run `opencode mcp list`. Note servers marked `○ disabled`.
2. **Match task to server** (table below). Multiple needs → enable all at once,
   one edit.
3. **Enable in `.opencode/opencode.json`** (project root; create from
   `opencode/project-mcp.json.template` if missing). V2 **replaces the whole
   server object** — the entry must repeat `type` + `command`/`url` + every
   env/header field from the global template. Omitting `enabled` means the
   server connects; `"enabled": false` disconnects.
4. **Verify JSON after every edit** before assuming it worked:

   ```bash
   python3 - <<'EOF'
   import json
   text = open('.opencode/opencode.json').read()
   out, i, n = [], 0, len(text)
   while i < n:
       ch = text[i]
       if ch == '"':
           j = i + 1
           while j < n:
               if text[j] == "\\": j += 2; continue
               if text[j] == '"': break
               j += 1
           out.append(text[i:j + 1]); i = j + 1; continue
       if ch == "/" and i + 1 < n and text[i + 1] == "/":
           while i < n and text[i] != "\n": i += 1
           continue
       out.append(ch); i += 1
   json.loads("".join(out)); print("JSON OK")
   EOF
   ```

   Known recurring bug: appending an entry before the closing `}` of `mcp`
   and eating the previous entry's `},`. The new entry needs a **leading
   comma**, the previous entry keeps its closing `},`.
5. **Hot reload**: takes seconds. Confirm with `opencode mcp list` — the
   server must show `✓ connected` and its tool namespace must appear in the
   Code Mode catalog. Never tell the user to restart.
6. **After the task**: leave state as-is unless the user asks to disable.
   Toggles are cheap; do not silently flip config back.

## Task → server mapping

| Need | Server | Signals |
|---|---|---|
| PoE build/gear work | `pob` | poe-* skills, PathOfBuilding, ~/pob |
| Real-browser control | `browse` | "browse", real Chrome, screenshots, logins |
| ERP tasks/orders/roles | `erp` | hrm-/admin- tools, DA-… order codes, ERP requests |
| MySQL queries | `mysql` | DB_* env, sql-langmaster / sql-web skills |
| Browser testing | `playwright` | E2E, CDP port 9222, page automation tests |
| Figma design files | `figma` | figma.com links, design frames (figma-mcp skill) |

Full server definitions to repeat live in `opencode/.config/opencode/opencode.jsonc`
(dotfiles repo). Token servers (`erp`) read secrets from `{env:ERP_TOKEN}` —
if auth fails, the token expired; tell the user, do not hack around it.

## Don'ts

- No enabling in the tracked global config — machine-local state only.
- No `enabled: true`-only project entries (dropped as
  `omitted enabled-only legacy MCP entry`).
- No claiming a server is unavailable while its config template exists —
  enable it instead of asking the user.
