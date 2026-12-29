# Prompt for another machine — sync dotfiles and verify

Paste everything below into the coding agent / OpenCode on the other machine.

---

Sync this machine's dotfiles from `~/.dotfiles` (branch `main`) with the latest
changes, then verify the Quickshell bar and OpenCode omo-slim setup. The repo must
be at least commit `cd2a8a3`. Do not overwrite machine-local runtime config, do not
commit or push anything, and report every failure instead of hiding it.

## 1. Preflight

```bash
git -C ~/.dotfiles status --short
git -C ~/.dotfiles branch --show-current
git -C ~/.dotfiles rev-parse --short HEAD
```

- If there are uncommitted tracked changes, stop and ask before touching anything.
- This prompt only syncs repo → `$HOME`. Do not run `collect`; it commits local
  changes back into the repo.

## 2. Pull and restow the selected config groups

Preferred (the sync engine pulls with `--ff-only`, then restows selected groups
and runs their post-commands):

```bash
~/.config/quickshell/scripts/sync-configs.sh apply
```

If it reports no selection, check
`~/.local/state/quickshell/sync-selection.json` and make sure at least these are
selected under `apply` (keep all other existing selections unchanged):

```json
{
  "apply": {
    "quickshell": true,
    "opencode": true
  }
}
```

Then run `sync-configs.sh apply` again.

If `stow opencode` fails with conflicts from legacy absolute directory symlinks
(such as `commands`, `plugins`, `skills`, `tool`, `agents`, or `config` under
`~/.config/opencode`), back up the conflicting symlinks to
`~/.cache/dotfiles-stow-backup/$(date +%Y%m%d-%H%M%S)-$$/.config/opencode/`,
remove dead symlinks reported in step 3, then run `sync-configs.sh apply` again.
The script only backs up conflicting file links automatically.

Fallback only if the script/hook does not exist yet:

```bash
git -C ~/.dotfiles pull --ff-only
stow --restow --ignore='install\.sh' \
  --ignore='^\.config/opencode/opencode\.jsonc$' \
  --ignore='^\.config/opencode/cli\.json$' \
  --dir ~/.dotfiles --target ~ quickshell opencode
```

`~/.config/opencode/opencode.jsonc` and `~/.config/opencode/cli.json` are
machine-local and must never be replaced by the repo copies.

## 3. Check synced files

```bash
test -e ~/.config/quickshell/common/BarAction.qml
test -e ~/.config/quickshell/volume/PrivacyWidget.qml
test -e ~/.config/opencode/oh-my-opencode-slim/coder.md
test -e ~/.config/opencode/oh-my-opencode-slim/debugger.md
test -e ~/.config/opencode/oh-my-opencode-slim/eyes.md
```

Verify `~/.config/opencode/oh-my-opencode-slim.json` contains all six subagents
under `agents`: `planner`, `tdd-guide`, `verifier`, `coder`, `eyes`, `debugger`:

```bash
python3 - <<'PY'
import json, os
p = os.path.expanduser("~/.config/opencode/oh-my-opencode-slim.json")
d = json.load(open(p))
print(sorted(d.get("agents", {})))
PY
```

(`oh-my-opencode-slim.json` must still parse as JSON.)

Check for dead symlinks left from the deleted OpenAgents pack:

```bash
find ~/.config/opencode -xtype l
```

If any dead symlink points into the deleted `opencode` paths, remove that symlink.
Do not delete real files under `~/.config/opencode`.

## 4. Merge machine-local OpenCode agent permissions

`~/.config/opencode/opencode.jsonc` is protected and intentionally NOT synced.
Preserve everything already in it — especially provider headers/baseURL, existing
permissions, MCP entries and machine-specific settings. Add or merge these
permissions for the six ECC subagents inside the top-level `"agents"` object
(create that object if it does not exist):

```json
"planner": {
  "permissions": [
    { "action": "edit", "resource": "*", "effect": "deny" },
    { "action": "shell", "resource": "*", "effect": "deny" },
    { "action": "subagent", "resource": "*", "effect": "deny" }
  ]
},
"tdd-guide": {
  "permissions": [
    { "action": "edit", "resource": "*.env*", "effect": "deny" },
    { "action": "edit", "resource": "*.key", "effect": "deny" },
    { "action": "edit", "resource": "*.secret", "effect": "deny" },
    { "action": "edit", "resource": "*node_modules/*", "effect": "deny" },
    { "action": "edit", "resource": "*.git/*", "effect": "deny" },
    { "action": "subagent", "resource": "*", "effect": "deny" }
  ]
},
"verifier": {
  "permissions": [
    { "action": "edit", "resource": "*", "effect": "deny" },
    { "action": "subagent", "resource": "*", "effect": "deny" }
  ]
},
"coder": {
  "permissions": [
    { "action": "edit", "resource": "*.env*", "effect": "deny" },
    { "action": "edit", "resource": "*.key", "effect": "deny" },
    { "action": "edit", "resource": "*.secret", "effect": "deny" },
    { "action": "edit", "resource": "*node_modules/*", "effect": "deny" },
    { "action": "edit", "resource": "*.git/*", "effect": "deny" },
    { "action": "subagent", "resource": "*", "effect": "deny" }
  ]
},
"eyes": {
  "permissions": [
    { "action": "shell", "resource": "*", "effect": "deny" },
    { "action": "edit", "resource": "*", "effect": "deny" },
    { "action": "subagent", "resource": "*", "effect": "deny" }
  ]
},
"debugger": {
  "permissions": [
    { "action": "edit", "resource": "*.env*", "effect": "deny" },
    { "action": "edit", "resource": "*.key", "effect": "deny" },
    { "action": "edit", "resource": "*.secret", "effect": "deny" },
    { "action": "edit", "resource": "*node_modules/*", "effect": "deny" },
    { "action": "edit", "resource": "*.git/*", "effect": "deny" },
    { "action": "subagent", "resource": "*", "effect": "deny" }
  ]
}
```

Keep the JSONC valid (comments and trailing commas allowed if they were already
there). Do not copy the repo's `opencode.jsonc` over the runtime file.

## 5. OpenCode version and agent verification

`oh-my-opencode-slim` requires OpenCode >= 2.6.0. Check:

```bash
command -v opencode
opencode --version
```

If `opencode` on `PATH` is 2.5.x, look for the v2.6+ binary at
`~/.opencode/bin/opencode` (or `~/.opencode/native/opencode`) and use that;
report the paths/versions. Do not install or upgrade packages without asking.

Reload OpenCode config / start a new session so the plugin picks up the updated
config. Then verify the live agent list includes:

- `coder` — subagent, model `opencode-go/deepseek-v4.1-flash`, variant `high`
- `debugger` — subagent, model `opencode-go/deepseek-v4.1-flash`, variant `high`
- `eyes` — subagent, model `opencode-go/claude-haiku-5-5`, read-only permissions

If the native binary supports `--standalone debug agents`, its output is a valid
check; otherwise inspect `/api/agent` on the running service or start a fresh
session. Also confirm the descriptions are the real ones, not
`"Custom subagent 'eyes'"`.

If practical, run one smoke check with `coder` (for example ask it to reply
exactly `PONG`) and one image read with `eyes`; otherwise report that live smoke
testing was skipped.

## 6. Quickshell verification

Run the repo's pure-JS tests (no restart needed):

```bash
node ~/.dotfiles/quickshell/.config/quickshell/tests/run.mjs
```

Expected: all tests pass (currently 93).

Check `qs` is running and inspect its log; reload/restart it only if needed so the
bar loads the synced QML cleanly. Confirm there are no new QML errors from
`Bar.qml`, `QuickTiles.qml`, `TodoPanel.qml`, `LauncherPanel.qml` or
`WindowTitle.qml`. The bar should keep the style 01 "Bến" layout.

## 7. OpenPencil MCP note

No OpenPencil MCP entry exists in the current repo or global runtime config. If
this machine has one enabled, it is controlled through the ignored workspace file
`.opencode/opencode.json`, not through git: set `mcp.open-pencil.enabled` to
`false` there if you want it disabled (or leave it unchanged to keep it enabled).
Do not add it to the global `opencode.jsonc`.

## 8. Final report

Report concisely:

- `git -C ~/.dotfiles rev-parse --short HEAD` and branch
- whether `sync-configs.sh apply` succeeded and which groups were restowed
- confirmation of the synced files + coder/debugger/eyes entries
- whether dead symlinks were found/removed
- exact `opencode` path/version and whether `coder`/`debugger`/`eyes` are loaded
  with the expected models/permissions
- Quickshell test result and live `qs` status
- exact errors or skipped checks; do not claim success without command evidence
