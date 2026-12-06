#!/usr/bin/env bash
# Turn every display off/on (used by hypridle).
#
# Hyprland 0.57.x implements "DPMS off" by disabling the CRTC, and that path
# is broken on this system (verified on 0.57.2 / aquamarine 0.16):
#   - it can crash the compositor outright, silently, especially while a
#     session lock is active (hyprwm/Hyprland#16840);
#   - sinks that drop their HPD link when the CRTC goes down are re-added as
#     brand-new outputs and modeset right back on ~9 s later
#     (hyprwm/Hyprland#16855, #16858), so the screen never stays off.
#
# Every output is therefore powered down with DDC/CI power mode (VCP 0xD6):
# the CRTC is left alone, so there is no HPD event, no unwanted wakeup and
# no crash path, while the panels still go to sleep. The compositor DPMS
# path remains only as a fallback for failed DDC writes (waking an output
# with dpms on has never crashed here; dpms off has).
#
# Usage: dpms.sh on|off|toggle
set -euo pipefail

action="${1:-on}"
case "$action" in
  on|off|toggle) ;;
  *) echo "usage: $(basename "$0") on|off|toggle" >&2; exit 1 ;;
esac

# Host-specific DDC handling: output:d6-power-down-value pairs. The value is
# the VCP 0xD6 code used to put the panel to sleep; 1 (On) always wakes it.
#   HDMI-A-1 (AOC 24G2W1G4)   d6=4 (deep off)  — I2C survives, proven in use.
#   DP-1     (Samsung G5)     d6=4 (deep off)  — verified: standby + wake OK.
#   DP-2     (MSI G255F)      d6=3 (suspend)    — d6=4 kills its I2C bus and
#                                                drops HPD: the output vanishes
#                                                from Hyprland and can only be
#                                                woken with the power button.
#                                                Verified: I2C stays alive in
#                                                d6=3, wake works.
DDC_OUTPUTS="HDMI-A-1:4 DP-1:4 DP-2:3"

state_file="${XDG_RUNTIME_DIR:-/tmp}/hypr-dpms-bus"

# Map a Hyprland output name to its ddcutil i2c bus. The result is cached so
# it can also be used while the monitor is in standby (ddcutil detect may not
# see a sleeping sink).
ddc_bus() {
  local name="$1" bus
  bus="$(awk -F= -v n="$name" '$1 == n { print $2; exit }' "$state_file" 2>/dev/null || true)"
  if [ -z "$bus" ]; then
    bus="$(ddcutil detect --brief 2>/dev/null | awk -v name="$1" '
      /I2C bus:/       { b = $NF }
      /DRM connector:/ && $NF ~ ("-" name "$") { sub("/dev/i2c-", "", b); print b; exit }
    ')"
    [ -n "$bus" ] && printf '%s=%s\n' "$name" "$bus" >>"$state_file"
  fi
  printf '%s' "$bus"
}

monitors() {
  hyprctl monitors -j | jq -r '.[].name'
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
  # Compositor dpmsStatus never flips for DDC-driven panels, so probe the
  # first DDC output directly: a getvcp that fails or reports a non-On
  # power state means the display is asleep.
  probe="$(printf '%s\n' $DDC_OUTPUTS | head -1 | cut -d: -f1)"
  probe_bus="$(ddc_bus "$probe" || true)"
  if [ -n "$probe_bus" ] && ddcutil -b "$probe_bus" getvcp d6 2>/dev/null | grep -q 'DPM: On'; then
    action=off
  else
    action=on
  fi
fi

if [ "$action" = off ]; then
  dpms_action=off
else
  dpms_action=on
fi

while IFS= read -r name; do
  [ -n "$name" ] || continue

  off_value="$(ddc_off_value "$name" || true)"
  if [ -n "$off_value" ]; then
    power=1 # DPM: On
    [ "$action" = off ] && power="$off_value"
    bus="$(ddc_bus "$name" || true)"
    if [ -n "$bus" ] && ddcutil -b "$bus" --noverify setvcp d6 "$power" >/dev/null 2>&1; then
      continue
    fi
    # DDC unavailable: fall through to compositor DPMS for this output.
  fi

  hyprctl dispatch "hl.dsp.dpms({ action = \"$dpms_action\", monitor = \"$name\" })" >/dev/null
done < <(monitors)
