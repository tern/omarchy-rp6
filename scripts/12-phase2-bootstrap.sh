#!/usr/bin/env bash
# Phase 2A bootstrap on a live USB-C-connected RP6:
# 1. Sync system clock from host and enable systemd-timesyncd.
# 2. Apply the quiet Plymouth splash GRUB config if changed.
# 3. Connect WCN7850 Wi-Fi 7 (wlp1s0) interactively if offline.
# 4. Configure Omarchy aarch64 edge pacman repos and omarchy-keyring.
# 5. Upgrade system and install Hyprland 0.57 + Graphics/Input test tools.
# 6. Add user to video,render,input groups and install hyprland-rp6.lua.
# 7. Run Vulkan/GPU/firmware/input verification checks.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@172.16.42.1"
WIFI_SSID=""

usage() {
  echo "Usage: $0 [--wifi \"<SSID>\"]" >&2
  echo "Example: $0" >&2
  echo "         $0 --wifi \"MyWiFi\"" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --wifi)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --wifi requires an SSID argument" >&2
        usage
      fi
      WIFI_SSID="$2"
      shift 2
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

HOST_EPOCH="$(date -u +%s)"
"$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase2-bootstrap.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
trap 'rm -f /tmp/rp6-phase2-bootstrap.sh /tmp/pacman-rp6-edge.conf /tmp/hyprland-rp6.lua /tmp/grub-rp6.cfg /tmp/omarchy-keyring.pkg.tar.zst' EXIT

sudo -v

echo "=== [1/7] Syncing system clock ==="
sudo date -u -s "@$HOST_EPOCH"
sudo systemctl enable --now systemd-timesyncd
date

echo
echo "=== [2/7] Checking GRUB config (quiet Plymouth splash) ==="
if ! sudo cmp -s /tmp/grub-rp6.cfg /boot/EFI/BOOT/grub.cfg || \
  ! sudo cmp -s /tmp/grub-rp6.cfg /boot/grub/grub.cfg; then
  sudo mkdir -p /boot/EFI/BOOT /boot/grub
  sudo install -m 0644 /tmp/grub-rp6.cfg /boot/EFI/BOOT/grub.cfg
  sudo install -m 0644 /tmp/grub-rp6.cfg /boot/grub/grub.cfg
  sudo cmp /tmp/grub-rp6.cfg /boot/EFI/BOOT/grub.cfg
  sudo cmp /tmp/grub-rp6.cfg /boot/grub/grub.cfg
  echo "Updated GRUB configs (will take effect on next reboot)."
else
  echo "GRUB configs already up to date."
fi

echo
echo "=== [3/7] Checking Wi-Fi 7 (wlp1s0) connectivity ==="
if curl -fsSI --max-time 5 https://pkgs.omarchy.org/edge/aarch64/omarchy.db >/dev/null 2>&1; then
  echo "Already online: Omarchy edge repository is reachable."
else
  if [[ -z "${WIFI_SSID:-}" ]]; then
    echo "Scanning nearby Wi-Fi networks on wlp1s0..."
    nmcli -f SSID,SIGNAL,SECURITY,FREQ dev wifi list ifname wlp1s0 --rescan yes || true
    read -r -p "請輸入要連線的 Wi-Fi SSID: " WIFI_SSID
  fi
  if [[ -z "$WIFI_SSID" ]]; then
    echo "ERROR: Wi-Fi SSID cannot be empty." >&2
    exit 1
  fi
  sudo nmcli --ask dev wifi connect "$WIFI_SSID" ifname wlp1s0
  ip -br addr show wlp1s0
  curl -fsSI --max-time 10 https://pkgs.omarchy.org/edge/aarch64/omarchy.db >/dev/null
  echo "OK: Wi-Fi connected and Omarchy edge repository is reachable."
fi

echo
echo "=== [4/7] Configuring Omarchy aarch64 edge pacman & keyring ==="
if [[ ! -f /etc/pacman.conf.phase1.bak ]]; then
  sudo cp -a /etc/pacman.conf /etc/pacman.conf.phase1.bak
fi
printf 'Server = https://arm-mirror.omarchy.org/$arch/$repo\n' | sudo tee /etc/pacman.d/mirrorlist >/dev/null
if [[ ! -d /etc/pacman.d/gnupg ]]; then
  sudo pacman-key --init
fi
if ! pacman -Q omarchy-keyring >/dev/null 2>&1; then
  KEYRING_URL="https://pkgs.omarchy.org/edge/aarch64/omarchy-keyring-20261203-2-any.pkg.tar.zst"
  KEYRING_SHA="a931412ec90e676bba5c22d3a17435df47850e6e5664c23e24daec83446998ab"
  curl -fsSL "$KEYRING_URL" -o /tmp/omarchy-keyring.pkg.tar.zst
  echo "${KEYRING_SHA}  /tmp/omarchy-keyring.pkg.tar.zst" | sha256sum -c -
  sudo pacman -U --noconfirm /tmp/omarchy-keyring.pkg.tar.zst
fi
sudo pacman-key --populate archlinux archlinuxarm omarchy
sudo install -m 0644 /tmp/pacman-rp6-edge.conf /etc/pacman.conf

echo
echo "=== [5/7] Upgrading system & installing Phase 2 packages ==="
sudo pacman -Syu --noconfirm
sudo pacman -S --needed --noconfirm \
  hyprland \
  aquamarine \
  xdg-desktop-portal-hyprland \
  xdg-desktop-portal-gtk \
  foot \
  ttf-jetbrains-mono-nerd-basic \
  vulkan-tools \
  mesa-utils \
  evtest \
  grim \
  wl-clipboard \
  polkit

echo
echo "=== [6/7] Configuring user groups & Hyprland Lua config ==="
sudo usermod -aG video,render,input "$USER"
mkdir -p "$HOME/.config/hypr"
install -m 0644 /tmp/hyprland-rp6.lua "$HOME/.config/hypr/hyprland.lua"
echo "Verifying ~/.config/hypr/hyprland.lua..."
Hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua" || true

echo
echo "=== [7/7] Hardware verification checks ==="
echo "=== VULKAN SUMMARY ==="
vulkaninfo --summary || true
echo "=== GPU / WIFI / INPUT DMESG CHECK ==="
sudo dmesg | grep -iE 'adreno|zap|gmu|ath12k' | tail -n 25 || true
echo "=== INPUT DEVICES ==="
grep -E '^(N:|H:|P:)' /proc/bus/input/devices || true

echo
echo "=== PHASE 2A BOOTSTRAP COMPLETE ==="
echo "提示：video/render/input 群組變更會在下次登入或重開機後生效。"
REMOTE

echo "Uploading Phase 2 configs and bootstrap script to RP6..."
scp -o StrictHostKeyChecking=accept-new \
  "$WORKDIR/configs/pacman-rp6-edge.conf" \
  "$WORKDIR/configs/hyprland-rp6.lua" \
  "$WORKDIR/configs/grub-rp6.cfg" \
  "${RP6_TARGET}:/tmp/"
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-phase2-bootstrap.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "HOST_EPOCH=$HOST_EPOCH WIFI_SSID=$(printf '%q' "$WIFI_SSID") bash /tmp/rp6-phase2-bootstrap.sh"
