#!/usr/bin/env bash
# Phase 4C: Install and verify native 4 KiB ARM64 Steam + FEX-Emu on RP6,
# plus an x86_64/i686 Turnip + Freedreno graphics overlay over
# fex-emu-rootfs-arch (Omarchy's Aurora FEX build sets -DBUILD_THUNKS=OFF,
# so guest Vulkan/OpenGL run directly against the mainline msm DRM kernel).
# Explicitly excludes Apple Silicon packages (omarchy-steam-fex,
# aurora-userpages, mesa-aurora-fex-guest).
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
LOOKNFEEL_LUA="$WORKDIR/configs/omarchy-hypr/looknfeel.lua"
FEX_SETUP_BIN="$WORKDIR/overlay/usr/local/sbin/rp6-fex-mesa-setup"
FEX_SERVICE="$WORKDIR/overlay/etc/systemd/system/rp6-fex-mesa.service"
FEX_ENV="$WORKDIR/overlay/etc/environment.d/60-rp6-fex.conf"
RP6_HOST=""
WITH_EMULATORS=0

FEX_GUEST_PKGS=(
  extra/vulkan-freedreno
  multilib/lib32-vulkan-freedreno
  extra/mesa
  multilib/lib32-mesa
  extra/libdisplay-info
  multilib/lib32-libdisplay-info
  extra/vulkan-mesa-implicit-layers
  multilib/lib32-vulkan-mesa-implicit-layers
)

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

for req in "$LOOKNFEEL_LUA" "$FEX_SETUP_BIN" "$FEX_SERVICE" "$FEX_ENV"; do
  if [[ ! -f "$req" ]]; then
    echo "ERROR: missing required file: $req" >&2
    exit 1
  fi
done

for tool in pacman curl bsdtar tar python3 ssh scp; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: missing required host tool: $tool" >&2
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

STAGE_LOCAL="$(mktemp -d "${TMPDIR:-/tmp}/rp6-phase4-fex.XXXXXX")"
trap 'rm -rf "$STAGE_LOCAL"' EXIT

echo "=== Building x86_64/i686 Turnip + Freedreno FEX layer on host ==="
PKG_DIR="$STAGE_LOCAL/pkgs"
LAYER_DIR="$STAGE_LOCAL/layer"
LAYER_TAR="$STAGE_LOCAL/rp6-fex-mesa-layer.tar.gz"
mkdir -p "$PKG_DIR" "$LAYER_DIR"

mapfile -t PKG_URLS < <(LC_ALL=C pacman -Sp "${FEX_GUEST_PKGS[@]}")
if [[ "${#PKG_URLS[@]}" -eq 0 ]]; then
  echo "ERROR: pacman -Sp returned no URLs for FEX guest graphics packages." >&2
  exit 1
fi

for url in "${PKG_URLS[@]}"; do
  pkg_file="$PKG_DIR/$(basename "$url")"
  if [[ "$url" == file://* ]]; then
    src_path="${url#file://}"
    cp "$src_path" "$pkg_file"
  else
    echo "Downloading $(basename "$url")..."
    curl -fsSL "$url" -o "$pkg_file"
  fi
  # Extract only runtime library/ICD/glvnd/drirc payload paths.
  bsdtar -xf "$pkg_file" -C "$LAYER_DIR" \
    --include='usr/lib' \
    --include='usr/lib/*' \
    --include='usr/lib32' \
    --include='usr/lib32/*' \
    --include='usr/share/vulkan' \
    --include='usr/share/vulkan/*' \
    --include='usr/share/glvnd' \
    --include='usr/share/glvnd/*' \
    --include='usr/share/drirc.d' \
    --include='usr/share/drirc.d/*' \
    2>/dev/null || true
done

if [[ ! -f "$LAYER_DIR/usr/lib/libvulkan_freedreno.so" ]]; then
  echo "ERROR: extracted layer missing usr/lib/libvulkan_freedreno.so" >&2
  exit 1
fi
if [[ ! -f "$LAYER_DIR/usr/lib32/libvulkan_freedreno.so" ]]; then
  echo "ERROR: extracted layer missing usr/lib32/libvulkan_freedreno.so" >&2
  exit 1
fi

cat >"$LAYER_DIR/graphics_provider.json" <<'JSON'
{
  "graphics_provider_v0": {
    "root": "./",
    "locales": false,
    "va_api": false,
    "vdpau": false,
    "architectures": {
      "x86_64-linux-gnu": {
        "dri": "/usr/lib/dri",
        "fallback_library_paths": ["/usr/lib"],
        "gconv": "/usr/lib/gconv"
      },
      "i386-linux-gnu": {
        "dri": "/usr/lib32/dri",
        "fallback_library_paths": ["/usr/lib32"],
        "gconv": "/usr/lib32/gconv"
      }
    }
  }
}
JSON

python3 -m json.tool "$LAYER_DIR/graphics_provider.json" >/dev/null
tar -C "$LAYER_DIR" -czf "$LAYER_TAR" .
echo "Layer tarball size: $(du -h "$LAYER_TAR" | cut -f1)"

REMOTE_SCRIPT="$STAGE_LOCAL/rp6-phase4-steam-fex.sh"
cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
WITH_EMULATORS="${1:-0}"
STAGE="/tmp/rp6-phase4-fex-stage"
trap 'rm -rf "$STAGE" /tmp/rp6-phase4-steam-fex.sh' EXIT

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
if ! locale -a | grep -ix 'en_US.utf8' >/dev/null; then
  sudo sed -i 's/^#[[:space:]]*en_US\.UTF-8[[:space:]]\+UTF-8[[:space:]]*$/en_US.UTF-8 UTF-8/' /etc/locale.gen
  sudo locale-gen
fi

echo
echo "=== [3/5] Deploying RP6 Turnip/Freedreno FEX graphics overlay & Hyprland rules ==="
sudo systemctl stop rp6-fex-mesa.service 2>/dev/null || true
sudo rm -rf /usr/share/guestos/rp6-fex-mesa-layer
sudo install -d -m 0755 /usr/share/guestos/rp6-fex-mesa-layer
sudo tar -xzf "$STAGE/rp6-fex-mesa-layer.tar.gz" -C /usr/share/guestos/rp6-fex-mesa-layer --no-same-owner
sudo install -Dm755 "$STAGE/rp6-fex-mesa-setup" /usr/local/sbin/rp6-fex-mesa-setup
sudo install -Dm644 "$STAGE/rp6-fex-mesa.service" /etc/systemd/system/rp6-fex-mesa.service
sudo install -Dm644 "$STAGE/60-rp6-fex.conf" /etc/environment.d/60-rp6-fex.conf
sudo systemctl daemon-reload
sudo systemctl enable --now rp6-fex-mesa.service

# ARM64 Steam only creates ~/.steam/sdkarm64; x86_64/i686 Linux games under FEX
# look for steamclient.so under ~/.steam/sdk64 and ~/.steam/sdk32.
mkdir -p "$HOME/.steam"
if [[ ! -d "$HOME/.steam/sdk64" || -L "$HOME/.steam/sdk64" ]]; then
  ln -sfn "$HOME/.local/share/Steam/linux64" "$HOME/.steam/sdk64"
fi
if [[ ! -d "$HOME/.steam/sdk32" || -L "$HOME/.steam/sdk32" ]]; then
  ln -sfn "$HOME/.local/share/Steam/linux32" "$HOME/.steam/sdk32"
fi

mkdir -p "$HOME/.config/hypr"
install -m644 "$STAGE/looknfeel.lua" "$HOME/.config/hypr/looknfeel.lua"
USER_UID="$(id -u)"
export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
export WAYLAND_DISPLAY="$(ls -t "${XDG_RUNTIME_DIR}"/wayland-* 2>/dev/null | grep -v '\.lock$' | head -n 1 | xargs -r basename || true)"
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
echo "--- /run/fex-emu/Config.json ---"
cat /run/fex-emu/Config.json
echo "--- FEXBash uname -m ---"
FEXBash -c 'uname -m'
echo "--- Guest Turnip driver check ---"
FEXBash -c 'file /usr/lib/libvulkan_freedreno.so /usr/lib32/libvulkan_freedreno.so 2>/dev/null || ls -la /usr/lib/libvulkan_freedreno.so /usr/lib32/libvulkan_freedreno.so'
echo "--- Host Vulkan (Turnip) ---"
if command -v vulkaninfo >/dev/null 2>&1; then
  vulkaninfo --summary 2>/dev/null | grep -iE "deviceName|driverName|driverInfo|apiVersion" | head -n 12 || true
else
  echo "(vulkaninfo not installed on host)"
fi
echo "--- Guest FEX Vulkan (Turnip) ---"
GUEST_VK="$(FEXBash -c 'vulkaninfo --summary' 2>&1 || true)"
echo "$GUEST_VK" | grep -iE "deviceName|driverName|driverInfo|apiVersion|ERROR|llvmpipe" | head -n 20 || true
if ! echo "$GUEST_VK" | grep -q 'Turnip Adreno'; then
  echo "ERROR: Guest FEX Vulkan did not expose Turnip Adreno!" >&2
  exit 1
fi
if echo "$GUEST_VK" | grep -qi 'llvmpipe'; then
  echo "ERROR: Guest FEX Vulkan unexpectedly fell back to llvmpipe!" >&2
  exit 1
fi
echo "OK: Guest FEX Vulkan exposes Turnip Adreno"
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

echo "Uploading Phase 4C files and FEX Turnip layer to RP6 ($RP6_HOST)..."
ssh -o StrictHostKeyChecking=accept-new "$RP6_TARGET" "rm -rf /tmp/rp6-phase4-fex-stage && mkdir -p /tmp/rp6-phase4-fex-stage"
scp -o StrictHostKeyChecking=accept-new \
  "$LOOKNFEEL_LUA" \
  "$FEX_SETUP_BIN" \
  "$FEX_SERVICE" \
  "$FEX_ENV" \
  "$LAYER_TAR" \
  "${RP6_TARGET}:/tmp/rp6-phase4-fex-stage/"
scp -o StrictHostKeyChecking=accept-new "$REMOTE_SCRIPT" "${RP6_TARGET}:/tmp/rp6-phase4-steam-fex.sh"

ssh -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase4-steam-fex.sh $WITH_EMULATORS"
