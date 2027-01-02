#!/usr/bin/env bash
# Deploy and verify RP6 Phase 5 gaming stack polish items:
#   1. microSD read-ahead (2048 KB), Mesa Turnip 8G shader cache, safe gamemode.ini,
#      Hyprland looknfeel.lua sync (RetroArch fullscreen + no_hardware_cursors),
#      and rp6-power-mode halfwidth slash fix.
#   2. Kernel NTSync (/dev/ntsync 0666) via modules-load.d and udev rule.
#   3. PipeWire-Pulse gaming anti-crackling buffers (RNNoise/Voxtype-safe).
#   4. Gamescope physical power button daemon (rp6-powerbuttond).
#   5. Thumbstick RGB CLI (rp6-rgb) + s2idle sleep hook + Decky RP6 Power Control integration.
set -euo pipefail

WORKDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RP6_HOST="${RP6_HOST:-172.16.42.1}"
SKIP_BUILD=0

usage() {
  cat <<'EOF'
Usage: ./scripts/28-phase5-gaming-polish.sh [options]

Options:
  --host <target>  SSH target for RP6 (default: 172.16.42.1 or $RP6_HOST).
  --skip-build     Skip local Decky plugin npm build.
  -h, --help       Show this help.
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --host)
      RP6_HOST="${2:?missing value for --host}"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

STAGE_LOCAL="$(mktemp -d)"
trap 'rm -rf "$STAGE_LOCAL"' EXIT

mkdir -p "$STAGE_LOCAL"
tar -C "$WORKDIR" -cf - \
  overlay/etc/udev/rules.d/60-rp6-io-scheduler.rules \
  overlay/etc/udev/rules.d/60-rp6-ntsync.rules \
  overlay/etc/modules-load.d/rp6-gaming.conf \
  overlay/etc/environment.d/20-rp6-mesa-cache.conf \
  overlay/etc/gamemode.ini \
  overlay/etc/pipewire/pipewire-pulse.conf.d/99-rp6-gaming-buffers.conf \
  overlay/etc/pacman.d/hooks/95-rp6-omarchy-launch-feedback.hook \
  overlay/usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh \
  overlay/usr/local/bin/rp6-powerbuttond \
  configs/omarchy-hypr/looknfeel.lua \
  | tar -C "$STAGE_LOCAL" -xf -

echo "Deploying RP6 gaming polish configs to ${RP6_HOST}..."
ssh -o BatchMode=yes "$RP6_HOST" 'rm -rf /tmp/rp6-gaming-polish && mkdir -p /tmp/rp6-gaming-polish'
tar -C "$STAGE_LOCAL" -cf - . | ssh -o BatchMode=yes "$RP6_HOST" 'tar -C /tmp/rp6-gaming-polish -xf -'

ssh -o BatchMode=yes "$RP6_HOST" '
set -euo pipefail
ROOT=/tmp/rp6-gaming-polish
trap "rm -rf \"$ROOT\"" EXIT
sudo pacman -S --needed --noconfirm gamemode

sudo install -Dm644 "$ROOT/overlay/etc/udev/rules.d/60-rp6-io-scheduler.rules" /etc/udev/rules.d/60-rp6-io-scheduler.rules
sudo install -Dm644 "$ROOT/overlay/etc/udev/rules.d/60-rp6-ntsync.rules" /etc/udev/rules.d/60-rp6-ntsync.rules
sudo install -Dm644 "$ROOT/overlay/etc/modules-load.d/rp6-gaming.conf" /etc/modules-load.d/rp6-gaming.conf
sudo install -Dm644 "$ROOT/overlay/etc/environment.d/20-rp6-mesa-cache.conf" /etc/environment.d/20-rp6-mesa-cache.conf
sudo install -Dm644 "$ROOT/overlay/etc/gamemode.ini" /etc/gamemode.ini
sudo install -Dm644 "$ROOT/overlay/etc/pipewire/pipewire-pulse.conf.d/99-rp6-gaming-buffers.conf" /etc/pipewire/pipewire-pulse.conf.d/99-rp6-gaming-buffers.conf
sudo install -Dm644 "$ROOT/overlay/etc/pacman.d/hooks/95-rp6-omarchy-launch-feedback.hook" /etc/pacman.d/hooks/95-rp6-omarchy-launch-feedback.hook
sudo install -Dm755 "$ROOT/overlay/usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh" /usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh
sudo /usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh
sudo install -Dm755 "$ROOT/overlay/usr/local/bin/rp6-powerbuttond" /usr/local/bin/rp6-powerbuttond
install -Dm644 "$ROOT/configs/omarchy-hypr/looknfeel.lua" "$HOME/.config/hypr/looknfeel.lua"

if getent group gamemode >/dev/null; then
  sudo usermod -aG gamemode "$USER"
fi

sudo modprobe ntsync
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=block --sysname-match=mmcblk0
sudo udevadm trigger --subsystem-match=misc --attr-match=name=ntsync
if systemctl --user show-environment >/dev/null 2>&1; then
  systemctl --user restart pipewire-pulse.service
else
  echo "WARN: no active user systemd bus; restart pipewire-pulse.service after login." >&2
fi
'

DECKY_ARGS=(--host "$RP6_HOST")
if (( SKIP_BUILD == 1 )); then
  DECKY_ARGS+=(--skip-build)
fi
"$WORKDIR/scripts/27-phase5-decky-power-control.sh" "${DECKY_ARGS[@]}"

echo "Verifying RP6 gaming polish on ${RP6_HOST}..."
ssh -o BatchMode=yes "$RP6_HOST" '
set -euo pipefail
test -c /dev/ntsync
python3 -c "import os; fd=os.open(\"/dev/ntsync\", os.O_RDWR); os.close(fd); print(\"ntsync: ok\")"
echo "mmcblk0 read_ahead_kb=$(cat /sys/block/mmcblk0/queue/read_ahead_kb)"
echo "mmcblk0 scheduler=$(cat /sys/block/mmcblk0/queue/scheduler)"
rp6-powerbuttond --check
rp6-powerbuttond --self-test
rp6-rgb status
systemctl --user is-active pipewire.service pipewire-pulse.service wireplumber.service
systemctl is-active plugin_loader.service
'
