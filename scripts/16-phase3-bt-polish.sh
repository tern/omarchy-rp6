#!/usr/bin/env bash
# Phase 3A polish on a live USB-C-connected RP6:
# 1. Install and enable rtkit + upower (eliminates WirePlumber warnings).
# 2. Configure deterministic BD_ADDR for WCN7850 Bluetooth (hci0).
# 3. Restart bluetooth + PipeWire/WirePlumber and verify both cleanly.
# 4. Install updated hyprland-rp6.lua (volume & brightness keys) and reload.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@172.16.42.1"
BT_SCRIPT="$WORKDIR/overlay/usr/local/sbin/rp6-bt-bdaddr.sh"
BT_SERVICE="$WORKDIR/overlay/etc/systemd/system/rp6-bt-bdaddr.service"
HYPR_CONF="$WORKDIR/configs/hyprland-rp6.lua"

for f in "$BT_SCRIPT" "$BT_SERVICE" "$HYPR_CONF"; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: missing required file: $f" >&2
    exit 1
  fi
done

"$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase3-bt-polish.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
trap 'rm -f /tmp/rp6-phase3-bt-polish.sh /tmp/rp6-bt-bdaddr.sh /tmp/rp6-bt-bdaddr.service /tmp/hyprland-rp6.lua' EXIT

sudo -v

echo "=== [1/5] Installing & enabling rtkit + upower ==="
if ! pacman -Q rtkit upower >/dev/null 2>&1; then
  sudo pacman -S --needed --noconfirm rtkit upower
fi
sudo systemctl enable --now upower.service || true
sudo systemctl enable --now rtkit-daemon.service || true

echo
echo "=== [2/5] Installing deterministic Bluetooth BD_ADDR service ==="
sudo install -Dm755 /tmp/rp6-bt-bdaddr.sh /usr/local/sbin/rp6-bt-bdaddr.sh
sudo install -Dm644 /tmp/rp6-bt-bdaddr.service /etc/systemd/system/rp6-bt-bdaddr.service
sudo systemctl daemon-reload
sudo systemctl enable rp6-bt-bdaddr.service
sudo systemctl restart rp6-bt-bdaddr.service
sudo journalctl -u rp6-bt-bdaddr.service -n 5 --no-pager || true

echo
echo "=== [3/5] Restarting BlueZ & checking hci0 ==="
sudo systemctl restart bluetooth.service
sleep 1
sudo bluetoothctl power on || true
sleep 1
echo "=== BTMGMT INFO ==="
btmgmt --index 0 info || true
echo "=== BLUETOOTHCTL SHOW ==="
bluetoothctl show || true

echo
echo "=== [4/5] Restarting PipeWire/WirePlumber & verifying clean status ==="
export XDG_RUNTIME_DIR=/run/user/1000
export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus"
systemctl --user restart pipewire.service wireplumber.service
sleep 3
echo "=== WPCTL STATUS (CLEAN) ==="
wpctl status || true

echo
echo "=== [5/5] Updating hyprland-rp6.lua (volume/brightness keys) ==="
mkdir -p "$HOME/.config/hypr"
install -m 0644 /tmp/hyprland-rp6.lua "$HOME/.config/hypr/hyprland.lua"
SOCK_PATH="$(ls -t /run/user/1000/hypr/*/.socket.sock 2>/dev/null | head -n 1 || true)"
if [[ -n "$SOCK_PATH" ]]; then
  export HYPRLAND_INSTANCE_SIGNATURE="$(basename "$(dirname "$SOCK_PATH")")"
  hyprctl reload || true
fi

echo
echo "=== UPOWER BATTERY ==="
upower -e || true
upower -i /org/freedesktop/UPower/devices/battery_qcom_battmgr_bat || true

echo
echo "=== PHASE 3A POLISH COMPLETE ==="
REMOTE

echo "Uploading BT BD_ADDR service, Hyprland config, and polish script to RP6..."
scp -o StrictHostKeyChecking=accept-new \
  "$BT_SCRIPT" \
  "$BT_SERVICE" \
  "$HYPR_CONF" \
  "${RP6_TARGET}:/tmp/"
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-phase3-bt-polish.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase3-bt-polish.sh"
