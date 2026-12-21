# axidev-osk-ctl — show / hide / toggle / status for Axidev OSK (killua).
# Packaged by killua/home.nix (writeShellApplication; shebang + `set -euo
# pipefail` are added there).
#
# Axidev has no IPC of its own, but its root config can take `stdio = "text"`:
# each stdin line becomes a `stdio.received` event and `stdio.send` writes
# stdout lines. config.lua maps show/hide/toggle lines to window actions and
# writes `shown`/`hidden` whenever the keyboard's visibility changes. So:
#   stdin  <- FIFO  $DIR/in    (opened read-write so it never sees EOF)
#   stdout -> file  $DIR/state (last line = current visibility)
#
#   axidev-osk-ctl            same as toggle
#   axidev-osk-ctl show|hide|toggle   (starts the keyboard, visible, if it isn't running)
#   axidev-osk-ctl status     prints off | shown | hidden
#   axidev-osk-ctl quit

# Docked like wvkbd (dock.patch): full width, bottom edge, windows shrink above
# it. Height in logical px; override from the environment.
export AXIDEV_OSK_DOCK="${AXIDEV_OSK_DOCK:-bottom}"
export AXIDEV_OSK_DOCK_HEIGHT="${AXIDEV_OSK_DOCK_HEIGHT:-300}"

DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/axidev-osk"
FIFO="$DIR/in"
STATE="$DIR/state"
cmd="${1:-toggle}"

running() { pgrep -u "$(id -u)" -x axidev-osk >/dev/null; }

start() {
  mkdir -p "$DIR"
  [ -p "$FIFO" ] || { rm -f "$FIFO"; mkfifo -m 600 "$FIFO"; }
  : >"$STATE"
  # shellcheck disable=SC2016  # $1..$3 expand in the inner sh, on purpose
  # setsid: survive the short-lived `sh -c` the DMS bar pill spawns.
  setsid -f sh -c 'exec axidev-osk <>"$1" >"$2" 2>>"$3"' _ \
    "$FIFO" "$STATE" "$DIR/log"
}

send() { printf '%s\n' "$1" >"$FIFO"; }

case "$cmd" in
  status)
    if ! running; then echo off
    else
      last=$(tail -n 1 "$STATE" 2>/dev/null || true)
      echo "${last:-hidden}"
    fi
    ;;
  show | hide | toggle)
    if running; then send "$cmd"
    elif [ "$cmd" != hide ]; then start   # the bundled keyboard shows on start
    fi
    ;;
  quit)
    pkill -u "$(id -u)" -x axidev-osk || true
    ;;
  *)
    echo "usage: axidev-osk-ctl [show|hide|toggle|status|quit]" >&2
    exit 2
    ;;
esac
