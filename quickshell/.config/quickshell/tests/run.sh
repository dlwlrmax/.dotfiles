#!/bin/bash
# Run the JS unit tests (needs node), the launcher script tests, the
# stow-configs tests, the sync-configs tests and the backup-configs
# tests.  Usage: tests/run.sh
here="$(dirname "$0")"
node "$here/run.mjs" "$@" || exit 1
bash "$here/scripts.sh" || exit 1
bash "$here/stow-configs.sh" || exit 1
bash "$here/sync-configs.sh" || exit 1
bash "$here/backup-configs.sh" || exit 1
python3 "$here/../scripts/palette.py" --self-test
