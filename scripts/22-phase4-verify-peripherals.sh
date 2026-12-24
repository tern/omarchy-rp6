#!/usr/bin/env bash
# Phase 4D: Inspect and optionally test external peripherals on RP6:
#   - USB-C DP Alt Mode (card1-DP-1, Type-C roles, Hyprland monitors)
#   - PipeWire sinks/sources (DP0 HDMI, 3.5mm Headphones, Headset/Internal Mic)
#   - Optional speaker sine tone (--audio-test), mic capture level (--mic-test),
#     and 6s s2idle rtcwake test (--test-s2idle).
# Connect over Wi-Fi (--host <ip>) when testing USB-C DP Alt Mode so port0 is free.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
RP6_HOST=""
AUDIO_TEST=0
MIC_TEST=0
TEST_S2IDLE=0
DIAG_S2IDLE=0

usage() {
  cat <<'EOF'
Usage: ./scripts/22-phase4-verify-peripherals.sh [--host <ip-or-host>] [--audio-test] [--mic-test] [--diagnose-s2idle] [--test-s2idle]

Options:
  --host <ip>        Connect over Wi-Fi/SSH IP (recommended when USB-C is used for DP Alt Mode).
  --audio-test       Play a brief 440 Hz stereo tone on the default PipeWire sink.
  --mic-test         Record 3 seconds from the default PipeWire source and verify non-zero signal.
  --diagnose-s2idle  Run a safe pm_test=devices freeze cycle (tests driver suspend/resume without deep power-off).
  --test-s2idle      Trigger a 6-second rtcwake s2idle freeze/resume check with boot_id verification.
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
    --audio-test)
      AUDIO_TEST=1
      shift
      ;;
    --mic-test)
      MIC_TEST=1
      shift
      ;;
    --test-s2idle)
      TEST_S2IDLE=1
      shift
      ;;
    --diagnose-s2idle)
      DIAG_S2IDLE=1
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
    echo "Connect USB-C or pass --host <rp6-wifi-ip> (recommended for DP Alt Mode)." >&2
    exit 1
  fi
fi

RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@${RP6_HOST}"

SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=5)
if [[ "$TEST_S2IDLE" == "1" || "$DIAG_S2IDLE" == "1" ]]; then
  SSH_TTY=(-t)
else
  SSH_TTY=()
fi

REMOTE_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/rp6-verify-peripherals.XXXXXX.sh")"
trap 'rm -f "$REMOTE_SCRIPT"' EXIT

cat >"$REMOTE_SCRIPT" <<'REMOTE'
set -euo pipefail
trap 'rm -f /tmp/rp6-verify-peripherals.sh' EXIT
USER_UID="$(id -u)"
export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR}/bus"
SOCK_PATH="$(ls -t "${XDG_RUNTIME_DIR}"/hypr/*/.socket.sock 2>/dev/null | head -n 1 || true)"
if [[ -n "$SOCK_PATH" ]]; then
  export HYPRLAND_INSTANCE_SIGNATURE="$(basename "$(dirname "$SOCK_PATH")")"
  export WAYLAND_DISPLAY="$(ls -t "${XDG_RUNTIME_DIR}"/wayland-* 2>/dev/null | grep -v '\.lock$' | head -n 1 | xargs -r basename || true)"
fi

echo "=== [1/4] DRM Connectors & Hyprland Monitors ==="
grep -H . /sys/class/drm/card*-*/status 2>/dev/null || true
if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  hyprctl monitors | grep -E "Monitor|[0-9]+x[0-9]+@|scale:|transform:|dpmsStatus:" || true
fi

echo
echo "=== [2/4] USB-C Type-C Port Roles ==="
for f in data_role power_role preferred_role; do
  if [[ -r "/sys/class/typec/port0/$f" ]]; then
    echo "$f: $(cat "/sys/class/typec/port0/$f")"
  fi
done
if [[ -d /sys/class/typec/port0-partner ]]; then
  echo "partner: connected (pd=$(cat /sys/class/typec/port0-partner/supports_usb_power_delivery 2>/dev/null || echo n/a))"
else
  echo "partner: none"
fi

echo
echo "=== [3/4] Audio Devices, Jacks & PipeWire Status ==="
wpctl status 2>/dev/null | sed -n '/^Audio/,/^Video/p' || true
echo "--- ALSA jack input devices ---"
grep -A 4 -iE "Headset Jack|DP0 Jack" /proc/bus/input/devices 2>/dev/null || true

if [[ "$AUDIO_TEST" == "1" ]]; then
  echo
  echo "--- Playing 440 Hz test tone on default PipeWire sink ---"
  speaker-test -c 2 -t sine -f 440 -l 1 || true
fi

if [[ "$MIC_TEST" == "1" ]]; then
  echo
  echo "--- Recording 3s from default PipeWire source ---"
  TMP_WAV="$(mktemp /tmp/rp6-mic-test.XXXXXX.wav)"
  if command -v pw-record >/dev/null 2>&1; then
    timeout 3 pw-record --format=s16 --rate=48000 --channels=1 "$TMP_WAV" || true
  else
    arecord -d 3 -f S16_LE -r 48000 -c 1 "$TMP_WAV" || true
  fi
  python3 - "$TMP_WAV" <<'PY'
import array, pathlib, sys, wave
p = pathlib.Path(sys.argv[1])
if not p.exists() or p.stat().st_size <= 44:
    print("MIC_TEST: empty capture")
    sys.exit(0)
with wave.open(str(p), "rb") as w:
    data = w.readframes(w.getnframes())
samples = array.array("h")
samples.frombytes(data[:len(data) - (len(data) % 2)])
peak = max((abs(s) for s in samples), default=0)
print(f"MIC_TEST: frames={len(samples)} peak={peak}/32767")
PY
  rm -f "$TMP_WAV"
fi

echo
echo "=== [4/4] Sleep Mode & Fan Snapshot ==="
echo "mem_sleep: $(cat /sys/power/mem_sleep 2>/dev/null || echo n/a)"
if command -v rp6-fan-status >/dev/null 2>&1; then
  rp6-fan-status || true
fi

if [[ "$DIAG_S2IDLE" == "1" ]]; then
  echo
  echo "=== [DIAG] Safe pm_test=devices freeze test ==="
  sudo -v
  echo "pm_test:   $(cat /sys/power/pm_test 2>/dev/null || echo n/a)"
  echo "mem_sleep: $(cat /sys/power/mem_sleep 2>/dev/null || echo n/a)"
  grep -H . /sys/devices/system/cpu/cpu0/cpuidle/state*/name /sys/devices/system/cpu/cpu0/cpuidle/state*/disable 2>/dev/null || true
  restore_pm_test() {
    echo none | sudo tee /sys/power/pm_test >/dev/null 2>&1 || true
  }
  trap restore_pm_test EXIT
  echo devices | sudo tee /sys/power/pm_test >/dev/null
  sync
  DIAG_TS="$(date '+%Y-%m-%d %H:%M:%S')"
  echo "Running freeze with pm_test=devices (timestamp: $DIAG_TS)..."
  echo freeze | sudo tee /sys/power/state >/dev/null
  restore_pm_test
  trap - EXIT
  echo "pm_test restored: $(cat /sys/power/pm_test 2>/dev/null || echo n/a)"
  echo "--- journalctl pm_test=devices ---"
  sudo journalctl -b --since "$DIAG_TS" --no-pager | grep -iE "PM:|suspend|resume|freeze|ath12k|dwc3|msm|dsi|error|fail|timeout|warn" | tail -n 80 || true
fi

if [[ "$TEST_S2IDLE" == "1" ]]; then
  TS="$(date '+%Y-%m-%d %H:%M:%S')"
  echo "$TS" >/tmp/rp6-s2idle-start-ts
  cat /proc/sys/kernel/random/boot_id >/tmp/rp6-s2idle-boot-id
  sudo -v
  sudo rm -f /tmp/rp6-rtcwake.log
  echo "Scheduling detached 6s s2idle rtcwake test (timestamp: $TS)..."
  sudo systemd-run --unit="rp6-s2idle-test-$(date +%s)" --no-block \
    bash -c 'sleep 2; sync; rtcwake -m no -s 6 >/tmp/rp6-rtcwake.log 2>&1 && systemctl suspend -i >>/tmp/rp6-rtcwake.log 2>&1'
fi
REMOTE

scp "${SSH_OPTS[@]}" "$REMOTE_SCRIPT" "${RP6_TARGET}:/tmp/rp6-verify-peripherals.sh"
ssh "${SSH_TTY[@]}" "${SSH_OPTS[@]}" "$RP6_TARGET" \
  "AUDIO_TEST=$AUDIO_TEST MIC_TEST=$MIC_TEST TEST_S2IDLE=$TEST_S2IDLE DIAG_S2IDLE=$DIAG_S2IDLE bash /tmp/rp6-verify-peripherals.sh"

if [[ "$TEST_S2IDLE" == "1" ]]; then
  echo
  echo "Waiting for RP6 to suspend (6s) and resume..."
  sleep 4
  RECONNECTED=0
  for _ in $(seq 1 35); do
    if ssh -o BatchMode=yes -o ConnectTimeout=2 "$RP6_TARGET" true >/dev/null 2>&1; then
      RECONNECTED=1
      break
    fi
    sleep 1
  done
  if [[ "$RECONNECTED" != "1" ]]; then
    echo "ERROR: RP6 did not reconnect within 35s after s2idle rtcwake test. Tap power button to wake." >&2
    exit 1
  fi
  echo "=== POST-S2IDLE RESUME CHECK ==="
  ssh -o BatchMode=yes -o ConnectTimeout=5 "$RP6_TARGET" '
    BEFORE_BOOT="$(cat /tmp/rp6-s2idle-boot-id 2>/dev/null || echo unknown)"
    AFTER_BOOT="$(cat /proc/sys/kernel/random/boot_id)"
    if [[ "$BEFORE_BOOT" == "$AFTER_BOOT" ]]; then
      echo "RESULT: TRUE S2IDLE RESUME (same boot_id: $AFTER_BOOT)"
    else
      echo "RESULT: REBOOTED DURING SUSPEND (before=$BEFORE_BOOT after=$AFTER_BOOT)"
    fi
    cat /tmp/rp6-rtcwake.log 2>/dev/null || echo "(no log)"
    ip -br addr
    TS="$(cat /tmp/rp6-s2idle-start-ts 2>/dev/null || echo "1 minute ago")"
    journalctl -b --since "$TS" --no-pager | grep -iE "PM:|suspend|resume|s2idle|ath12k|wlp1s0|dwc3|msm|dsi|error|fail" | tail -n 60 || true
    rm -f /tmp/rp6-s2idle-start-ts /tmp/rp6-s2idle-boot-id
    rm -f /tmp/rp6-rtcwake.log 2>/dev/null || true
  '
fi
