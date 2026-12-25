# Prompt for home PC — PoE2 upgrade search setup (poe2brain + PoB2)

Paste everything below into OpenCode on the home machine.

---

Set up the PoE2 upgrade-search stack on this machine end to end. Install the CLI,
bootstrap the headless Path of Building 2 runtime, configure the realm, install the
upstream `poe2brain` agent skill for OpenCode, and verify it with a PoB2 smoke test.
Report paths, versions, verification results and any failure. Do not stop at a minor
issue; do not make in-game purchases or send whispers.

Constraints:

- No sudo unless a prerequisite is missing — stop and ask first if so.
- Realm defaults to **international**. If this machine is for 国服, use `cn` instead
  everywhere below.
- No credentials, POESESSID or game tokens. No input automation.
- Do not register a global MCP server; the verified path is the `poe2` CLI.
- Setup only: do not run trade searches or buy gear.

## 1. Install poe2brain CLI

Requires `git`, `make`, `cc` (C compiler), `curl`, `python3`. `curl` only needed if
neither `uv` nor `pipx` is present.

```bash
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
mkdir -p /tmp/poe2-setup

for c in git make cc curl python3; do
  command -v "$c" >/dev/null || { echo "MISSING prerequisite: $c"; exit 1; }
done

if ! command -v uv >/dev/null; then
  if command -v pipx >/dev/null; then
    pipx install uv
  else
    curl -LsSf https://astral.sh/uv/install.sh | sh
  fi
  export PATH="$HOME/.local/bin:$PATH"
fi

if uv tool list 2>/dev/null | grep -q '^poe2brain '; then
  uv tool upgrade poe2brain
else
  uv tool install --python 3.12 poe2brain
fi

command -v poe2
poe2 --version
```

Expected: `poe2brain 0.10.1` or newer (0.10.1 is the tested version).

## 2. Bootstrap headless PoB2

```bash
export PATH="$HOME/.local/bin:$PATH"
poe2 bootstrap pob2 --slim
```

Expected tail: `PoB2 runtime ready ...` with a source path ending in
`PathOfBuilding-PoE2/src`. This compiles LuaJIT and can take a few minutes.
On failure, report the exact last 40 log lines; missing build tools are the common cause.

## 3. Set realm

```bash
export PATH="$HOME/.local/bin:$PATH"
poe2 init international --json
```

For 国服 use `poe2 init cn --json`. Do not run both.

## 4. Install upstream poe2brain skill (OpenCode)

First try the built-in installer:

```bash
set +e
poe2 setup-skill --host opencode --global --dry-run --json \
  > /tmp/poe2-setup/skill-dry.json 2> /tmp/poe2-setup/skill-dry.err
rc=$?
set -e
cat /tmp/poe2-setup/skill-dry.json
cat /tmp/poe2-setup/skill-dry.err >&2
echo "dry-run rc=$rc"
```

- If `rc=0`: run the real install and verify the files:

  ```bash
  poe2 setup-skill --host opencode --global --json
  test -f "$HOME/.config/opencode/skills/poe2brain/SKILL.md"
  ```

- Known bug in **0.10.1** (`dry-run rc=1`):
  `Could not locate bundled poe2brain SKILL.md under .agents/skills/poe2brain.`
  The wheel actually bundles the skill at `_bundled/skills/poe2brain`. Workaround:

  ```bash
  SRC=$(find "$HOME/.local/share/uv/tools/poe2brain" \
    -path '*/poe2brain/_bundled/skills/poe2brain' -type d -print -quit)
  DEST="$HOME/.config/opencode/skills/poe2brain"
  test -n "$SRC" || { echo "bundled poe2brain skill not found"; exit 1; }
  if [ ! -e "$DEST" ]; then
    mkdir -p "$HOME/.config/opencode/skills"
    cp -a "$SRC" "$DEST"
  elif [ -f "$DEST/SKILL.md" ]; then
    echo "skill already exists: $DEST"
  else
    echo "CONFLICT: $DEST exists without SKILL.md — inspect it first"; exit 1
  fi
  test -f "$DEST/SKILL.md"
  test -d "$DEST/references"
  find "$DEST" -maxdepth 2 -type f | sort
  ```

- Any other error: stop and report stderr; do not hide it.

## 5. Verify

```bash
export PATH="$HOME/.local/bin:$PATH"

poe2 doctor --json > /tmp/poe2-setup/doctor.json
poe2 status --json > /tmp/poe2-setup/status.json
poe2 econ rates --json > /tmp/poe2-setup/rates.json

python3 - <<'PY'
import json
d = json.load(open("/tmp/poe2-setup/doctor.json"))
assert d["ok"] is True, d.get("issues")
assert d["gamedata_db_ready"] is True
assert d["pob2_runtime_ready"] is True
assert d["game_realm"] == "international", d["game_realm"]
print("doctor OK:", d["version"], "pob2", d.get("pob2_commit", "")[:8], "realm", d["game_realm"])
json.load(open("/tmp/poe2-setup/status.json"))
json.load(open("/tmp/poe2-setup/rates.json"))
print("status + econ rates JSON OK")
PY

poe2 pob day0-probe Stormweaver --template caster_es_crit --json \
  > /tmp/poe2-setup/smoke.json
python3 - <<'PY'
import json
d = json.load(open("/tmp/poe2-setup/smoke.json"))
print("PoB2 smoke OK:", type(d).__name__)
PY
```

For 国服, expect `game_realm == "cn"` in the Python check.

`econ rates` is a public read-only endpoint and needs network; if it alone fails,
report that separately — it does not invalidate the local PoB2 setup.

## 6. Report back

Print:

- `poe2 --version`, Python version, `poe2` binary path
- `pob2_runtime_ready`, `gamedata_db_ready`, `pob2_commit`, `pob2_src_dir`
- realm and default league
- whether `setup-skill` succeeded natively or via the 0.10.1 fallback; skill path
- smoke-test artifact paths and pass/fail
- any issues from `doctor --json` or failed commands

Finish with: "Open a new OpenCode session, load `poe2brain`, and provide a PoB2 build
code/XML or local build plus budget, slots and objective." Do not trade or whisper.
