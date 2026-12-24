#!/usr/bin/env bash
# Phase 4: Safely expand RP6 microSD OMARCHY_ROOT (/dev/mmcblkXp2) and live
# ext4 (or btrfs) filesystem online to occupy the full microSD capacity.
# Strictly refuses internal UFS (/dev/sd*) or unexpected partition layouts.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_HOST=""
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: ./scripts/19-phase4-expand-rootfs.sh [--host <ip-or-host>] [--dry-run]

Options:
  --host <ip>  Connect to RP6 at the specified IP/host instead of auto-detecting
               USB-C (172.16.42.1).
  --dry-run    Run all safety checks and show current/available capacity without
               modifying the partition table or filesystem.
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
    --dry-run)
      DRY_RUN=1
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

if [[ -z "$RP6_HOST" ]]; then
  if "$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only >/dev/null 2>&1; then
    RP6_HOST="172.16.42.1"
    echo "Using RP6 over USB-C debug link: $RP6_HOST"
  else
    echo "ERROR: RP6 USB-C debug link (172.16.42.1) is not reachable." >&2
    echo "Wake RP6 / reconnect the USB-C cable, or pass --host <rp6-wifi-ip>." >&2
    exit 1
  fi
fi

RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@${RP6_HOST}"

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-expand-rootfs.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
DRY_RUN="${1:-0}"
trap 'rm -f /tmp/rp6-expand-rootfs.sh' EXIT

sudo -v

to_gib() {
  awk -v b="$1" 'BEGIN { printf "%.2f GiB", b / 1073741824 }'
}

echo "=== [1/5] Detecting root device & verifying safety guards ==="
ROOT_SRC="$(findmnt -n -o SOURCE /)"
ROOT_DEV="${ROOT_SRC%%\[*}"
ROOT_FSTYPE="$(findmnt -n -o FSTYPE /)"

echo "Root source: $ROOT_SRC (device: $ROOT_DEV, fstype: $ROOT_FSTYPE)"

if [[ ! "$ROOT_DEV" =~ ^/dev/mmcblk[0-9]+p2$ ]]; then
  echo "ERROR: refusing to resize non-microSD or unexpected root device: $ROOT_DEV" >&2
  echo "Expected pattern: /dev/mmcblkNp2 (never /dev/sd* or internal UFS)." >&2
  exit 1
fi

DISK="${ROOT_DEV%p2}"
P1_DEV="${DISK}p1"

ROOT_LABEL="$(sudo blkid -s LABEL -o value "$ROOT_DEV" 2>/dev/null || true)"
P1_LABEL="$(sudo blkid -s LABEL -o value "$P1_DEV" 2>/dev/null || true)"
PTTYPE="$(sudo blkid -s PTTYPE -o value "$DISK" 2>/dev/null || true)"
PART_COUNT="$(sudo lsblk -n -o TYPE "$DISK" | awk '$1 == "part" { c++ } END { print c + 0 }')"

if [[ "$ROOT_LABEL" != "OMARCHY_ROOT" ]]; then
  echo "ERROR: expected $ROOT_DEV label 'OMARCHY_ROOT', got '$ROOT_LABEL'" >&2
  exit 1
fi
if [[ "$P1_LABEL" != "OMARCHY_ESP" ]]; then
  echo "ERROR: expected $P1_DEV label 'OMARCHY_ESP', got '$P1_LABEL'" >&2
  exit 1
fi
if [[ "$PTTYPE" != "gpt" ]]; then
  echo "ERROR: expected $DISK partition table type 'gpt', got '$PTTYPE'" >&2
  exit 1
fi
if [[ "$PART_COUNT" -ne 2 ]]; then
  echo "ERROR: expected exactly 2 partitions on $DISK, found $PART_COUNT" >&2
  exit 1
fi

echo "OK: safety checks passed ($DISK GPT, 2 partitions: OMARCHY_ESP + OMARCHY_ROOT)"
echo
echo "--- BEFORE: lsblk ---"
lsblk -p -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
echo "--- BEFORE: df ---"
df -h / /boot

BOOT_GRUB_BEFORE="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB before: $BOOT_GRUB_BEFORE"

echo
echo "=== [2/5] Calculating available unallocated space ==="
P2_NAME="$(basename "$ROOT_DEV")"
DISK_BYTES="$(sudo blockdev --getsize64 "$DISK")"
P2_START_BYTES="$(( $(cat "/sys/class/block/${P2_NAME}/start") * 512 ))"
P2_SIZE_BYTES="$(( $(cat "/sys/class/block/${P2_NAME}/size") * 512 ))"
FREE_BYTES="$(( DISK_BYTES - (P2_START_BYTES + P2_SIZE_BYTES) ))"

echo "Disk size:        $(to_gib "$DISK_BYTES") ($DISK_BYTES bytes)"
echo "Partition 2 size: $(to_gib "$P2_SIZE_BYTES") ($P2_SIZE_BYTES bytes)"
echo "Unallocated tail: $(to_gib "$FREE_BYTES") ($FREE_BYTES bytes)"

if [[ "$DRY_RUN" == "1" ]]; then
  echo
  echo "DRY-RUN COMPLETE: no changes made."
  exit 0
fi

echo
echo "=== [3/5] Expanding GPT partition 2 online ==="
MIN_GROW_BYTES=$(( 64 * 1024 * 1024 ))
if (( FREE_BYTES >= MIN_GROW_BYTES )); then
  DUMP_PATH="/var/tmp/rp6-gpt-pre-expand.dump"
  sudo sfdisk --dump "$DISK" | sudo tee "$DUMP_PATH" >/dev/null
  echo "Saved pre-resize GPT dump to $DUMP_PATH"
  sudo sfdisk --no-reread --relocate gpt-bak-std "$DISK"
  echo ", +" | sudo sfdisk --no-reread -N 2 "$DISK"
  sudo partx -u -n 2 "$DISK"
  sudo udevadm settle 2>/dev/null || sleep 1
else
  echo "Partition 2 already occupies full disk; skipping sfdisk."
fi

echo
echo "=== [4/5] Expanding live $ROOT_FSTYPE filesystem online ==="
case "$ROOT_FSTYPE" in
  ext4)
    sudo resize2fs "$ROOT_DEV"
    ;;
  btrfs)
    sudo btrfs filesystem resize max /
    ;;
  *)
    echo "ERROR: unsupported root filesystem type: $ROOT_FSTYPE" >&2
    exit 1
    ;;
esac

echo
echo "=== [5/5] Verifying partition table, filesystem, and GRUB ==="
sudo sfdisk --verify "$DISK"
echo "--- AFTER: lsblk ---"
lsblk -p -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
echo "--- AFTER: df ---"
df -h / /boot

BOOT_GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB after:  $BOOT_GRUB_AFTER"
if [[ "$BOOT_GRUB_BEFORE" == "$BOOT_GRUB_AFTER" ]]; then
  echo "OK: /boot/EFI/BOOT/grub.cfg untouched"
else
  echo "WARN: /boot/EFI/BOOT/grub.cfg changed!" >&2
  exit 1
fi

echo
echo "=== PHASE 4 ROOTFS EXPANSION COMPLETE ==="
REMOTE

echo "Uploading rootfs expansion script to RP6 ($RP6_HOST)..."
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-expand-rootfs.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-expand-rootfs.sh $DRY_RUN"
