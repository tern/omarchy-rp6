#!/usr/bin/env bash
# Cross-compile RetroidPocket/linux (retroidpocket/v7.3) using Omarchy aarch64
# config.aarch64 overlaid with configs/kernel-rp6.fragment.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
KSRC="$WORKDIR/build/linux-rp6"
OUT="$WORKDIR/build/kernel-out"
CONFIG_URL="https://raw.githubusercontent.com/omacom/omarchy-pkgs/master/pkgbuilds/linux-omarchy-aarch64/config.aarch64"

# Preflight tool checks
for tool in aarch64-linux-gnu-gcc bc dtc pahole flex bison openssl git curl; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: missing required tool '$tool'" >&2
    echo "Install missing host packages with: sudo pacman -S --needed bc arch-install-scripts" >&2
    exit 1
  fi
done

mkdir -p "$WORKDIR/build"

if [[ ! -d "$KSRC" ]]; then
  git clone --depth=1 -b retroidpocket/v7.3 \
    https://github.com/RetroidPocket/linux.git "$KSRC"
fi

if [[ -d "$WORKDIR/patches/kernel" ]]; then
  for patch_file in "$WORKDIR/patches/kernel"/*.patch; do
    [[ -f "$patch_file" ]] || continue
    if git -C "$KSRC" apply --reverse --check "$patch_file" >/dev/null 2>&1; then
      echo "Patch already applied: $(basename "$patch_file")"
    else
      git -C "$KSRC" apply "$patch_file"
      echo "Applied patch: $(basename "$patch_file")"
    fi
  done
fi

if [[ ! -s "$WORKDIR/build/omarchy-config.aarch64" ]]; then
  curl -fsSL "$CONFIG_URL" -o "$WORKDIR/build/omarchy-config.aarch64"
fi

cp "$WORKDIR/build/omarchy-config.aarch64" "$KSRC/.config"

cd "$KSRC"
export ARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-

./scripts/kconfig/merge_config.sh -m .config "$WORKDIR/configs/kernel-rp6.fragment"
make olddefconfig

make -j"$(nproc)" Image modules qcom/qcs8550-retroidpocket-rp6.dtb

rm -rf "$OUT"
mkdir -p "$OUT/boot/dtbs/qcom"
cp arch/arm64/boot/Image "$OUT/boot/vmlinuz-linux-omarchy-rp6"
cp arch/arm64/boot/dts/qcom/qcs8550-retroidpocket-rp6.dtb "$OUT/boot/dtbs/qcom/"
make INSTALL_MOD_PATH="$OUT/usr" INSTALL_MOD_STRIP=1 modules_install

KREL="$(make -s kernelrelease)"
echo "Kernel build complete ($KREL): $OUT"
