#!/usr/bin/env bash
# Config-sync engine for the Quickshell settings panel. Syncs the groups
# the QML panel selected in ~/.local/state/quickshell/sync-selection.json
# (read-only here — the panel writes it) over the manifest in
# ../deps/sync.list:
#
#   apply    repo -> $HOME: git pull --ff-only first (unless --no-pull),
#            then for each selected group back up stray blocking files —
#            except the group's protected machine-local paths (manifest
#            column 6: never moved, and pinned with stow --ignore so the
#            host app's real file stays real) — restow the package (repo
#            wins; strays land in ~/.cache/dotfiles-stow-backup/<ts>,
#            never deleted), run the row's post-cmd, then re-run
#            check-configs.sh.
#   collect  $HOME -> repo: copy each selected live path into the stow
#            package that owns it (dirs MERGE into the repo copy,
#            stow symlinks skipped at any depth), then ONE auto-commit
#            "sync: collect <groups>". Commits, but NEVER pushes —
#            pushing stays a human decision.
#
# Usage:
#   sync-configs.sh apply [--dry-run] [--no-pull] [--quiet]
#   sync-configs.sh collect [--dry-run] [--quiet]
#   sync-configs.sh --list    group<TAB>direction<TAB>label<TAB>selected
#
# A missing selection file (or one with nothing selected) is a safe
# no-op: a note is printed and the script exits 0. Unknown groups in the
# selection are warned about and skipped. Runs are appended to
# ~/.cache/quickshell-sync.log unless --quiet. DOTFILES_DIR overrides the
# repo location, like the sibling scripts.

set -uo pipefail

here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
checker="$here/check-configs.sh"
manifest="$here/../deps/sync.list"
dotfiles="${DOTFILES_DIR:-$HOME/.dotfiles}"
selection_file="$HOME/.local/state/quickshell/sync-selection.json"
log_file="$HOME/.cache/quickshell-sync.log"
backup_root="$HOME/.cache/dotfiles-stow-backup"

DRY_RUN=0 QUIET=0 NO_PULL=0
invoked="$*"

say() { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }

# log LINE -> append a timestamped run record. Deliberately NOT gated on
# --quiet: the post-merge hook runs quiet, and a hook run that nothing
# recorded is a hook nobody can debug.
log() {
  mkdir -p "$HOME/.cache" 2>/dev/null || true
  printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$log_file" 2>/dev/null || true
}

usage() {
  cat >&2 <<EOF
usage: sync-configs.sh apply [--dry-run] [--no-pull] [--quiet]
       sync-configs.sh collect [--dry-run] [--quiet]
       sync-configs.sh --list
EOF
}

MODE="${1:-}"
case "$MODE" in
  apply|collect) shift ;;
  --list) shift ;;
  *) usage; log "bad mode: ${MODE:-<none>} (invoked as: sync-configs.sh $invoked)"; exit 2 ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --no-pull)
      [ "$MODE" = apply ] || { usage; log "bad flag: $1 (only valid for apply)"; exit 2; }
      NO_PULL=1 ;;
    --quiet) QUIET=1 ;;
    *) usage; log "bad flag: $1"; exit 2 ;;
  esac
  shift
done

log "run: sync-configs.sh $invoked"

# ── manifest ────────────────────────────────────────────────────────────
declare -A m_dir=() m_label=() m_target=() m_post=() m_protect=() m_seen=()
declare -a m_groups=()
if [ ! -r "$manifest" ]; then
  say "sync-configs: no manifest at $manifest"
  exit 1
fi
while IFS=$'\t' read -r group direction label target post protect; do
  [ -z "$group" ] && continue
  [[ "$group" == \#* ]] && continue
  [ -n "${m_seen[$group]:-}" ] && continue
  case "$direction" in
    apply|collect) ;;
    *) say "sync-configs: bad direction '$direction' for group $group, skipping"; continue ;;
  esac
  m_seen[$group]=1
  m_groups+=("$group")
  m_dir[$group]="$direction"
  m_label[$group]="$label"
  m_target[$group]="$target"
  m_post[$group]="${post:--}"
  m_protect[$group]="${protect:--}"
done < "$manifest"

# ── selection (written by the QML panel; read-only here) ────────────────
# read_selection -> "direction<TAB>group" lines for every group marked
# true. Missing/unparsable file or no python3 prints nothing, which
# callers treat as "nothing selected" (safe no-op).
read_selection() {
  command -v python3 >/dev/null 2>&1 || return 0
  [ -r "$selection_file" ] || return 0
  python3 - "$selection_file" <<'PY'
import json, sys
try:
    with open(sys.argv[1]) as f:
        data = json.load(f)
except Exception:
    sys.exit(0)
if not isinstance(data, dict):
    sys.exit(0)
for direction in ("apply", "collect"):
    groups = data.get(direction)
    if not isinstance(groups, dict):
        continue
    for group, on in sorted(groups.items()):
        if on is True:
            print(f"{direction}\t{group}")
PY
}

declare -A sel_apply=() sel_collect=()
while IFS=$'\t' read -r direction group; do
  [ -n "$group" ] || continue
  case "$direction" in
    apply) sel_apply[$group]=1 ;;
    collect) sel_collect[$group]=1 ;;
  esac
done < <(read_selection)

# ── helpers ─────────────────────────────────────────────────────────────
# resolve_ok FILE -> 0 when FILE resolves inside the repo (stowed already)
resolve_ok() {
  case "$(readlink -f "$1" 2>/dev/null)" in "$dotfiles"/*) return 0 ;; *) return 1 ;; esac
}

# pkg_anchor REL -> echoes the package whose tree owns REL, falling back to
# the nearest existing ancestor dir (a collect target may not exist in the
# repo yet on a fresh clone).
pkg_anchor() {
  local rel="$1" d r
  for d in "$dotfiles"/*/; do
    [ -e "${d}${rel}" ] && { basename "$d"; return 0; }
  done
  r="$rel"
  while :; do
    r="$(dirname "$r")"
    # "." and single-component dirs (e.g. .config) are too generic to
    # anchor on — every package would match. Require at least one slash.
    [ "$r" = "." ] && return 1
    case "$r" in */*) ;; *) return 1 ;; esac
    for d in "$dotfiles"/*/; do
      [ -e "${d}${r}" ] && { basename "$d"; return 0; }
    done
  done
  return 1
}

# PID suffix: two runs inside the same second must not overwrite each
# other's backups.
backup_dir="$backup_root/$(date +%Y%m%d-%H%M%S)-$$"
moved=0

# Back up anything under ~ that would collide with the package's files
# (strays lose, but are kept in the timestamped backup — never deleted).
# PROTECT (manifest column 6) lists machine-local paths the host app owns
# and rewrites in place: those are never moved — a backup would hand the
# path to stow and the app would then fight the symlink (that is exactly
# the opencode.jsonc/cli.json production incident).
backup_blocking() {
  local pkg="$1" protect="${2:--}" f rel target
  while IFS= read -r f; do
    rel="${f#./}"
    target="$HOME/$rel"
    if [ "$protect" != "-" ] && [[ " $protect " == *" $rel "* ]]; then
      if { [ -e "$target" ] || [ -L "$target" ]; } && ! resolve_ok "$target"; then
        say "protected ~/$rel left untouched (machine-local)"
        log "protect: ~/$rel left untouched"
      fi
      continue
    fi
    if { [ -e "$target" ] || [ -L "$target" ]; } && ! resolve_ok "$target"; then
      if [ "$DRY_RUN" -eq 1 ]; then
        say "[dry-run] mv ~/$rel -> ~/${backup_dir#$HOME/}/$rel"
      else
        mkdir -p "$backup_dir/$(dirname "$rel")"
        mv "$target" "$backup_dir/$rel"
      fi
      say "backed up ~/$rel (was not stowed; repo copy wins)"
      moved=$((moved + 1))
    elif [ -L "$target" ] && [[ "$(readlink "$target")" == /* ]] && resolve_ok "$target"; then
      # Legacy manual link: absolute text that happens to point into the
      # repo. It resolves fine, but stow only owns links IT created, so a
      # restow fails with "existing target is not owned by stow" (that is
      # exactly the 8-custom-skills + dolphin service production
      # incident). Treat it as a stray: the link carries no unique content
      # (the repo file is the source of truth), so back it up and let
      # stow re-link in its own shape. Self-healing, no manual step.
      if [ "$DRY_RUN" -eq 1 ]; then
        say "[dry-run] mv ~/$rel (legacy absolute link) -> ~/${backup_dir#$HOME/}/$rel"
      else
        mkdir -p "$backup_dir/$(dirname "$rel")"
        mv "$target" "$backup_dir/$rel"
      fi
      say "backed up legacy link ~/$rel (absolute text; stow will re-link)"
      moved=$((moved + 1))
    fi
  done < <(cd "$dotfiles/$pkg" && find . \( -type f -o -type l \) ! -name install.sh -print)
}

# Warn about selected groups the manifest does not know; they are skipped.
warn_unknown() {
  local direction="$1" g
  case "$direction" in
    apply) for g in "${!sel_apply[@]}"; do
             [ -n "${m_dir[$g]:-}" ] || say "warning: unknown apply group '$g' in selection, skipping"
           done ;;
    collect) for g in "${!sel_collect[@]}"; do
               [ -n "${m_dir[$g]:-}" ] || say "warning: unknown collect group '$g' in selection, skipping"
             done ;;
  esac
}

# run_post_cmd GROUP CMD -> run the manifest post-cmd when its binary
# exists; a missing binary or a failure is a warning, never a failed sync.
run_post_cmd() {
  local g="$1" cmd="$2" bin="${2%% *}" t rc
  if ! command -v "$bin" >/dev/null 2>&1; then
    say "warning: post-cmd skipped ($bin not installed): $cmd"
    log "group $g: post-cmd skipped ($bin missing)"
    return 0
  fi
  # hyprctl needs the Hyprland instance signature, which shells outside the
  # session (git hooks, systemd units, agent shells) do not inherit; recover
  # the newest instance from the runtime dir when it is unset.
  if [ "$bin" = hyprctl ] && [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    local hypr_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr" d
    for d in $(ls -t "$hypr_dir" 2>/dev/null); do
      [ -S "$hypr_dir/$d/.socket.sock" ] || continue
      export HYPRLAND_INSTANCE_SIGNATURE="$d"
      break
    done
  fi
  # Best-effort reload niceties must never hang the hook (e.g. swaync-client
  # blocks forever when its daemon is absent). SYNC_POST_TIMEOUT overrides for tests.
  t="${SYNC_POST_TIMEOUT:-10}"
  timeout "$t" bash -c "$cmd"; rc=$?
  if [ "$rc" -eq 124 ]; then
    say "warning: post-cmd timed out after ${t}s (daemon absent?), skipped: $cmd"
    log "group $g: post-cmd timed out (rc 124)"
  elif [ "$rc" -eq 0 ]; then
    say "post-cmd ok: $cmd"
    log "group $g: post-cmd ok"
  else
    say "warning: post-cmd failed: $cmd"
    log "group $g: post-cmd failed (rc $rc)"
  fi
  return 0
}

# escape_regex STR -> STR with every regex metacharacter backslashed, so
# manifest paths can be embedded in stow --ignore patterns verbatim.
escape_regex() {
  local s="$1" out="" i ch
  for ((i = 0; i < ${#s}; i++)); do
    ch="${s:i:1}"
    case "$ch" in
      [.\\^$\[\]\(\)\|\?\*\+\{\}]) out+="\\$ch" ;;
      *) out+="$ch" ;;
    esac
  done
  printf '%s' "$out"
}

# build_protect_args PROTECT -> fills protect_args / protect_show from a
# group's protect list ("-" = none). Each entry becomes one
# --ignore=^<path> regexp; stow itself wraps every --ignore as
# qr{($regex)\z} and applies it while walking BOTH the stow and unstow
# phases of a restow (Stow.pm stow_contents ~435 / unstow_contents ~805),
# so a protected machine-local file is never moved, linked or a conflict.
# (--defer is NOT used: Stow.pm consults it only when the live target is
# already a symlink owned by stow, ~556; a real machine-local file would
# still hit the "cannot stow over existing target" conflict at ~642.)
build_protect_args() {
  protect_args=() protect_show=""
  [ "${1:--}" = "-" ] && return 0
  local e esc
  # unquoted on purpose: the protect column is a space-separated list
  for e in $1; do
    esc="$(escape_regex "$e")"
    protect_args+=(--ignore="^$esc")
    protect_show="$protect_show --ignore=^$esc"
  done
}

# copy_real_tree SRC DEST -> recursively copy ONLY real files/dirs from
# SRC into DEST, skipping every symlink at ANY depth (stow links must
# never be collected into the repo: committing nested pointer links is
# exactly what corrupted the repo once). shutil.copy2 preserves mtime
# and permissions. Returns non-zero when python3 is missing or the walk
# fails (the caller counts that as a failed entry).
copy_real_tree() {
  command -v python3 >/dev/null 2>&1 || return 1
  python3 - "$1" "$2" <<'PY'
import os, shutil, sys
src, dest = sys.argv[1], sys.argv[2]
for root, dirs, files in os.walk(src):  # top-down; symlinks are not followed
    rel = os.path.relpath(root, src)
    out = dest if rel == "." else os.path.join(dest, rel)
    for d in dirs:
        if os.path.islink(os.path.join(root, d)):
            continue  # stow link: never claim it
        os.makedirs(os.path.join(out, d), exist_ok=True)
    for f in files:
        p = os.path.join(root, f)
        if os.path.islink(p):
            continue  # stow link: never claim it
        shutil.copy2(p, os.path.join(out, f))
PY
}

# ── --list: group<TAB>direction<TAB>label<TAB>selected(1|0) ─────────────
list_rows() {
  local g selected
  for g in "${m_groups[@]}"; do
    case "${m_dir[$g]}" in
      apply)   [ -n "${sel_apply[$g]:-}" ] && selected=1 || selected=0 ;;
      collect) [ -n "${sel_collect[$g]:-}" ] && selected=1 || selected=0 ;;
      *) selected=0 ;;
    esac
    printf '%s\t%s\t%s\t%s\n' "$g" "${m_dir[$g]}" "${m_label[$g]}" "$selected"
  done
}

# ── apply: repo -> $HOME ────────────────────────────────────────────────
do_apply() {
  local -a todo=()
  local g pkg post protect pull_out out stowed=0 failed=0
  for g in "${m_groups[@]}"; do
    [ "${m_dir[$g]}" = apply ] || continue
    [ -n "${sel_apply[$g]:-}" ] && todo+=("$g")
  done
  warn_unknown apply
  if [ ${#todo[@]} -eq 0 ]; then
    say "no apply groups selected (~/.local/state/quickshell/sync-selection.json) — nothing to do"
    log "apply: no selection, no-op"
    return 0
  fi

  # Bring the repo up to date first; a failed pull (offline, diverged)
  # warns but continues with the local state.
  if [ "$DRY_RUN" -eq 1 ]; then
    [ "$NO_PULL" -eq 0 ] && say "[dry-run] git -C \"$dotfiles\" pull --ff-only"
  elif [ "$NO_PULL" -eq 0 ]; then
    if pull_out="$(git -C "$dotfiles" pull --ff-only 2>&1)"; then
      say "pull: ok (ff-only)"
    else
      say "warning: git pull failed (offline? diverged?); continuing with the local repo"
      [ -n "$pull_out" ] && say "$pull_out"
    fi
  fi

  for g in "${todo[@]}"; do
    pkg="${m_target[$g]}"
    if [ ! -d "$dotfiles/$pkg" ]; then
      say "error: no package '$pkg' in $dotfiles (group $g)"
      failed=$((failed + 1))
      log "group $g: no package $pkg"
      continue
    fi
    protect="${m_protect[$g]:-}"
    backup_blocking "$pkg" "$protect"
    # Protected machine-local paths become --ignore regexps pinned to
    # the exact package-relative path (verified against stow 2.4.1:
    # every --ignore is wrapped qr{($regex)\z} and applied in BOTH the
    # stow and unstow phases of a restow, so the live file is never
    # moved, linked or a conflict).
    build_protect_args "$protect"
    # --restow prunes links to files the repo no longer carries. The
    # package argument must follow -R: stow applies -S/-D/-R to the
    # packages after the flag, so `--restow ... -S pkg` would silently
    # degrade to a plain stow.
    if [ "$DRY_RUN" -eq 1 ]; then
      say "[dry-run] stow --restow $pkg$protect_show"
      stowed=$((stowed + 1))
      log "group $g: [dry-run] stow planned"
    elif out="$(stow --restow --ignore='install\.sh' "${protect_args[@]}" --dir "$dotfiles" --target "$HOME" "$pkg" 2>&1)"; then
      say "stowed $pkg (restow)"
      stowed=$((stowed + 1))
      log "group $g: stowed"
    else
      say "error: stow $pkg failed"
      [ -n "$out" ] && say "$out"
      say "hint: run \`stow -n -v --ignore='install\\.sh' --dir \"$dotfiles\" --target \"$HOME\" $pkg\` to list the conflicting paths; apply already backs up real strays and legacy absolute links"
      failed=$((failed + 1))
      log "group $g: stow failed"
      continue
    fi
    post="${m_post[$g]}"
    if [ -n "$post" ] && [ "$post" != "-" ]; then
      if [ "$DRY_RUN" -eq 1 ]; then
        say "[dry-run] post-cmd: $post"
        log "group $g: [dry-run] post-cmd planned"
      else
        run_post_cmd "$g" "$post"
      fi
    fi
  done

  [ "$moved" -gt 0 ] && say "moved $moved file(s) to ~/${backup_dir#$HOME/}"
  say "$stowed package(s) stowed, $failed error(s)"

  if [ "$DRY_RUN" -eq 1 ]; then
    say "[dry-run] nothing applied; run without --dry-run to fix"
    return 0
  fi

  # Same closing contract as stow-configs.sh: exit 0 only when every
  # manifest row passes the checker. A checker that cannot run (missing,
  # not executable, or crashing) must not masquerade as "all healthy".
  local remaining
  if ! remaining="$("$checker" --list 2>/dev/null)"; then
    say "warning: check-configs.sh unavailable or failed; cannot verify manifest health"
    log "checker unavailable; health gate skipped"
    [ "$failed" -eq 0 ] && return 0
    return 1
  fi
  if [ -z "$remaining" ] && [ "$failed" -eq 0 ]; then
    say "all manifest configs healthy"
    return 0
  fi
  [ -n "$remaining" ] && say "still failing:" && say "$remaining"
  return 1
}

# ── collect: $HOME -> repo ───────────────────────────────────────────────
do_collect() {
  local -a todo=() staged=() done_groups=()
  local g rel src pkg dest entry name merged copied=0 failed=0
  for g in "${m_groups[@]}"; do
    [ "${m_dir[$g]}" = collect ] || continue
    [ -n "${sel_collect[$g]:-}" ] && todo+=("$g")
  done
  warn_unknown collect
  if [ ${#todo[@]} -eq 0 ]; then
    say "no collect groups selected (~/.local/state/quickshell/sync-selection.json) — nothing to do"
    log "collect: no selection, no-op"
    return 0
  fi

  for g in "${todo[@]}"; do
    rel="${m_target[$g]}"
    src="$HOME/$rel"
    if [ ! -e "$src" ] && [ ! -L "$src" ]; then
      say "warning: ~/$rel does not exist, skipping $g"
      log "group $g: live path missing, skipped"
      continue
    fi
    if [ -L "$src" ]; then
      # Any symlink (a stow link, also a broken one): there is no
      # machine-local content behind it, and copying it back would
      # commit a dangling link over the repo's own file. Skip, not fail.
      say "live path ~/$rel is a stow symlink — nothing machine-local to collect, skipping"
      log "group $g: live path is a symlink, skipped"
      continue
    fi
    if ! pkg="$(pkg_anchor "$rel")"; then
      say "error: no package in $dotfiles owns $rel"
      failed=$((failed + 1))
      log "group $g: no package owns $rel"
      continue
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
      say "[dry-run] collect $g: ~/$rel -> $pkg/$rel"
      log "group $g: [dry-run] collect planned"
      continue
    fi
    dest="$dotfiles/$pkg/$rel"
    if [ -d "$src" ]; then
      # Directory targets MERGE into the repo copy — never wipe it.
      # Top-level symlinks are skipped silently: they are stow links
      # pointing back at this very package. Real dirs are copied with
      # copy_real_tree, which also skips symlinks at ANY depth (nested
      # stow links are exactly what corrupted the repo once); real files
      # overwrite. Deletions do not propagate here — prune them via
      # `git rm`.
      merged=0
      mkdir -p "$dest"
      for entry in "$src"/* "$src"/.*; do
        name="${entry##*/}"
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        case "$name" in .|..) continue ;; esac
        [ -L "$entry" ] && continue
        if [ -d "$entry" ]; then
          mkdir -p "$dest/$name"
          copy_real_tree "$entry" "$dest/$name" || { failed=$((failed + 1)); continue; }
        else
          cp -a -- "$entry" "$dest/$name" || { failed=$((failed + 1)); continue; }
        fi
        merged=$((merged + 1))
      done
      if [ "$merged" -gt 0 ]; then
        say "collected ~/$rel -> $pkg/$rel (merged $merged entries, symlinks skipped)"
        copied=$((copied + 1))
        staged+=("$pkg/$rel")
        done_groups+=("$g")
        log "group $g: collected ~/$rel -> $pkg/$rel (merge, $merged entries)"
      else
        say "nothing to collect for ~/$rel (empty or only stow symlinks)"
        log "group $g: dir collect empty or symlink-only, skipped"
      fi
    else
      rm -f "$dest"
      mkdir -p "$(dirname "$dest")"
      if cp -a -- "$src" "$dest"; then
        say "collected ~/$rel -> $pkg/$rel"
        copied=$((copied + 1))
        staged+=("$pkg/$rel")
        done_groups+=("$g")
        log "group $g: collected ~/$rel -> $pkg/$rel"
      else
        say "error: copying ~/$rel into $pkg failed"
        failed=$((failed + 1))
        log "group $g: copy failed"
      fi
    fi
  done

  if [ "$DRY_RUN" -eq 1 ]; then
    say "[dry-run] nothing collected; run without --dry-run to collect"
    return 0
  fi
  if [ "$copied" -eq 0 ]; then
    say "nothing collected"
    [ "$failed" -eq 0 ] || return 1
    return 0
  fi

  # One commit for everything collected. Pathspec-scoped so user work
  # already in the index is never swept in. NEVER pushes. The message
  # names the groups that actually staged — skipped groups (missing
  # path, symlink, no owner) must not claim credit.
  git -C "$dotfiles" add -A -- "${staged[@]}" >/dev/null 2>&1 || true
  if git -C "$dotfiles" diff --cached --quiet -- "${staged[@]}" >/dev/null 2>&1; then
    say "collected $copied path(s), no changes to commit"
    return 0
  fi
  if git -C "$dotfiles" commit -m "sync: collect ${done_groups[*]}" -- "${staged[@]}" >/dev/null 2>&1; then
    say "committed: sync: collect ${done_groups[*]} (not pushed)"
    log "commit: sync: collect ${done_groups[*]}"
  else
    say "error: commit failed (git identity configured?)"
    log "commit failed"
    return 1
  fi
  [ "$failed" -eq 0 ] || return 1
  return 0
}

# ── main ─────────────────────────────────────────────────────────────────
rc=0
case "$MODE" in
  --list) list_rows ;;
  apply) do_apply; rc=$? ;;
  collect) do_collect; rc=$? ;;
esac
log "exit $rc"
exit "$rc"
