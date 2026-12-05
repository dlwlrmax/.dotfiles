#!/usr/bin/env bash
# Reinstall herdr plugins tracked by these dotfiles.
# Run after stowing the herdr package (config.toml is synced; plugins are
# rebuilt from source upstream, so the 65MB install tree stays machine-local).
set -euo pipefail

PLUGINS=(
  fullerzz/herdr-plugin-sesh
  kryptamine/herdr-auto-title
  senna-lang/herdr-agent-usage
  persiyanov/herdr-reviewr
  smarzban/herdr-file-viewer
  qintmb/herdr-theme-picker
)

for p in "${PLUGINS[@]}"; do
  herdr plugin install "$p" --yes
done

# usagebar needs one setup pass on a fresh machine: it seeds the plugin's own
# config and prints config snippets. The sidebar rows are already in config.toml,
# so only the toast block could be missing -- it is included there as well.
herdr plugin action invoke usagebar.setup || true
herdr server reload-config
