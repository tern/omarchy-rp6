#!/usr/bin/env bash
# Rebuild Phase 1 image (--resume), refresh its SHA-256 file, and sync updated
# boot artifacts + mkinitcpio.conf onto an already-flashed RP6 microSD card.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
IMG="$WORKDIR/build/omarchy-rp6-phase1.img"
SYNC_ARGS=()
DEV=""

usage() {
  echo "Usage: $0 [--img path/to/image.img] [--no-power-off] <target-block-device>" >&2
  echo "Example: $0 /dev/sdc" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --img)
      IMG="${2:-}"
      shift 2
      ;;
    --no-power-off)
      SYNC_ARGS+=(--no-power-off)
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
[[ -f "$IMG" ]] || { echo "ERROR: image not found: $IMG" >&2; exit 1; }
[[ -b "$DEV" ]] || { echo "ERROR: not a block device: $DEV" >&2; exit 1; }

sudo -v

"$WORKDIR/scripts/04-build-sd-image.sh" --resume --out "$IMG"

IMG_DIR="$(dirname "$IMG")"
IMG_BASE="$(basename "$IMG")"
(
  cd "$IMG_DIR"
  sha256sum "$IMG_BASE" > "${IMG_BASE}.sha256"
  cat "${IMG_BASE}.sha256"
)

"$WORKDIR/scripts/06-sync-sd-boot.sh" --img "$IMG" "${SYNC_ARGS[@]}" "$DEV"
