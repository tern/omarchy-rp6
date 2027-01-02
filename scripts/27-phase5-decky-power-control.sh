#!/usr/bin/env bash
# Build and deploy RP6 Power Control (Decky plugin + rp6-power-mode CLI +
# rp6-power-restore.service + updated rp6-gamescope-session) to RP6.
set -euo pipefail

WORKDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_DIR="$WORKDIR/decky/rp6-power-control"
RP6_HOST="${RP6_HOST:-172.16.42.1}"
SKIP_BUILD=0

usage() {
  cat <<'EOF'
Usage: ./scripts/27-phase5-decky-power-control.sh [options]

Options:
  --host <target>  SSH target for RP6 (default: 172.16.42.1 or $RP6_HOST).
  --skip-build     Skip local npm build if dist/index.js is already built.
  -h, --help       Show this help.
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --host)
      RP6_HOST="${2:?missing value for --host}"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if (( SKIP_BUILD == 0 )); then
  if [[ ! -d "$PLUGIN_DIR/node_modules" ]]; then
    (cd "$PLUGIN_DIR" && npm install)
  fi
  (cd "$PLUGIN_DIR" && npm run build)
fi

if [[ ! -s "$PLUGIN_DIR/dist/index.js" ]]; then
  echo "ERROR: $PLUGIN_DIR/dist/index.js missing or empty" >&2
  exit 1
fi

STAGE_LOCAL="$(mktemp -d)"
trap 'rm -rf "$STAGE_LOCAL"' EXIT
mkdir -p "$STAGE_LOCAL/plugin" "$STAGE_LOCAL/overlay"

cp -a \
  "$PLUGIN_DIR/plugin.json" \
  "$PLUGIN_DIR/package.json" \
  "$PLUGIN_DIR/main.py" \
  "$PLUGIN_DIR/py_modules" \
  "$PLUGIN_DIR/dist" \
  "$STAGE_LOCAL/plugin/"

cp -a "$WORKDIR/overlay/usr/local/bin/rp6-power-mode" "$STAGE_LOCAL/overlay/"
cp -a "$WORKDIR/overlay/usr/local/bin/rp6-rgb" "$STAGE_LOCAL/overlay/"
cp -a "$WORKDIR/overlay/usr/local/bin/rp6-gamescope-session" "$STAGE_LOCAL/overlay/"
cp -a "$WORKDIR/overlay/usr/lib/systemd/system-sleep/rp6-rgb-sleep" "$STAGE_LOCAL/overlay/"
cp -a "$WORKDIR/overlay/etc/systemd/system/rp6-power-restore.service" "$STAGE_LOCAL/overlay/"

echo "Deploying RP6 Power Control to ${RP6_HOST}..."
ssh -o BatchMode=yes "$RP6_HOST" 'rm -rf /tmp/rp6-power-deploy && mkdir -p /tmp/rp6-power-deploy'
tar -C "$STAGE_LOCAL" -cf - . | ssh -o BatchMode=yes "$RP6_HOST" 'tar -C /tmp/rp6-power-deploy -xf -'

ssh -o BatchMode=yes "$RP6_HOST" '
set -euo pipefail
trap "rm -rf /tmp/rp6-power-deploy" EXIT
sudo install -Dm755 /tmp/rp6-power-deploy/overlay/rp6-power-mode /usr/local/bin/rp6-power-mode
sudo install -Dm755 /tmp/rp6-power-deploy/overlay/rp6-rgb /usr/local/bin/rp6-rgb
sudo install -Dm755 /tmp/rp6-power-deploy/overlay/rp6-gamescope-session /usr/local/bin/rp6-gamescope-session
sudo install -Dm755 /tmp/rp6-power-deploy/overlay/rp6-rgb-sleep /usr/lib/systemd/system-sleep/rp6-rgb-sleep
sudo install -Dm644 /tmp/rp6-power-deploy/overlay/rp6-power-restore.service /etc/systemd/system/rp6-power-restore.service
sudo systemctl daemon-reload
sudo systemctl enable rp6-power-restore.service

PLUGIN_DEST=/home/tern/homebrew/plugins/rp6-power-control
sudo rm -rf "$PLUGIN_DEST"
sudo install -d -m 0755 -o root -g root "$PLUGIN_DEST"
sudo cp -a /tmp/rp6-power-deploy/plugin/. "$PLUGIN_DEST/"
sudo chown -R root:root "$PLUGIN_DEST"
sudo find "$PLUGIN_DEST" -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true

rm -rf /tmp/rp6-power-deploy

if systemctl list-unit-files plugin_loader.service >/dev/null 2>&1; then
  sudo systemctl restart plugin_loader.service
  sleep 2
  systemctl is-active plugin_loader.service
  sudo journalctl -u plugin_loader -n 20 --no-pager
else
  echo "WARN: plugin_loader.service not installed yet; run scripts/25-phase4-decky-agent-doctor.sh first." >&2
fi
'
