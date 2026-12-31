#!/bin/bash
# Tests for scripts/sync-configs.sh (the settings panel's sync engine) and
# its post-merge git hook.  Everything runs against a throwaway HOME, a
# fake DOTFILES_DIR holding stand-in packages for real manifest rows, and
# selection files written on the fly — no real config, git repo or
# selection is ever touched.  The safe surface is exercised (--list,
# --dry-run, missing-selection no-ops, --quiet, bash -n) plus real
# collect + one protected apply against a throwaway git repo (dir
# merge, symlink skip, protect list); only an unprotected real apply
# is left to the panel.   Usage:
# tests/sync-configs.sh   (or: tests/run.sh)

here="$(cd "$(dirname "$0")" && pwd)"
scripts="$here/../scripts"
engine="$scripts/sync-configs.sh"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export HOME="$work/home"
export DOTFILES_DIR="$work/dotfiles"
selection="$HOME/.local/state/quickshell/sync-selection.json"

mkdir -p "$HOME/.cache"

# Fake dotfiles: stand-ins for the real manifest rows under test —
# swaync (apply row, post-cmd restarts swaync when it is running) and the
# opencode package
# that owns the collect targets.
mkdir -p "$DOTFILES_DIR/swaync/.config/swaync" "$DOTFILES_DIR/opencode/.config/opencode/skills"
printf 'repo config\n' > "$DOTFILES_DIR/swaync/.config/swaync/config.json"
printf '{}\n' > "$DOTFILES_DIR/opencode/.config/opencode/cli.json"
printf 'repo skill\n' > "$DOTFILES_DIR/opencode/.config/opencode/skills/keep.md"
printf 'repo agents\n' > "$DOTFILES_DIR/opencode/.config/opencode/AGENTS.md"

# Live state: a stray swaync copy (must lose to the repo, but only for
# real — never in dry-run) and a live cli.json + skills dir to collect.
mkdir -p "$HOME/.config/swaync" "$HOME/.config/opencode/skills"
printf 'local config\n' > "$HOME/.config/swaync/config.json"
printf '{"live":true}\n' > "$HOME/.config/opencode/cli.json"
printf 'live skill\n' > "$HOME/.config/opencode/skills/live.md"

write_selection() {
  mkdir -p "$(dirname "$selection")"
  printf '%s' "$1" > "$selection"
}

passed=0; failed=0
ok() { passed=$((passed + 1)); echo "  ok   $1"; }
bad() { failed=$((failed + 1)); echo "  FAIL $1"; }
check() { local name="$1"; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }

# every line: group<TAB>direction<TAB>label<TAB>selected, nothing more
tsv_ok() {
  local g d l s x
  [ -n "$1" ] || return 1
  while IFS=$'\t' read -r g d l s x; do
    [ -n "$g" ] && [ -n "$l" ] || return 1
    [ -z "$x" ] || return 1
    case "$d" in apply|collect) ;; *) return 1 ;; esac
    case "$s" in 0|1) ;; *) return 1 ;; esac
  done <<< "$1"
}

echo "sync-configs.sh"

# ── shape: executable, parses, refuses bad input ──
check "engine is executable" test -x "$engine"
check "engine passes bash -n" bash -n "$engine"
check "post-merge hook passes bash -n" bash -n "$scripts/git-hooks/post-merge"
check "hook calls the engine without pulling" grep -q 'sync-configs.sh" apply --no-pull --quiet' "$scripts/git-hooks/post-merge"
bash "$engine" frobnicate >/dev/null 2>&1; check "unknown mode exits 2" test "$?" = 2
check "bad mode is logged for debugging" grep -q "bad mode: frobnicate" "$HOME/.cache/quickshell-sync.log"
bash "$engine" apply --bogus >/dev/null 2>&1; check "unknown flag exits 2" test "$?" = 2
check "bad flag is logged for debugging" grep -q "bad flag: --bogus" "$HOME/.cache/quickshell-sync.log"

# ── --list: header-consistent TSV, selected straight from the file ──
rows="$(bash "$engine" --list 2>/dev/null)"
check "--list is 4-column TSV (group/direction/label/selected)" tsv_ok "$rows"
check "--list covers every manifest row" bash -c '[ "$(grep -c . <<< "$1")" -ge 24 ]' _ "$rows"
check "no selection file means all rows unselected" grep -qP '^swaync\tapply\t.*\t0$' <<< "$rows"
check "collect rows are listed too" grep -qP '^opencode-cli\tcollect\t.*\t0$' <<< "$rows"
write_selection '{"apply":{"swaync":true,"no-such-group":true},"collect":{"opencode-cli":true}}'
rows="$(bash "$engine" --list 2>/dev/null)"
check "selected apply row is marked 1" grep -qP '^swaync\tapply\t.*\t1$' <<< "$rows"
check "selected collect row is marked 1" grep -qP '^opencode-cli\tcollect\t.*\t1$' <<< "$rows"
check "unselected rows stay 0" grep -qP '^hypr\tapply\t.*\t0$' <<< "$rows"
check "--list has no banner or note lines" bash -c 'case "$1" in fish*) exit 0 ;; *) exit 1 ;; esac' _ "$rows"

# ── apply --dry-run: fake group warns, real group plans, nothing changes ──
out="$(bash "$engine" apply --dry-run --no-pull 2>/dev/null)"
check "dry-run warns about the unknown group" grep -q "unknown apply group 'no-such-group'" <<< "$out"
check "dry-run announces backing up the stray config" grep -q "backed up ~/.config/swaync/config.json" <<< "$out"
check "dry-run announces the stow plan" grep -q "\[dry-run\] stow --restow swaync" <<< "$out"
check "dry-run announces the post-cmd" grep -qF "[dry-run] post-cmd: pgrep -x swaync >/dev/null 2>&1 && swaync-client -R || true" <<< "$out"
check "dry-run reports the summary" grep -q "1 package(s) stowed, 0 error(s)" <<< "$out"
check "dry-run leaves the stray file in place" test -f "$HOME/.config/swaync/config.json" -a ! -L "$HOME/.config/swaync/config.json"
check "dry-run creates no backup dir" test ! -e "$HOME/.cache/dotfiles-stow-backup"
check "dry-run stows nothing" test -d "$HOME/.config/swaync" -a ! -L "$HOME/.config/swaync"
out="$(bash "$engine" apply --dry-run 2>/dev/null)"
check "dry-run announces the pull it would do" grep -q "\[dry-run\] git -C .* pull --ff-only" <<< "$out"

# ── collect --dry-run: prints the plan, changes nothing ──
write_selection '{"collect":{"opencode-cli":true,"opencode-skills":true}}'
out="$(bash "$engine" collect --dry-run 2>/dev/null)"
check "collect dry-run plans the cli.json copy" grep -q "\[dry-run\] collect opencode-cli: ~/.config/opencode/cli.json -> opencode/.config/opencode/cli.json" <<< "$out"
check "collect dry-run plans the skills copy" grep -q "\[dry-run\] collect opencode-skills: ~/.config/opencode/skills -> opencode/.config/opencode/skills" <<< "$out"
check "collect dry-run reports nothing collected" grep -q "\[dry-run\] nothing collected" <<< "$out"
check "collect dry-run reports no errors" bash -c '! grep -q "^error:" <<< "$1"' _ "$out"
check "collect dry-run leaves the repo copy alone" bash -c 'grep -qx "{}" "$1/opencode/.config/opencode/cli.json"' _ "$DOTFILES_DIR"
check "collect dry-run leaves the repo skills alone" bash -c 'grep -qx "repo skill" "$1/opencode/.config/opencode/skills/keep.md"' _ "$DOTFILES_DIR"
check "collect dry-run leaves the live files alone" bash -c 'grep -qx "live skill" "$1/.config/opencode/skills/live.md"' _ "$HOME"

# ── collect (real run): dir merge + symlink skip, sandbox git repo ──
git init -q "$DOTFILES_DIR"
git -C "$DOTFILES_DIR" config user.email test@local
git -C "$DOTFILES_DIR" config user.name test
git -C "$DOTFILES_DIR" config commit.gpgsign false
git -C "$DOTFILES_DIR" add -A
git -C "$DOTFILES_DIR" commit -qm "sandbox: initial state"

# live dir with only a stow-style symlink: sane no-op, repo side intact
rm -f "$HOME/.config/opencode/skills/live.md"
ln -sfn "$DOTFILES_DIR/opencode/.config/opencode/skills/keep.md" "$HOME/.config/opencode/skills/keep.md"
write_selection '{"collect":{"opencode-skills":true}}'
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "symlink-only dir collect exits 0" test "$rc" = 0
check "symlink-only dir reports nothing to collect" grep -q "nothing to collect for ~/.config/opencode/skills" <<< "$out"
check "symlink-only dir still reports nothing collected" grep -q "nothing collected" <<< "$out"
check "symlink-only dir leaves the repo copy alone" bash -c 'grep -qx "repo skill" "$1/opencode/.config/opencode/skills/keep.md"' _ "$DOTFILES_DIR"

# mixed live dir: one real file, one real subdir, one stow symlink
mkdir -p "$HOME/.config/opencode/skills/custom-skill"
printf 'live skill\n' > "$HOME/.config/opencode/skills/live.md"
printf 'SKILL body\n' > "$HOME/.config/opencode/skills/custom-skill/SKILL.md"
printf 'repo readme\n' > "$DOTFILES_DIR/opencode/.config/opencode/skills/README.md"
write_selection '{"collect":{"opencode-cli":true,"opencode-skills":true}}'
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "real collect exits 0" test "$rc" = 0
check "real collect commits once, never pushes" grep -q "committed: sync: collect opencode-cli opencode-skills (not pushed)" <<< "$out"
check "dir collect announces the merge" grep -q "collected ~/.config/opencode/skills -> opencode/.config/opencode/skills (merged 2 entries, symlinks skipped)" <<< "$out"
check "file target still overwrites" bash -c 'grep -qx "{\"live\":true}" "$1/opencode/.config/opencode/cli.json"' _ "$DOTFILES_DIR"
check "real file merged into the repo" bash -c 'grep -qx "live skill" "$1/opencode/.config/opencode/skills/live.md"' _ "$DOTFILES_DIR"
check "real subdir recursively merged" bash -c 'grep -qx "SKILL body" "$1/opencode/.config/opencode/skills/custom-skill/SKILL.md"' _ "$DOTFILES_DIR"
check "symlink is not collected back" bash -c '[ -z "$(find "$1/opencode/.config/opencode/skills" -maxdepth 1 -type l -print -quit)" ]' _ "$DOTFILES_DIR"
check "stow link target stays a real repo file" bash -c '[ ! -L "$1/opencode/.config/opencode/skills/keep.md" ] && grep -qx "repo skill" "$1/opencode/.config/opencode/skills/keep.md"' _ "$DOTFILES_DIR"
check "repo-only file survives the collect" bash -c 'grep -qx "repo readme" "$1/opencode/.config/opencode/skills/README.md"' _ "$DOTFILES_DIR"

# ── collect: nested symlinks are never copied, real files around them are ──
mkdir -p "$HOME/.config/opencode/skills/custom-skill/deep"
printf 'nested real\n' > "$HOME/.config/opencode/skills/custom-skill/real.md"
printf 'deep file\n' > "$HOME/.config/opencode/skills/custom-skill/deep/d.md"
ln -sfn "$DOTFILES_DIR/opencode/.config/opencode/skills/keep.md" "$HOME/.config/opencode/skills/custom-skill/nested-link"
ln -sfn "$DOTFILES_DIR/opencode/.config/opencode/skills/keep.md" "$HOME/.config/opencode/skills/custom-skill/deep/deep-link"
write_selection '{"collect":{"opencode-skills":true}}'
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "nested-symlink collect exits 0" test "$rc" = 0
check "nested-symlink collect announces the merge" grep -q "collected ~/.config/opencode/skills -> opencode/.config/opencode/skills (merged 2 entries, symlinks skipped)" <<< "$out"
check "nested real file is collected" bash -c 'grep -qx "nested real" "$1/opencode/.config/opencode/skills/custom-skill/real.md"' _ "$DOTFILES_DIR"
check "file two levels deep is collected" bash -c 'grep -qx "deep file" "$1/opencode/.config/opencode/skills/custom-skill/deep/d.md"' _ "$DOTFILES_DIR"
check "no symlink survives at any depth in the repo copy" bash -c '[ -z "$(find "$1/opencode/.config/opencode/skills" -type l -print -quit)" ]' _ "$DOTFILES_DIR"

# ── collect: a dir target that IS a symlink is skipped ──
rm -rf "$HOME/.config/opencode/skills"
ln -s "$DOTFILES_DIR/opencode/.config/opencode/skills" "$HOME/.config/opencode/skills"
write_selection '{"collect":{"opencode-skills":true}}'
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "dir-target symlink collect exits 0" test "$rc" = 0
check "dir-target symlink is skipped with the note" grep -q "live path ~/.config/opencode/skills is a stow symlink — nothing machine-local to collect" <<< "$out"
check "dir-target symlink collects nothing" grep -q "nothing collected" <<< "$out"
check "dir-target symlink leaves the repo side alone" bash -c 'grep -qx "repo skill" "$1/opencode/.config/opencode/skills/keep.md"' _ "$DOTFILES_DIR"

# ── apply: protected machine-local files are never claimed ──
# drop the skills link so stow folds the dir cleanly — the point here
# is cli.json/AGENTS.md, not fold noise
rm -f "$HOME/.config/opencode/skills"
write_selection '{"apply":{"opencode":true}}'
out="$(bash "$engine" apply --dry-run --no-pull 2>/dev/null)"
check "dry-run shows the protect --ignore flags" grep -qF -- "[dry-run] stow --restow opencode --ignore=^\.config/opencode/opencode\.jsonc --ignore=^\.config/opencode/cli\.json" <<< "$out"
check "dry-run announces the protected live file" grep -q "protected ~/.config/opencode/cli.json left untouched (machine-local)" <<< "$out"
out="$(bash "$engine" apply --no-pull 2>/dev/null)"
check "protected apply reports no error" bash -c '! grep -q "^error:" <<< "$1"' _ "$out"
check "protected apply announces the untouched file" grep -q "protected ~/.config/opencode/cli.json left untouched (machine-local)" <<< "$out"
check "protected live file stays REAL with its content" bash -c '[ ! -L "$1/.config/opencode/cli.json" ] && grep -qx "{\"live\":true}" "$1/.config/opencode/cli.json"' _ "$HOME"
check "unprotected package file is stowed as a symlink" bash -c '[ -L "$1/.config/opencode/AGENTS.md" ] && case "$(readlink -f "$1/.config/opencode/AGENTS.md")" in "$2"/*) exit 0 ;; *) exit 1 ;; esac' _ "$HOME" "$DOTFILES_DIR"
check "protected apply moves nothing to backup" test ! -e "$HOME/.cache/dotfiles-stow-backup"
check "package dir is folded into one stow symlink" bash -c '[ -L "$1/.config/opencode/skills" ] && case "$(readlink -f "$1/.config/opencode/skills")" in "$2"/*) exit 0 ;; *) exit 1 ;; esac' _ "$HOME" "$DOTFILES_DIR"

# ── collect: a file target that IS a symlink is skipped ──
ln -sfn "$DOTFILES_DIR/opencode/.config/opencode/cli.json" "$HOME/.config/opencode/cli.json"
write_selection '{"collect":{"opencode-cli":true}}'
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "file-target symlink collect exits 0" test "$rc" = 0
check "file-target symlink is skipped with the note" grep -q "live path ~/.config/opencode/cli.json is a stow symlink — nothing machine-local to collect" <<< "$out"
check "file-target symlink collects nothing" grep -q "nothing collected" <<< "$out"
check "file-target symlink leaves the repo side alone" bash -c 'grep -qx "{\"live\":true}" "$1/opencode/.config/opencode/cli.json" && [ ! -L "$1/opencode/.config/opencode/cli.json" ]' _ "$DOTFILES_DIR"

# ── collect: commit message names only groups that actually staged ──
# opencode-cli stages (real file, new content); opencode-skills is skipped
# (skills is still a symlink), so it must not appear in the message.
rm -f "$HOME/.config/opencode/cli.json"
printf '{"live":2}\n' > "$HOME/.config/opencode/cli.json"
write_selection '{"collect":{"opencode-cli":true,"opencode-skills":true}}'
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "partially-staged collect exits 0" test "$rc" = 0
check "commit message names only the staged group" bash -c 'grep -q "committed: sync: collect opencode-cli (not pushed)" <<< "$1" && ! grep -q "collect opencode-cli opencode-skills" <<< "$1"' _ "$out"

# ── missing/empty selection: safe no-op, exit 0 ──
rm -f "$selection"
out="$(bash "$engine" apply --no-pull 2>/dev/null)"; rc=$?
check "apply without a selection file exits 0" test "$rc" = 0
check "apply without a selection prints the note" grep -q "no apply groups selected" <<< "$out"
check "apply no-op leaves the stray file alone" test -f "$HOME/.config/swaync/config.json" -a ! -L "$HOME/.config/swaync/config.json"
check "apply no-op is logged" grep -q "apply: no selection, no-op" "$HOME/.cache/quickshell-sync.log"
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "collect without a selection file exits 0" test "$rc" = 0
check "collect without a selection prints the note" grep -q "no collect groups selected" <<< "$out"
check "collect no-op is logged" grep -q "collect: no selection, no-op" "$HOME/.cache/quickshell-sync.log"
write_selection '{"apply":{},"collect":{}}'
out="$(bash "$engine" apply --no-pull 2>/dev/null)"
check "empty selection is a no-op" grep -q "no apply groups selected" <<< "$out"
write_selection '{"apply":{"swaync":false}}'
out="$(bash "$engine" apply --no-pull 2>/dev/null)"
check "false in the selection means unselected" grep -q "no apply groups selected" <<< "$out"
write_selection '{"collect":{"bogus-group":true}}'
out="$(bash "$engine" collect 2>/dev/null)"; rc=$?
check "collect with only an unknown group warns and no-ops" bash -c '[ "$1" = 0 ] && grep -q "unknown collect group .bogus-group." <<< "$2"' _ "$rc" "$out"

# ── --quiet: silent on stdout, still logged (hook traceability) ──
rm -f "$HOME/.cache/quickshell-sync.log"
write_selection '{"apply":{"swaync":true}}'
out="$(bash "$engine" apply --dry-run --no-pull --quiet 2>/dev/null)"
check "--quiet prints nothing" test -z "$out"
check "--quiet still logs the run" grep -q "run: sync-configs.sh apply --dry-run --no-pull --quiet" "$HOME/.cache/quickshell-sync.log"

# ── apply: legacy absolute links are backed up and stow re-links them ──
# Last on purpose: the real apply turns the swaync stray into a stow link,
# which earlier sections (no-op "leaves the stray file alone") assert about.
rm -f "$HOME/.config/swaync/config.json"
ln -s "$DOTFILES_DIR/swaync/.config/swaync/config.json" "$HOME/.config/swaync/config.json"
write_selection '{"apply":{"swaync":true}}'
out="$(SYNC_POST_TIMEOUT=1 bash "$engine" apply --dry-run --no-pull 2>/dev/null)"
check "dry-run announces the legacy link backup" grep -q "backed up legacy link ~/.config/swaync/config.json (absolute text; stow will re-link)" <<< "$out"
out="$(SYNC_POST_TIMEOUT=1 bash "$engine" apply --no-pull 2>/dev/null)"
check "real apply re-links a legacy absolute link" bash -c '[ -L "$1/.config/swaync/config.json" ] && [ "$(readlink "$1/.config/swaync/config.json")" != "$2/swaync/.config/swaync/config.json" ] && case "$(readlink -f "$1/.config/swaync/config.json")" in "$2"/*) exit 0 ;; *) exit 1 ;; esac' _ "$HOME" "$DOTFILES_DIR"
check "legacy link is kept in the timestamped backup" test -L "$(find "$HOME/.cache/dotfiles-stow-backup" -path '*/swaync/config.json' -print -quit)"

# ── apply: hyprctl post-cmd recovers the instance signature when unset ──
mkdir -p "$DOTFILES_DIR/hypr/.config/hypr" "$work/bin" \
  "$work/run/hypr/old_sig" "$work/run/hypr/newer_stale" "$work/run/hypr/abc_123"
printf 'test\n' > "$DOTFILES_DIR/hypr/.config/hypr/test.conf"
touch -d '2 hours ago' "$work/run/hypr/old_sig"
python3 - "$work/run/hypr/old_sig/.socket.sock" "$work/run/hypr/abc_123/.socket.sock" <<'PY'
import socket, sys
for p in sys.argv[1:]:
    s = socket.socket(socket.AF_UNIX)
    s.bind(p)
PY
touch -d '2 hours ago' "$work/run/hypr/old_sig/.socket.sock"
touch -d '1 hour ago' "$work/run/hypr/abc_123/.socket.sock"
# newer dir has no command socket (crashed instance) and must be skipped
touch -d '10 minutes ago' "$work/run/hypr/newer_stale"
printf '#!/bin/bash\nprintf "%%s\\n" "${HYPRLAND_INSTANCE_SIGNATURE:-}" > "$HYPR_SIG_OUT"\n' > "$work/bin/hyprctl"
chmod +x "$work/bin/hyprctl"
write_selection '{"apply":{"hypr":true}}'
out="$(env -u HYPRLAND_INSTANCE_SIGNATURE PATH="$work/bin:$PATH" XDG_RUNTIME_DIR="$work/run" \
  HYPR_SIG_OUT="$work/hypr-sig" bash "$engine" apply --no-pull 2>/dev/null)"
check "hypr package is restowed with unset signature" grep -q "stowed hypr (restow)" <<< "$out"
check "hypr post-cmd runs with the newest live instance signature" \
  bash -c '[ "$(cat "$1/hypr-sig")" = "abc_123" ]' _ "$work"
check "hypr post-cmd reports ok" grep -q "post-cmd ok: hyprctl reload" <<< "$out"
out="$(HYPRLAND_INSTANCE_SIGNATURE=preset_sig PATH="$work/bin:$PATH" XDG_RUNTIME_DIR="$work/run" \
  HYPR_SIG_OUT="$work/hypr-sig" bash "$engine" apply --no-pull 2>/dev/null)"
check "hypr post-cmd keeps an inherited signature" \
  bash -c '[ "$(cat "$1/hypr-sig")" = "preset_sig" ]' _ "$work"

echo
if [ "$failed" -eq 0 ]; then echo "all $passed checks passed"; exit 0; fi
echo "$failed of $((passed + failed)) checks failed"; exit 1
