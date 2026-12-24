#!/usr/bin/env bash
# Launch or stop Hyprland 0.57+ on a live USB-C-connected RP6 tty1 via
# systemd-run with PAMName=login (no USB keyboard required).
# Captures hyprctl monitors/clients/devices and a grim screenshot.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@172.16.42.1"
ACTION="start"

usage() {
  echo "Usage: $0 [--stop]" >&2
  echo "Example: $0" >&2
  echo "         $0 --stop" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stop)
      ACTION="stop"
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "ERROR: unknown option: $1" >&2
      usage
      ;;
  esac
done

"$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-launch-hyprland.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
trap 'rm -f /tmp/rp6-launch-hyprland.sh /tmp/hyprland-rp6.lua' EXIT

sudo -v

if [[ "$ACTION" == "stop" ]]; then
  sudo systemctl stop rp6-hyprland-test.service 2>/dev/null || true
  sudo systemctl reset-failed rp6-hyprland-test.service 2>/dev/null || true
  sudo systemctl start getty@tty1.service
  sudo chvt 1 || true
  echo "Stopped rp6-hyprland-test and restored getty@tty1.service."
  exit 0
fi

mkdir -p "$HOME/.config/hypr"
install -m 0644 /tmp/hyprland-rp6.lua "$HOME/.config/hypr/hyprland.lua"
if getent group seat >/dev/null; then
  sudo usermod -aG seat "$USER" || true
fi

sudo systemctl stop rp6-hyprland-test.service 2>/dev/null || true
sudo systemctl reset-failed rp6-hyprland-test.service 2>/dev/null || true
sudo systemctl stop getty@tty1.service 2>/dev/null || true
sudo chvt 1 || true

echo "Launching Hyprland on /dev/tty1 via systemd-run (PAMName=login)..."
USER_UID="$(id -u)"
USER_GRP="$(id -gn)"
sudo systemd-run --unit=rp6-hyprland-test \
  --property=User="$USER" \
  --property=Group="$USER_GRP" \
  --property=PAMName=login \
  --property=TTYPath=/dev/tty1 \
  --property=StandardInput=tty \
  --property=StandardOutput=journal \
  --property=StandardError=journal \
  --property=TTYReset=yes \
  --property=TTYVHangup=yes \
  --property=TTYVTDisallocate=yes \
  --property=WorkingDirectory="$HOME" \
  --property=Environment="HOME=$HOME" \
  --property=Environment="XDG_RUNTIME_DIR=/run/user/$USER_UID" \
  --property=Environment=XDG_SESSION_TYPE=wayland \
  --property=Environment=XDG_CURRENT_DESKTOP=Hyprland \
  --property=Environment=XDG_SESSION_DESKTOP=Hyprland \
  --property=Environment=XDG_SEAT=seat0 \
  --property=Environment=XDG_VTNR=1 \
  /usr/bin/start-hyprland

SIG=""
WAYLAND_SOCK=""
for _ in $(seq 1 12); do
  SOCK_PATH="$(ls -t "/run/user/${USER_UID}"/hypr/*/.socket.sock 2>/dev/null | head -n 1 || true)"
  if [[ -n "$SOCK_PATH" ]]; then
    SIG="$(basename "$(dirname "$SOCK_PATH")")"
  fi
  WAYLAND_SOCK="$(ls -t "/run/user/${USER_UID}"/wayland-* 2>/dev/null | grep -v '\.lock$' | head -n 1 | xargs -r basename || true)"
  if [[ -n "$SIG" && -n "$WAYLAND_SOCK" ]]; then
    break
  fi
  sleep 1
done

if [[ -z "$SIG" || -z "$WAYLAND_SOCK" ]]; then
  echo "ERROR: Hyprland did not become ready within 12s" >&2
  sudo journalctl -u rp6-hyprland-test.service -n 80 --no-pager || true
  sudo systemctl start getty@tty1.service || true
  exit 1
fi

sleep 2
export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
export HYPRLAND_INSTANCE_SIGNATURE="$SIG"
export WAYLAND_DISPLAY="$WAYLAND_SOCK"

echo
echo "=== HYPRCTL MONITORS ==="
hyprctl monitors || true

echo
echo "=== HYPRCTL CLIENTS ==="
hyprctl clients || true

echo
echo "=== HYPRCTL DEVICES (TOUCH/KEYBOARD/MOUSE) ==="
hyprctl devices || true

echo
echo "=== GRIM SCREENSHOT ==="
rm -f /tmp/rp6-hyprland.png
grim /tmp/rp6-hyprland.png && ls -lh /tmp/rp6-hyprland.png || true

echo
echo "=== DRM / BACKLIGHT STATUS ==="
for f in status enabled dpms; do
  echo "card1-DSI-1/$f=$(cat "/sys/class/drm/card1-DSI-1/$f" 2>/dev/null || echo unreadable)"
done
echo "backlight/actual_brightness=$(cat /sys/class/backlight/ae94000.dsi.0/actual_brightness 2>/dev/null || echo unreadable)"

echo
echo "=== HYPRLAND JOURNAL (LAST 25 LINES) ==="
sudo journalctl -u rp6-hyprland-test.service -n 25 --no-pager || true
REMOTE

if [[ "$ACTION" == "start" ]]; then
  echo "Uploading hyprland-rp6.lua and launch script to RP6..."
  scp -o StrictHostKeyChecking=accept-new \
    "$WORKDIR/configs/hyprland-rp6.lua" \
    "${RP6_TARGET}:/tmp/hyprland-rp6.lua"
else
  echo "Uploading stop script to RP6..."
fi
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-launch-hyprland.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "ACTION=$ACTION bash /tmp/rp6-launch-hyprland.sh"

if [[ "$ACTION" == "start" ]]; then
  if scp -o StrictHostKeyChecking=accept-new "${RP6_TARGET}:/tmp/rp6-hyprland.png" "$WORKDIR/build/rp6-hyprland.png" 2>/dev/null; then
    echo "Saved screenshot to: $WORKDIR/build/rp6-hyprland.png"
    ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new "$RP6_TARGET" "rm -f /tmp/rp6-hyprland.png" || true
  fi
fi
