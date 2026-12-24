#!/usr/bin/env bash
# Compile RetroidPocket AudioReach topology (.tplg) and stage only the 3
# RetroidPocket SM8550 ALSA UCM2 files into build/audio-out/.
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
TPLG_SRC="$WORKDIR/build/audioreach-topology"
UCM_SRC="$WORKDIR/build/alsa-ucm-conf"
STAGE="$WORKDIR/build/audio-out"

for tool in cmake m4 alsatplg git; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: missing required tool '$tool'" >&2
    exit 1
  fi
done

mkdir -p "$WORKDIR/build"

if [[ ! -d "$TPLG_SRC" ]]; then
  git clone --depth=1 -b retroidpocket/v1.0.5 \
    https://github.com/RetroidPocket/audioreach-topology.git "$TPLG_SRC"
fi

if [[ ! -d "$UCM_SRC" ]]; then
  git clone --depth=1 -b retroidpocket/v1.2.16 \
    https://github.com/RetroidPocket/alsa-ucm-conf.git "$UCM_SRC"
fi

cmake -S "$TPLG_SRC" -B "$TPLG_SRC/build"
cmake --build "$TPLG_SRC/build" --target topology_SM8550-RetroidPocket-I2S

TPLG_FILE="$TPLG_SRC/build/qcom/sm8550/SM8550-RetroidPocket-I2S-tplg.bin"
if [[ ! -s "$TPLG_FILE" ]]; then
  echo "ERROR: SM8550-RetroidPocket-I2S-tplg.bin not found at $TPLG_FILE" >&2
  exit 1
fi

rm -rf "$STAGE"
install -Dm644 "$TPLG_FILE" \
  "$STAGE/usr/lib/firmware/qcom/sm8550/SM8550-RetroidPocket-I2S-tplg.bin"

install -Dm644 "$UCM_SRC/ucm2/RetroidPocket/SM8550/HiFi.conf" \
  "$STAGE/usr/share/alsa/ucm2/RetroidPocket/SM8550/HiFi.conf"
install -Dm644 "$UCM_SRC/ucm2/RetroidPocket/SM8550/SM8550-RetroidPocket-I2S.conf" \
  "$STAGE/usr/share/alsa/ucm2/RetroidPocket/SM8550/SM8550-RetroidPocket-I2S.conf"
install -Dm644 "$UCM_SRC/ucm2/conf.d/sm8550/SM8550-RetroidPocket-I2S.conf" \
  "$STAGE/usr/share/alsa/ucm2/conf.d/sm8550/SM8550-RetroidPocket-I2S.conf"

echo "Audio staging complete: $STAGE"
find "$STAGE" -type f | sort
