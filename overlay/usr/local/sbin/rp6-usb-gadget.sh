#!/usr/bin/env bash
# Configure ConfigFS USB Ethernet (ECM) gadget on RP6 for headless Phase 1 SSH debugging.
set -euo pipefail

GADGET_DIR=/sys/kernel/config/usb_gadget/rp6dbg
USB_IP="172.16.42.1/24"

modprobe libcomposite || true
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config

if [[ -d "$GADGET_DIR" ]]; then
  exit 0
fi

UDC="$(ls /sys/class/udc | head -n1 || true)"
if [[ -z "$UDC" ]]; then
  echo "rp6-usb-gadget: no UDC found in /sys/class/udc" >&2
  exit 0
fi

mkdir -p "$GADGET_DIR"
cd "$GADGET_DIR"

echo 0x1d6b > idVendor
echo 0x0104 > idProduct
echo 0x0100 > bcdDevice
echo 0x0200 > bcdUSB

mkdir -p strings/0x409
echo "rp6-omarchy-01" > strings/0x409/serialnumber
echo "Omarchy-RP6" > strings/0x409/manufacturer
echo "RP6 USB Debug Gadget" > strings/0x409/product

mkdir -p configs/c.1/strings/0x409
echo "ECM" > configs/c.1/strings/0x409/configuration
echo 250 > configs/c.1/MaxPower

mkdir -p functions/ecm.usb0
echo "02:52:50:36:00:01" > functions/ecm.usb0/dev_addr
echo "02:52:50:36:00:02" > functions/ecm.usb0/host_addr
ln -s functions/ecm.usb0 configs/c.1/

echo "$UDC" > UDC

sleep 1
if ip link show usb0 >/dev/null 2>&1; then
  ip addr add "$USB_IP" dev usb0 || true
  ip link set usb0 up || true
fi
