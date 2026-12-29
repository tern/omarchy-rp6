#!/usr/bin/env bash
# Build a Phase 1 bootable GPT microSD image for Retroid Pocket 6 (Omarchy aarch64 edge).
# Uses Stock UEFI (VOL-) + standalone GRUB AA64 + explicit qcs8550-retroidpocket-rp6.dtb.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
export LC_ALL=C
RESUME=0
SETUP_USER=0
RP6_USER="${RP6_USER:-${USER}}"
FS_TYPE="ext4"
IMG_SIZE="16G"
IMG="$WORKDIR/build/omarchy-rp6-phase1.img"
MNT="$WORKDIR/build/mnt"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --setup-user)
      SETUP_USER=1
      shift
      ;;
    --user)
      RP6_USER="${2:-}"
      shift 2
      ;;
    --resume)
      RESUME=1
      shift
      ;;
    --fs)
      FS_TYPE="${2:-}"
      shift 2
      ;;
    --size)
      IMG_SIZE="${2:-}"
      shift 2
      ;;
    --out)
      IMG="${2:-}"
      shift 2
      ;;
    *)
      echo "Usage: $0 [--resume] [--setup-user] [--user name] [--fs ext4|btrfs] [--size 16G] [--out path/to/image.img]" >&2
      exit 1
      ;;
  esac
done

[[ "$FS_TYPE" == "ext4" || "$FS_TYPE" == "btrfs" ]] || {
  echo "ERROR: --fs must be ext4 or btrfs (got: $FS_TYPE)" >&2
  exit 1
}

if (( RESUME )) && [[ "$FS_TYPE" != ext4 || ! -f "$IMG" || -L "$IMG" ]]; then
  echo "Resume requires an existing regular RP6 ext4 image." >&2
  exit 1
fi

# Preflight checks
if (( SETUP_USER )); then
  [[ "$RP6_USER" =~ ^[a-z_][a-z0-9_-]*$ && "$RP6_USER" != "root" ]] || {
    echo "ERROR: invalid non-root username for --user / RP6_USER: '$RP6_USER'" >&2
    exit 1
  }
  PUBKEY="$HOME/.ssh/id_ed25519.pub"
  [[ -t 0 && -r "$PUBKEY" ]] || {
    echo "Run from an interactive terminal with $PUBKEY available." >&2
    exit 1
  }
  PUBLIC_KEY="$(cat "$PUBKEY")"
  [[ "$PUBLIC_KEY" == "ssh-ed25519 "* && "$PUBLIC_KEY" != *$'\n'* ]] || {
    echo "Expected one Ed25519 public key." >&2
    exit 1
  }
  ssh-keygen -lf - <<< "$PUBLIC_KEY"
fi

for tool in pacstrap arch-chroot parted mkfs.vfat losetup qemu-aarch64-static pacman-key curl bsdtar gpg gpgconf flock; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: missing required tool '$tool'" >&2
    echo "Install missing host packages with: sudo pacman -S --needed bc arch-install-scripts" >&2
    exit 1
  fi
done

[[ "$FS_TYPE" == "ext4" ]] && command -v mkfs.ext4 >/dev/null
[[ "$FS_TYPE" == "btrfs" ]] && command -v mkfs.btrfs >/dev/null

for req in \
  "$WORKDIR/build/kernel-out/boot/vmlinuz-linux-omarchy-rp6" \
  "$WORKDIR/build/kernel-out/boot/dtbs/qcom/qcs8550-retroidpocket-rp6.dtb" \
  "$WORKDIR/build/audio-out/usr/lib/firmware/qcom/sm8550/SM8550-RetroidPocket-I2S-tplg.bin" \
  "$WORKDIR/firmware-staging/qcom/sm8550/retroidpocket/rp6/adsp.mbn"; do
  if [[ ! -s "$req" ]]; then
    echo "ERROR: missing build artifact: $req" >&2
    echo "Run scripts 01-extract-firmware.sh, 02-build-kernel.sh, and 03-build-audio.sh first." >&2
    exit 1
  fi
done

mkdir -p "$WORKDIR/build" "$MNT"
exec 9>"$WORKDIR/build/image.lock"
flock -n 9 || { echo "Another image build is running." >&2; exit 1; }
attached=""
if [[ -e "$IMG" ]]; then
  attached="$(sudo losetup -j "$IMG")"
fi
if mountpoint -q "$MNT" || [[ -n "$attached" ]]; then
  echo "Image or mount point still in use. Check findmnt and losetup before retrying." >&2
  exit 1
fi

# Bootstrap only the image keyring. Pin the archive and check the signing
# fingerprint published at https://archlinuxarm.org/about/package-signing.
KEYDIR="$(mktemp -d)"
trap 'rm -rf "$KEYDIR"' EXIT
if (( ! RESUME )); then
  curl -fsSL https://arm-mirror.omarchy.org/aarch64/core/archlinuxarm-keyring-20240419-2-any.pkg.tar.xz -o "$KEYDIR/arm.pkg"
  echo "3cb36869edfe413672a6e932cc55d7f8386e1a9d3b38663cfb3bc6fe0d146e21  $KEYDIR/arm.pkg" | sha256sum -c -
  bsdtar -xf "$KEYDIR/arm.pkg" -C "$KEYDIR" usr/share/pacman/keyrings
  ARM_KEYS="$KEYDIR/usr/share/pacman/keyrings"
  gpg --homedir "$KEYDIR" --with-colons --show-keys "$ARM_KEYS/archlinuxarm.gpg" |
    grep '^fpr:::::::::68B3537F39A313B3E574D06777193F152BDBE6A6:' >/dev/null
  truncate -s "$IMG_SIZE" "$IMG"
  parted -s "$IMG" \
    mklabel gpt \
    mkpart ESP fat32 1MiB 513MiB \
    set 1 esp on \
    mkpart ROOT "$FS_TYPE" 513MiB 100%
fi

GPG_DIR="$MNT/etc/pacman.d/gnupg"
cleanup() {
  local status=$?
  if mountpoint -q "$MNT"; then
    # pacman-key can leave an agent holding the image open after pacstrap exits.
    if sudo test -d "$GPG_DIR"; then
      sudo gpgconf --homedir "$GPG_DIR" --kill all || status=1
    fi
    sudo umount -R "$MNT" || status=1
  fi
  sudo losetup -d "$LOOP" || status=1
  rm -rf "$KEYDIR"
  if (( status == 0 )); then
    echo "Phase 1 image ready: $IMG"
  fi
  exit "$status"
}
LOOP="$(sudo losetup --find --show --partscan "$IMG")"
trap cleanup EXIT

if (( RESUME )); then
  if [[ "$(sudo blkid -s LABEL -o value "${LOOP}p1")" != OMARCHY_ESP ||
        "$(sudo blkid -s LABEL -o value "${LOOP}p2")" != OMARCHY_ROOT ]]; then
    echo "Unexpected RP6 partition labels." >&2
    exit 1
  fi
  sudo mount -t ext4 "${LOOP}p2" "$MNT"
  if ! grep -qx 'ID=archarm' "$MNT/usr/lib/os-release" ||
     ! grep -Fq '[ALPM] transaction completed' "$MNT/var/log/pacman.log" ||
     [[ ! -x "$MNT/usr/bin/mkinitcpio" || ! -x "$MNT/usr/bin/grub-install" ||
        ! -d "$MNT/usr/lib/grub/arm64-efi" || -e "$MNT/var/lib/pacman/db.lck" ]]; then
    echo "Incomplete Arch Linux ARM installation. Cannot resume." >&2
    exit 1
  fi
else
  sudo mkfs.vfat -F32 -n OMARCHY_ESP "${LOOP}p1"
  if [[ "$FS_TYPE" == "btrfs" ]]; then
    sudo mkfs.btrfs -f -L OMARCHY_ROOT "${LOOP}p2"
    sudo mount "${LOOP}p2" "$MNT"
    sudo btrfs subvolume create "$MNT/@"
    sudo btrfs subvolume create "$MNT/@home"
    sudo umount "$MNT"
    sudo mount -o subvol=@,compress=zstd:1,noatime "${LOOP}p2" "$MNT"
    sudo mkdir -p "$MNT/home"
    sudo mount -o subvol=@home,compress=zstd:1,noatime "${LOOP}p2" "$MNT/home"
  else
    sudo mkfs.ext4 -F -L OMARCHY_ROOT "${LOOP}p2"
    sudo mount "${LOOP}p2" "$MNT"
  fi
fi

sudo mkdir -p "$MNT/boot"
sudo mount "${LOOP}p1" "$MNT/boot"

if (( ! RESUME )); then
  echo "Running pacstrap (Omarchy aarch64 edge)..."
  sudo mkdir -p "$GPG_DIR"
  sudo pacman-key --gpgdir "$GPG_DIR" --init
  sudo pacman-key --gpgdir "$GPG_DIR" --populate-from "$ARM_KEYS" --populate archlinuxarm
  sudo pacman-key --gpgdir "$GPG_DIR" --populate omarchy
  # Keep host-specific Limine hooks out of the ARM transaction.
  sudo mkdir -p "$MNT/etc/pacman.d/hooks"
  sudo LC_ALL=C pacstrap -G -C "$WORKDIR/configs/pacman-rp6-edge.conf" "$MNT" \
    --hookdir "$MNT/etc/pacman.d/hooks" --gpgdir "$GPG_DIR" base archlinuxarm-keyring mkinitcpio systemd systemd-sysvcompat \
    networkmanager openssh sudo vim git iproute2 \
    linux-firmware-qcom linux-firmware-atheros \
    mesa vulkan-freedreno evtest grub
fi

echo "Installing RP6 kernel, DTB, audio, firmware, and overlay..."
# FAT32 cannot preserve Unix ownership or modes.
sudo cp -R "$WORKDIR/build/kernel-out/boot/." "$MNT/boot/"
for file in vmlinuz-linux-omarchy-rp6 dtbs/qcom/qcs8550-retroidpocket-rp6.dtb; do
  sudo cmp "$WORKDIR/build/kernel-out/boot/$file" "$MNT/boot/$file"
done
sudo cp -a --no-preserve=ownership "$WORKDIR/build/kernel-out/usr/lib/modules" "$MNT/usr/lib/"
sudo cp -a --no-preserve=ownership "$WORKDIR/build/audio-out/usr/." "$MNT/usr/"
sudo cp -a --no-preserve=ownership "$WORKDIR/firmware-staging/qcom" "$MNT/usr/lib/firmware/"
sudo cp -a --no-preserve=ownership "$WORKDIR/overlay/." "$MNT/"
sudo cp "$WORKDIR/configs/mkinitcpio-rp6.conf" "$MNT/etc/mkinitcpio.conf"

# fstab
if [[ "$FS_TYPE" == "btrfs" ]]; then
  sudo tee "$MNT/etc/fstab" >/dev/null <<'EOF'
LABEL=OMARCHY_ROOT  /      btrfs  subvol=@,compress=zstd:1,noatime,rw 0 0
LABEL=OMARCHY_ROOT  /home  btrfs  subvol=@home,compress=zstd:1,noatime,rw 0 0
LABEL=OMARCHY_ESP   /boot  vfat   defaults,umask=0077,noauto,x-systemd.automount,x-systemd.idle-timeout=60 0 0
EOF
else
  sudo tee "$MNT/etc/fstab" >/dev/null <<'EOF'
LABEL=OMARCHY_ROOT  /      ext4   defaults,noatime 0 1
LABEL=OMARCHY_ESP   /boot  vfat   defaults,umask=0077,noauto,x-systemd.automount,x-systemd.idle-timeout=60 0 0
EOF
fi

# Hostname, services, initramfs & standalone GRUB AA64
echo "omarchy-rp6" | sudo tee "$MNT/etc/hostname" >/dev/null
KVER="$(basename "$(echo "$MNT"/usr/lib/modules/7.3*)")"
sudo LC_ALL=C arch-chroot "$MNT" mkinitcpio -k "$KVER" -g /boot/initramfs-linux-omarchy-rp6.img
sudo arch-chroot "$MNT" systemctl enable NetworkManager sshd rp6-usb-gadget.service
sudo arch-chroot "$MNT" grub-install \
  --target=arm64-efi --efi-directory=/boot --bootloader-id=BOOT \
  --removable --no-nvram

sudo mkdir -p "$MNT/boot/EFI/BOOT" "$MNT/boot/grub"
sudo cp "$WORKDIR/configs/grub-rp6.cfg" "$MNT/boot/EFI/BOOT/grub.cfg"
sudo cp "$WORKDIR/configs/grub-rp6.cfg" "$MNT/boot/grub/grub.cfg"
sudo test -s "$MNT/boot/initramfs-linux-omarchy-rp6.img"
sudo test -s "$MNT/boot/EFI/BOOT/BOOTAA64.EFI"

if (( SETUP_USER )); then
  echo "Configuring $RP6_USER in the RP6 image..."
  sudo LC_ALL=C arch-chroot "$MNT" /bin/bash -s -- "$PUBLIC_KEY" "$RP6_USER" <<'SETUP'
set -euo pipefail
PUBKEY_VAL="$1"
TARGET_USER="$2"
if ! id "$TARGET_USER" >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G wheel "$TARGET_USER"
else
  usermod -aG wheel "$TARGET_USER"
fi
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
[[ "$(id -u "$TARGET_USER")" != 0 && "$TARGET_HOME" == "/home/$TARGET_USER" ]]
passwd -l root
install -d -m 0750 /etc/sudoers.d
printf '%s\n' '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-rp6-wheel
chmod 0440 /etc/sudoers.d/10-rp6-wheel
visudo -c

runuser -u "$TARGET_USER" -- /bin/bash -s -- "$PUBKEY_VAL" "$TARGET_HOME" <<'KEYS'
set -euo pipefail
umask 077
keyfile="$2/.ssh/authorized_keys"
mkdir -p "$2/.ssh"
chmod 0700 "$2/.ssh"
touch "$keyfile"
if ! grep -Fxq -- "$1" "$keyfile"; then
  if [[ -s "$keyfile" ]]; then printf '\n' >> "$keyfile"; fi
  printf '%s\n' "$1" >> "$keyfile"
fi
chmod 0600 "$keyfile"
ssh-keygen -lf "$keyfile"
KEYS

ln -sfn /usr/share/zoneinfo/Asia/Taipei /etc/localtime
need_locale_gen=0
for loc in en_US zh_TW; do
  if ! locale -a | grep -ix "${loc}.utf8" >/dev/null; then
    sed -i "s/^#[[:space:]]*${loc}\\.UTF-8[[:space:]]\\+UTF-8[[:space:]]*\$/${loc}.UTF-8 UTF-8/" /etc/locale.gen
    need_locale_gen=1
  fi
done
if [[ "$need_locale_gen" -eq 1 ]]; then
  locale-gen
  locale -a | grep -ix 'en_US.utf8'
  locale -a | grep -ix 'zh_TW.utf8'
fi
echo 'LANG=zh_TW.UTF-8' > /etc/locale.conf
systemctl --root=/ set-default multi-user.target
SETUP
  if ! sudo LC_ALL=C arch-chroot "$MNT" passwd -S "$RP6_USER" | grep -q "^${RP6_USER} P "; then
    echo "Set the RP6 login password for $RP6_USER (enter twice):"
    sudo LC_ALL=C arch-chroot "$MNT" passwd "$RP6_USER"
  fi
fi
