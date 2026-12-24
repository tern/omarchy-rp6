#!/usr/bin/env bash
# Phase 4C: Install and verify native 4 KiB ARM64 Steam + FEX-Emu on RP6.
# Explicitly excludes Apple Silicon packages (omarchy-steam-fex, aurora-userpages,
# mesa-aurora-fex-guest) because QCS8550 runs native 4 KiB pages with Freedreno/Turnip.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
LOOKNFEEL_LUA="$WORKDIR/configs/omarchy-hypr/looknfeel.lua"
RP6_HOST=""
WITH_EMULATORS=0

usage() {
  cat <<'EOF'
Usage: ./scripts/21-phase4-steam-fex.sh [--host <ip-or-host>] [--with-emulators]

Options:
  --host <ip>       Connect to RP6 at the specified IP/host instead of auto-detecting
                    USB-C (172.16.42.1).
  --with-emulators  Also install native ARM64 RetroArch and PPSSPP.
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
    --with-emulators)
      WITH_EMULATORS=1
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

if [[ ! -f "$LOOKNFEEL_LUA" ]]; then
  echo "ERROR: missing required file: $LOOKNFEEL_LUA" >&2
  exit 1
fi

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

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase4-steam-fex.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
WITH_EMULATORS="${1:-0}"
trap 'rm -f /tmp/rp6-phase4-steam-fex.sh /tmp/looknfeel.lua' EXIT

sudo -n true 2>/dev/null || sudo -v

echo "=== [1/5] Verifying 4 KiB page size & recording GRUB checksum ==="
PAGESIZE="$(getconf PAGESIZE)"
echo "PAGESIZE=$PAGESIZE"
if [[ "$PAGESIZE" != "4096" ]]; then
  echo "ERROR: Expected native 4096-byte pages on QCS8550, got $PAGESIZE." >&2
  exit 1
fi
GRUB_BEFORE="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB before: $GRUB_BEFORE"

echo
echo "=== [2/5] Installing native ARM64 Steam, FEX-Emu, Gamescope & MangoHud ==="
echo "Note: Excluding Apple Silicon packages (omarchy-steam-fex, aurora-userpages, mesa-aurora-fex-guest)."
PKGS=(steam fex-emu fex-emu-rootfs-arch fex-emu-steam gamescope mangohud)
if [[ "$WITH_EMULATORS" == "1" ]]; then
  PKGS+=(retroarch ppsspp)
fi
sudo pacman -S --needed --noconfirm "${PKGS[@]}"

echo
echo "=== [3/5] Installing Steam floating window rule & reloading Hyprland ==="
mkdir -p "$HOME/.config/hypr"
install -m644 /tmp/looknfeel.lua "$HOME/.config/hypr/looknfeel.lua"
USER_UID="$(id -u)"
export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
SOCK_PATH="$(ls -t "${XDG_RUNTIME_DIR}"/hypr/*/.socket.sock 2>/dev/null | head -n 1 || true)"
if [[ -n "$SOCK_PATH" ]]; then
  export HYPRLAND_INSTANCE_SIGNATURE="$(basename "$(dirname "$SOCK_PATH")")"
  hyprctl reload || true
fi

echo
echo "=== [4/5] Verifying FEX-Emu, Steam & Vulkan/Turnip ==="
echo "--- /usr/bin/steam ---"
ls -la /usr/bin/steam
echo "--- fex-aurora compatibility tool ---"
ls -la /usr/share/steam/compatibilitytools.d/fex-aurora/
echo "--- FEXBash uname -m ---"
FEXBash -c 'uname -m' || true
echo "--- Host Vulkan (Turnip) ---"
if command -v vulkaninfo >/dev/null 2>&1; then
  vulkaninfo --summary 2>/dev/null | grep -iE "deviceName|driverName|driverInfo|apiVersion" | head -n 12 || true
else
  echo "(vulkaninfo not installed on host)"
fi
echo "--- Guest FEX Vulkan ---"
FEXBash -c 'if command -v vulkaninfo >/dev/null 2>&1; then vulkaninfo --summary 2>/dev/null | grep -iE "deviceName|driverName|apiVersion" | head -n 8; else echo "(vulkaninfo not in FEX RootFS)"; fi' || true
echo "--- System failed units ---"
systemctl --failed --no-pager || true

echo
echo "=== [5/5] Verifying GRUB checksum ==="
GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB after:  $GRUB_AFTER"
if [[ "$GRUB_BEFORE" != "$GRUB_AFTER" ]]; then
  echo "ERROR: /boot/EFI/BOOT/grub.cfg changed unexpectedly!" >&2
  exit 1
fi
echo "OK: /boot/EFI/BOOT/grub.cfg untouched"

echo
echo "=== PHASE 4C STEAM + FEX SETUP COMPLETE ==="
echo "Launch Steam on the desktop with: steam"
REMOTE

echo "Uploading looknfeel.lua and Phase 4C script to RP6 ($RP6_HOST)..."
scp -o StrictHostKeyChecking=accept-new "$LOOKNFEEL_LUA" "${RP6_TARGET}:/tmp/looknfeel.lua"
scp -o StrictHostKeyChecking=accept-new "$REMOTE_SCRIPT" "${RP6_TARGET}:/tmp/rp6-phase4-steam-fex.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase4-steam-fex.sh $WITH_EMULATORS"
