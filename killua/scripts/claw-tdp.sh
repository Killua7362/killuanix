# claw-tdp — set CPU package power limits (PL1/PL2) on the MSI Claw 8 AI+
# through the intel-rapl MSR powercap zone.
#
# Mainline has no firmware-attribute TDP for this model yet (msi-wmi-platform
# patches still unmerged, Dec 2026), and steamos-manager's Steam TDP slider is
# a no-op here. RAPL MSR writes are what HHD master / the rivoreo SteamOS port
# use. Firmware leaves PL1 at 200 W in the MSR (the EC does the real capping),
# so a lower PL1 written here takes effect immediately.
#
# Write access to the constraint files is granted to the wheel group by a udev
# rule in killua/power.nix, so no root is needed. SimpleDeckyTDP (Decky) writes
# the same files — last writer wins.
#
# Usage:
#   claw-tdp                      show current limits
#   claw-tdp <pl1> [pl2]          set limits in watts (pl2 defaults to pl1+8, max 37)
#   claw-tdp eco|balanced|performance|max
#   claw-tdp reset                restore the firmware values captured at boot
#   claw-tdp resume-fix           Lunar Lake 400 MHz-after-s2idle workaround
set -euo pipefail

ZONE=/sys/class/powercap/intel-rapl:0
STATE=/run/claw-tdp
PL2_MAX=37

pl1_file=$ZONE/constraint_0_power_limit_uw
pl2_file=$ZONE/constraint_1_power_limit_uw
tau_file=$ZONE/constraint_0_time_window_us

read_w() { echo $(($(cat "$1") / 1000000)); }

show() {
  echo "PL1 (long_term):  $(read_w "$pl1_file") W"
  echo "PL2 (short_term): $(read_w "$pl2_file") W"
  echo "Tau:              $(($(cat "$tau_file") / 1000)) ms"
}

set_limits() {
  local pl1=$1 pl2=${2:-$(($1 + 8))}
  # PL1 is capped 2 W under the PL2 ceiling so PL2 can always stay strictly
  # above it (PL2 <= PL1 removes the boost window entirely).
  if ((pl1 < 4 || pl1 > PL2_MAX - 2)); then
    echo "claw-tdp: PL1 must be 4..$((PL2_MAX - 2)) W" >&2
    exit 1
  fi
  ((pl2 > PL2_MAX)) && pl2=$PL2_MAX
  ((pl2 <= pl1)) && pl2=$((pl1 + 2))
  echo $((pl2 * 1000000)) >"$pl2_file"
  echo $((pl1 * 1000000)) >"$pl1_file"
  show
}

case "${1:-}" in
"") show ;;
eco) set_limits 8 15 ;;
balanced) set_limits 15 25 ;;
performance) set_limits 22 32 ;;
max) set_limits 30 37 ;;
reset)
  [[ -r $STATE/pl1 ]] || {
    echo "claw-tdp: no boot snapshot in $STATE" >&2
    exit 1
  }
  cat "$STATE/pl2" >"$pl2_file"
  cat "$STATE/pl1" >"$pl1_file"
  show
  ;;
snapshot)
  # Run once at boot by claw-tdp-snapshot.service (root).
  mkdir -p "$STATE"
  cat "$pl1_file" >"$STATE/pl1"
  cat "$pl2_file" >"$STATE/pl2"
  ;;
resume-fix)
  # linux-pm 2026-09 report (X1 Carbon Gen 13, 258V): after long s2idle the
  # package stays pinned at 400 MHz until PL1/Tau accounting is reset.
  # Briefly dropping Tau to 125 ms and restoring it cleared the fault.
  tau=$(cat "$tau_file")
  echo 125000 >"$tau_file"
  sleep 2
  echo "$tau" >"$tau_file"
  ;;
[0-9]*) set_limits "$1" "${2:-}" ;;
*)
  echo "usage: claw-tdp [<pl1> [pl2] | eco | balanced | performance | max | reset | resume-fix]" >&2
  exit 1
  ;;
esac
