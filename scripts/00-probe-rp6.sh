#!/usr/bin/env bash
# Read-only hardware & boot probe against a live Retroid Pocket 6 running Armada OS.
set -euo pipefail

HOST="${1:-rp6}"
WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$WORKDIR/docs/rp6-live-probe.txt"

echo "Probing $HOST (read-only) -> $OUT"

ssh -o ConnectTimeout=10 "$HOST" '
echo "=== TIMESTAMP ==="
date -Is
echo "=== UNAME & MODEL ==="
uname -a
tr "\0" "\n" < /proc/device-tree/model 2>/dev/null; echo
tr "\0" " " < /proc/device-tree/compatible 2>/dev/null; echo
echo "=== CMDLINE ==="
cat /proc/cmdline
echo "=== OS RELEASE ==="
cat /etc/os-release 2>/dev/null
echo "=== LSBLK ==="
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL,MOUNTPOINTS
echo "=== BOOT / EFI ==="
find /boot -maxdepth 4 2>/dev/null | sort | head -n 120
echo "=== GRUB / LOADER CONFIGS ==="
for f in /boot/efi/EFI/*/grub.cfg /boot/grub2/grub.cfg /boot/grub/grub.cfg /boot/loader/entries/*; do
  if [[ -r "$f" ]]; then
    echo "--- $f ---"
    cat "$f"
  fi
done
echo "=== FIRMWARE qcom / ath12k ==="
find /usr/lib/firmware/qcom /usr/lib/firmware/ath12k/WCN7850 -maxdepth 5 2>/dev/null | sort -u | head -n 200
echo "=== APLAY & UCM2 ==="
aplay -l 2>/dev/null || true
find /usr/share/alsa/ucm2 -iname "*retroid*" -o -iname "*sm8550*" 2>/dev/null | sort
echo "=== INPUT DEVICES ==="
grep -E "^(I|N|H):" /proc/bus/input/devices 2>/dev/null || true
echo "=== DRM / POWER / THERMAL / LEDS ==="
ls /sys/class/drm/ 2>/dev/null || true
ls /sys/class/power_supply/ 2>/dev/null || true
ls /sys/class/thermal/ 2>/dev/null || true
ls /sys/class/leds/ 2>/dev/null | head -n 40 || true
cat /sys/power/mem_sleep 2>/dev/null || true
echo "=== LOADED MODULES (selected) ==="
lsmod | grep -iE "msm|panel|vtdr|ft5|rsinput|htr3212|aw88|wcd|ath12k|qca|sdhci|ufs|pmic|battmgr|fan|qcom" || true
' | tee "$OUT"

echo "Saved probe output to: $OUT"
