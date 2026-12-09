#!/bin/sh
# Show the focused Herdr workspace label for ui.tab_bar_right.
# Env provided by Herdr: HERDR_ACTIVE_WORKSPACE_ID, HERDR_BIN_PATH, HERDR_SOCKET_PATH.
[ -n "$HERDR_ACTIVE_WORKSPACE_ID" ] || exit 0
"${HERDR_BIN_PATH:-herdr}" workspace get "$HERDR_ACTIVE_WORKSPACE_ID" 2>/dev/null \
  | jq -r '.result.workspace.label // empty'
