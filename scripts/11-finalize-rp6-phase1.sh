#!/usr/bin/env bash
# Clean up temporary Phase 1 diagnostics on a live USB-C-connected RP6,
# install the clean GRUB/mkinitcpio configs (with large TER16x32 console font
# and without drm.debug=0x1e), rebuild initramfs, and reboot into login:.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@172.16.42.1"
DTB_FILE="$WORKDIR/build/kernel-out/boot/dtbs/qcom/qcs8550-retroidpocket-rp6.dtb"
REBOOT=1

usage() {
  echo "Usage: $0 [--no-reboot]" >&2
  echo "Example: $0" >&2
  echo "         $0 --no-reboot" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-reboot)
      REBOOT=0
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

if [[ ! -f "$DTB_FILE" ]]; then
  echo "ERROR: missing RP6 device tree: $DTB_FILE" >&2
  exit 1
fi

"$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-finalize-remote.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
trap 'rm -f /tmp/rp6-finalize-remote.sh /tmp/grub-rp6.cfg /tmp/mkinitcpio-rp6.conf /tmp/qcs8550-retroidpocket-rp6.dtb' EXIT
sudo -v

echo "Removing temporary Phase 1 diagnostics and debug hooks..."
sudo systemctl disable --now rp6-drm-diag.service 2>/dev/null || true
sudo rm -f \
  /etc/systemd/system/rp6-drm-diag.service \
  /etc/systemd/system/multi-user.target.wants/rp6-drm-diag.service \
  /usr/local/sbin/rp6-drm-diag.sh \
  /var/log/rp6-drm-diag.txt \
  /etc/initcpio/hooks/rp6debug \
  /etc/initcpio/install/rp6debug \
  /tmp/rp6-kms-test \
  /tmp/rp6-wb-capture \
  /tmp/rp6-wb.ppm \
  /tmp/dmesg.txt \
  /tmp/dmesg-wb.txt \
  /tmp/kmsgdump \
  /tmp/kmsg-snap.txt

echo "Installing clean GRUB configs..."
sudo mkdir -p /boot/EFI/BOOT /boot/grub
sudo install -m 0644 /tmp/grub-rp6.cfg /boot/EFI/BOOT/grub.cfg
sudo install -m 0644 /tmp/grub-rp6.cfg /boot/grub/grub.cfg
sudo cmp /tmp/grub-rp6.cfg /boot/EFI/BOOT/grub.cfg
sudo cmp /tmp/grub-rp6.cfg /boot/grub/grub.cfg

echo "Installing RP6 device tree..."
sudo mkdir -p /boot/dtbs/qcom
sudo install -m 0644 /tmp/qcs8550-retroidpocket-rp6.dtb /boot/dtbs/qcom/qcs8550-retroidpocket-rp6.dtb
sudo cmp /tmp/qcs8550-retroidpocket-rp6.dtb /boot/dtbs/qcom/qcs8550-retroidpocket-rp6.dtb

if sudo cmp -s /tmp/mkinitcpio-rp6.conf /etc/mkinitcpio.conf; then
  echo "mkinitcpio.conf unchanged; skipping initramfs rebuild."
else
  echo "Installing clean /etc/mkinitcpio.conf..."
  sudo install -m 0644 /tmp/mkinitcpio-rp6.conf /etc/mkinitcpio.conf
  sudo cmp /tmp/mkinitcpio-rp6.conf /etc/mkinitcpio.conf

  KVER="$(uname -r)"
  echo "Rebuilding initramfs for $KVER..."
  sudo mkinitcpio -k "$KVER" -g /boot/initramfs-linux-omarchy-rp6.img
fi

rm -f /tmp/grub-rp6.cfg /tmp/mkinitcpio-rp6.conf /tmp/qcs8550-retroidpocket-rp6.dtb

sudo systemctl daemon-reload
echo "=== Failed systemd units ==="
systemctl --failed --no-pager || true
sync

if [[ "$REBOOT" == "1" ]]; then
  echo "Cleanup complete. Rebooting RP6 into clean omarchy-rp6 login: console..."
  rm -f /tmp/rp6-finalize-remote.sh
  sudo reboot
else
  echo "Cleanup complete (--no-reboot specified)."
fi
REMOTE

echo "Uploading clean configs, DTB, and remote script to RP6..."
scp -o StrictHostKeyChecking=accept-new \
  "$WORKDIR/configs/grub-rp6.cfg" \
  "$WORKDIR/configs/mkinitcpio-rp6.conf" \
  "$DTB_FILE" \
  "${RP6_TARGET}:/tmp/"
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-finalize-remote.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "REBOOT=$REBOOT bash /tmp/rp6-finalize-remote.sh"
