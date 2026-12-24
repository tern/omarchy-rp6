#!/usr/bin/env bash
# Stage proprietary Retroid Pocket 6 Qualcomm firmware into firmware-staging/.
# Supports extracting from live Armada OS over SSH (--from-ssh [host]) or from
# an unpacked Android vendor/firmware directory (--from-dir <path>).
set -euo pipefail

WORKDIR="$(cd "$(dirname "$0")/.." && pwd)"
STAGE="$WORKDIR/firmware-staging"

REQUIRED_FILES=(
  "qcom/sm8550/retroidpocket/rp6/adsp.mbn"
  "qcom/sm8550/retroidpocket/rp6/adsp_dtb.mbn"
  "qcom/sm8550/retroidpocket/cdsp.mbn"
  "qcom/sm8550/retroidpocket/cdsp_dtb.mbn"
  "qcom/sm8550/retroidpocket/a740_zap.mbn"
  "qcom/sm8550/retroidpocket/rp6/aw883xx_acf.bin"
)

OPTIONAL_JSN_FILES=(
  "qcom/sm8550/retroidpocket/rp6/adspr.jsn"
  "qcom/sm8550/retroidpocket/rp6/adsps.jsn"
  "qcom/sm8550/retroidpocket/rp6/adspua.jsn"
  "qcom/sm8550/retroidpocket/rp6/battmgr.jsn"
)

usage() {
  cat <<EOF
Usage:
  $0 --from-ssh [host]     Pull RP6 firmware from live Armada OS (default host: rp6)
  $0 --from-dir <path>     Copy RP6 firmware from an unpacked vendor/firmware tree
EOF
  exit 1
}

MODE=""
SOURCE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from-ssh)
      MODE="ssh"
      SOURCE="${2:-rp6}"
      shift 2 || shift 1
      ;;
    --from-dir)
      MODE="dir"
      SOURCE="${2:-}"
      [[ -n "$SOURCE" ]] || usage
      shift 2
      ;;
    *)
      usage
      ;;
  esac
done

[[ -n "$MODE" ]] || usage

mkdir -p "$STAGE/qcom/sm8550/retroidpocket/rp6"

if [[ "$MODE" == "ssh" ]]; then
  echo "Extracting RP6 firmware from $SOURCE over SSH..."

  # 1. RP6-specific ADSP, AW88166 speaker tuning, and .jsn files
  ssh -o ConnectTimeout=10 "$SOURCE" \
    'tar -C /usr/lib/firmware -cf - qcom/sm8550/retroidpocket/rp6' \
    | tar -C "$STAGE" -xvf -

  # 2. CDSP (prefer retroidpocket/ path, fall back to ayn/ path used on Armada OS)
  for f in cdsp.mbn cdsp_dtb.mbn; do
    if ssh -o ConnectTimeout=10 "$SOURCE" "test -r /usr/lib/firmware/qcom/sm8550/retroidpocket/$f"; then
      echo "  Pulling retroidpocket/$f"
      ssh -o ConnectTimeout=10 "$SOURCE" "cat /usr/lib/firmware/qcom/sm8550/retroidpocket/$f" \
        > "$STAGE/qcom/sm8550/retroidpocket/$f"
    elif ssh -o ConnectTimeout=10 "$SOURCE" "test -r /usr/lib/firmware/qcom/sm8550/ayn/$f"; then
      echo "  Pulling ayn/$f -> retroidpocket/$f"
      ssh -o ConnectTimeout=10 "$SOURCE" "cat /usr/lib/firmware/qcom/sm8550/ayn/$f" \
        > "$STAGE/qcom/sm8550/retroidpocket/$f"
    else
      echo "  MISSING remote CDSP file: $f" >&2
    fi
  done

  # 3. Adreno 740 zap shader (prefer retroidpocket/a740_zap.mbn, fall back to decompressing sm8550/a740_zap.mbn.xz)
  if ssh -o ConnectTimeout=10 "$SOURCE" "test -r /usr/lib/firmware/qcom/sm8550/retroidpocket/a740_zap.mbn"; then
    echo "  Pulling retroidpocket/a740_zap.mbn"
    ssh -o ConnectTimeout=10 "$SOURCE" "cat /usr/lib/firmware/qcom/sm8550/retroidpocket/a740_zap.mbn" \
      > "$STAGE/qcom/sm8550/retroidpocket/a740_zap.mbn"
  elif ssh -o ConnectTimeout=10 "$SOURCE" "test -r /usr/lib/firmware/qcom/sm8550/a740_zap.mbn.xz"; then
    echo "  Decompressing sm8550/a740_zap.mbn.xz -> retroidpocket/a740_zap.mbn"
    ssh -o ConnectTimeout=10 "$SOURCE" "cat /usr/lib/firmware/qcom/sm8550/a740_zap.mbn.xz" \
      | xz -dc > "$STAGE/qcom/sm8550/retroidpocket/a740_zap.mbn"
  elif ssh -o ConnectTimeout=10 "$SOURCE" "test -r /usr/lib/firmware/qcom/sm8550/a740_zap.mbn"; then
    echo "  Pulling sm8550/a740_zap.mbn -> retroidpocket/a740_zap.mbn"
    ssh -o ConnectTimeout=10 "$SOURCE" "cat /usr/lib/firmware/qcom/sm8550/a740_zap.mbn" \
      > "$STAGE/qcom/sm8550/retroidpocket/a740_zap.mbn"
  else
    echo "  MISSING remote GPU zap shader: a740_zap.mbn" >&2
  fi
elif [[ "$MODE" == "dir" ]]; then
  echo "Staging RP6 firmware from local directory: $SOURCE"
  for rel in "${REQUIRED_FILES[@]}" "${OPTIONAL_JSN_FILES[@]}"; do
    base="$(basename "$rel")"
    match="$(find "$SOURCE" -type f -name "$base" | head -n1 || true)"
    if [[ -n "$match" ]]; then
      install -Dm644 "$match" "$STAGE/$rel"
      echo "  Copied: $match -> $rel"
    else
      echo "  MISSING: $base (expected at $rel)" >&2
    fi
  done
fi

echo "Verifying required RP6 firmware files..."
MISSING=0
for rel in "${REQUIRED_FILES[@]}"; do
  if [[ -s "$STAGE/$rel" ]]; then
    echo "  [OK] $rel ($(du -h "$STAGE/$rel" | cut -f1))"
  else
    echo "  [MISSING] $rel" >&2
    MISSING=$((MISSING + 1))
  fi
done

echo "Checking RP6 ADSP/battmgr .jsn files..."
for rel in "${OPTIONAL_JSN_FILES[@]}"; do
  if [[ -s "$STAGE/$rel" ]]; then
    echo "  [OK] $rel ($(du -h "$STAGE/$rel" | cut -f1))"
  else
    echo "  [MISSING] $rel" >&2
  fi
done

(
  cd "$STAGE"
  find qcom -type f | sort | xargs -r sha256sum > SHA256SUMS
)
echo "Wrote checksums to: $STAGE/SHA256SUMS"

if [[ "$MISSING" -gt 0 ]]; then
  echo "WARNING: $MISSING required firmware file(s) missing." >&2
  exit 1
fi
