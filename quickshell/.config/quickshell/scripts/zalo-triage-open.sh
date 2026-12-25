#!/usr/bin/env bash
# Open Zalo Triage in Zen, reusing the existing tab directly (no address-bar typing).
#
# 1. If a Zen window currently shows the Zalo Triage tab, just focus it.
# 2. Otherwise inspect the active Zen profile's newest readable sessionstore for
#    a background tab at zalo-triage.test, then cycle tabs with Hyprland's
#    send_shortcut (Ctrl+Page_Down / Ctrl+Page_Up) until the Zalo Triage title
#    appears, and focus Zen. No synthetic typing, no URL-bar search.
# 3. If the snapshot is stale, scan the real tab cycle with wrap detection before
#    falling back to xdg-open. Restore the original tab on failures.
set -u

URL="https://zalo-triage.test/"
STALE_EXTRA_STEPS=8
DEADLINE_SECONDS=8
RESTORE_SECONDS=5
MAX_NOPLAN_SCAN_STEPS=200

notify_problem() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send -a 'Zalo Triage' -u low "$1" >/dev/null 2>&1 || true
}

open_new_tab() {
    exec xdg-open "$URL" >/dev/null 2>&1
}

focus_window() {
    local out rc
    out=$(hyprctl dispatch "hl.dsp.focus({ window = \"address:$1\" })" 2>&1)
    rc=$?
    (( rc == 0 )) || return 1
    case "$out" in
        *[Ee]rror*|*"not found"*|*warning*) return 1 ;;
    esac
    return 0
}

norm_title() {
    local t="${1:-}"
    t="${t% — Zen Browser}"
    t="${t% - Zen Browser}"
    if [[ "$t" =~ ^\([0-9+]+\)[[:space:]]+(.*)$ ]]; then
        t="${BASH_REMATCH[1]}"
    fi
    printf '%s' "$t"
}

is_zalo_title() {
    [[ "$(norm_title "${1:-}")" == "Zalo Triage"* ]]
}

command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 \
    && command -v python3 >/dev/null 2>&1 || open_new_tab

runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
if command -v flock >/dev/null 2>&1; then
    exec 9>"$runtime_dir/zalo-triage-open.lock" || open_new_tab
    flock -n 9 || exit 0
fi

clients=$(hyprctl clients -j 2>/dev/null) || open_new_tab

zen_windows='
    [ .[] | select((.class // "") | test("^zen($|-)"))
           | select((.title // "") != "Picture-in-Picture") ]
'

# Zalo Triage already active in some Zen window: just bring it forward.
zalo_addr=$(jq -r '
    def norm_title:
        (. // "")
        | sub(" [—–-] Zen Browser$"; "")
        | sub("^\\([0-9+]+\\)\\s+"; "");
    [ .[] | select((.class // "") | test("^zen($|-)"))
           | select((.title // "") != "Picture-in-Picture") ]
    | map(select((.title | norm_title) | startswith("Zalo Triage")))
    | sort_by(.focusHistoryID) | .[0].address // empty
' <<<"$clients")
if [[ -n "$zalo_addr" ]]; then
    if focus_window "$zalo_addr"; then exit 0; fi
    open_new_tab
fi

main_json=$(jq -c "${zen_windows} | sort_by(.focusHistoryID) | .[0] // empty" <<<"$clients")
main_addr=$(jq -r '.address // empty' <<<"$main_json")
main_title=$(jq -r '.title // ""' <<<"$main_json")
[[ -n "$main_addr" ]] || open_new_tab

# Only the profile holding Zen's lock symlink is active.
profile_dirs=()
shopt -s nullglob
for base in "$HOME/.zen" "$HOME/.config/zen"; do
    [[ -d "$base" ]] || continue
    for dir in "$base"/*/; do
        dir="${dir%/}"
        if [[ -L "$dir/lock" || -e "$dir/lock" ]]; then
            profile_dirs+=("$dir")
        fi
    done
done
shopt -u nullglob

# Output: "<direction> <tab_count> <steps_to_target> <found> <at_target>".
plan=$(MAIN_TITLE="$main_title" python3 - "${profile_dirs[@]}" <<'PY'
import json
import os
import re
import sys
import urllib.parse
from pathlib import Path


def lz4_block_decompress(src: bytes) -> bytes:
    out = bytearray()
    i, n = 0, len(src)
    while i < n:
        token = src[i]
        i += 1
        literal_len = token >> 4
        if literal_len == 15:
            while True:
                extra = src[i]
                i += 1
                literal_len += extra
                if extra != 255:
                    break
        out += src[i : i + literal_len]
        i += literal_len
        if i >= n:
            break
        offset = src[i] | (src[i + 1] << 8)
        i += 2
        match_len = token & 0xF
        if match_len == 15:
            while True:
                extra = src[i]
                i += 1
                match_len += extra
                if extra != 255:
                    break
        match_len += 4
        if offset <= 0 or offset > len(out):
            raise ValueError("invalid lz4 offset")
        start = len(out) - offset
        if offset >= match_len:
            out += out[start : start + match_len]
        else:
            pattern = out[start:]
            repeat, tail = divmod(match_len, offset)
            out += pattern * repeat + pattern[:tail]
    return bytes(out)


def decode_session(path: Path):
    raw = path.read_bytes()
    if raw[:8] != b"mozLz40\x00":
        raise ValueError("not a Mozilla jsonlz4 file")
    return json.loads(lz4_block_decompress(raw[12:]))


TITLE_SUFFIXES = (
    " — Zen Browser",
    " - Zen Browser",
    " — Mozilla Zen",
    " - Mozilla Zen",
)


UNREAD_PREFIX = re.compile(r"^\(\d+\+?\)\s+")


def normalize_title(title: str) -> str:
    title = (title or "").strip()
    for suffix in TITLE_SUFFIXES:
        if title.endswith(suffix):
            title = title[: -len(suffix)]
            break
    title = UNREAD_PREFIX.sub("", title)
    return title.strip()


def entries(tab):
    return tab.get("entries") or []


def last_title(tab):
    e = entries(tab)
    return (e[-1].get("title") or "") if e else ""


def last_url(tab):
    e = entries(tab)
    return (e[-1].get("url") or "") if e else ""


def visible_tabs(window):
    active_space = window.get("activeZenSpace")
    tabs = []
    for tab in window.get("tabs") or []:
        if tab.get("zenIsEmpty") and not tab.get("groupId"):
            continue
        workspace = tab.get("zenWorkspace")
        if active_space and workspace not in (None, active_space):
            continue
        tabs.append(tab)
    return tabs


def safe_is_file(path: Path) -> bool:
    try:
        return path.is_file()
    except OSError:
        return False


def safe_mtime(path: Path) -> float:
    try:
        return path.stat().st_mtime
    except OSError:
        return 0.0


profiles = [Path(arg) for arg in sys.argv[1:]]
if not profiles:
    sys.exit(1)

candidates = set()
for profile in profiles:
    backups = profile / "sessionstore-backups"
    for pattern in ("recovery*.jsonlz4", "recovery*.baklz4", "previous*.jsonlz4"):
        try:
            candidates.update(backups.glob(pattern))
        except OSError:
            pass

candidates = sorted(
    (path for path in candidates if safe_is_file(path)),
    key=safe_mtime,
    reverse=True,
)

snapshot = None
for path in candidates:
    try:
        snapshot = decode_session(path)
        break
    except Exception:
        continue

if snapshot is None:
    sys.exit(1)

main_title = normalize_title(os.environ.get("MAIN_TITLE", ""))
matching_windows = []
all_windows = []
for window in snapshot.get("windows", []):
    tabs = visible_tabs(window)
    if not tabs:
        continue
    all_windows.append(tabs)
    if main_title and any(
        normalize_title(last_title(tab)) == main_title for tab in tabs
    ):
        matching_windows.append(tabs)

if len(matching_windows) == 1:
    tabs = matching_windows[0]
elif len(all_windows) == 1:
    # Window title may be mid-update; a single window still gives a valid count.
    tabs = all_windows[0]
else:
    # Ambiguous or missing window match: let the shell scan the tab cycle.
    sys.exit(1)
count = len(tabs)
target_indices = []
for index, tab in enumerate(tabs):
    host = (urllib.parse.urlparse(last_url(tab)).hostname or "").lower()
    if host == "zalo-triage.test":
        target_indices.append(index)

if not target_indices:
    print("down", count, 0, 0, 0)
    sys.exit(0)

target_index = target_indices[0]
matches = [
    index
    for index, tab in enumerate(tabs)
    if normalize_title(last_title(tab)) == main_title
]

if count == 1:
    print("down", count, 0, 1, 1)
    sys.exit(0)

if len(matches) == 1:
    current_index = matches[0]
    if current_index == target_index:
        print("down", count, 0, 1, 1)
        sys.exit(0)
    forward = (target_index - current_index) % count
    backward = (current_index - target_index) % count
    if backward < forward:
        direction = "up"
        steps = backward
    else:
        direction = "down"
        steps = forward
else:
    direction = "down"
    steps = 0

print(direction, count, steps, 1, 0)
PY
)
plan_rc=$?

direction="down"
tab_count=0
plan_steps=0
found=0
at_target=0
have_plan=0
if (( plan_rc == 0 )) && read -r p_direction p_count p_steps p_found p_at <<<"$plan"; then
    if [[ "$p_direction" == "up" || "$p_direction" == "down" ]] \
        && [[ "$p_count" =~ ^[0-9]+$ ]] && (( p_count > 0 )) \
        && [[ "$p_steps" =~ ^[0-9]+$ ]] \
        && [[ "$p_found" =~ ^[01]$ ]] \
        && [[ "$p_at" =~ ^[01]$ ]]; then
        direction="$p_direction"
        tab_count="$p_count"
        plan_steps="$p_steps"
        found="$p_found"
        at_target="$p_at"
        have_plan=1
    fi
fi

if [[ "$direction" == "up" ]]; then
    page_key="Page_Up"
    opposite_key="Page_Down"
else
    page_key="Page_Down"
    opposite_key="Page_Up"
fi

zen_title() {
    hyprctl clients -j 2>/dev/null \
        | jq -r --arg a "$main_addr" '.[] | select(.address == $a) | .title // empty' 2>/dev/null
}

send_page() {
    local key="$1" out rc
    out=$(hyprctl dispatch "hl.dsp.send_shortcut({ mods = \"CONTROL\", key = \"$key\", window = \"address:$main_addr\" })" 2>&1)
    rc=$?
    (( rc == 0 )) || return 1
    case "$out" in
        *[Ee]rror*|*"not found"*|*warning*) return 1 ;;
    esac
    return 0
}

wait_for_zalo() {
    local loops="$1" current
    for _ in $(seq 1 "$loops"); do
        current=$(zen_title)
        if is_zalo_title "$current"; then
            if focus_window "$main_addr"; then exit 0; fi
            open_new_tab
        fi
        sleep 0.02
    done
    return 1
}

wait_title_settle() {
    local target="$1" loops="$2" current normalized_target
    normalized_target=$(norm_title "$target")
    for _ in $(seq 1 "$loops"); do
        current=$(zen_title)
        if [[ "$(norm_title "$current")" == "$normalized_target" ]]; then
            return 0
        fi
        sleep 0.02
    done
    return 1
}

if (( at_target == 1 )); then
    if focus_window "$main_addr"; then exit 0; fi
    open_new_tab
fi

deadline=$(( SECONDS + DEADLINE_SECONDS ))
start_title="$main_title"

# First try the exact number of Ctrl+PageUp/PageDown presses computed from
# the sessionstore. On a miss, keep scanning in the same direction from the
# current position: do not undo yet, so a dropped press cannot desync an undo.
planned_failed=""
moved_steps=0
if (( plan_steps > 0 )); then
    for ((step = 0; step < plan_steps; step++)); do
        if (( SECONDS >= deadline )); then
            planned_failed="timeout"
            break
        fi
        if ! send_page "$page_key"; then
            planned_failed="dispatch"
            break
        fi
        ((moved_steps++))
        sleep 0.005
    done
    if [[ -z "$planned_failed" ]]; then
        wait_for_zalo 40 && exit 0
    fi
fi

# Continue scanning in the same direction. With a known snapshot count, scan
# that many tabs plus a small allowance for added/removed tabs; title equality
# is only used to detect Zalo Triage, never to identify a tab.
scan_start=$(zen_title)
if [[ -z "$scan_start" ]]; then
    notify_problem "Không đọc được cửa sổ Zen để chuyển tab Zalo Triage"
    open_new_tab
fi

if (( have_plan == 1 && tab_count > 0 )); then
    scan_limit=$(( tab_count + STALE_EXTRA_STEPS ))
else
    scan_limit=0
fi

moved_scan=0
scan_completed=0
scan_aborted=""
scan_iter=0
while :; do
    if (( SECONDS >= deadline )); then
        scan_aborted="timeout"
        break
    fi
    if (( scan_limit > 0 )); then
        if (( moved_scan >= scan_limit )); then
            scan_completed=1
            break
        fi
    else
        if (( scan_iter >= MAX_NOPLAN_SCAN_STEPS )); then
            scan_aborted="timeout"
            break
        fi
    fi
    ((scan_iter++))

    before=$(zen_title)
    if [[ -z "$before" ]]; then
        scan_aborted="window"
        break
    fi
    if is_zalo_title "$before"; then
        if focus_window "$main_addr"; then exit 0; fi
        open_new_tab
    fi
    if ! send_page "$page_key"; then
        scan_aborted="dispatch"
        break
    fi
    ((moved_scan++))

    current="$before"
    changed=0
    for _ in $(seq 1 12); do
        sleep 0.02
        current=$(zen_title)
        [[ -n "$current" ]] || break
        if is_zalo_title "$current"; then
            if focus_window "$main_addr"; then exit 0; fi
            open_new_tab
        fi
        if [[ "$(norm_title "$current")" != "$(norm_title "$before")" ]]; then
            changed=1
            break
        fi
    done
    if [[ -z "$current" ]]; then
        scan_aborted="window"
        break
    fi
    if is_zalo_title "$current"; then
        if focus_window "$main_addr"; then exit 0; fi
        open_new_tab
    fi
    if (( scan_limit == 0 && changed == 1 )); then
        if [[ "$(norm_title "$current")" == "$(norm_title "$scan_start")" ]]; then
            scan_completed=1
            break
        fi
    fi
done

total_moved=$(( moved_steps + moved_scan ))
restore_ok=1
if (( total_moved > 0 )); then
    restore_deadline=$(( SECONDS + RESTORE_SECONDS ))
    for ((step = 0; step < total_moved; step++)); do
        if (( SECONDS >= restore_deadline )); then
            restore_ok=0
            break
        fi
        if ! send_page "$opposite_key"; then
            restore_ok=0
            break
        fi
        sleep 0.003
    done
    if (( restore_ok == 1 )); then
        wait_title_settle "$start_title" 50 || restore_ok=0
    fi
fi

if (( restore_ok == 0 )); then
    notify_problem "Không khôi phục được tab Zalo Triage trong Zen"
    exit 1
fi

if [[ "$scan_aborted" == "window" && "$total_moved" -eq 0 ]]; then
    open_new_tab
fi

case "${scan_aborted}${planned_failed}" in
    *dispatch*|*window*|*timeout*|*restore*)
        notify_problem "Không chuyển được tab Zalo Triage trong Zen"
        exit 1
        ;;
esac

if (( scan_completed == 1 )); then
    notify_problem "Chưa có tab Zalo Triage trong Zen, đang mở tab mới"
    open_new_tab
fi

notify_problem "Không chuyển được tab Zalo Triage trong Zen"
exit 1
