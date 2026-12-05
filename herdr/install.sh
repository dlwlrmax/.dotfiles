#!/usr/bin/env bash
# Reinstall herdr plugins tracked by these dotfiles.
# Run after stowing the herdr package (config.toml is synced; plugins are
# rebuilt from source upstream, so the 65MB install tree stays machine-local).
set -euo pipefail

PLUGINS=(
  fullerzz/herdr-plugin-sesh
  kryptamine/herdr-auto-title
  senna-lang/herdr-agent-usage
  qintmb/herdr-theme-picker
  ChmaraX/herdr-nvim
  ezcorp-org/herdr-git-status
)

for p in "${PLUGINS[@]}"; do
  herdr plugin install "$p" --yes
done

# git-status: default mode is agents-panel; we want the spaces card.
# Seed its machine-local config so sidebar mode + toggle survive reinstalls.
gs_dir="$(herdr plugin config-dir ez-corp.git-status)"
mkdir -p "$gs_dir"
printf 'mode = "sidebar"\ninterval_seconds = 5\n' > "$gs_dir/config.toml"
herdr plugin action invoke status-toggle --plugin ez-corp.git-status || true

# usagebar needs one setup pass on a fresh machine: it seeds the plugin's own
# config and prints config snippets. The sidebar rows are already in config.toml,
# so only the toast block could be missing -- it is included there as well.
herdr plugin action invoke usagebar.setup || true
herdr server reload-config || true   # no-op on fresh machine before first launch
