#!/usr/bin/env bash
# Phase 3B: Install full native Omarchy 4.6.3 desktop on a live USB-C-connected
# RP6 while protecting RP6 /boot GRUB/initramfs, apply RP6 Hyprland overrides,
# enable greetd autologin on tty1, and capture a live screenshot.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@172.16.42.1"
MONITORS_LUA="$WORKDIR/configs/omarchy-hypr/monitors.lua"
INPUT_LUA="$WORKDIR/configs/omarchy-hypr/input.lua"
LOOKNFEEL_LUA="$WORKDIR/configs/omarchy-hypr/looknfeel.lua"
GREETD_CONF="$WORKDIR/overlay/etc/greetd/config.toml"
MKINITCPIO_OVERRIDE="$WORKDIR/overlay/etc/mkinitcpio.conf.d/zz-rp6-hooks.conf"
POLKIT_NM_RULE="$WORKDIR/configs/polkit/50-rp6-networkmanager.rules"
POLKIT_SUSPEND_RULE="$WORKDIR/configs/polkit/50-rp6-suspend.rules"

for f in "$MONITORS_LUA" "$INPUT_LUA" "$LOOKNFEEL_LUA" "$GREETD_CONF" "$MKINITCPIO_OVERRIDE" "$POLKIT_NM_RULE" "$POLKIT_SUSPEND_RULE"; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: missing required file: $f" >&2
    exit 1
  fi
done

"$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase3-omarchy.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
trap 'rm -f /tmp/rp6-phase3-omarchy.sh /tmp/monitors.lua /tmp/input.lua /tmp/looknfeel.lua /tmp/config.toml /tmp/zz-rp6-hooks.conf /tmp/50-rp6-networkmanager.rules /tmp/50-rp6-suspend.rules' EXIT

sudo -v

echo "=== [1/6] Protecting RP6 /boot GRUB & initramfs from Omarchy hooks ==="
sudo mkdir -p /etc/pacman.d/hooks
sudo ln -sfn /dev/null /etc/pacman.d/hooks/90-omarchy-boot-splash.hook
sudo ln -sfn /dev/null /etc/pacman.d/hooks/91-omarchy-initcpio-rebuild.hook
sudo install -Dm644 /tmp/zz-rp6-hooks.conf /etc/mkinitcpio.conf.d/zz-rp6-hooks.conf
if [[ ! -d /etc/polkit-1/rules.d ]]; then
  sudo install -d -m 0750 -o root -g polkitd /etc/polkit-1/rules.d
fi
sudo install -m 0644 /tmp/50-rp6-networkmanager.rules /etc/polkit-1/rules.d/50-rp6-networkmanager.rules
sudo install -m 0644 /tmp/50-rp6-suspend.rules /etc/polkit-1/rules.d/50-rp6-suspend.rules
BOOT_GRUB_BEFORE="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB before: $BOOT_GRUB_BEFORE"

echo
echo "=== [2/6] Installing full native Omarchy & greetd-agreety ==="
# socat is not an omarchy package dependency, but omarchy-shell talks to the
# running shell through it. Without it, Super+Space > Apps closes and does nothing.
sudo pacman -S --needed --noconfirm \
  omarchy greetd-agreety qt6-imageformats bluez-tools \
  omarchy-power-profiles-daemon python-gobject socat
sudo systemctl enable --now power-profiles-daemon.service

echo
echo "=== [3/6] Seeding Omarchy user configs & applying RP6 overrides ==="
mkdir -p "$HOME/.config/hypr"
if [[ -f "$HOME/.config/hypr/hyprland.lua" && ! -f "$HOME/.config/hypr/hyprland.phase2.lua.bak" ]]; then
  cp -a "$HOME/.config/hypr/hyprland.lua" "$HOME/.config/hypr/hyprland.phase2.lua.bak"
fi
cp -a /usr/share/omarchy/config/hypr/* "$HOME/.config/hypr/"

if [[ ! -d "$HOME/.config/omarchy" && -d /usr/share/omarchy/config/omarchy ]]; then
  cp -a /usr/share/omarchy/config/omarchy "$HOME/.config/omarchy"
fi
if [[ ! -d "$HOME/.config/foot" && -d /usr/share/omarchy/config/foot ]]; then
  cp -a /usr/share/omarchy/config/foot "$HOME/.config/foot"
fi
if [[ ! -d "$HOME/.config/xdg-desktop-portal" && -d /usr/share/omarchy/config/xdg-desktop-portal ]]; then
  cp -a /usr/share/omarchy/config/xdg-desktop-portal "$HOME/.config/xdg-desktop-portal"
fi

install -m 0644 /tmp/monitors.lua "$HOME/.config/hypr/monitors.lua"
install -m 0644 /tmp/input.lua "$HOME/.config/hypr/input.lua"
install -m 0644 /tmp/looknfeel.lua "$HOME/.config/hypr/looknfeel.lua"

if [[ ! -e "$HOME/.config/omarchy/current/theme" ]]; then
  mkdir -p "$HOME/.config/omarchy/current"
  OMARCHY_PATH=/usr/share/omarchy PATH="/usr/share/omarchy/bin:$PATH" \
    omarchy-theme-set catppuccin || true
  if [[ ! -e "$HOME/.config/omarchy/current/theme" && -d /usr/share/omarchy/themes/catppuccin ]]; then
    ln -sfn /usr/share/omarchy/themes/catppuccin "$HOME/.config/omarchy/current/theme"
  fi
fi

if [[ -d /usr/share/omarchy/migrations ]]; then
  mkdir -p "$HOME/.local/state/omarchy/migrations"
  for m in /usr/share/omarchy/migrations/*.sh; do
    [[ -f "$m" ]] && touch "$HOME/.local/state/omarchy/migrations/$(basename "$m")"
  done
fi

echo "Verifying ~/.config/hypr/hyprland.lua..."
OMARCHY_PATH=/usr/share/omarchy Hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua" || true

echo
echo "=== [4/6] Configuring greetd autologin on tty1 ==="
if [[ ! -x /usr/share/omarchy/default/splash/login-session ]]; then
  echo "WARN: /usr/share/omarchy/default/splash/login-session not found; falling back to /usr/bin/start-hyprland"
  sed -i 's|/usr/share/omarchy/default/splash/login-session|/usr/bin/start-hyprland|' /tmp/config.toml
fi
sed -i "s/^user = \"omarchy\"$/user = \"$USER\"/" /tmp/config.toml
sudo install -Dm644 /tmp/config.toml /etc/greetd/config.toml
sudo systemctl stop rp6-hyprland-test.service 2>/dev/null || true
sudo systemctl reset-failed rp6-hyprland-test.service 2>/dev/null || true
sudo systemctl disable --now getty@tty1.service 2>/dev/null || true
sudo systemctl enable greetd.service
sudo systemctl set-default graphical.target
sudo rm -f /run/greetd.run
sudo systemctl restart greetd.service

echo
echo "=== [5/6] Waiting for live Omarchy Hyprland + Quickshell session ==="
USER_UID="$(id -u)"
SIG=""
WAYLAND_SOCK=""
for _ in $(seq 1 15); do
  SOCK_PATH="$(ls -t "/run/user/${USER_UID}"/hypr/*/.socket.sock 2>/dev/null | head -n 1 || true)"
  if [[ -n "$SOCK_PATH" ]]; then
    SIG="$(basename "$(dirname "$SOCK_PATH")")"
  fi
  WAYLAND_SOCK="$(ls -t "/run/user/${USER_UID}"/wayland-* 2>/dev/null | grep -v '\.lock$' | head -n 1 | xargs -r basename || true)"
  if [[ -n "$SIG" && -n "$WAYLAND_SOCK" ]]; then
    break
  fi
  sleep 1
done

if [[ -n "$SIG" && -n "$WAYLAND_SOCK" ]]; then
  sleep 3
  export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
  export HYPRLAND_INSTANCE_SIGNATURE="$SIG"
  export WAYLAND_DISPLAY="$WAYLAND_SOCK"

  echo "=== HYPRCTL MONITORS ==="
  hyprctl monitors | grep -E "Monitor|1080x1920|scale|transform|dpmsStatus" || true

  echo "=== HYPRCTL LAYERS (QUICKSHELL BAR) ==="
  hyprctl layers || true

  echo "=== QUICKSHELL / OMARCHY PROCESSES ==="
  ps aux | grep -iE "Hyprland|quickshell|omarchy|uwsm|greetd" | grep -v grep || true

  echo "=== GRIM SCREENSHOT ==="
  rm -f /tmp/rp6-omarchy.png
  grim /tmp/rp6-omarchy.png && ls -lh /tmp/rp6-omarchy.png || true
else
  echo "WARN: Hyprland session not ready yet."
  sudo journalctl -u greetd.service -n 40 --no-pager || true
fi

echo
echo "=== [6/6] Verifying RP6 /boot GRUB was not modified ==="
BOOT_GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB after:  $BOOT_GRUB_AFTER"
if [[ "$BOOT_GRUB_BEFORE" == "$BOOT_GRUB_AFTER" ]]; then
  echo "OK: /boot/EFI/BOOT/grub.cfg untouched"
else
  echo "WARN: /boot/EFI/BOOT/grub.cfg changed!" >&2
fi

echo
echo "=== PHASE 3B OMARCHY DESKTOP COMPLETE ==="
REMOTE

echo "Uploading Omarchy RP6 overrides, greetd config, and installer script to RP6..."
scp -o StrictHostKeyChecking=accept-new \
  "$MONITORS_LUA" \
  "$INPUT_LUA" \
  "$LOOKNFEEL_LUA" \
  "$GREETD_CONF" \
  "$MKINITCPIO_OVERRIDE" \
  "$POLKIT_NM_RULE" \
  "$POLKIT_SUSPEND_RULE" \
  "${RP6_TARGET}:/tmp/"
scp -o StrictHostKeyChecking=accept-new \
  "$REMOTE_SCRIPT" \
  "${RP6_TARGET}:/tmp/rp6-phase3-omarchy.sh"

ssh -t -o StrictHostKeyChecking=accept-new "$RP6_TARGET" \
  "bash /tmp/rp6-phase3-omarchy.sh"

if scp -o StrictHostKeyChecking=accept-new "${RP6_TARGET}:/tmp/rp6-omarchy.png" "$WORKDIR/build/rp6-omarchy.png" 2>/dev/null; then
  echo "Saved screenshot to: $WORKDIR/build/rp6-omarchy.png"
  ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new "$RP6_TARGET" "rm -f /tmp/rp6-omarchy.png" || true
fi
