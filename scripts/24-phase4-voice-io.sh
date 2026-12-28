#!/usr/bin/env bash
# Phase 4E: Deploy RP6 Traditional Chinese voice I/O stack:
#   - STT: Omarchy voxtype-bin (CPU-only, never Vulkan) + SenseVoice + OpenCC s2twp
#   - TTS: Dual-track rp6-tts (edge-tts >= 7.4.3 zh-TW Neural + sherpa-onnx Matcha zh-baker fallback)
#   - Noise suppression: PipeWire 48 kHz RNNoise virtual microphone source
#   - Controls: Top-right Start button (desktop profile KeyF14 -> push-to-talk),
#               SUPER+SHIFT+V (toggle dictation), SUPER+SHIFT+R (TTS read-aloud)
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_HOST=""

usage() {
  cat <<'EOF'
Usage: ./scripts/24-phase4-voice-io.sh [--host <ip-or-host>]

Options:
  --host <ip>  Connect to RP6 at the specified IP/host instead of auto-detecting
               USB-C (172.16.42.1).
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

REQUIRED_FILES=(
  "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-desktop.yaml"
  "$WORKDIR/overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf"
  "$WORKDIR/overlay/usr/local/bin/rp6-voice-input"
  "$WORKDIR/overlay/usr/local/bin/rp6-voice-postprocess"
  "$WORKDIR/overlay/usr/local/bin/rp6-tts"
  "$WORKDIR/overlay/usr/local/share/applications/rp6-tts.desktop"
  "$WORKDIR/overlay/usr/local/share/rp6/voxtype/config.toml.template"
  "$WORKDIR/configs/omarchy-hypr/bindings.lua"
)
for f in "${REQUIRED_FILES[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: missing required file: $f" >&2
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
if [[ "$RP6_HOST" == "rp6" ]]; then
  RP6_TARGET="rp6"
else
  RP6_TARGET="${RP6_USER}@${RP6_HOST}"
fi

if ! ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 "$RP6_TARGET" true >/dev/null 2>&1; then
  echo "ERROR: RP6 is unreachable via SSH at $RP6_TARGET." >&2
  exit 1
fi

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-phase4-voice.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
STAGE="/tmp/rp6-phase4-voice-stage"
trap 'rm -rf "$STAGE" /tmp/rp6-phase4-voice.sh' EXIT

sudo -n true 2>/dev/null || sudo -v

echo "=== [1/6] Recording GRUB checksum & installing voice I/O packages ==="
GRUB_BEFORE="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB before: $GRUB_BEFORE"
sudo pacman -S --needed --noconfirm \
  voxtype-bin opencc mpv noise-suppression-for-voice \
  python-pip python-virtualenv python-aiohttp

echo
echo "=== [2/6] Installing overlay helpers, InputPlumber profile, PipeWire RNNoise & Hyprland bindings ==="
sudo install -Dm755 "$STAGE/rp6-voice-input" /usr/local/bin/rp6-voice-input
sudo install -Dm755 "$STAGE/rp6-voice-postprocess" /usr/local/bin/rp6-voice-postprocess
sudo install -Dm755 "$STAGE/rp6-tts" /usr/local/bin/rp6-tts
sudo install -Dm644 "$STAGE/rp6-tts.desktop" /usr/local/share/applications/rp6-tts.desktop
sudo install -Dm644 "$STAGE/rp6-desktop.yaml" /etc/inputplumber/profiles/rp6-desktop.yaml
sudo install -Dm644 "$STAGE/90-rp6-rnnoise.conf" /etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf

mkdir -p "$HOME/.config/hypr"
install -Dm644 "$STAGE/bindings.lua" "$HOME/.config/hypr/bindings.lua"

echo
echo "=== [3/6] Configuring Voxtype 1.4.0 for Chinese SenseVoice (CPU only, never Vulkan) ==="
ENGINES_OUT="$(voxtype info engines 2>&1 || true)"
echo "$ENGINES_OUT"

SELECTED_ENGINE=""
ENGINE_SECTION=""
MODEL_TO_DOWNLOAD=""

if grep -qE 'compiled[[:space:]]+gguf' <<<"$ENGINES_OUT"; then
  SELECTED_ENGINE="gguf"
  MODEL_TO_DOWNLOAD="SenseVoiceSmall-Q8_0.gguf"
  ENGINE_SECTION='[gguf]
model = "SenseVoiceSmall-Q8_0.gguf"
architecture = "sensevoice"
language = "auto"
gguf_backend = "cpu"
threads = 4'
elif [[ -x /usr/lib/voxtype/voxtype-onnx || -f /usr/lib/voxtype/voxtype-onnx-cpu ]]; then
  echo "Switching Voxtype to ONNX CPU variant..."
  sudo voxtype setup onnx --enable
  SELECTED_ENGINE="sensevoice"
  MODEL_TO_DOWNLOAD="sensevoice-small"
  ENGINE_SECTION='[sensevoice]
model = "sensevoice-small"
language = "auto"
use_itn = true
threads = 4'
else
  echo "ERROR: voxtype-bin on this aarch64 host has neither gguf nor ONNX SenseVoice support." >&2
  exit 1
fi

echo "Selected Voxtype engine: $SELECTED_ENGINE ($MODEL_TO_DOWNLOAD)"
voxtype setup --download --model "$MODEL_TO_DOWNLOAD" --no-post-install

mkdir -p "$HOME/.config/voxtype"
python3 - "$STAGE/config.toml.template" "$HOME/.config/voxtype/config.toml" "$SELECTED_ENGINE" "$ENGINE_SECTION" <<'PY'
import pathlib, sys
tpl_path, out_path, engine, section = sys.argv[1:5]
content = pathlib.Path(tpl_path).read_text(encoding="utf-8")
content = content.replace("__ENGINE__", engine).replace("__ENGINE_SECTION__", section)
pathlib.Path(out_path).write_text(content, encoding="utf-8")
PY

voxtype config validate-selection
voxtype setup systemd
omarchy-dictation-use voxtype
systemctl --user daemon-reload
systemctl --user enable --now voxtype.service
systemctl --user restart voxtype.service

echo
echo "=== [4/6] Setting up /opt/rp6-voice (edge-tts >= 7.4.3 + sherpa-onnx v2.0.4 Matcha zh-baker) ==="
sudo mkdir -p /opt/rp6-voice/models
sudo chown -R "$USER:$USER" /opt/rp6-voice

if [[ ! -x /opt/rp6-voice/venv/bin/python ]]; then
  python3 -m venv --system-site-packages /opt/rp6-voice/venv
fi
/opt/rp6-voice/venv/bin/pip install --upgrade "edge-tts>=7.4.3"

if [[ ! -x /opt/rp6-voice/sherpa-onnx/bin/sherpa-onnx-offline-tts ]]; then
  tmp_tar="$(mktemp /tmp/sherpa-onnx.XXXXXX.tar.bz2)"
  curl -fL --retry 3 -o "$tmp_tar" \
    "https://github.com/k2-fsa/sherpa-onnx/releases/download/v2.0.4/sherpa-onnx-v2.0.4-linux-aarch64-shared-cpu.tar.bz2"
  rm -rf /opt/rp6-voice/sherpa-onnx
  mkdir -p /opt/rp6-voice/sherpa-onnx
  tar -xjf "$tmp_tar" -C /opt/rp6-voice/sherpa-onnx --strip-components=1
  rm -f "$tmp_tar"
fi

MATCHA_DIR="/opt/rp6-voice/models/matcha-icefall-zh-baker"
if [[ ! -f "$MATCHA_DIR/model-steps-3.onnx" ]]; then
  tmp_tar="$(mktemp /tmp/matcha-zh-baker.XXXXXX.tar.bz2)"
  curl -fL --retry 3 -o "$tmp_tar" \
    "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/matcha-icefall-zh-baker.tar.bz2"
  rm -rf "$MATCHA_DIR"
  mkdir -p /opt/rp6-voice/models
  tar -xjf "$tmp_tar" -C /opt/rp6-voice/models
  rm -f "$tmp_tar"
fi

if [[ ! -f "$MATCHA_DIR/vocos-22khz-univ.onnx" ]]; then
  curl -fL --retry 3 -o "$MATCHA_DIR/vocos-22khz-univ.onnx" \
    "https://github.com/k2-fsa/sherpa-onnx/releases/download/vocoder-models/vocos-22khz-univ.onnx"
fi

echo
echo "=== [5/6] Reloading InputPlumber, PipeWire & Hyprland ==="
sudo systemctl restart inputplumber.service
sleep 1
if command -v rp6-input-mode >/dev/null 2>&1; then
  rp6-input-mode desktop || true
fi

if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  export HYPRLAND_INSTANCE_SIGNATURE="$(ls -1 "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr" 2>/dev/null | head -n1 || true)"
fi
if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  hyprctl reload || true
fi

systemctl --user restart pipewire wireplumber || true
sleep 2
systemctl --user restart voxtype.service || true

echo
echo "=== [6/6] Verifying GRUB checksum and service health ==="
GRUB_AFTER="$(sudo sha256sum /boot/EFI/BOOT/grub.cfg)"
echo "GRUB after:  $GRUB_AFTER"
if [[ "$GRUB_BEFORE" != "$GRUB_AFTER" ]]; then
  echo "ERROR: GRUB checksum changed unexpectedly!" >&2
  exit 1
fi
echo "System failed units: $(systemctl --failed --no-legend | wc -l)"
echo "User failed units:   $(systemctl --user --failed --no-legend | wc -l)"
echo "Voxtype status:      $(systemctl --user is-active voxtype.service || true)"
echo "InputPlumber status: $(systemctl is-active inputplumber.service || true)"
echo "Default dictation:   $(omarchy-default-dictation || true)"
REMOTE

ssh "$RP6_TARGET" "rm -rf /tmp/rp6-phase4-voice-stage && mkdir -p /tmp/rp6-phase4-voice-stage"
scp \
  "$WORKDIR/overlay/etc/inputplumber/profiles/rp6-desktop.yaml" \
  "$WORKDIR/overlay/etc/pipewire/pipewire.conf.d/90-rp6-rnnoise.conf" \
  "$WORKDIR/overlay/usr/local/bin/rp6-voice-input" \
  "$WORKDIR/overlay/usr/local/bin/rp6-voice-postprocess" \
  "$WORKDIR/overlay/usr/local/bin/rp6-tts" \
  "$WORKDIR/overlay/usr/local/share/applications/rp6-tts.desktop" \
  "$WORKDIR/overlay/usr/local/share/rp6/voxtype/config.toml.template" \
  "$WORKDIR/configs/omarchy-hypr/bindings.lua" \
  "$REMOTE_SCRIPT" \
  "$RP6_TARGET:/tmp/rp6-phase4-voice-stage/"

REMOTE_SCRIPT_NAME="$(basename "$REMOTE_SCRIPT")"
ssh -t "$RP6_TARGET" "mv /tmp/rp6-phase4-voice-stage/${REMOTE_SCRIPT_NAME} /tmp/rp6-phase4-voice.sh && bash /tmp/rp6-phase4-voice.sh"
