#!/usr/bin/env bash
# Assign a deterministic locally-administered BD_ADDR to the RP6 WCN7850
# Bluetooth controller (hci0) when DT does not supply local-bd-address.
set -euo pipefail

HCI_DEV="/sys/class/bluetooth/hci0"
WAIT_SECS=20

ready=0
for _ in $(seq 1 "$WAIT_SECS"); do
  if [[ -e "$HCI_DEV" ]]; then
    ready=1
    break
  fi
  sleep 1
done

if [[ "$ready" != "1" ]]; then
  echo "rp6-bt-bdaddr: $HCI_DEV not present after ${WAIT_SECS}s; skipping."
  exit 0
fi

if [[ -r /sys/devices/soc0/serial_number ]]; then
  SEED="$(tr -d '[:space:]' < /sys/devices/soc0/serial_number)"
elif [[ -r /etc/machine-id ]]; then
  SEED="$(tr -d '[:space:]' < /etc/machine-id)"
else
  SEED="omarchy-rp6"
fi

HEX="$(printf '%s' "$SEED" | sha256sum | cut -c1-6 | tr 'a-f' 'A-F')"
BDADDR="02:52:50:${HEX:0:2}:${HEX:2:2}:${HEX:4:2}"

echo "rp6-bt-bdaddr: waiting for hci0 mgmt index to set public address $BDADDR"
LAST_ERR=""
for _ in $(seq 1 25); do
  INFO_OUT="$(btmgmt --index 0 info 2>/dev/null || true)"
  if grep -qE 'addr ([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}' <<< "$INFO_OUT" && \
    ! grep -q 'addr 00:00:00:00:00:00' <<< "$INFO_OUT"; then
    echo "rp6-bt-bdaddr: hci0 already has a configured address."
    exit 0
  fi

  if OUT="$(btmgmt --index 0 public-addr "$BDADDR" 2>&1)"; then
    [[ -n "$OUT" ]] && echo "$OUT"
    exit 0
  fi
  LAST_ERR="$OUT"
  sleep 1
done

echo "rp6-bt-bdaddr: failed to set public address $BDADDR after 25s: $LAST_ERR" >&2
exit 1
