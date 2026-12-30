#!/usr/bin/env bash
# Turn every display off/on (used by hypridle).
#
# On hosts where the compositor DPMS-off path is broken (see below), outputs
# can instead be powered down with DDC/CI power mode (VCP 0xD6): the CRTC is
# left alone, so there is no HPD event, no unwanted wakeup and no crash path,
# while the panels still go to sleep. Waking them via dpms on has never
# crashed anywhere, so the compositor path remains the fallback for failed
# DDC writes and for hosts with no DDC list.
#
# Why DDC at all — Hyprland 0.57.x implements "DPMS off" by disabling the
# CRTC, and that path can be broken (verified on 0.57.2 / aquamarine 0.16):
#   - it can crash the compositor outright, silently, especially while a
#     session lock is active (hyprwm/Hyprland#16840);
#   - sinks that drop their HPD link when the CRTC goes down are re-added as
#     brand-new outputs and modeset right back on ~9 s later
#     (hyprwm/Hyprland#16855, #16858), so the screen never stays off.
#
# Per-machine DDC lists live in dpms.local.sh next to this script
# (gitignored, same pattern as lua/local.lua). With no local file, every
# output uses the compositor DPMS path.
#
# Usage: dpms.sh on|off|toggle
set -euo pipefail

action="${1:-on}"
case "$action" in
  on|off|toggle) ;;
  *) echo "usage: $(basename "$0") on|off|toggle" >&2; exit 1 ;;
esac

# Per-machine: output:d6-power-down-value pairs, set in dpms.local.sh
# (gitignored). The value is the VCP 0xD6 code used to put the panel to
# sleep; 1 (On) always wakes it. Empty = compositor DPMS for everything.
DDC_OUTPUTS=""
# Outputs powered down by disabling the output instead of DDC/DPMS. The
# monitor sees no signal and enters standby; re-enabling it reloads the
# configured monitor layout in monitors.lua.
DISABLE_OUTPUTS=""

# shellcheck source=/dev/null
local_conf="$(dirname "$0")/dpms.local.sh"
[ -f "$local_conf" ] && . "$local_conf"

state_file="${XDG_RUNTIME_DIR:-/tmp}/hypr-dpms-bus"
disabled_state_file="${XDG_RUNTIME_DIR:-/tmp}/hypr-dpms-disabled"

# Outputs disabled by this script (owned) are tracked so wake only reloads
# outputs we put to sleep, never an arbitrary user-disabled output.
owned_record() {
  local name="$1"
  grep -qxF "$name" "$disabled_state_file" 2>/dev/null || printf '%s\n' "$name" >>"$disabled_state_file"
}

owned_forget() {
  local name="$1" tmp
  [ -f "$disabled_state_file" ] || return 0
  tmp="$(mktemp "${disabled_state_file}.XXXXXX")" || return 1
  grep -vxF "$name" "$disabled_state_file" >"$tmp" || true
  if [ -s "$tmp" ]; then
    mv "$tmp" "$disabled_state_file"
  else
    rm -f "$tmp" "$disabled_state_file"
  fi
}

# Map a Hyprland output name to its ddcutil i2c bus. The result is cached so
# it can also be used while the monitor is in standby (ddcutil detect may not
# see a sleeping sink).
ddc_bus() {
  local name="$1" bus
  bus="$(awk -F= -v n="$name" '$1 == n { print $2; exit }' "$state_file" 2>/dev/null || true)"
  if [ -z "$bus" ]; then
    bus="$(timeout 5 ddcutil detect --brief 2>/dev/null | awk -v name="$1" '
      /I2C bus:/       { b = $NF }
      /DRM connector:/ && $NF ~ ("-" name "$") { sub("/dev/i2c-", "", b); print b; exit }
    ' || true)"
    [ -n "$bus" ] && { printf '%s=%s\n' "$name" "$bus" >>"$state_file" || true; }
  fi
  printf '%s' "$bus"
}

monitors() {
  hyprctl monitors -j | jq -r '.[].name'
}

# Returns 0 if disabled, 1 if known active, 2 if the query failed.
output_is_disabled() {
  local raw state
  raw="$(hyprctl monitors all -j 2>/dev/null)" || return 2
  state="$(printf '%s\n' "$raw" | jq -r --arg n "$1" 'any(.[]; .name == $n and .disabled == true)' 2>/dev/null)" || return 2
  case "$state" in
    true) return 0 ;;
    false) return 1 ;;
    *) return 2 ;;
  esac
}

should_disable_output() {
  case " $DISABLE_OUTPUTS " in *" $1 "*) return 0 ;; esac
  return 1
}

# Print the configured d6 power-down value for a Hyprland output name
# (empty when the output is not handled via DDC).
ddc_off_value() {
  awk -v n="$1" -v pairs="$DDC_OUTPUTS" '
    BEGIN { nP = split(pairs, a, " ")
            for (i = 1; i <= nP; i++) {
              split(a[i], p, ":")
              if (p[1] == n) { print p[2]; exit }
            } }'
}

if [ "$action" = toggle ]; then
  # A disabled output is absent from the active list and its dpmsStatus never
  # flips, so any disabled DISABLE_OUTPUTS output means "currently off".
  toggle_disabled=0
  for name in $DISABLE_OUTPUTS; do
    rc=0
    output_is_disabled "$name" || rc=$?
    if [ "$rc" -eq 0 ]; then
      toggle_disabled=1
      break
    fi
  done
  if [ "$toggle_disabled" = 1 ]; then
    action=on
  else
    probe="$(printf '%s\n' $DDC_OUTPUTS | head -1 | cut -d: -f1)"
    probe_bus=""
    [ -n "$probe" ] && probe_bus="$(ddc_bus "$probe" || true)"
    if [ -n "$probe_bus" ]; then
      # Compositor dpmsStatus never flips for DDC-driven panels, so probe a
      # DDC output directly: a getvcp that fails or reports a non-On power
      # state means the display is asleep.
      if timeout 5 ddcutil -b "$probe_bus" getvcp d6 2>/dev/null | grep -q 'DPM: On'; then
        action=off
      else
        action=on
      fi
    elif hyprctl monitors -j | grep -q '"dpmsStatus": *false'; then
      # No DDC outputs configured: trust the compositor's DPMS state.
      action=on
    else
      action=off
    fi
  fi
fi

if [ "$action" = off ]; then
  dpms_action=off
else
  dpms_action=on
fi

wake_failed=0

# A disabled output is absent from the active monitor list. Reload the
# Hyprland config to re-apply monitors.lua only for outputs this script
# disabled; arbitrary user-disabled outputs are left untouched.
if [ "$action" = on ] && [ -s "$disabled_state_file" ]; then
  owned_outputs="$(cat "$disabled_state_file" 2>/dev/null || true)"
  owned_disabled=""
  for name in $owned_outputs; do
    rc=0
    output_is_disabled "$name" || rc=$?
    if [ "$rc" -eq 0 ]; then
      owned_disabled="$owned_disabled $name"
    elif [ "$rc" -eq 1 ]; then
      owned_forget "$name" || wake_failed=1
    else
      wake_failed=1
    fi
  done
  if [ -n "$owned_disabled" ]; then
    if ! hyprctl reload >/dev/null; then
      echo "dpms.sh: hyprctl reload failed" >&2
      wake_failed=1
    else
      for _ in $(seq 1 20); do
        pending=0
        for name in $owned_disabled; do
          rc=0
          output_is_disabled "$name" || rc=$?
          [ "$rc" -eq 1 ] || pending=1
        done
        [ "$pending" = 0 ] && break
        sleep 0.1
      done
      for name in $owned_disabled; do
        rc=0
        output_is_disabled "$name" || rc=$?
        if [ "$rc" -eq 1 ]; then
          owned_forget "$name" || wake_failed=1
        else
          wake_failed=1
        fi
      done
    fi
  fi
fi

monitor_list="$(monitors)" || {
  echo "dpms.sh: failed to query Hyprland monitors" >&2
  exit 1
}

# Disable DISABLE_OUTPUTS last so DDC/DPMS outputs go off first.
ordered_monitors=""
deferred_monitors=""
for name in $monitor_list; do
  if should_disable_output "$name"; then
    deferred_monitors="$deferred_monitors $name"
  else
    ordered_monitors="$ordered_monitors $name"
  fi
done
ordered_monitors="$ordered_monitors $deferred_monitors"

off_failed=0
off_ddc_outputs=""
off_dpms_outputs=""
off_disabled_outputs=""

for name in $ordered_monitors; do
  [ -n "$name" ] || continue

  if should_disable_output "$name"; then
    if [ "$action" = off ]; then
      if hyprctl eval "hl.monitor({ output = \"$name\", disabled = true })" >/dev/null; then
        off_disabled_outputs="$off_disabled_outputs $name"
        if ! owned_record "$name"; then
          echo "dpms.sh: failed to record disabled output $name" >&2
          off_failed=1
        fi
      else
        echo "dpms.sh: failed to disable output $name" >&2
        off_failed=1
      fi
    fi
    continue
  fi

  off_value="$(ddc_off_value "$name" || true)"
  if [ -n "$off_value" ]; then
    power=1 # DPM: On
    [ "$action" = off ] && power="$off_value"
    bus="$(ddc_bus "$name" || true)"
    if [ -n "$bus" ]; then
      # Write without verification: a panel can stop answering DDC while
      # powering down. Verify by readback instead: --noverify alone returns
      # success even when the monitor ignores the value (e.g. invalid D6).
      if timeout 5 ddcutil -b "$bus" --noverify setvcp d6 "$power" >/dev/null 2>&1; then
        if [ "$action" = off ]; then
          # Retry readback briefly: power-down can take a moment to reflect.
          # Only a persistent DPM: On falls back to compositor DPMS; an
          # inconclusive readback (error/timeout/Invalid/no response) after a
          # successful write counts as success.
          off_ok=1
          readback=""
          for attempt in 1 2 3 4; do
            readback="$(timeout 5 ddcutil -b "$bus" getvcp d6 2>&1 || true)"
            case "$readback" in
              *"DPM: On"*)
                if [ "$attempt" -lt 4 ]; then sleep 0.2; fi
                ;;
              *) break ;;
            esac
          done
          case "$readback" in
            *"DPM: On"*) off_ok=0 ;;
          esac
          if [ "$off_ok" = 1 ]; then
            off_ddc_outputs="$off_ddc_outputs $name"
            continue
          fi
        else
          readback="$(timeout 5 ddcutil -b "$bus" getvcp d6 2>&1 || true)"
          if printf '%s\n' "$readback" | grep -q 'DPM: On'; then
            continue
          fi
        fi
      fi
    fi
    # DDC unavailable: fall through to compositor DPMS for this output.
  fi

  if [ "$action" = off ]; then
    if hyprctl dispatch "hl.dsp.dpms({ action = \"$dpms_action\", monitor = \"$name\" })" >/dev/null; then
      off_dpms_outputs="$off_dpms_outputs $name"
    else
      echo "dpms.sh: failed to turn off output $name" >&2
      off_failed=1
    fi
  else
    if ! hyprctl dispatch "hl.dsp.dpms({ action = \"$dpms_action\", monitor = \"$name\" })" >/dev/null; then
      echo "dpms.sh: failed to wake output $name" >&2
      wake_failed=1
    fi
  fi
done

# Roll back any partial off so displays are not left dark without a wake path.
if [ "$action" = off ] && [ "$off_failed" -ne 0 ]; then
  echo "dpms.sh: off failed; rolling back" >&2
  for name in $off_ddc_outputs; do
    bus="$(ddc_bus "$name" || true)"
    if [ -n "$bus" ] && timeout 5 ddcutil -b "$bus" --noverify setvcp d6 1 >/dev/null 2>&1; then
      continue
    fi
    hyprctl dispatch "hl.dsp.dpms({ action = \"on\", monitor = \"$name\" })" >/dev/null 2>&1 || true
  done
  for name in $off_dpms_outputs; do
    hyprctl dispatch "hl.dsp.dpms({ action = \"on\", monitor = \"$name\" })" >/dev/null 2>&1 || true
  done
  if [ -n "$off_disabled_outputs" ]; then
    if hyprctl reload >/dev/null 2>&1; then
      for _ in $(seq 1 20); do
        pending=0
        for name in $off_disabled_outputs; do
          rc=0
          output_is_disabled "$name" || rc=$?
          [ "$rc" -eq 1 ] || pending=1
        done
        [ "$pending" = 0 ] && break
        sleep 0.1
      done
      for name in $off_disabled_outputs; do
        rc=0
        output_is_disabled "$name" || rc=$?
        if [ "$rc" -eq 1 ]; then
          owned_forget "$name" || true
        fi
      done
    fi
  fi
  exit 1
fi

if [ "$wake_failed" -ne 0 ]; then
  exit 1
fi
