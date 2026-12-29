#!/usr/bin/env bash
# Phase 3B polish: Protect RP6 mkinitcpio HOOKS/COMPRESSION from Omarchy
# drop-ins, authorize wheel users for NetworkManager in polkit (silencing the
# omarchy-polkit popup on boot), install missing Omarchy runtime companion
# packages (qt6-imageformats, bluez-tools, omarchy-power-profiles-daemon,
# python-gobject), and verify via live greetd restart or full reboot.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
MKINITCPIO_OVERRIDE="$WORKDIR/overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf"
POLKIT_NM_RULE="$WORKDIR/configs/polkit/50-rp6-networkmanager.rules"
POLKIT_SUSPEND_RULE="$WORKDIR/configs/polkit/50-rp6-suspend.rules"
BT_BDADDR_SCRIPT="$WORKDIR/overlay/usr/local/sbin/rp6-bt-bdaddr.sh"
RP6_HOST=""
DO_REBOOT=0

usage() {
  cat <<'EOF'
Usage: ./scripts/18-phase3-omarchy-polish.sh [--host <ip-or-host>] [--reboot]

Options:
  --host <ip>  Connect to RP6 at the specified IP/host instead of auto-detecting
               USB-C (172.16.42.1).
  --reboot     Reboot RP6 cleanly at the end instead of only restarting greetd.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --host requires an IP or hostname" >&2
        exit 1
      fi
      RP6_HOST="$2"
      shift 2
      ;;
    --reboot)
      DO_REBOOT=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

for f in "$MKINITCPIO_OVERRIDE" "$POLKIT_NM_RULE" "$POLKIT_SUSPEND_RULE" "$BT_BDADDR_SCRIPT"; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: missing required file: $f" >&2
    exit 1
  fi
done

if [[ -z "$RP6_HOST" ]]; then
  if "$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only >/dev/null 2>&1; then
    RP6_HOST="172.16.42.1"
    echo "Using RP6 over USB-C debug link: $RP6_HOST"
  else
    echo "ERROR: RP6 USB-C debug link (172.16.42.1) is not reachable." >&2
    echo "Connect USB-C or pass --host <rp6-wifi-ip>." >&2
    exit 1
  fi
fi

RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@${RP6_HOST}"

if ! ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 "$RP6_TARGET" true >/dev/null 2>&1; then
  if ! ping -c1 -W2 "$RP6_HOST" >/dev/null 2>&1; then
    echo "ERROR: RP6 is unreachable at $RP6_HOST (neither SSH nor ping responded)." >&2
    echo "Connect USB-C or pass --host <rp6-wifi-ip>." >&2
    exit 1
  fi
  echo "WARN: ping reached $RP6_HOST, continuing with interactive SSH..."
fi

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase3-polish.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
DO_REBOOT="${1:-0}"
trap 'rm -f /tmp/rp6-phase3-polish.sh /tmp/zz-rp6-hooks.conf /tmp/50-rp6-networkmanager.rules /tmp/50-rp6-suspend.rules /tmp/rp6-bt-bdaddr.sh' EXIT

sudo -v

echo "=== [1/6] Checking masked Omarchy pacman hooks & recording GRUB checksum ==="
sudo mkdir -p /etc/pacman.d/hooks
for hook in 90-omarchy-boot-splash.hook 91-omarchy-initcpio-rebuild.hook; do
  if [[ "$(readlink "/etc/pacman.d/hooks/$hook" 2>/dev/null || true)" != "/dev/null" ]]; then
    sudo ln -sfn /dev/null "/etc/pacman.d/hooks/$hook"
    echo "Re-masked /etc/pacman.d/hooks/$hook -> /dev/null"
  else
    echo "OK: /etc/pacman.d/hooks/$hook -> /dev/null"
  fi
done
BOOT_GRUB_BEFORE="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB before: $BOOT_GRUB_BEFORE"

echo
echo "=== [2/6] Installing mkinitcpio safety override (zz-rp6-hooks.conf) ==="
sudo install -Dm644 /tmp/zz-rp6-hooks.conf /etc/mkinitcpio.conf.d/zz-rp6-hooks.conf
MKINITCPIO_CHECK="$(bash -c '
  set -e
  source /etc/mkinitcpio.conf
  for f in /etc/mkinitcpio.conf.d/*.conf; do
    [[ -f "$f" ]] && source "$f"
  done
  printf "HOOKS=(%s)\n" "${HOOKS[*]}"
  printf "COMPRESSION=%s\n" "${COMPRESSION:-}"
')"
echo "$MKINITCPIO_CHECK"
EXPECTED_HOOKS="HOOKS=(base udev autodetect modconf keyboard keymap block filesystems fsck)"
if ! grep -Fxq "$EXPECTED_HOOKS" <<<"$MKINITCPIO_CHECK"; then
  echo "ERROR: effective HOOKS mismatch! Expected: $EXPECTED_HOOKS" >&2
  exit 1
fi
if ! grep -Fxq "COMPRESSION=gzip" <<<"$MKINITCPIO_CHECK"; then
  echo "ERROR: effective COMPRESSION mismatch! Expected: COMPRESSION=gzip" >&2
  exit 1
fi
echo "OK: effective mkinitcpio HOOKS and COMPRESSION verified"

echo
echo "=== [3/6] Installing NetworkManager and suspend polkit rules for wheel ==="
if [[ ! -d /etc/polkit-1/rules.d ]]; then
  sudo install -d -m 0750 -o root -g polkitd /etc/polkit-1/rules.d
fi
sudo install -m 0644 /tmp/50-rp6-networkmanager.rules /etc/polkit-1/rules.d/50-rp6-networkmanager.rules
sudo install -m 0644 /tmp/50-rp6-suspend.rules /etc/polkit-1/rules.d/50-rp6-suspend.rules
echo "Polkit rules dir perms: $(sudo stat -c '%a %U:%G %n' /etc/polkit-1/rules.d)"
sleep 1
NM_PERMS="$(nmcli general permissions)"
echo "$NM_PERMS"
for perm in \
  org.freedesktop.NetworkManager.network-control \
  org.freedesktop.NetworkManager.wifi.scan \
  org.freedesktop.NetworkManager.enable-disable-wifi \
  org.freedesktop.NetworkManager.settings.modify.system; do
  if ! awk -v p="$perm" '$1 == p && ($2 == "yes" || $2 == "是") { found = 1 } END { exit !found }' <<<"$NM_PERMS"; then
    echo "WARN: permission $perm is not 'yes' yet" >&2
  fi
done

echo
echo "=== [4/6] Installing missing Omarchy runtime companion packages ==="
# socat is not an omarchy package dependency, but omarchy-shell talks to the
# running shell through it. Without it, Super+Space > Apps closes and does nothing.
sudo pacman -S --needed --noconfirm \
  qt6-imageformats bluez-tools omarchy-power-profiles-daemon python-gobject socat
sudo systemctl enable --now power-profiles-daemon.service
systemctl --user reset-failed bt-agent.service 2>/dev/null || true
systemctl --user restart bt-agent.service 2>/dev/null || true
if [[ -d /usr/share/omarchy/migrations ]]; then
  mkdir -p "$HOME/.local/state/omarchy/migrations"
  for m in /usr/share/omarchy/migrations/*.sh; do
    [[ -f "$m" ]] && touch "$HOME/.local/state/omarchy/migrations/$(basename "$m")"
  done
  PENDING_COUNT="$(OMARCHY_PATH=/usr/share/omarchy /usr/share/omarchy/bin/omarchy-migrate --pending 2>/dev/null | wc -l || true)"
  echo "Pending Omarchy migrations after baseline seed: $PENDING_COUNT"
fi
if [[ ! -s "$HOME/.config/omarchy/language" ]] && command -v omarchy-language >/dev/null 2>&1; then
  if grep -Eq '^LANG=zh_TW(\.|$)' /etc/locale.conf 2>/dev/null; then
    OMARCHY_PATH=/usr/share/omarchy omarchy-language seed zh-TW || true
    echo "Seeded Omarchy UI language: zh-TW"
  fi
fi
sudo systemctl set-default graphical.target
echo "Default target: $(systemctl get-default)"
sudo install -Dm755 /tmp/rp6-bt-bdaddr.sh /usr/local/sbin/rp6-bt-bdaddr.sh
sudo systemctl reset-failed rp6-bt-bdaddr.service 2>/dev/null || true
sudo systemctl restart rp6-bt-bdaddr.service
bluetoothctl show | head -n 8 || true

echo
if [[ "$DO_REBOOT" == "1" ]]; then
  echo "=== [5/6] Verifying GRUB checksum before reboot ==="
  BOOT_GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
  echo "GRUB after:  $BOOT_GRUB_AFTER"
  if [[ "$BOOT_GRUB_BEFORE" != "$BOOT_GRUB_AFTER" ]]; then
    echo "ERROR: /boot/EFI/BOOT/grub.cfg changed unexpectedly! Aborting reboot." >&2
    exit 1
  fi
  echo "OK: /boot/EFI/BOOT/grub.cfg untouched"
  echo
  echo "=== [6/6] Rebooting RP6 into Omarchy 4.6.3 desktop ==="
  sudo systemctl reboot
  exit 0
fi

echo "=== [5/6] Restarting greetd & verifying clean Omarchy desktop ==="
RESTART_TS="$(date '+%Y-%m-%d %H:%M:%S')"
sudo rm -f /run/greetd.run
sudo systemctl restart greetd.service

USER_UID="$(id -u)"
SIG=""
WAYLAND_SOCK=""
for _ in $(seq 1 20); do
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

if [[ -n "$SIG" && -n "$WAYLAND_SOCK" ]]; then
  for _ in $(seq 1 15); do
    if ! pgrep -f "omarchy-startup-cover" >/dev/null 2>&1; then
      break
    fi
    sleep 1
  done
  sleep 2

  export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
  export HYPRLAND_INSTANCE_SIGNATURE="$SIG"
  export WAYLAND_DISPLAY="$WAYLAND_SOCK"

  echo "--- SYSTEM FAILED UNITS ---"
  systemctl --failed --no-pager || true
  echo "--- USER FAILED UNITS ---"
  systemctl --user --failed --no-pager || true
  echo "--- COMPANION SERVICES ---"
  echo "bt-agent.service: $(systemctl --user is-active bt-agent.service 2>/dev/null || true)"
  echo "power-profiles-daemon.service: $(systemctl is-active power-profiles-daemon.service 2>/dev/null || true)"
  echo "powerprofilesctl: $(powerprofilesctl get 2>/dev/null || true)"
  echo "--- HYPRCTL MONITORS ---"
  hyprctl monitors | grep -E "Monitor|1080x1920|scale|transform|dpmsStatus" || true
  echo "--- HYPRCTL LAYERS ---"
  hyprctl layers | grep -E "Monitor|namespace:" || true
  echo "--- USER JOURNAL CHECK (SINCE $RESTART_TS) ---"
  journalctl --user --since "$RESTART_TS" --no-pager | \
    grep -iE "Unsupported image format|PowerProfiles|screensaver-inhibit exitCode|bt-agent.*Failed|polkit" || \
    echo "CLEAN: no wallpaper/PPD/idle/bt-agent errors"
  echo "--- GRIM SCREENSHOT ---"
  rm -f /tmp/rp6-omarchy-desktop.png
  grim /tmp/rp6-omarchy-desktop.png && ls -lh /tmp/rp6-omarchy-desktop.png || true
else
  echo "WARN: Hyprland session not ready within 20s." >&2
  sudo journalctl -u greetd.service -n 40 --no-pager || true
fi

echo
echo "=== [6/6] Verifying RP6 /boot GRUB was not modified ==="
BOOT_GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB after:  $BOOT_GRUB_AFTER"
if [[ "$BOOT_GRUB_BEFORE" == "$BOOT_GRUB_AFTER" ]]; then
  echo "OK: /boot/EFI/BOOT/grub.cfg untouched"
else
  echo "WARN: /boot/EFI/BOOT/grub.cfg changed!" >&2
fi

echo
echo "=== PHASE 3B OMARCHY POLISH COMPLETE ==="
REMOTE

echo "Uploading mkinitcpio override, polkit rule, and polish script to RP6 ($RP6_HOST)..."
scp -o StrictHostKeyChecking=accept-new \
  "$MKINITCPIO_OVERRIDE" \
  "$POLKIT_NM_RULE" \
  "$POLKIT_SUSPEND_RULE" \
  "$BT_BDADDR_SCRIPT" \
  "${RP6_TARGET}:/tmp/"
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-phase3-polish.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase3-polish.sh $DO_REBOOT"

if [[ "$DO_REBOOT" == "0" ]]; then
  if scp -o StrictHostKeyChecking=accept-new "${RP6_TARGET}:/tmp/rp6-omarchy-desktop.png" "$WORKDIR/build/rp6-omarchy-desktop.png" 2>/dev/null; then
    echo "Saved screenshot to: $WORKDIR/build/rp6-omarchy-desktop.png"
    ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new "$RP6_TARGET" "rm -f /tmp/rp6-omarchy-desktop.png" || true
  fi
fi
