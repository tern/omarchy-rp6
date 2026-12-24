#!/usr/bin/env bash
# Phase 3A bring-up on a live USB-C-connected RP6:
# 1. Persist and load snd-soc-aw88166 (missing OF modalias on v7.3).
# 2. Verify I2C speaker amps (1-0034, 1-0035) and ALSA soundcard binding.
# 3. Install & enable PipeWire, WirePlumber, ALSA utils, BlueZ, brightnessctl.
# 4. Run gentle stereo speaker test and check BT / backlight / fan / battery.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@172.16.42.1"
AUDIO_MODCONF="$WORKDIR/overlay/etc/modules-load.d/rp6-audio.conf"

if [[ ! -f "$AUDIO_MODCONF" ]]; then
  echo "ERROR: missing module load config: $AUDIO_MODCONF" >&2
  exit 1
fi

"$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase3-audio-bt.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
trap 'rm -f /tmp/rp6-phase3-audio-bt.sh /tmp/rp6-audio.conf' EXIT

sudo -v

echo "=== [1/4] Loading & persisting snd-soc-aw88166 ==="
sudo install -Dm644 /tmp/rp6-audio.conf /etc/modules-load.d/rp6-audio.conf
sudo modprobe snd-soc-aw88166
sleep 2

echo "=== I2C SPEAKER AMPS ==="
for dev in /sys/bus/i2c/devices/1-0034 /sys/bus/i2c/devices/1-0035; do
  if [[ -e "$dev/driver" ]]; then
    echo "$(basename "$dev"): driver=$(basename "$(readlink -f "$dev/driver")")"
  else
    echo "$(basename "$dev"): (unbound)"
  fi
done

echo "=== /proc/asound/cards ==="
cat /proc/asound/cards || true

echo "=== KERNEL AUDIO LOGS ==="
sudo dmesg | grep -iE 'aw88|sc8280|sound|tplg|q6apm|wcd938x' | tail -n 30 || true

echo
echo "=== [2/4] Installing PipeWire / WirePlumber / ALSA / BlueZ / brightnessctl ==="
sudo pacman -S --needed --noconfirm \
  wireplumber \
  pipewire-alsa \
  pipewire-pulse \
  pipewire-jack \
  alsa-utils \
  bluez \
  bluez-utils \
  brightnessctl

echo
echo "=== [3/4] Enabling PipeWire/WirePlumber (user) & Bluetooth (system) ==="
export XDG_RUNTIME_DIR=/run/user/1000
export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus"
systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service
sudo systemctl enable --now bluetooth.service
sleep 2

echo
echo "=== [4/4] Hardware verification ==="
echo "=== APLAY -L ==="
aplay -l || true

echo "=== WPCTL STATUS ==="
wpctl status || true

wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 || true
wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.50 || true

echo "=== SPEAKER TEST (440Hz gentle beep, ~2s) ==="
timeout 3 speaker-test -c 2 -t sine -f 440 -l 1 2>&1 || true

echo "=== BLUETOOTH ==="
bluetoothctl show 2>&1 | head -n 15 || true

echo "=== BRIGHTNESSCTL ==="
brightnessctl -l 2>&1 || true

echo "=== THERMAL / FAN / BATTERY ==="
for p in \
  /sys/class/thermal/cooling_device4/type \
  /sys/class/thermal/cooling_device4/cur_state \
  /sys/class/power_supply/qcom-battmgr-bat/status \
  /sys/class/power_supply/qcom-battmgr-bat/capacity; do
  if [[ -r "$p" ]]; then
    echo "$p=$(cat "$p")"
  fi
done

echo
echo "=== PHASE 3A AUDIO/BT CHECK COMPLETE ==="
REMOTE

echo "Uploading rp6-audio.conf and Phase 3A script to RP6..."
scp -o StrictHostKeyChecking=accept-new \
  "$AUDIO_MODCONF" \
  "${RP6_TARGET}:/tmp/rp6-audio.conf"
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-phase3-audio-bt.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase3-audio-bt.sh"
