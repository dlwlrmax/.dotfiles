#!/usr/bin/env bash
# Backup/rollback engine for the Quickshell settings panel. Snapshots
# every live path the health checker watches (deps/configs.list) plus
# the protected machine-local entries from deps/sync.list's protect
# column (parsed from the manifest, never hardcoded) into
# ~/.cache/dotfiles-backup/<YYYYmmdd-HHMMSS>/, and restores snapshots
# back into $HOME on request.
#
# Usage:
#   backup-configs.sh backup  [--dry-run] [--quiet]
#   backup-configs.sh rollback <stamp> [--dry-run] [--quiet]
#   backup-configs.sh list    <stamp>\t<entries>\t<human-size>, newest first
#
# Policy:
#   - cp -a everywhere: dirs recursive, symlinks copied AS symlinks.
#   - rollback never writes through a stow link into the repo: any path
#     whose readlink -f resolves inside $DOTFILES_DIR — a stow link, or
#     a real file behind a folded stow dir — is skipped, repo-managed.
#   - rollback auto-snapshots current live state as pre-rollback-<stamp>
#     first, so a rollback is itself reversible; rolling back that
#     pre-snapshot nests stamps cleanly.
#   - runs are ALWAYS logged to ~/.cache/quickshell-backup.log — log is
#     NOT gated on --quiet (post-merge hook lesson: quiet runs must stay
#     traceable); bad invocations are logged too and exit 2.
#   - retention: the newest $BACKUP_KEEP (default 10, 0 disables) snapshot
#     dirs are kept — pre-rollback-* counts toward retention as well.
#   - DOTFILES_DIR overrides the repo location, like the sibling scripts.

set -uo pipefail

here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
configs_list="$here/../deps/configs.list"
sync_list="$here/../deps/sync.list"
dotfiles="${DOTFILES_DIR:-$HOME/.dotfiles}"
snap_root="$HOME/.cache/dotfiles-backup"
log_file="$HOME/.cache/quickshell-backup.log"

DRY_RUN=0 QUIET=0
invoked="$*"

say() { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }

# log LINE -> ALWAYS appended, even under --quiet (traceability lesson
# from the post-merge hook: a quiet run must still show up in the log)
log() {
  mkdir -p "$HOME/.cache" 2>/dev/null || true
  printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$log_file" 2>/dev/null || true
}

usage() {
  cat >&2 <<EOF
usage: backup-configs.sh backup [--dry-run] [--quiet]
       backup-configs.sh rollback <stamp> [--dry-run] [--quiet]
       backup-configs.sh list
EOF
}

# resolve_ok FILE -> 0 when FILE resolves inside the repo. readlink -f
# canonicalises the WHOLE path, so this is true for a leaf stow link AND
# for a real file reached through a folded stow directory — both are
# repo-managed and must never be overwritten by a rollback.
resolve_ok() {
  case "$(readlink -f "$1" 2>/dev/null)" in "$dotfiles"/*) return 0 ;; *) return 1 ;; esac
}

# collect_entries -> prints every $HOME-relative path worth backing up:
# all deps/configs.list rows plus the protect column of deps/sync.list
# apply rows (the machine-local files like opencode.jsonc/cli.json that
# sync-configs.sh deliberately never claims — parsed, never hardcoded).
collect_entries() {
  local path rest group direction label target post protect e
  declare -A seen=()
  if [ -r "$configs_list" ]; then
    while IFS=$'\t' read -r path rest; do
      [ -z "$path" ] && continue
      [[ "$path" == \#* ]] && continue
      [ -n "${seen[$path]:-}" ] && continue
      seen[$path]=1
      printf '%s\n' "$path"
    done < "$configs_list"
  fi
  if [ -r "$sync_list" ]; then
    while IFS=$'\t' read -r group direction label target post protect; do
      # only apply rows carry protect; a 5-column row leaves the extra
      # read variable empty (bash assigns "" to leftover variables)
      [ "$direction" = apply ] || continue
      [ -n "${protect:-}" ] && [ "$protect" != "-" ] || continue
      # unquoted on purpose: the protect column is space-separated
      for e in $protect; do
        [ -n "${seen[$e]:-}" ] && continue
        seen[$e]=1
        printf '%s\n' "$e"
      done
    done < "$sync_list"
  fi
}

# snapshot_live DEST -> copy every existing manifest/protect entry into
# DEST, preserving $HOME-relative structure (cp -a: dirs recursive,
# symlinks as links). Sets snapshot_copied; missing paths are skipped
# silently, so the count reflects what actually exists live.
snapshot_live() {
  local dest="$1" e
  snapshot_copied=0
  mkdir -p "$dest"
  while IFS= read -r e; do
    [ -e "$HOME/$e" ] || [ -L "$HOME/$e" ] || continue
    mkdir -p "$dest/$(dirname "$e")"
    if cp -a -- "$HOME/$e" "$dest/$e"; then
      snapshot_copied=$((snapshot_copied + 1))
    else
      say "error: copying ~/$e into the snapshot failed"
      log "snapshot: cp failed ~/$e"
    fi
  done < <(collect_entries)
}

# prune_old -> keep only the newest $BACKUP_KEEP snapshot dirs (default
# 10, 0 disables pruning); pre-rollback-* counts toward retention. Same
# newest-first (mtime) order that `list` shows.
prune_old() {
  local keep="${BACKUP_KEEP:-10}"
  [[ "$keep" =~ ^[0-9]+$ ]] || keep=10
  [ "$keep" -gt 0 ] || return 0
  [ -d "$snap_root" ] || return 0
  local -a snaps=()
  local d i name
  while IFS= read -r d; do snaps+=("$d"); done < <(ls -1dt "$snap_root"/*/ 2>/dev/null)
  for ((i = keep; i < ${#snaps[@]}; i++)); do
    name="$(basename "${snaps[$i]}")"
    say "pruned old snapshot $name (retention: keep $keep)"
    log "pruned $name (keep $keep)"
    [ "$DRY_RUN" -eq 1 ] || rm -rf "${snaps[$i]}"
  done
}

# ── backup ───────────────────────────────────────────────────────────────
do_backup() {
  local stamp dest e
  stamp="$(date +%Y%m%d-%H%M%S)"
  dest="$snap_root/$stamp"
  # same-second collision: keep both runs, disambiguate with the pid
  [ -e "$dest" ] && dest="$snap_root/$stamp-$$"
  if [ "$DRY_RUN" -eq 1 ]; then
    while IFS= read -r e; do
      [ -e "$HOME/$e" ] || [ -L "$HOME/$e" ] || continue
      say "[dry-run] cp -a ~/$e -> ~/${dest#$HOME/}/$e"
    done < <(collect_entries)
    say "[dry-run] nothing written; run without --dry-run to back up"
    return 0
  fi
  snapshot_live "$dest"
  if [ "$snapshot_copied" -eq 0 ]; then
    rmdir "$dest" 2>/dev/null || true
    say "nothing to back up — no manifest paths exist live"
    log "backup: nothing existed live, no snapshot written"
    return 0
  fi
  say "backed up $snapshot_copied entries -> ~/${dest#$HOME/}/"
  log "backup: $snapshot_copied entries -> $dest"
  prune_old
  return 0
}

# ── rollback <stamp> ─────────────────────────────────────────────────────
do_rollback() {
  # two statements on purpose: a single `local stamp="$1" src="$snap_root/$stamp"`
  # expands $stamp BEFORE local ever assigns it, and with stamp unset
  # under set -u the whole script dies on entry — every rollback
  # invocation printed nothing and exited 1 (bash -n cannot catch this).
  local stamp="$1" src
  src="$snap_root/$stamp"
  if [ ! -d "$src" ]; then
    say "error: no snapshot '$stamp' in ~/${snap_root#$HOME/}"
    log "rollback: unknown stamp '$stamp'"
    return 2
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    say "[dry-run] pre-rollback snapshot -> ~/${snap_root#$HOME/}/pre-rollback-$stamp"
    say "[dry-run] restore entries from $stamp (repo-managed paths skipped)"
    return 0
  fi
  # Auto-snapshot the CURRENT live state first, so a rollback is itself
  # reversible; rolling back that snapshot nests stamps cleanly, and a
  # repeated rollback of the same stamp gets a pid suffix.
  local predest="$snap_root/pre-rollback-$stamp"
  [ -e "$predest" ] && predest="$snap_root/pre-rollback-$stamp-$$"
  snapshot_live "$predest"
  say "pre-rollback snapshot saved as $(basename "$predest")"
  log "rollback: pre-snapshot $(basename "$predest") ($snapshot_copied entries)"

  local f rel live restored=0 skipped=0 rb_failed=0
  while IFS= read -r f; do
    rel="${f#"$src"/}"
    live="$HOME/$rel"
    # Never write through a stow link into the repo. readlink -f
    # resolves both a leaf symlink and a real file behind a folded stow
    # dir into $DOTFILES_DIR — either way the repo owns the path.
    if resolve_ok "$live"; then
      say "skipped stow symlink ~/$rel (repo-managed)"
      log "rollback: skipped stow symlink ~/$rel"
      skipped=$((skipped + 1))
      continue
    fi
    rm -f "$live"
    mkdir -p "$(dirname "$live")"
    if cp -a -- "$f" "$live"; then
      restored=$((restored + 1))
    else
      say "error: restoring ~/$rel failed"
      log "rollback: restore failed ~/$rel"
      rb_failed=$((rb_failed + 1))
    fi
  done < <(find "$src" \( -type f -o -type l \) -print)
  say "rolled back $restored entries from $stamp (skipped $skipped stow symlinks)"
  log "rollback: $restored restored, $skipped skipped ($stamp)"
  say "note: reload running apps if needed"
  [ "$rb_failed" -eq 0 ] || return 1
  return 0
}

# ── list: <stamp>\t<entries>\t<human-size>, newest first ─────────────────
# ONLY those rows — this is the QML panel's parse contract, keep it
# machine-stable (no headers, no notes).
do_list() {
  [ -d "$snap_root" ] || return 0
  local d name entries size
  while IFS= read -r d; do
    name="$(basename "$d")"
    entries="$(find "$d" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)"
    entries="${entries//[[:space:]]/}"
    size="$(du -sh "$d" 2>/dev/null | cut -f1)"
    printf '%s\t%s\t%s\n' "$name" "$entries" "${size:-?}"
  done < <(ls -1dt "$snap_root"/*/ 2>/dev/null)
  return 0
}

# ── main ─────────────────────────────────────────────────────────────────
MODE="${1:-}"
STAMP=""
case "$MODE" in
  backup|list) shift ;;
  rollback)
    [ $# -ge 2 ] || { log "bad invocation: rollback without a stamp"; usage; exit 2; }
    STAMP="$2"
    shift 2
    ;;
  *) log "bad mode: ${MODE:-none}"; usage; exit 2 ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --quiet) QUIET=1 ;;
    *) log "bad flag: $1"; usage; exit 2 ;;
  esac
  shift
done

# a stamp names a directory: reject anything that could travel —
# separators, dot-leading names (covers ".."), double dots
if [ "$MODE" = rollback ]; then
  case "$STAMP" in
    ''|*[!A-Za-z0-9._-]*|.*|*..*)
      log "bad stamp: $STAMP"; usage; exit 2 ;;
  esac
fi

log "run: backup-configs.sh $invoked"

rc=0
case "$MODE" in
  backup) do_backup; rc=$? ;;
  rollback) do_rollback "$STAMP"; rc=$? ;;
  list) do_list; rc=$? ;;
esac
log "exit $rc"
exit "$rc"
