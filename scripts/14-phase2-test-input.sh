#!/usr/bin/env bash
# Interactive evtest helper for verifying RP6 gamepad (rsinput) or touchscreen
# (FocalTech FT5452) over USB-C SSH.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@172.16.42.1"
MODE="${1:-gamepad}"

usage() {
  echo "Usage: $0 [gamepad|touch]" >&2
  echo "Example: $0 gamepad" >&2
  echo "         $0 touch" >&2
  exit 1
}

case "$MODE" in
  gamepad)
    DEV_MATCH="RetroidPocket Gamepad"
    FALLBACK_DEV="/dev/input/event1"
    ;;
  touch)
    DEV_MATCH="generic ft5x06"
    FALLBACK_DEV="/dev/input/event4"
    ;;
  -h|--help)
    usage
    ;;
  *)
    echo "ERROR: unknown mode: $MODE" >&2
    usage
    ;;
esac

"$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only

echo "Launching evtest for '$MODE' ($DEV_MATCH) on RP6 (press Ctrl+C to exit)..."
ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "MODE='$MODE' DEV_MATCH='$DEV_MATCH' FALLBACK_DEV='$FALLBACK_DEV' bash -c '
    dev=\"\"
    for ev in /sys/class/input/event*; do
      name=\"\$(cat \"\$ev/device/name\" 2>/dev/null || true)\"
      if [[ \"\$name\" == *\"\$DEV_MATCH\"* ]]; then
        dev=\"/dev/input/\$(basename \"\$ev\")\"
        break
      fi
    done
    if [[ -z \"\$dev\" ]]; then
      dev=\"\$FALLBACK_DEV\"
    fi
    echo \"Testing device: \$dev (\$(cat /sys/class/input/\$(basename \"\$dev\")/device/name 2>/dev/null || echo unknown))\"
    exec evtest \"\$dev\"
  '"
