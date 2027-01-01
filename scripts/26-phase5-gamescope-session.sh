#!/usr/bin/env bash
# Phase 5: Deploy standalone Gamescope Gaming Mode session switching on RP6
# (Omarchy Hyprland desktop <-> standalone DRM gamescope + mangoapp + Steam Gamepad UI)
# while preserving Omarchy's native greetd, uwsm, Plymouth, and GRUB configuration.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_HOST=""
DEFAULT_SESSION=""

usage() {
  cat <<'EOF'
Usage: ./scripts/26-phase5-gamescope-session.sh [--host <ip-or-host>] [--default <desktop|gamescope>]

Options:
  --host <ip>        Connect to RP6 at the specified IP/host instead of auto-detecting
                     USB-C (172.16.42.1).
  --default <mode>   Set default boot session (desktop or gamescope). If omitted,
                     keeps the existing setting or initializes to desktop.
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
    --default)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --default requires desktop or gamescope" >&2
        exit 1
      fi
      case "$2" in
        desktop|gamescope)
          DEFAULT_SESSION="$2"
          ;;
        *)
          echo "ERROR: --default must be 'desktop' or 'gamescope'" >&2
          exit 1
          ;;
      esac
      shift 2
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
  "$WORKDIR/overlay/etc/udev/rules.d/70-rp6-deck-uhid.rules"
  "$WORKDIR/overlay/etc/modprobe.d/rp6-hid-steam.conf"
  "$WORKDIR/configs/polkit/50-rp6-inputplumber.rules"
  "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-gamescope.yaml"
  "$WORKDIR/overlay/usr/local/bin/rp6-input-mode"
  "$WORKDIR/overlay/usr/local/sbin/rp6-wifi-unpin-mac"
  "$WORKDIR/overlay/etc/systemd/system/NetworkManager.service.d/rp6-wifi-unpin-mac.conf"
  "$WORKDIR/overlay/etc/NetworkManager/dispatcher.d/10-rp6-wifi-unpin-mac"
  "$WORKDIR/overlay/etc/NetworkManager/conf.d/22-rp6-wifi-mac.conf"
  "$WORKDIR/overlay/usr/local/sbin/rp6-session-restart"
  "$WORKDIR/overlay/usr/local/bin/rp6-backlight"
  "$WORKDIR/overlay/etc/sudoers.d/50-rp6-session-restart"
  "$WORKDIR/overlay/etc/greetd/config-gamescope.toml"
  "$WORKDIR/overlay/usr/local/bin/rp6-session-launcher"
  "$WORKDIR/overlay/usr/local/bin/rp6-gamescope-session"
  "$WORKDIR/overlay/usr/local/bin/rp6-session-select"
  "$WORKDIR/overlay/usr/local/bin/steamos-session-select"
  "$WORKDIR/overlay/usr/local/share/applications/rp6-gamescope-mode.desktop"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/manifest.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/BarWidget.qml"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/Launcher.qml"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/en.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-TW.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-CN.json"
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

STAGE_LOCAL="$(mktemp -d "${TMPDIR:-/tmp}/rp6-phase5-gs.XXXXXX")"
trap 'rm -rf "$STAGE_LOCAL"' EXIT

REMOTE_SCRIPT="$STAGE_LOCAL/rp6-phase5-deploy.sh"
cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
DEFAULT_SESSION="${1:-}"
STAGE="/tmp/rp6-phase5-gs-stage"
trap 'rm -rf "$STAGE" /tmp/rp6-phase5-deploy.sh' EXIT

sudo -n true 2>/dev/null || sudo -v

echo "=== [1/6] Recording GRUB checksum ==="
GRUB_BEFORE="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB before: $GRUB_BEFORE"

echo
echo "=== [2/6] Verifying Gamescope, MangoHud, Steam, greetd & InputPlumber ==="
MISSING_PKGS=()
command -v gamescope >/dev/null 2>&1 || MISSING_PKGS+=(gamescope)
command -v mangoapp >/dev/null 2>&1 || MISSING_PKGS+=(mangohud)
if [[ "${#MISSING_PKGS[@]}" -gt 0 ]]; then
  sudo pacman -S --needed --noconfirm "${MISSING_PKGS[@]}"
fi
for bin in gamescope mangoapp steam greetd inputplumber; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "ERROR: required binary missing on RP6: $bin" >&2
    exit 1
  fi
done
echo "gamescope=$(gamescope --help 2>&1 | head -n 1)"

echo
echo "=== [3/6] Installing sudoers helper, InputPlumber deck-uhid rules & session scripts ==="
sudo install -Dm755 "$STAGE/rp6-session-restart" /usr/local/sbin/rp6-session-restart
sudo install -Dm755 "$STAGE/rp6-backlight" /usr/local/bin/rp6-backlight
sudo install -Dm755 "$STAGE/rp6-input-mode" /usr/local/bin/rp6-input-mode
sudo install -Dm644 "$STAGE/70-rp6-deck-uhid.rules" /etc/udev/rules.d/70-rp6-deck-uhid.rules
sudo install -Dm644 "$STAGE/rp6-hid-steam.conf" /etc/modprobe.d/rp6-hid-steam.conf
sudo install -Dm644 "$STAGE/50-rp6-inputplumber.rules" /etc/polkit-1/rules.d/50-rp6-inputplumber.rules
sudo install -Dm644 "$STAGE/rp6-gamescope.yaml" /etc/inputplumber/profiles/rp6-gamescope.yaml
sudo visudo -cf "$STAGE/50-rp6-session-restart"
sudo install -Dm440 "$STAGE/50-rp6-session-restart" /etc/sudoers.d/50-rp6-session-restart

sudo install -Dm755 "$STAGE/rp6-session-launcher" /usr/local/bin/rp6-session-launcher
sudo install -Dm755 "$STAGE/rp6-gamescope-session" /usr/local/bin/rp6-gamescope-session
sudo install -Dm755 "$STAGE/rp6-session-select" /usr/local/bin/rp6-session-select
sudo install -Dm755 "$STAGE/steamos-session-select" /usr/local/bin/steamos-session-select
sudo install -Dm644 "$STAGE/rp6-gamescope-mode.desktop" /usr/local/share/applications/rp6-gamescope-mode.desktop

if [[ -f "$STAGE/uhid.ko.zst" && -f "$STAGE/hid-steam.ko.zst" ]]; then
  echo "--- Installing patched uhid / hid-steam kernel modules ---"
  KREL="$(uname -r)"
  for mod in uhid.ko.zst hid-steam.ko.zst; do
    tmpko="$STAGE/${mod%.zst}"
    zstd -d -f "$STAGE/$mod" -o "$tmpko"
    ver="$(modinfo -F vermagic "$tmpko" | awk '{print $1}')"
    if [[ "$ver" != "$KREL" ]]; then
      echo "ERROR: $mod vermagic ($ver) does not match running kernel ($KREL)" >&2
      exit 1
    fi
    sudo install -Dm644 "$STAGE/$mod" "/lib/modules/${KREL}/kernel/drivers/hid/$mod"
    rm -f "$tmpko"
  done
  sudo depmod -a
  if lsmod | awk '{print $1}' | grep -qx 'hid_steam'; then
    refcnt="$(awk '$1=="hid_steam"{print $3}' /proc/modules)"
    if [[ "$refcnt" == "0" ]]; then
      sudo modprobe -r hid_steam || true
      sudo modprobe hid_steam
    else
      echo "NOTE: hid_steam is in use (refcnt=$refcnt); updated module takes effect on next reload/reboot."
    fi
  else
    sudo modprobe hid_steam
  fi
  if ! lsmod | awk '{print $1}' | grep -qx 'uhid'; then
    sudo modprobe uhid
  else
    echo "NOTE: uhid is already loaded; updated module takes effect on next reload/reboot."
  fi
else
  echo "NOTE: patched uhid/hid-steam modules not staged; skipping module install."
fi
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=hidraw || true

echo "--- Installing Wi-Fi MAC unpinning & ath12k NetworkManager fixes ---"
sudo install -Dm755 "$STAGE/rp6-wifi-unpin-mac" /usr/local/sbin/rp6-wifi-unpin-mac
sudo install -Dm644 "$STAGE/rp6-wifi-unpin-mac.conf" /etc/systemd/system/NetworkManager.service.d/rp6-wifi-unpin-mac.conf
sudo install -Dm755 "$STAGE/10-rp6-wifi-unpin-mac" /etc/NetworkManager/dispatcher.d/10-rp6-wifi-unpin-mac
sudo install -Dm644 "$STAGE/22-rp6-wifi-mac.conf" /etc/NetworkManager/conf.d/22-rp6-wifi-mac.conf
sudo systemctl daemon-reload
sudo /usr/local/sbin/rp6-wifi-unpin-mac
sudo nmcli general reload conf && sudo nmcli connection reload

echo
echo "=== [4/6] Syncing updated rp6.launcher plugin ==="
PLUGIN_DIR="$HOME/.config/omarchy/plugins/rp6.launcher"
mkdir -p "$PLUGIN_DIR/i18n"
install -m644 "$STAGE/manifest.json" "$PLUGIN_DIR/manifest.json"
install -m644 "$STAGE/BarWidget.qml" "$PLUGIN_DIR/BarWidget.qml"
install -m644 "$STAGE/Launcher.qml" "$PLUGIN_DIR/Launcher.qml"
install -m644 "$STAGE/en.json" "$PLUGIN_DIR/i18n/en.json"
install -m644 "$STAGE/zh-TW.json" "$PLUGIN_DIR/i18n/zh-TW.json"
install -m644 "$STAGE/zh-CN.json" "$PLUGIN_DIR/i18n/zh-CN.json"
if command -v omarchy-plugin-validate >/dev/null 2>&1; then
  omarchy-plugin-validate "$PLUGIN_DIR"
fi

echo
echo "=== [5/6] Configuring default session & greetd dispatcher ==="
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/rp6"
mkdir -p "$STATE_DIR"
if [[ -n "$DEFAULT_SESSION" ]]; then
  /usr/local/bin/rp6-session-select set-default "$DEFAULT_SESSION"
elif [[ ! -r "$STATE_DIR/default-session" ]]; then
  /usr/local/bin/rp6-session-select set-default desktop
fi

test -x /usr/local/bin/rp6-session-launcher
sudo -l -U "$USER" /usr/local/sbin/rp6-session-restart >/dev/null

# Substitute the target user in config-gamescope.toml while keeping greetd config clean.
sed "s/^user = \"omarchy\"$/user = \"$USER\"/" "$STAGE/config-gamescope.toml" >"$STAGE/greetd-config.toml"
sudo install -Dm644 "$STAGE/greetd-config.toml" /etc/greetd/config.toml
echo "--- /etc/greetd/config.toml ---"
cat /etc/greetd/config.toml

echo
echo "=== [6/6] Verifying GRUB checksum, services & session status ==="
GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB after:  $GRUB_AFTER"
if [[ "$GRUB_BEFORE" != "$GRUB_AFTER" ]]; then
  echo "ERROR: /boot/EFI/BOOT/grub.cfg changed unexpectedly!" >&2
  exit 1
fi
echo "OK: /boot/EFI/BOOT/grub.cfg untouched"
echo "--- System failed units ---"
systemctl --failed --no-pager
echo "--- User failed units ---"
systemctl --user --failed --no-pager || true
echo "--- rp6-session-select status ---"
/usr/local/bin/rp6-session-select status

echo
echo "=== PHASE 5 GAMESCOPE SESSION DEPLOYED ==="
REMOTE

echo "Uploading Phase 5 files to RP6 ($RP6_HOST)..."
ssh -o StrictHostKeyChecking=accept-new "$RP6_TARGET" "rm -rf /tmp/rp6-phase5-gs-stage && mkdir -p /tmp/rp6-phase5-gs-stage"
UPLOAD_FILES=(
  "$WORKDIR/overlay/etc/udev/rules.d/70-rp6-deck-uhid.rules"
  "$WORKDIR/overlay/etc/modprobe.d/rp6-hid-steam.conf"
  "$WORKDIR/configs/polkit/50-rp6-inputplumber.rules"
  "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-gamescope.yaml"
  "$WORKDIR/overlay/usr/local/bin/rp6-input-mode"
  "$WORKDIR/overlay/usr/local/sbin/rp6-wifi-unpin-mac"
  "$WORKDIR/overlay/etc/systemd/system/NetworkManager.service.d/rp6-wifi-unpin-mac.conf"
  "$WORKDIR/overlay/etc/NetworkManager/dispatcher.d/10-rp6-wifi-unpin-mac"
  "$WORKDIR/overlay/etc/NetworkManager/conf.d/22-rp6-wifi-mac.conf"
  "$WORKDIR/overlay/usr/local/sbin/rp6-session-restart"
  "$WORKDIR/overlay/usr/local/bin/rp6-backlight"
  "$WORKDIR/overlay/etc/sudoers.d/50-rp6-session-restart"
  "$WORKDIR/overlay/etc/greetd/config-gamescope.toml"
  "$WORKDIR/overlay/usr/local/bin/rp6-session-launcher"
  "$WORKDIR/overlay/usr/local/bin/rp6-gamescope-session"
  "$WORKDIR/overlay/usr/local/bin/rp6-session-select"
  "$WORKDIR/overlay/usr/local/bin/steamos-session-select"
  "$WORKDIR/overlay/usr/local/share/applications/rp6-gamescope-mode.desktop"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/manifest.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/BarWidget.qml"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/Launcher.qml"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/en.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-TW.json"
  "$WORKDIR/overlay/usr/local/share/rp6/plugins/rp6.launcher/i18n/zh-CN.json"
)
if [[ -f "$WORKDIR/build/hid-modules-out/uhid.ko.zst" && -f "$WORKDIR/build/hid-modules-out/hid-steam.ko.zst" ]]; then
  UPLOAD_FILES+=(
    "$WORKDIR/build/hid-modules-out/uhid.ko.zst"
    "$WORKDIR/build/hid-modules-out/hid-steam.ko.zst"
  )
fi
scp -o StrictHostKeyChecking=accept-new "${UPLOAD_FILES[@]}" "${RP6_TARGET}:/tmp/rp6-phase5-gs-stage/"
scp -o StrictHostKeyChecking=accept-new "$REMOTE_SCRIPT" "${RP6_TARGET}:/tmp/rp6-phase5-deploy.sh"

ssh -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase5-deploy.sh '$DEFAULT_SESSION'"
