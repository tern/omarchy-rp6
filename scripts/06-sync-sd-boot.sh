#!/usr/bin/env bash
# Quickly sync rebuilt boot artifacts (initramfs, GRUB cfg, kernel/DTB if changed)
# and mkinitcpio.conf from a Phase 1 image onto an already-flashed RP6 microSD card.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
IMG="$WORKDIR/build/omarchy-rp6-phase1.img"
GRUB_ONLY=0
POWER_OFF=1
DEV=""

usage() {
  echo "Usage: $0 [--img path/to/image.img] [--grub-only] [--no-power-off] <target-block-device>" >&2
  echo "Example: $0 /dev/sdc" >&2
  echo "         $0 --grub-only /dev/sdc" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --img)
      IMG="${2:-}"
      shift 2
      ;;
    --grub-only)
      GRUB_ONLY=1
      shift
      ;;
    --no-power-off)
      POWER_OFF=0
      shift
      ;;
    -h|--help)
      usage
      ;;
    -*)
      echo "ERROR: unknown option: $1" >&2
      usage
      ;;
    *)
      if [[ -n "$DEV" ]]; then
        echo "ERROR: unexpected argument: $1" >&2
        usage
      fi
      DEV="$1"
      shift
      ;;
  esac
done

[[ -n "$DEV" ]] || usage
if (( GRUB_ONLY )); then
  [[ -s "$WORKDIR/configs/grub-rp6.cfg" ]] || { echo "ERROR: grub config not found: $WORKDIR/configs/grub-rp6.cfg" >&2; exit 1; }
else
  [[ -f "$IMG" ]] || { echo "ERROR: image not found: $IMG" >&2; exit 1; }
fi
[[ -b "$DEV" ]] || { echo "ERROR: not a block device: $DEV" >&2; exit 1; }

# Guardrails: require whole removable disk with no active system mountpoints.
TYPE="$(lsblk -no TYPE "$DEV" | head -n1)"
[[ "$TYPE" == "disk" ]] || { echo "ERROR: $DEV is type '$TYPE', expected whole 'disk'" >&2; exit 1; }

RM="$(lsblk -no RM "$DEV" | head -n1 | tr -d ' ')"
TRAN="$(lsblk -no TRAN "$DEV" | head -n1 | tr -d ' ')"
if [[ "$RM" != "1" && "$TRAN" != "usb" && "$TRAN" != "mmc" ]]; then
  echo "ERROR: refusing to touch non-removable device $DEV (RM=$RM TRAN=$TRAN)" >&2
  exit 1
fi

if lsblk -no MOUNTPOINTS "$DEV" | grep -qxE '/|/home|/boot'; then
  echo "ERROR: $DEV contains an active system mountpoint!" >&2
  exit 1
fi

if [[ "$DEV" =~ [0-9]$ ]]; then
  ESP_PART="${DEV}p1"
  ROOT_PART="${DEV}p2"
else
  ESP_PART="${DEV}1"
  ROOT_PART="${DEV}2"
fi

[[ -b "$ESP_PART" && -b "$ROOT_PART" ]] || {
  echo "ERROR: expected partitions $ESP_PART and $ROOT_PART not found" >&2
  exit 1
}

ESP_LABEL="$(lsblk -no LABEL "$ESP_PART" | head -n1)"
ROOT_LABEL="$(lsblk -no LABEL "$ROOT_PART" | head -n1)"
if [[ "$ESP_LABEL" != "OMARCHY_ESP" || "$ROOT_LABEL" != "OMARCHY_ROOT" ]]; then
  echo "ERROR: unexpected labels on $DEV: p1='$ESP_LABEL' p2='$ROOT_LABEL'" >&2
  echo "Expected OMARCHY_ESP and OMARCHY_ROOT." >&2
  exit 1
fi

echo "Target RP6 microSD card:"
lsblk -p -o NAME,TYPE,SIZE,MODEL,TRAN,RM,FSTYPE,LABEL,MOUNTPOINTS "$DEV"
echo

sudo -v

# Unmount any auto-mounted partitions on the card and verify mountpoints are empty.
for part in "$ESP_PART" "$ROOT_PART"; do
  if [[ -n "$(lsblk -no MOUNTPOINTS "$part")" ]]; then
    udisksctl unmount -b "$part" 2>/dev/null || sudo umount "$part"
  fi
  if [[ -n "$(lsblk -no MOUNTPOINTS "$part")" ]]; then
    echo "ERROR: failed to unmount $part" >&2
    exit 1
  fi
done

TMP="$(mktemp -d)"
LOOP=""
CLEANED=0

cleanup() {
  if (( CLEANED )); then
    return 0
  fi
  CLEANED=1
  set +e
  sudo umount "$TMP/src_esp" "$TMP/dst_esp" "$TMP/dst_root" 2>/dev/null
  if [[ -n "$LOOP" ]]; then
    sudo losetup -d "$LOOP" 2>/dev/null
  fi
  rmdir "$TMP/src_esp" "$TMP/dst_esp" "$TMP/dst_root" "$TMP" 2>/dev/null
}
trap cleanup EXIT

if (( GRUB_ONLY )); then
  mkdir -p "$TMP/dst_esp"
  sudo mount "$ESP_PART" "$TMP/dst_esp"
  for rel in "EFI/BOOT/grub.cfg" "grub/grub.cfg"; do
    dst="$TMP/dst_esp/$rel"
    echo "Syncing ESP: $rel"
    sudo mkdir -p "$(dirname "$dst")"
    sudo cp "$WORKDIR/configs/grub-rp6.cfg" "$dst"
  done
  sync
  echo "Verifying synced grub.cfg files with cmp..."
  for rel in "EFI/BOOT/grub.cfg" "grub/grub.cfg"; do
    sudo cmp "$WORKDIR/configs/grub-rp6.cfg" "$TMP/dst_esp/$rel"
  done
  echo "GRUB SYNC & CMP OK"
else
  mkdir -p "$TMP/src_esp" "$TMP/dst_esp" "$TMP/dst_root"
  LOOP="$(sudo losetup --find --show --partscan --read-only "$IMG")"
  sudo mount -o ro "${LOOP}p1" "$TMP/src_esp"

  INITRAMFS="$TMP/src_esp/initramfs-linux-omarchy-rp6.img"
  [[ -s "$INITRAMFS" ]] || { echo "ERROR: missing initramfs in image" >&2; exit 1; }

  MODULES_SRC="$WORKDIR/build/kernel-out/usr/lib/modules"
  [[ -d "$MODULES_SRC" ]] || { echo "ERROR: kernel modules directory not found: $MODULES_SRC" >&2; exit 1; }
  KVER_DIR="$(find "$MODULES_SRC" -mindepth 1 -maxdepth 1 -type d | head -n1)"
  [[ -n "$KVER_DIR" && -s "$KVER_DIR/modules.dep" ]] || {
    echo "ERROR: valid kernel version directory with modules.dep not found under $MODULES_SRC" >&2
    exit 1
  }

  echo "Verifying required RP6 boot drivers (initramfs or built-in)..."
  INIT_LIST="$(lsinitcpio "$INITRAMFS")"
  BUILTIN_LIST="$KVER_DIR/modules.builtin"
  for mod in fixed.ko sdhci-msm.ko mmc_block.ko qnoc-sm8550.ko pinctrl-spmi-gpio.ko spmi-pmic-arb.ko; do
    if grep -Fq "/${mod}" <<< "$INIT_LIST"; then
      grep -F "/${mod}" <<< "$INIT_LIST"
    elif [[ -f "$BUILTIN_LIST" ]] && grep -Fq "/${mod}" "$BUILTIN_LIST"; then
      echo "  [built-in] $(grep -F "/${mod}" "$BUILTIN_LIST" | head -n1)"
    else
      echo "ERROR: required driver '${mod}' missing from both initramfs and modules.builtin!" >&2
      exit 1
    fi
  done

  sudo mount "$ESP_PART" "$TMP/dst_esp"
  sudo mount "$ROOT_PART" "$TMP/dst_root"

  SYNC_ESP_FILES=(
    "initramfs-linux-omarchy-rp6.img"
    "EFI/BOOT/grub.cfg"
    "grub/grub.cfg"
    "vmlinuz-linux-omarchy-rp6"
    "dtbs/qcom/qcs8550-retroidpocket-rp6.dtb"
  )

  for rel in "${SYNC_ESP_FILES[@]}"; do
    src="$TMP/src_esp/$rel"
    dst="$TMP/dst_esp/$rel"
    [[ -s "$src" ]] || { echo "ERROR: missing $rel in image ESP" >&2; exit 1; }
    if [[ ! -f "$dst" ]] || ! sudo cmp -s "$src" "$dst"; then
      echo "Syncing ESP: $rel"
      sudo mkdir -p "$(dirname "$dst")"
      sudo cp "$src" "$dst"
    fi
  done

  echo "Syncing ROOT: /etc/mkinitcpio.conf"
  sudo cp "$WORKDIR/configs/mkinitcpio-rp6.conf" "$TMP/dst_root/etc/mkinitcpio.conf"

  echo "Syncing ROOT: /usr/lib/modules/$(basename "$KVER_DIR")"
  sudo rm -rf "$TMP/dst_root/usr/lib/modules"
  sudo cp -a --no-preserve=ownership "$MODULES_SRC" "$TMP/dst_root/usr/lib/"
  sync

  echo "Verifying synced files with cmp..."
  for rel in "${SYNC_ESP_FILES[@]}"; do
    sudo cmp "$TMP/src_esp/$rel" "$TMP/dst_esp/$rel"
  done
  sudo cmp "$WORKDIR/configs/mkinitcpio-rp6.conf" "$TMP/dst_root/etc/mkinitcpio.conf"
  sudo cmp "$KVER_DIR/modules.dep" "$TMP/dst_root/usr/lib/modules/$(basename "$KVER_DIR")/modules.dep"
  echo "SYNC & CMP OK"
fi

# Unmount and detach loop before powering off the card reader.
cleanup

if (( POWER_OFF )); then
  udisksctl power-off -b "$DEV"
  echo "CARD POWERED OFF ($DEV) — 可安全拔卡"
else
  echo "Sync complete ($DEV left powered on due to --no-power-off)"
fi
