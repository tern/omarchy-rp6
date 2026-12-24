#!/usr/bin/env bash
# Safely flash a built image to a removable microSD card with explicit guardrails.
set -euo pipefail

IMG="${1:-}"
DEV="${2:-}"

if [[ -z "$IMG" || -z "$DEV" ]]; then
  echo "Usage: $0 <image.img> <target-block-device>" >&2
  echo "Example: $0 build/omarchy-rp6-phase1.img /dev/sda" >&2
  exit 1
fi

[[ -f "$IMG" ]] || { echo "ERROR: image not found: $IMG" >&2; exit 1; }
[[ -b "$DEV" ]] || { echo "ERROR: not a block device: $DEV" >&2; exit 1; }

# Refuse partition devices (require whole disk)
TYPE="$(lsblk -no TYPE "$DEV" | head -n1)"
[[ "$TYPE" == "disk" ]] || { echo "ERROR: $DEV is type '$TYPE', expected whole 'disk'" >&2; exit 1; }

# Refuse non-removable devices
RM="$(lsblk -no RM "$DEV" | head -n1 | tr -d ' ')"
TRAN="$(lsblk -no TRAN "$DEV" | head -n1 | tr -d ' ')"
if [[ "$RM" != "1" && "$TRAN" != "usb" && "$TRAN" != "mmc" ]]; then
  echo "ERROR: refusing to write to non-removable device $DEV (RM=$RM TRAN=$TRAN)" >&2
  exit 1
fi

# Refuse device containing root mount
if lsblk -no MOUNTPOINTS "$DEV" | grep -qxE '/|/home|/boot'; then
  echo "ERROR: $DEV contains an active system mountpoint!" >&2
  exit 1
fi

echo "Target device details:"
lsblk -o NAME,SIZE,MODEL,TRAN,RM,MOUNTPOINTS "$DEV"
echo
echo "Image to write: $IMG ($(du -h "$IMG" | cut -f1))"
echo "WARNING: ALL DATA on $DEV will be destroyed."
read -r -p "Type the exact device path ($DEV) to proceed: " CONFIRM
if [[ "$CONFIRM" != "$DEV" ]]; then
  echo "Aborted."
  exit 1
fi

# Unmount any mounted partitions on the target card
for p in $(lsblk -lnpo NAME "$DEV" | tail -n +2); do
  sudo umount "$p" 2>/dev/null || true
done

sudo dd if="$IMG" of="$DEV" bs=4M status=progress conv=fsync
sync
echo "Flashing complete: $DEV"
