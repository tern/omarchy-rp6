#!/usr/bin/env bash
# Bring up the host USB-C ECM debug interface for RP6 (172.16.42.2/24 <-> 172.16.42.1/24)
# using a persistent NetworkManager profile so DHCP does not flush the static IP,
# and optionally SSH into ${RP6_USER}@172.16.42.1.
set -euo pipefail

HOST_MAC="02:52:50:36:00:02"
HOST_IP="172.16.42.2"
HOST_CIDR="172.16.42.2/24"
NM_CON="rp6-usb-debug"
RP6_IP="172.16.42.1"
RP6_USER="${RP6_USER:-${USER}}"
SETUP_ONLY=0

usage() {
  echo "Usage: $0 [--setup-only] [ssh-args...]" >&2
  echo "Example: $0 --setup-only" >&2
  echo "         $0" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --setup-only)
      SETUP_ONLY=1
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      break
      ;;
  esac
done

find_rp6_iface() {
  local addr_file iface mac dev_dir vid pid

  for addr_file in /sys/class/net/*/address; do
    [[ -r "$addr_file" ]] || continue
    mac="$(tr '[:upper:]' '[:lower:]' < "$addr_file" 2>/dev/null || true)"
    if [[ "$mac" == "$HOST_MAC" ]]; then
      basename "$(dirname "$addr_file")"
      return 0
    fi
  done

  for addr_file in /sys/class/net/*/address; do
    [[ -r "$addr_file" ]] || continue
    iface="$(basename "$(dirname "$addr_file")")"
    dev_dir="/sys/class/net/$iface/device"
    [[ -d "$dev_dir" ]] || continue
    if [[ -r "$dev_dir/../idVendor" && -r "$dev_dir/../idProduct" ]]; then
      vid="$(tr '[:upper:]' '[:lower:]' < "$dev_dir/../idVendor" 2>/dev/null || true)"
      pid="$(tr '[:upper:]' '[:lower:]' < "$dev_dir/../idProduct" 2>/dev/null || true)"
      if [[ "$vid" == "1d6b" && "$pid" == "0104" ]]; then
        echo "$iface"
        return 0
      fi
    elif [[ -r "$dev_dir/../../idVendor" && -r "$dev_dir/../../idProduct" ]]; then
      vid="$(tr '[:upper:]' '[:lower:]' < "$dev_dir/../../idVendor" 2>/dev/null || true)"
      pid="$(tr '[:upper:]' '[:lower:]' < "$dev_dir/../../idProduct" 2>/dev/null || true)"
      if [[ "$vid" == "1d6b" && "$pid" == "0104" ]]; then
        echo "$iface"
        return 0
      fi
    fi
  done

  return 1
}

configure_with_nmcli() {
  local iface="$1"
  command -v nmcli >/dev/null 2>&1 || return 1

  if nmcli connection show "$NM_CON" >/dev/null 2>&1; then
    nmcli connection modify "$NM_CON" \
      802-3-ethernet.mac-address "$HOST_MAC" \
      ipv4.method manual \
      ipv4.addresses "$HOST_CIDR" \
      ipv4.never-default yes \
      ipv6.method disabled \
      connection.autoconnect yes
  else
    nmcli connection add \
      type ethernet \
      con-name "$NM_CON" \
      802-3-ethernet.mac-address "$HOST_MAC" \
      ipv4.method manual \
      ipv4.addresses "$HOST_CIDR" \
      ipv4.never-default yes \
      ipv6.method disabled \
      connection.autoconnect yes
  fi

  nmcli connection up "$NM_CON" ifname "$iface"
}

IFACE="$(find_rp6_iface || true)"
if [[ -z "$IFACE" ]]; then
  echo "ERROR: RP6 USB ECM debug interface (MAC $HOST_MAC / 1d6b:0104) not found." >&2
  echo "Please confirm RP6 has finished booting (~20s) and the USB-C cable is connected." >&2
  exit 1
fi

echo "Detected RP6 USB ECM interface: $IFACE"
if configure_with_nmcli "$IFACE"; then
  echo "Activated NetworkManager profile '$NM_CON' on $IFACE ($HOST_CIDR)"
else
  echo "WARN: nmcli unavailable or failed; falling back to ip command" >&2
  sudo ip link set "$IFACE" up
  sudo ip addr replace "$HOST_CIDR" dev "$IFACE"
fi

echo "Checking connectivity to $RP6_IP..."
if ! ping -c 1 -W 2 "$RP6_IP" >/dev/null 2>&1; then
  echo "ERROR: ping $RP6_IP failed via $IFACE ($HOST_IP)." >&2
  exit 1
fi
echo "OK: RP6 reachable at $RP6_IP via $IFACE ($HOST_CIDR)"

if (( SETUP_ONLY )); then
  exit 0
fi

exec ssh -o StrictHostKeyChecking=accept-new "${RP6_USER}@${RP6_IP}" "$@"
