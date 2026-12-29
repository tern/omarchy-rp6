#!/usr/bin/env bash
# Phase 4E: Install/verify Decky Loader ARM64 and deploy the RP6 Agent Doctor
# Decky plugin from the standalone tern/decky-agent-doctor repository.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN_NAME="rp6-agent-doctor"
PLUGIN_REPO="${DECKY_AGENT_DOCTOR_REPO:-https://github.com/tern/decky-agent-doctor.git}"
PLUGIN_REF="${DECKY_AGENT_DOCTOR_REF:-main}"
PLUGIN_DIR=""
RP6_HOST=""
SKIP_BUILD=0

usage() {
  cat <<'EOF'
Usage: ./scripts/25-phase4-decky-agent-doctor.sh [options]

Options:
  --host <ip>         Connect to RP6 at the specified IP/host instead of
                      auto-detecting USB-C (172.16.42.1).
  --plugin-dir <path> Use an existing local checkout of decky-agent-doctor.
  --repo <url>        Git URL to clone when no local checkout is found
                      (default: https://github.com/tern/decky-agent-doctor.git).
  --ref <branch/tag>  Git branch or tag to check out (default: main).
  --skip-build        Reuse existing dist/index.js inside the plugin directory.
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
    --plugin-dir)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --plugin-dir requires a directory path" >&2
        exit 1
      fi
      PLUGIN_DIR="$2"
      shift 2
      ;;
    --repo)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --repo requires a git URL" >&2
        exit 1
      fi
      PLUGIN_REPO="$2"
      shift 2
      ;;
    --ref)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --ref requires a branch or tag" >&2
        exit 1
      fi
      PLUGIN_REF="$2"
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
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -n "$PLUGIN_DIR" ]]; then
  PLUGIN_SRC="$PLUGIN_DIR"
elif [[ -f "$(dirname "$WORKDIR")/decky-agent-doctor/plugin.json" ]]; then
  PLUGIN_SRC="$(dirname "$WORKDIR")/decky-agent-doctor"
  echo "Using sibling checkout: $PLUGIN_SRC"
else
  PLUGIN_SRC="$WORKDIR/build/decky-agent-doctor"
  mkdir -p "$WORKDIR/build"
  if [[ -d "$PLUGIN_SRC/.git" ]]; then
    echo "=== Updating $PLUGIN_SRC ($PLUGIN_REF) ==="
    git -C "$PLUGIN_SRC" fetch --depth 1 origin "$PLUGIN_REF"
    git -C "$PLUGIN_SRC" checkout -f FETCH_HEAD
  else
    echo "=== Cloning $PLUGIN_REPO ($PLUGIN_REF) into $PLUGIN_SRC ==="
    git clone --depth 1 --branch "$PLUGIN_REF" "$PLUGIN_REPO" "$PLUGIN_SRC"
  fi
fi

if [[ ! -f "$PLUGIN_SRC/plugin.json" ]]; then
  echo "ERROR: plugin.json missing in: $PLUGIN_SRC" >&2
  exit 1
fi

if [[ "$SKIP_BUILD" -eq 0 ]]; then
  echo "=== Building $PLUGIN_NAME frontend on host ==="
  (
    cd "$PLUGIN_SRC"
    if [[ ! -d node_modules ]]; then
      npm install --legacy-peer-deps
    fi
    npm run build
  )
fi

if [[ ! -f "$PLUGIN_SRC/dist/index.js" ]]; then
  echo "ERROR: missing built bundle: $PLUGIN_SRC/dist/index.js" >&2
  exit 1
fi

if [[ -z "$RP6_HOST" ]]; then
  if "$WORKDIR/scripts/09-usb-ssh-rp6.sh" --setup-only >/dev/null 2>&1; then
    RP6_HOST="172.16.42.1"
    echo "Using RP6 over USB-C debug link: $RP6_HOST"
  else
    echo "ERROR: RP6 USB-C debug link (172.16.42.1) is not reachable. Pass --host rp6 or IP." >&2
    exit 1
  fi
fi

RP6_USER="${RP6_USER:-${USER}}"
RP6_TARGET="${RP6_USER}@${RP6_HOST}"

STAGE_LOCAL="$(mktemp -d "${TMPDIR:-/tmp}/rp6-agent-doctor.XXXXXX")"
trap 'rm -rf "$STAGE_LOCAL"' EXIT

TAR_PATH="$STAGE_LOCAL/${PLUGIN_NAME}.tar.gz"
tar -C "$PLUGIN_SRC" \
  --exclude='__pycache__' \
  --exclude='*.pyc' \
  -czf "$TAR_PATH" \
  plugin.json package.json main.py py_modules dist

echo "=== Uploading $PLUGIN_NAME to $RP6_TARGET ==="
ssh "$RP6_TARGET" "rm -rf /tmp/rp6-doctor-stage && mkdir -p /tmp/rp6-doctor-stage"
scp "$TAR_PATH" "${RP6_TARGET}:/tmp/rp6-doctor-stage/${PLUGIN_NAME}.tar.gz"

echo "=== Ensuring Decky Loader ARM64 and deploying plugin on RP6 ==="
ssh "$RP6_TARGET" "bash -s -- '${PLUGIN_NAME}'" <<'REMOTE'
set -euo pipefail
PLUGIN_NAME="$1"
HOMEBREW="$HOME/homebrew"
STEAM_DIR="$HOME/.local/share/Steam"
PLUGIN_DEST="$HOMEBREW/plugins/$PLUGIN_NAME"
STAGE="/tmp/rp6-doctor-stage"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$HOMEBREW/data" "$HOMEBREW/logs" "$HOMEBREW/services" "$HOMEBREW/settings"
sudo mkdir -p "$HOMEBREW/plugins"
if [[ -d "$STEAM_DIR" ]]; then
  touch "$STEAM_DIR/.cef-enable-remote-debugging"
fi

if [[ ! -x "$HOMEBREW/services/PluginLoader" ]]; then
  echo "Installing latest Decky Loader ARM64..."
  REL_JSON="$(curl -fsSL https://api.github.com/repos/SteamDeckHomebrew/decky-loader/releases/latest)"
  TAG="$(jq -r '.tag_name' <<<"$REL_JSON")"
  DL_URL="$(jq -r '.assets[] | select(.name == "PluginLoader-arm64") | .browser_download_url' <<<"$REL_JSON")"
  DL_SIZE="$(jq -r '.assets[] | select(.name == "PluginLoader-arm64") | .size' <<<"$REL_JSON")"
  DL_HASH="$(jq -r '.assets[] | select(.name == "PluginLoader-arm64") | .digest' <<<"$REL_JSON")"
  DL_HASH="${DL_HASH#sha256:}"

  curl -fL "$DL_URL" -o "$HOMEBREW/PluginLoader.tmp"
  [[ "$(stat -c%s "$HOMEBREW/PluginLoader.tmp")" == "$DL_SIZE" ]] || { echo "ERROR: size mismatch" >&2; exit 1; }
  [[ "$(sha256sum "$HOMEBREW/PluginLoader.tmp" | awk '{print $1}')" == "$DL_HASH" ]] || { echo "ERROR: sha256 mismatch" >&2; exit 1; }
  mv -f "$HOMEBREW/PluginLoader.tmp" "$HOMEBREW/services/PluginLoader"
  chmod +x "$HOMEBREW/services/PluginLoader"
  printf '%s\n' "$TAG" >"$HOMEBREW/services/.loader.version"
fi

if [[ ! -f /etc/systemd/system/plugin_loader.service ]]; then
  sudo tee /etc/systemd/system/plugin_loader.service >/dev/null <<UNIT
[Unit]
Description=SteamDeck Plugin Loader
After=network.target

[Service]
Type=simple
User=root
Restart=always
KillMode=process
TimeoutStopSec=15
ExecStart=${HOMEBREW}/services/PluginLoader
WorkingDirectory=${HOMEBREW}/services
Environment=UNPRIVILEGED_PATH=${HOMEBREW}
Environment=PRIVILEGED_PATH=${HOMEBREW}
Environment=LOG_LEVEL=INFO

[Install]
WantedBy=multi-user.target
UNIT
  sudo systemctl daemon-reload
fi

sudo rm -rf "$PLUGIN_DEST"
sudo mkdir -p "$PLUGIN_DEST"
sudo tar -xzf "$STAGE/${PLUGIN_NAME}.tar.gz" -C "$PLUGIN_DEST" --no-same-owner
sudo chmod -R a+rX "$PLUGIN_DEST"

sudo systemctl enable plugin_loader.service
sudo systemctl restart plugin_loader.service
sleep 3
sudo systemctl status plugin_loader.service --no-pager | head -n 18
sudo journalctl -u plugin_loader -n 25 --no-pager
REMOTE

echo "=== Done: $PLUGIN_NAME deployed to $RP6_TARGET ==="
