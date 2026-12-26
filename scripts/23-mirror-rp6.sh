#!/usr/bin/env bash
# Host-side helper to start/stop on-demand wayvnc mirroring on RP6 over SSH.
set -euo pipefail

HOST="rp6"
MODE="auto"
KEEP=0
OFF_ONLY=0

usage() {
  cat <<'EOF'
Usage: ./scripts/23-mirror-rp6.sh [--host <ssh-host>] [--mode auto|usb|tailscale] [--keep] [--off]

Starts rp6-mirror (wayvnc --max-fps=30) on RP6 bound strictly to usb0 or tailscale0,
opens a local VNC viewer if available (vncviewer/wlvncc/remmina), and stops mirroring
on exit unless --keep is specified.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host)
      [[ $# -ge 2 ]] || { echo "ERROR: --host requires a value" >&2; exit 1; }
      HOST="$2"
      shift 2
      ;;
    --mode)
      [[ $# -ge 2 ]] || { echo "ERROR: --mode requires a value" >&2; exit 1; }
      MODE="$2"
      shift 2
      ;;
    --keep)
      KEEP=1
      shift
      ;;
    --off)
      OFF_ONLY=1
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

if (( OFF_ONLY )); then
  ssh -o BatchMode=yes "$HOST" "rp6-mirror off"
  exit 0
fi

cleanup() {
  if (( KEEP == 0 )); then
    ssh -o BatchMode=yes -o ConnectTimeout=5 "$HOST" "rp6-mirror off" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT INT TERM

out="$(ssh -o BatchMode=yes "$HOST" "rp6-mirror on $(printf '%q' "$MODE")")"
echo "$out"
addr="$(awk '/^MIRROR_READY / {print $2}' <<<"$out" | tail -n 1)"
if [[ -z "$addr" ]]; then
  echo "ERROR: failed to parse MIRROR_READY address from rp6-mirror output" >&2
  exit 1
fi

if command -v vncviewer >/dev/null 2>&1; then
  vncviewer "$addr"
elif command -v wlvncc >/dev/null 2>&1; then
  wlvncc "${addr%%:*}" "${addr##*:}"
elif command -v remmina >/dev/null 2>&1; then
  remmina -c "vnc://${addr}"
else
  echo "No local VNC viewer found (install tigervnc/wlvncc/remmina)."
  echo "Connect your VNC viewer to: ${addr}"
  if (( KEEP )); then
    exit 0
  fi
  echo "Press Ctrl+C to stop rp6-mirror."
  while true; do
    sleep 3600
  done
fi
