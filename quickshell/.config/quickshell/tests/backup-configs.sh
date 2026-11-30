#!/bin/bash
# Tests for scripts/backup-configs.sh (the settings panel's backup and
# rollback engine).  Everything runs against a throwaway HOME and a fake
# DOTFILES_DIR — no real config, snapshot or log is ever touched.  The
# engine reads the REAL manifests (deps/configs.list + the protect column
# of deps/sync.list), so the live fixture below counts exactly: 8
# configs.list rows exist live (hypr, fish, fcitx5/config, fcitx5/profile
# dir, rofi link, nvim link, folded ghostty link, ~/.tmux.conf) plus the
# 2 protect entries (opencode.jsonc, cli.json) => every real backup
# copies 10 entries.  Editing deps/configs.list means adjusting that
# count.  Usage: tests/backup-configs.sh   (or: tests/run.sh)

here="$(cd "$(dirname "$0")" && pwd)"
engine="$here/../scripts/backup-configs.sh"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export HOME="$work/home"
export DOTFILES_DIR="$work/dotfiles"
snap_root="$HOME/.cache/dotfiles-backup"
log_file="$HOME/.cache/quickshell-backup.log"

mkdir -p "$HOME/.cache"

# Fake repo: targets for the two stow-style links and the folded dir.
mkdir -p "$DOTFILES_DIR/rofi/.config/rofi" "$DOTFILES_DIR/nvim/.config/nvim" \
         "$DOTFILES_DIR/ghostty/.config/ghostty"
printf 'repo rasi\n' > "$DOTFILES_DIR/rofi/.config/rofi/config.rasi"
printf 'repo init\n' > "$DOTFILES_DIR/nvim/.config/nvim/init.lua"
printf 'repo ghostty\n' > "$DOTFILES_DIR/ghostty/.config/ghostty/config"

# Live state: 8 configs.list rows (one as a dir, two as stow-style links,
# one reached through a folded dir link) + the 2 protect entries.
mkdir -p "$HOME/.config/hypr" "$HOME/.config/fish" "$HOME/.config/fcitx5" \
         "$HOME/.config/fcitx5/profile" "$HOME/.config/rofi" "$HOME/.config/nvim" \
         "$HOME/.config/opencode"
printf 'hypr config\n' > "$HOME/.config/hypr/hyprland.lua"
printf 'fish config\n' > "$HOME/.config/fish/config.fish"
printf 'fcitx main\n' > "$HOME/.config/fcitx5/config"
printf 'fcitx in-dir\n' > "$HOME/.config/fcitx5/profile/inner.conf"
printf 'tmux\n' > "$HOME/.tmux.conf"
printf 'machine local jsonc\n' > "$HOME/.config/opencode/opencode.jsonc"
printf '{"live":true}\n' > "$HOME/.config/opencode/cli.json"
ln -s "$DOTFILES_DIR/rofi/.config/rofi/config.rasi" "$HOME/.config/rofi/config.rasi"
ln -s "$DOTFILES_DIR/nvim/.config/nvim/init.lua" "$HOME/.config/nvim/init.lua"
ln -s "$DOTFILES_DIR/ghostty/.config/ghostty" "$HOME/.config/ghostty"

passed=0; failed=0
ok() { passed=$((passed + 1)); echo "  ok   $1"; }
bad() { failed=$((failed + 1)); echo "  FAIL $1"; }
check() { local name="$1"; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }

# every line: stamp<TAB>entries<TAB>size and nothing more
tsv3_ok() {
  local s e z x
  [ -n "$1" ] || return 1
  while IFS=$'\t' read -r s e z x; do
    [ -n "$s" ] || return 1
    case "$e" in ''|*[!0-9]*) return 1 ;; esac
    [ -n "$z" ] || return 1
    [ -z "$x" ] || return 1
  done <<< "$1"
}

echo "backup-configs.sh"

# ── shape: executable, parses, refuses bad input ──
check "engine is executable" test -x "$engine"
check "engine passes bash -n" bash -n "$engine"
bash "$engine" >/dev/null 2>&1; check "no mode exits 2" test "$?" = 2
check "no mode is logged" grep -q "bad mode: none" "$log_file"
bash "$engine" frobnicate >/dev/null 2>&1; check "unknown mode exits 2" test "$?" = 2
check "unknown mode is logged" grep -q "bad mode: frobnicate" "$log_file"
bash "$engine" backup --bogus >/dev/null 2>&1; check "unknown flag exits 2" test "$?" = 2
check "unknown flag is logged" grep -q "bad flag: --bogus" "$log_file"
bash "$engine" rollback >/dev/null 2>&1; check "rollback without a stamp exits 2" test "$?" = 2
check "rollback without a stamp is logged" grep -q "rollback without a stamp" "$log_file"
bash "$engine" rollback ../evil >/dev/null 2>&1; check "stamp path traversal exits 2" test "$?" = 2
check "stamp path traversal is logged" grep -q "bad stamp: ../evil" "$log_file"
bash "$engine" rollback no-such-stamp >/dev/null 2>&1; check "unknown stamp exits 2" test "$?" = 2
check "unknown stamp is logged" grep -q "unknown stamp 'no-such-stamp'" "$log_file"
rows="$(bash "$engine" list 2>/dev/null)"; rc=$?
check "list with no snapshots exits 0" test "$rc" = 0
check "list with no snapshots prints nothing" test -z "$rows"

# ── backup --dry-run: prints the plan, changes nothing ──
out="$(bash "$engine" backup --dry-run 2>/dev/null)"
check "dry-run plans a manifest copy" grep -q "\[dry-run\] cp -a ~/.config/hypr/hyprland.lua" <<< "$out"
check "dry-run plans a protect entry" grep -q "\[dry-run\] cp -a ~/.config/opencode/cli.json" <<< "$out"
check "dry-run skips paths that are missing live" bash -c '! grep -q "zellij" <<< "$1"' _ "$out"
check "dry-run writes nothing" test ! -e "$snap_root"
check "dry-run is logged" grep -q "run: backup-configs.sh backup --dry-run" "$log_file"

# ── backup: stamp dir, relative paths, links as links, protect entries ──
out="$(bash "$engine" backup 2>/dev/null)"
check "backup prints the exact summary" grep -qE 'backed up 10 entries -> ~/\.cache/dotfiles-backup/[0-9]{8}-[0-9]{6}/$' <<< "$out"
stamp1="$(sed -n 's/^backed up 10 entries -> ~\/\.cache\/dotfiles-backup\/\([^/]*\)\/$/\1/p' <<< "$out")"
check "stamp parses out of the summary" grep -qE '^[0-9]{8}-[0-9]{6}$' <<< "$stamp1"
snap1="$snap_root/$stamp1"
check "snapshot dir exists at the stamp" test -d "$snap1"
check "file lands at its relative path" bash -c 'grep -qx "hypr config" "$1/.config/hypr/hyprland.lua"' _ "$snap1"
check "root-level path is backed up too" bash -c 'grep -qx "tmux" "$1/.tmux.conf"' _ "$snap1"
check "dir entry is copied recursively" bash -c 'grep -qx "fcitx in-dir" "$1/.config/fcitx5/profile/inner.conf"' _ "$snap1"
check "symlink entry is copied AS a symlink" bash -c '[ -L "$1/.config/rofi/config.rasi" ] && [ "$(readlink "$1/.config/rofi/config.rasi")" = "$2/rofi/.config/rofi/config.rasi" ]' _ "$snap1" "$DOTFILES_DIR"
check "stow link is kept as a link" test -L "$snap1/.config/nvim/init.lua"
check "folded-dir path is snapshotted as a file" bash -c 'grep -qx "repo ghostty" "$1/.config/ghostty/config"' _ "$snap1"
check "protect entry opencode.jsonc is backed up" bash -c 'grep -qx "machine local jsonc" "$1/.config/opencode/opencode.jsonc"' _ "$snap1"
check "protect entry cli.json is backed up" bash -c 'grep -qx "{\"live\":true}" "$1/.config/opencode/cli.json"' _ "$snap1"
check "missing manifest paths stay out of the snapshot" test ! -e "$snap1/.config/zellij"
check "backup is logged" grep -q "backup: 10 entries ->" "$log_file"

# ── list: 3-column TSV, newest first ──
rows="$(bash "$engine" list 2>/dev/null)"
check "list is 3-column TSV" tsv3_ok "$rows"
check "list newest first: fresh snapshot on top" bash -c 'head -n 1 <<< "$1" | grep -qP "^$2\t"' _ "$rows" "$stamp1"

# ── rollback: dry-run plans; real run restores; repo paths skipped ──
# hand-made snapshot with old content (deterministic stamp)
snap="$snap_root/20260101-000000"
mkdir -p "$snap/.config/hypr" "$snap/.config/fish" "$snap/.config/nvim" \
         "$snap/.config/ghostty" "$snap/.config/fcitx5" "$snap/.config/fcitx5/profile/nested"
printf 'old hypr\n' > "$snap/.config/hypr/hyprland.lua"
printf 'old fish\n' > "$snap/.config/fish/config.fish"
printf 'old nvim\n' > "$snap/.config/nvim/init.lua"
printf 'old ghostty\n' > "$snap/.config/ghostty/config"
printf 'old fcitx\n' > "$snap/.config/fcitx5/config"
printf 'old nested\n' > "$snap/.config/fcitx5/profile/nested/x"

out="$(bash "$engine" rollback 20260101-000000 --dry-run 2>/dev/null)"
check "rollback dry-run prints the plan" grep -q "\[dry-run\] pre-rollback snapshot" <<< "$out"
check "rollback dry-run writes nothing" test ! -e "$snap_root/pre-rollback-20260101-000000"
check "rollback dry-run leaves live alone" bash -c 'grep -qx "hypr config" "$1/.config/hypr/hyprland.lua"' _ "$HOME"

out="$(bash "$engine" rollback 20260101-000000 2>/dev/null)"; rc=$?
check "rollback exits 0" test "$rc" = 0
check "old file content is restored" bash -c 'grep -qx "old hypr" "$1/.config/hypr/hyprland.lua"' _ "$HOME"
check "second manifest file is restored" bash -c 'grep -qx "old fish" "$1/.config/fish/config.fish"' _ "$HOME"
check "third manifest file is restored" bash -c 'grep -qx "old fcitx" "$1/.config/fcitx5/config"' _ "$HOME"
check "nested leaf is restored with parents created" bash -c 'grep -qx "old nested" "$1/.config/fcitx5/profile/nested/x"' _ "$HOME"
check "stow symlink is skipped with the note" grep -q "skipped stow symlink ~/.config/nvim/init.lua (repo-managed)" <<< "$out"
check "folded-dir path is skipped with the note" grep -q "skipped stow symlink ~/.config/ghostty/config (repo-managed)" <<< "$out"
check "rollback prints the exact summary" grep -q "rolled back 4 entries from 20260101-000000 (skipped 2 stow symlinks)" <<< "$out"
check "repo file behind the link is untouched" bash -c 'grep -qx "repo init" "$1/nvim/.config/nvim/init.lua"' _ "$DOTFILES_DIR"
check "repo file behind the folded dir is untouched" bash -c 'grep -qx "repo ghostty" "$1/ghostty/.config/ghostty/config"' _ "$DOTFILES_DIR"
check "live link still resolves into the repo" bash -c 'case "$(readlink -f "$1/.config/nvim/init.lua")" in "$2"/*) exit 0 ;; *) exit 1 ;; esac' _ "$HOME" "$DOTFILES_DIR"
check "live folded dir is still a link" test -L "$HOME/.config/ghostty"
check "pre-rollback snapshot is auto-created" test -d "$snap_root/pre-rollback-20260101-000000"
check "pre-rollback holds the CURRENT content" bash -c 'grep -qx "hypr config" "$1/.config/hypr/hyprland.lua"' _ "$snap_root/pre-rollback-20260101-000000"
check "pre-rollback kept the protect entry" bash -c 'grep -qx "{\"live\":true}" "$1/.config/opencode/cli.json"' _ "$snap_root/pre-rollback-20260101-000000"
check "pre-rollback preserved the live link as a link" test -L "$snap_root/pre-rollback-20260101-000000/.config/nvim/init.lua"
check "rollback is logged" grep -q "rollback: 4 restored, 2 skipped (20260101-000000)" "$log_file"
check "reload hint is printed" grep -q "note: reload running apps if needed" <<< "$out"

# ── retention: BACKUP_KEEP honored, oldest pruned ──
for i in 01 02 03 04 05 06; do
  mkdir -p "$snap_root/fake-$i"
  touch -d "2020-01-$i 12:00" "$snap_root/fake-$i"
done
# Age the pre-existing real snapshots so the retention race is
# deterministic and matches the intent. The engine sorts purely by
# mtime (newest first) at BOTH prune_old and list; without these two
# touches the hand-made rollback source kept its unforced current-day
# mtime, won the keep-4 slots (all six fakes pruned, fake-06 lost) and
# then list line 1, aging stamp1 to mid-2020 lets it survive ahead of
# fake-06 while the 2019 hand-made dir is the oldest thing present and
# is correctly pruned. Keep-4 set: {stamp2, pre-rollback, stamp1,
# fake-06}; list order: stamp2 > pre-rollback > stamp1 > fake-06.
touch -d '2019-01-01 00:00' "$snap_root/20260101-000000"
touch -d '2020-06-01 00:00' "$snap_root/$stamp1"
out="$(BACKUP_KEEP=4 bash "$engine" backup 2>/dev/null)"
stamp2="$(sed -n 's/^backed up 10 entries -> ~\/\.cache\/dotfiles-backup\/\([^/]*\)\/$/\1/p' <<< "$out")"
check "retention keeps exactly BACKUP_KEEP dirs" bash -c '[ "$(find "$1" -mindepth 1 -maxdepth 1 -type d | wc -l)" -eq 4 ]' _ "$snap_root"
check "oldest snapshot is pruned" test ! -e "$snap_root/fake-01"
check "newest fake survives retention" test -d "$snap_root/fake-06"
check "pruning is logged" grep -q "pruned fake-01" "$log_file"

# deterministic mtimes, then list must be newest-first
touch -d '2021-01-01 00:00' "$snap_root/$stamp1"
touch -d '2021-01-02 00:00' "$snap_root/pre-rollback-20260101-000000"
touch -d '2021-01-03 00:00' "$snap_root/$stamp2"
rows="$(bash "$engine" list 2>/dev/null)"
check "list order: newest backup on line 1" bash -c 'sed -n 1p <<< "$1" | grep -qP "^$2\t"' _ "$rows" "$stamp2"
check "list order: pre-rollback on line 2" bash -c 'sed -n 2p <<< "$1" | grep -qP "^pre-rollback-20260101-000000\t"' _ "$rows"
check "list order: first backup on line 3" bash -c 'sed -n 3p <<< "$1" | grep -qP "^$2\t"' _ "$rows" "$stamp1"
check "list order: oldest kept snapshot last" bash -c 'tail -n 1 <<< "$1" | grep -qP "^fake-06\t"' _ "$rows"
check "list rows stay 3-column TSV" tsv3_ok "$rows"

# ── --quiet: silent on stdout, still logged (log is never gated) ──
rm -f "$log_file"
out="$(bash "$engine" backup --quiet 2>/dev/null)"
check "--quiet prints nothing" test -z "$out"
check "--quiet still logs the run" grep -q "run: backup-configs.sh backup --quiet" "$log_file"

echo
if [ "$failed" -eq 0 ]; then echo "all $passed checks passed"; exit 0; fi
echo "$failed of $((passed + failed)) checks failed"; exit 1
