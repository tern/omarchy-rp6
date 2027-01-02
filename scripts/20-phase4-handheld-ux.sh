#!/usr/bin/env bash
# Phase 4B: Deploy handheld UX stack on RP6:
#   - Squeekboard Wayland OSK + rp6-osk-toggle (D-Bus sm.puri.OSK0)
#   - InputPlumber RP6 device override + desktop mouse/hotkey profile + rp6-input-mode
#   - s2idle default sleep mode (without touching /boot/EFI/BOOT/grub.cfg)
#   - RP6 fan curves and zram swap
#   - Omarchy Hyprland Lua overrides (autostart, bindings, looknfeel)
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_HOST=""
TEST_S2IDLE=0

usage() {
  cat <<'EOF'
Usage: ./scripts/20-phase4-handheld-ux.sh [--host <ip-or-host>] [--test-s2idle]

Options:
  --host <ip>    Connect to RP6 at the specified IP/host instead of auto-detecting
                 USB-C (172.16.42.1).
  --test-s2idle  Trigger a 6-second rtcwake s2idle suspend/resume check at the end.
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
    --test-s2idle)
      TEST_S2IDLE=1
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

REQUIRED_FILES=(
  "$WORKDIR/overlay/etc/inputplumber/devices.d/40-retroid_pocket6.yaml"
  "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-desktop.yaml"
  "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-nintendo-gamepad.yaml"
  "$WORKDIR/overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf"
  "$WORKDIR/overlay/etc/systemd/system/rp6-usb-gadget.service"
  "$WORKDIR/overlay/etc/systemd/system/service.d/90-rp6-no-watchdog.conf"
  "$WORKDIR/overlay/etc/pacman.d/hooks/95-rp6-omarchy-osk.hook"
  "$WORKDIR/overlay/usr/local/sbin/rp6-patch-omarchy-osk.sh"
  "$WORKDIR/overlay/etc/pacman.d/hooks/95-rp6-omarchy-launch-feedback.hook"
  "$WORKDIR/overlay/usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh"
  "$WORKDIR/overlay/etc/systemd/sleep.conf.d/10-rp6-s2idle.conf"
  "$WORKDIR/overlay/etc/tmpfiles.d/10-rp6-s2idle.conf"
  "$WORKDIR/overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle"
  "$WORKDIR/overlay/etc/udev/rules.d/99-rp6-gamepad.rules"
  "$WORKDIR/overlay/etc/udev/rules.d/90-rp6-backlight.rules"
  "$WORKDIR/overlay/etc/udev/rules.d/60-rp6-io-scheduler.rules"
  "$WORKDIR/overlay/etc/udev/rules.d/90-rp6-iio.rules"
  "$WORKDIR/overlay/usr/local/bin/rp6-osk-toggle"
  "$WORKDIR/overlay/usr/local/bin/rp6-input-mode"
  "$WORKDIR/overlay/usr/local/bin/rp6-fan-status"
  "$WORKDIR/overlay/usr/local/sbin/rp6-fand"
  "$WORKDIR/overlay/usr/local/bin/rp6-fan-mode"
  "$WORKDIR/overlay/usr/local/bin/rp6-gaming-mode"
  "$WORKDIR/overlay/usr/local/bin/rp6-launcher-toggle"
  "$WORKDIR/overlay/usr/local/bin/rp6-ui-scale"
  "$WORKDIR/overlay/usr/local/share/icons/rp6-launcher.svg"
  "$WORKDIR/overlay/usr/local/share/applications/rp6-launcher.desktop"
  "$WORKDIR/overlay/usr/local/share/applications/rp6-gaming-mode.desktop"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/manifest.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/BarWidget.qml"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/Launcher.qml"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/en.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-TW.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-CN.json"
  "$WORKDIR/overlay/etc/systemd/system/rp6-fand.service"
  "$WORKDIR/overlay/etc/sysctl.d/99-rp6-zram.conf"
  "$WORKDIR/overlay/etc/systemd/journald.conf.d/50-rp6-size.conf"
  "$WORKDIR/overlay/usr/local/bin/rp6-keyboard-theme"
  "$WORKDIR/overlay/usr/local/bin/rp6-ime-toggle"
  "$WORKDIR/overlay/usr/local/bin/rp6-ime-candidates"
  "$WORKDIR/overlay/usr/local/bin/rp6-osk-layout"
  "$WORKDIR/overlay/usr/local/bin/rp6-mirror"
  "$WORKDIR/overlay/etc/systemd/user/rp6-ime-candidates.service"
  "$WORKDIR/overlay/usr/local/share/rp6/hooks/50-rp6-keyboard"
  "$WORKDIR/overlay/usr/local/share/rp6/rime/default.custom.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/rime/bopomofo_tw.custom.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/us_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/us+split_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/tw_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/tw+split_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/tw+array_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/tw+array_split_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/terminal/us_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/terminal/us+split_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/terminal/tw_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/terminal/tw+split_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/terminal/tw+array_wide.yaml"
  "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/terminal/tw+array_split_wide.yaml"
  "$WORKDIR/overlay/etc/nftables.d/rp6-mirror-only.nft"
  "$WORKDIR/overlay/etc/systemd/system/rp6-mirror-firewall.service"
  "$WORKDIR/overlay/usr/local/bin/rp6-backlight"
  "$WORKDIR/overlay/etc/systemd/user/rp6-backlight.service"
  "$WORKDIR/overlay/usr/local/bin/rp6-screen-off"
  "$WORKDIR/overlay/usr/local/share/icons/rp6-screen-off.svg"
  "$WORKDIR/overlay/usr/local/share/applications/rp6-screen-off.desktop"
  "$WORKDIR/configs/omarchy-hypr/autostart.lua"
  "$WORKDIR/configs/omarchy-hypr/bindings.lua"
  "$WORKDIR/configs/omarchy-hypr/looknfeel.lua"
)
for f in "${REQUIRED_FILES[@]}"; do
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
    exit 1
  fi
  echo "WARN: ping reached $RP6_HOST, continuing with interactive SSH..."
fi

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase4-ux.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
TEST_S2IDLE="${1:-0}"
STAGE="/tmp/rp6-phase4-ux-stage"
trap 'rm -rf "$STAGE" /tmp/rp6-phase4-ux.sh' EXIT

sudo -n true 2>/dev/null || sudo -v

echo "=== [1/6] Recording GRUB checksum & installing handheld UX and zram packages ==="
GRUB_BEFORE="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB before: $GRUB_BEFORE"
sudo pacman -S --needed --noconfirm squeekboard libbsd inputplumber wayvnc gtk-layer-shell fcitx5-rime rime-bopomofo python zram-generator

echo
echo "=== [2/6] Installing InputPlumber configs, udev rules, s2idle config & helpers ==="
sudo install -Dm644 "$STAGE/40-retroid_pocket6.yaml" /etc/inputplumber/devices.d/40-retroid_pocket6.yaml
sudo install -Dm644 "$STAGE/rp6-desktop.yaml" /etc/inputplumber/profiles/rp6-desktop.yaml
sudo install -Dm644 "$STAGE/rp6-nintendo-gamepad.yaml" /etc/inputplumber/profiles/rp6-nintendo-gamepad.yaml
sudo install -Dm644 "$STAGE/99-rp6-gamepad.rules" /etc/udev/rules.d/99-rp6-gamepad.rules
sudo install -Dm644 "$STAGE/90-rp6-backlight.rules" /etc/udev/rules.d/90-rp6-backlight.rules
sudo install -Dm644 "$STAGE/60-rp6-io-scheduler.rules" /etc/udev/rules.d/60-rp6-io-scheduler.rules
sudo install -Dm644 "$STAGE/90-rp6-iio.rules" /etc/udev/rules.d/90-rp6-iio.rules
sudo rm -f /etc/udev/rules.d/60-omarchy-io-scheduler.rules
if ! grep -qE '^NoExtract[[:space:]]*=.*60-omarchy-io-scheduler\.rules' /etc/pacman.conf; then
  if grep -qE '^LocalFileSigLevel[[:space:]]*=' /etc/pacman.conf; then
    sudo sed -i '/^LocalFileSigLevel[[:space:]]*=/a NoExtract   = etc/udev/rules.d/60-omarchy-io-scheduler.rules' /etc/pacman.conf
  else
    sudo sed -i '/^\[options\]/a NoExtract   = etc/udev/rules.d/60-omarchy-io-scheduler.rules' /etc/pacman.conf
  fi
fi
sudo install -Dm644 "$STAGE/zz-rp6-hooks.conf" /etc/mkinitcpio.conf.d/zz-rp6-hooks.conf
sudo install -Dm644 "$STAGE/rp6-usb-gadget.service" /etc/systemd/system/rp6-usb-gadget.service
sudo install -Dm644 "$STAGE/90-rp6-no-watchdog.conf" /etc/systemd/system/service.d/90-rp6-no-watchdog.conf
sudo install -Dm755 "$STAGE/rp6-patch-omarchy-osk.sh" /usr/local/sbin/rp6-patch-omarchy-osk.sh
sudo install -Dm644 "$STAGE/95-rp6-omarchy-osk.hook" /etc/pacman.d/hooks/95-rp6-omarchy-osk.hook
sudo /usr/local/sbin/rp6-patch-omarchy-osk.sh
sudo install -Dm755 "$STAGE/rp6-patch-omarchy-launch-feedback.sh" /usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh
sudo install -Dm644 "$STAGE/95-rp6-omarchy-launch-feedback.hook" /etc/pacman.d/hooks/95-rp6-omarchy-launch-feedback.hook
sudo /usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh
if grep -qE '^LABEL=OMARCHY_ESP[[:space:]]+/boot[[:space:]]+vfat[[:space:]]+defaults,umask=0077[[:space:]]+0[[:space:]]+2' /etc/fstab; then
  sudo sed -i -E 's|^(LABEL=OMARCHY_ESP[[:space:]]+/boot[[:space:]]+vfat[[:space:]]+)defaults,umask=0077[[:space:]]+0[[:space:]]+2|\1defaults,umask=0077,noauto,x-systemd.automount,x-systemd.idle-timeout=60 0 0|' /etc/fstab
fi
sudo systemctl daemon-reload
sudo install -Dm644 "$STAGE/10-rp6-s2idle.conf.sleep" /etc/systemd/sleep.conf.d/10-rp6-s2idle.conf
sudo install -Dm644 "$STAGE/10-rp6-s2idle.conf.tmpfiles" /etc/tmpfiles.d/10-rp6-s2idle.conf
sudo install -Dm755 "$STAGE/rp6-s2idle-cpuidle" /usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle

sudo install -Dm755 "$STAGE/rp6-osk-toggle" /usr/local/bin/rp6-osk-toggle
sudo install -Dm755 "$STAGE/rp6-input-mode" /usr/local/bin/rp6-input-mode
sudo install -Dm755 "$STAGE/rp6-fan-status" /usr/local/bin/rp6-fan-status
sudo install -Dm755 "$STAGE/rp6-fand" /usr/local/sbin/rp6-fand
sudo install -Dm755 "$STAGE/rp6-fan-mode" /usr/local/bin/rp6-fan-mode
sudo install -Dm644 "$STAGE/rp6-fand.service" /etc/systemd/system/rp6-fand.service
# Defer zram sizing/algorithm to omarchy-settings's 90-omarchy.conf drop-in.
sudo rm -f /etc/systemd/zram-generator.conf
sudo install -Dm644 "$STAGE/99-rp6-zram.conf" /etc/sysctl.d/99-rp6-zram.conf
sudo install -Dm644 "$STAGE/50-rp6-size.conf" /etc/systemd/journald.conf.d/50-rp6-size.conf
sudo install -Dm755 "$STAGE/rp6-keyboard-theme" /usr/local/bin/rp6-keyboard-theme
sudo install -Dm755 "$STAGE/rp6-ime-toggle" /usr/local/bin/rp6-ime-toggle
sudo install -Dm755 "$STAGE/rp6-ime-candidates" /usr/local/bin/rp6-ime-candidates
sudo install -Dm755 "$STAGE/rp6-osk-layout" /usr/local/bin/rp6-osk-layout
sudo install -Dm755 "$STAGE/rp6-mirror" /usr/local/bin/rp6-mirror
sudo install -Dm644 "$STAGE/rp6-ime-candidates.service" /etc/systemd/user/rp6-ime-candidates.service
sudo systemctl --global enable rp6-ime-candidates.service
sudo install -Dm755 "$STAGE/50-rp6-keyboard" /usr/local/share/rp6/hooks/50-rp6-keyboard
sudo install -Dm644 "$STAGE/default.custom.yaml" /usr/local/share/rp6/rime/default.custom.yaml
sudo install -Dm644 "$STAGE/bopomofo_tw.custom.yaml" /usr/local/share/rp6/rime/bopomofo_tw.custom.yaml
mkdir -p "$HOME/.local/share/fcitx5/rime" "$HOME/.config/fcitx5"
ln -sfn /usr/local/share/rp6/rime/default.custom.yaml "$HOME/.local/share/fcitx5/rime/default.custom.yaml"
ln -sfn /usr/local/share/rp6/rime/bopomofo_tw.custom.yaml "$HOME/.local/share/fcitx5/rime/bopomofo_tw.custom.yaml"
if command -v rime_deployer >/dev/null 2>&1; then
  rime_deployer --build "$HOME/.local/share/fcitx5/rime" /usr/share/rime-data || true
fi
if [[ -f "$HOME/.config/fcitx5/profile" ]]; then
  if grep -q '^Name=chewing$' "$HOME/.config/fcitx5/profile" && ! grep -q '^Name=rime$' "$HOME/.config/fcitx5/profile"; then
    systemctl --user stop omarchy-fcitx5.service 2>/dev/null || true
    sed -i 's/^Name=chewing$/Name=rime/; s/^DefaultIM=chewing$/DefaultIM=rime/' "$HOME/.config/fcitx5/profile"
    systemctl --user start omarchy-fcitx5.service 2>/dev/null || true
  fi
fi
for kbd in us_wide.yaml us+split_wide.yaml tw_wide.yaml tw+split_wide.yaml tw+array_wide.yaml tw+array_split_wide.yaml; do
  sudo install -Dm644 "$STAGE/${kbd}" "/usr/local/share/rp6/squeekboard/keyboards/${kbd}"
  sudo install -Dm644 "$STAGE/terminal_${kbd}" "/usr/local/share/rp6/squeekboard/keyboards/terminal/${kbd}"
done
sudo install -Dm644 "$STAGE/rp6-mirror-only.nft" /etc/nftables.d/rp6-mirror-only.nft
sudo install -Dm644 "$STAGE/rp6-mirror-firewall.service" /etc/systemd/system/rp6-mirror-firewall.service
sudo systemctl daemon-reload
sudo systemctl enable --now rp6-mirror-firewall.service
mkdir -p "$HOME/.config/omarchy/hooks/theme-set.d" "$HOME/.local/share/squeekboard/keyboards/terminal" "$HOME/.local/state/rp6"
ln -sfn /usr/local/share/rp6/hooks/50-rp6-keyboard "$HOME/.config/omarchy/hooks/theme-set.d/50-rp6-keyboard"
for kbd in us_wide.yaml us+split_wide.yaml tw_wide.yaml tw+split_wide.yaml tw+array_wide.yaml tw+array_split_wide.yaml; do
  ln -sfn "/usr/local/share/rp6/squeekboard/keyboards/${kbd}" "$HOME/.local/share/squeekboard/keyboards/${kbd}"
  ln -sfn "/usr/local/share/rp6/squeekboard/keyboards/terminal/${kbd}" "$HOME/.local/share/squeekboard/keyboards/terminal/${kbd}"
done
if [[ ! -s "$HOME/.local/state/rp6/osk-layout-mode" ]]; then
  printf 'split\n' >"$HOME/.local/state/rp6/osk-layout-mode"
fi
/usr/local/bin/rp6-ime-toggle apply --quiet || true
/usr/local/bin/rp6-keyboard-theme --import || true
sudo install -Dm755 "$STAGE/rp6-backlight" /usr/local/bin/rp6-backlight
sudo install -Dm644 "$STAGE/rp6-backlight.service" /etc/systemd/user/rp6-backlight.service
sudo systemctl mask systemd-backlight@backlight:ae94000.dsi.0.service
sudo systemctl reset-failed 'systemd-backlight@backlight:ae94000.dsi.0.service' 2>/dev/null || true
sudo systemctl --global enable rp6-backlight.service
sudo install -Dm755 "$STAGE/rp6-screen-off" /usr/local/bin/rp6-screen-off
sudo install -Dm755 "$STAGE/rp6-gaming-mode" /usr/local/bin/rp6-gaming-mode
sudo install -Dm755 "$STAGE/rp6-launcher-toggle" /usr/local/bin/rp6-launcher-toggle
sudo install -Dm755 "$STAGE/rp6-ui-scale" /usr/local/bin/rp6-ui-scale
sudo install -Dm644 "$STAGE/rp6-screen-off.svg" /usr/local/share/icons/rp6-screen-off.svg
sudo install -Dm644 "$STAGE/rp6-screen-off.desktop" /usr/local/share/applications/rp6-screen-off.desktop
sudo install -Dm644 "$STAGE/rp6-launcher.svg" /usr/local/share/icons/rp6-launcher.svg
sudo install -Dm644 "$STAGE/rp6-launcher.desktop" /usr/local/share/applications/rp6-launcher.desktop
sudo install -Dm644 "$STAGE/rp6-gaming-mode.desktop" /usr/local/share/applications/rp6-gaming-mode.desktop
sudo update-desktop-database /usr/local/share/applications 2>/dev/null || true
if command -v omarchy-dock >/dev/null 2>&1; then
  OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" omarchy-dock pin rp6-screen-off || true
  OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" omarchy-dock pin rp6-launcher || true
fi

# Install RP6 handheld launcher Omarchy plugin as regular files (no symlinks).
PLUGIN_DST="$HOME/.config/omarchy/plugins/rp6.launcher"
rm -rf "$PLUGIN_DST"
install -d -m 0755 "$PLUGIN_DST/i18n"
install -m644 "$STAGE/plugin_manifest.json" "$PLUGIN_DST/manifest.json"
install -m644 "$STAGE/plugin_BarWidget.qml" "$PLUGIN_DST/BarWidget.qml"
install -m644 "$STAGE/plugin_Launcher.qml" "$PLUGIN_DST/Launcher.qml"
install -m644 "$STAGE/plugin_i18n_en.json" "$PLUGIN_DST/i18n/en.json"
install -m644 "$STAGE/plugin_i18n_zh-TW.json" "$PLUGIN_DST/i18n/zh-TW.json"
install -m644 "$STAGE/plugin_i18n_zh-CN.json" "$PLUGIN_DST/i18n/zh-CN.json"

mkdir -p "$HOME/.config/hypr"
install -m644 "$STAGE/autostart.lua" "$HOME/.config/hypr/autostart.lua"
install -m644 "$STAGE/bindings.lua" "$HOME/.config/hypr/bindings.lua"
install -m644 "$STAGE/looknfeel.lua" "$HOME/.config/hypr/looknfeel.lua"

sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=input --subsystem-match=misc --subsystem-match=backlight --subsystem-match=iio || true
sudo udevadm trigger --action=change --subsystem-match=block || true
sudo systemd-tmpfiles --create /etc/tmpfiles.d/10-rp6-s2idle.conf
echo "mem_sleep: $(cat /sys/power/mem_sleep)"

echo
echo "=== [3/6] Enabling InputPlumber service & verifying composite device ==="
sudo systemctl enable --now inputplumber.service
if systemctl list-unit-files inputplumber-suspend.service >/dev/null 2>&1; then
  sudo systemctl enable inputplumber-suspend.service || true
fi
sudo systemctl restart inputplumber.service
sleep 2
systemctl is-active inputplumber.service
echo "CompositeDevice tree:"
busctl tree --list org.shadowblip.InputPlumber 2>/dev/null | grep -E 'CompositeDevice|Target|Source' || true
if rp6-input-mode status; then
  rp6-input-mode desktop
  rp6-input-mode status
  rp6-input-mode gamepad
  rp6-input-mode status
  rp6-input-mode desktop
  rp6-input-mode status
  sudo journalctl -u inputplumber.service -n 20 --no-pager | grep -i "ERROR" || echo "CLEAN: no InputPlumber profile errors"
else
  echo "WARN: InputPlumber CompositeDevice0 not ready yet; inspect: sudo journalctl -u inputplumber.service -n 40" >&2
  sudo journalctl -u inputplumber.service -n 30 --no-pager || true
fi

echo
echo "=== [4/6] Reloading Hyprland & verifying Squeekboard OSK ==="
USER_UID="$(id -u)"
export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR}/bus"
systemctl --user daemon-reload && systemctl --user restart rp6-backlight.service rp6-ime-candidates.service || true
SOCK_PATH="$(ls -t "${XDG_RUNTIME_DIR}"/hypr/*/.socket.sock 2>/dev/null | head -n 1 || true)"
if [[ -n "$SOCK_PATH" ]]; then
  export HYPRLAND_INSTANCE_SIGNATURE="$(basename "$(dirname "$SOCK_PATH")")"
  export WAYLAND_DISPLAY="$(ls -t "${XDG_RUNTIME_DIR}"/wayland-* 2>/dev/null | grep -v '\.lock$' | head -n 1 | xargs -r basename || true)"
  hyprctl reload || true
  OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" omarchy-plugin-validate "$HOME/.config/omarchy/plugins/rp6.launcher"
  OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" omarchy-shell shell reloadPlugins >/dev/null 2>&1 || true
  sleep 0.5
  OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" omarchy-plugin-enable rp6.launcher || true
  OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" omarchy-bar put rp6.launcher --section left --after omarchy.menu || true
  rp6-osk-toggle show || true
  sleep 1
  echo "OSK status (after show): $(rp6-osk-toggle status)"
  hyprctl layers | grep -iE 'Monitor|namespace|squeek|osk|input' || true
  rp6-osk-toggle hide || true
  sleep 1
  echo "OSK status (after hide): $(rp6-osk-toggle status)"
else
  echo "WARN: No active Hyprland socket found; skipping live OSK toggle check." >&2
fi

echo
echo "=== [5/6] Verifying pwm-fan & thermal zones ==="
sudo systemctl daemon-reload
sudo systemctl restart systemd-journald
sudo systemctl start dev-zram0.swap
sudo sysctl -p /etc/sysctl.d/99-rp6-zram.conf
fan_was_active=false
if systemctl is-active --quiet rp6-fand.service; then
  fan_was_active=true
fi
sudo systemctl enable --now rp6-fand.service
if [[ "$fan_was_active" == true ]]; then
  sudo systemctl restart rp6-fand.service
fi
rp6-fan-mode status

echo
echo "=== [6/6] Verifying GRUB checksum & optionally scheduling s2idle test ==="
GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB after:  $GRUB_AFTER"
if [[ "$GRUB_BEFORE" != "$GRUB_AFTER" ]]; then
  echo "ERROR: /boot/EFI/BOOT/grub.cfg changed unexpectedly!" >&2
  exit 1
fi
echo "OK: /boot/EFI/BOOT/grub.cfg untouched"

if [[ "$TEST_S2IDLE" == "1" ]]; then
  TS="$(date '+%Y-%m-%d %H:%M:%S')"
  echo "$TS" >/tmp/rp6-s2idle-start-ts
  cat /proc/sys/kernel/random/boot_id >/tmp/rp6-s2idle-boot-id
  sudo rm -f /tmp/rp6-rtcwake.log
  echo "Scheduling detached 6s s2idle rtcwake test (timestamp: $TS)..."
  sudo systemd-run --unit="rp6-s2idle-test-$(date +%s)" --no-block \
    bash -c 'sleep 2; sync; rtcwake -m no -s 6 >/tmp/rp6-rtcwake.log 2>&1 && systemctl suspend -i >>/tmp/rp6-rtcwake.log 2>&1'
fi

echo "=== PHASE 4B HANDHELD UX SETUP COMPLETE ==="
REMOTE

STAGE_LOCAL="$(mktemp -d "${TMPDIR:-/tmp}/rp6-phase4-ux-stage.XXXXXX")"
trap 'rm -f "$REMOTE_SCRIPT"; rm -rf "$STAGE_LOCAL"' EXIT

cp "$WORKDIR/overlay/etc/inputplumber/devices.d/40-retroid_pocket6.yaml" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-desktop.yaml" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-nintendo-gamepad.yaml" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/udev/rules.d/99-rp6-gamepad.rules" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/udev/rules.d/90-rp6-backlight.rules" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/udev/rules.d/60-rp6-io-scheduler.rules" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/udev/rules.d/90-rp6-iio.rules" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/systemd/system/rp6-usb-gadget.service" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/systemd/system/service.d/90-rp6-no-watchdog.conf" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/pacman.d/hooks/95-rp6-omarchy-osk.hook" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/sbin/rp6-patch-omarchy-osk.sh" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/pacman.d/hooks/95-rp6-omarchy-launch-feedback.hook" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/sbin/rp6-patch-omarchy-launch-feedback.sh" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/systemd/sleep.conf.d/10-rp6-s2idle.conf" "$STAGE_LOCAL/10-rp6-s2idle.conf.sleep"
cp "$WORKDIR/overlay/etc/tmpfiles.d/10-rp6-s2idle.conf" "$STAGE_LOCAL/10-rp6-s2idle.conf.tmpfiles"
cp "$WORKDIR/overlay/usr/lib/systemd/system-sleep/rp6-s2idle-cpuidle" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-osk-toggle" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-input-mode" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-fan-status" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/sbin/rp6-fand" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-fan-mode" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-gaming-mode" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-launcher-toggle" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-ui-scale" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/icons/rp6-launcher.svg" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/applications/rp6-launcher.desktop" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/applications/rp6-gaming-mode.desktop" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/manifest.json" "$STAGE_LOCAL/plugin_manifest.json"
cp "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/BarWidget.qml" "$STAGE_LOCAL/plugin_BarWidget.qml"
cp "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/Launcher.qml" "$STAGE_LOCAL/plugin_Launcher.qml"
cp "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/en.json" "$STAGE_LOCAL/plugin_i18n_en.json"
cp "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-TW.json" "$STAGE_LOCAL/plugin_i18n_zh-TW.json"
cp "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-CN.json" "$STAGE_LOCAL/plugin_i18n_zh-CN.json"
cp "$WORKDIR/overlay/etc/systemd/system/rp6-fand.service" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/sysctl.d/99-rp6-zram.conf" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/systemd/journald.conf.d/50-rp6-size.conf" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-keyboard-theme" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-ime-toggle" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-ime-candidates" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-osk-layout" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-mirror" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/systemd/user/rp6-ime-candidates.service" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/rp6/hooks/50-rp6-keyboard" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/rp6/rime/default.custom.yaml" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/rp6/rime/bopomofo_tw.custom.yaml" "$STAGE_LOCAL/"
for kbd in us_wide.yaml us+split_wide.yaml tw_wide.yaml tw+split_wide.yaml tw+array_wide.yaml tw+array_split_wide.yaml; do
  cp "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/${kbd}" "$STAGE_LOCAL/${kbd}"
  cp "$WORKDIR/overlay/usr/local/share/rp6/squeekboard/keyboards/terminal/${kbd}" "$STAGE_LOCAL/terminal_${kbd}"
done
cp "$WORKDIR/overlay/etc/nftables.d/rp6-mirror-only.nft" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/systemd/system/rp6-mirror-firewall.service" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-backlight" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/etc/systemd/user/rp6-backlight.service" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/bin/rp6-screen-off" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/icons/rp6-screen-off.svg" "$STAGE_LOCAL/"
cp "$WORKDIR/overlay/usr/local/share/applications/rp6-screen-off.desktop" "$STAGE_LOCAL/"
cp "$WORKDIR/configs/omarchy-hypr/autostart.lua" "$STAGE_LOCAL/"
cp "$WORKDIR/configs/omarchy-hypr/bindings.lua" "$STAGE_LOCAL/"
cp "$WORKDIR/configs/omarchy-hypr/looknfeel.lua" "$STAGE_LOCAL/"

echo "Uploading Phase 4B handheld UX files to RP6 ($RP6_HOST)..."
ssh -o StrictHostKeyChecking=accept-new "$RP6_TARGET" "rm -rf /tmp/rp6-phase4-ux-stage && mkdir -p /tmp/rp6-phase4-ux-stage"
scp -o StrictHostKeyChecking=accept-new "$STAGE_LOCAL"/* "${RP6_TARGET}:/tmp/rp6-phase4-ux-stage/"
scp -o StrictHostKeyChecking=accept-new "$REMOTE_SCRIPT" "${RP6_TARGET}:/tmp/rp6-phase4-ux.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase4-ux.sh $TEST_S2IDLE"

if [[ "$TEST_S2IDLE" == "1" ]]; then
  echo
  echo "Waiting for RP6 to suspend (6s) and resume..."
  sleep 4
  RECONNECTED=0
  for _ in $(seq 1 35); do
    if ssh -o BatchMode=yes -o ConnectTimeout=2 "$RP6_TARGET" true >/dev/null 2>&1; then
      RECONNECTED=1
      break
    fi
    sleep 1
  done
  if [[ "$RECONNECTED" != "1" ]]; then
    echo "ERROR: RP6 did not reconnect within 35s after s2idle rtcwake test. Tap power button to wake." >&2
    exit 1
  fi
  echo "=== POST-S2IDLE RESUME CHECK ==="
  ssh -o BatchMode=yes -o ConnectTimeout=5 "$RP6_TARGET" '
    BEFORE_BOOT="$(cat /tmp/rp6-s2idle-boot-id 2>/dev/null || echo unknown)"
    AFTER_BOOT="$(cat /proc/sys/kernel/random/boot_id)"
    if [[ "$BEFORE_BOOT" == "$AFTER_BOOT" ]]; then
      echo "RESULT: TRUE S2IDLE RESUME (same boot_id: $AFTER_BOOT)"
    else
      echo "RESULT: REBOOTED DURING SUSPEND (before=$BEFORE_BOOT after=$AFTER_BOOT)"
    fi
    echo "--- rtcwake log ---"
    cat /tmp/rp6-rtcwake.log 2>/dev/null || echo "(no log)"
    echo "--- interfaces ---"
    ip -br addr
    echo "--- monitors ---"
    USER_UID="$(id -u)"
    export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
    SOCK_PATH="$(ls -t "${XDG_RUNTIME_DIR}"/hypr/*/.socket.sock 2>/dev/null | head -n 1 || true)"
    if [[ -n "$SOCK_PATH" ]]; then
      export HYPRLAND_INSTANCE_SIGNATURE="$(basename "$(dirname "$SOCK_PATH")")"
      hyprctl monitors | grep -E "Monitor|dpmsStatus" || true
    fi
    echo "--- journalctl suspend/resume ---"
    TS="$(cat /tmp/rp6-s2idle-start-ts 2>/dev/null || echo "1 minute ago")"
    journalctl -b --since "$TS" --no-pager | grep -iE "PM:|suspend|resume|s2idle|ath12k|wlp1s0|dwc3|msm|dsi|error|fail" | tail -n 60 || true
    rm -f /tmp/rp6-s2idle-start-ts /tmp/rp6-s2idle-boot-id
    rm -f /tmp/rp6-rtcwake.log 2>/dev/null || true
  '
fi
