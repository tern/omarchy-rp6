#!/usr/bin/env bash
# Idempotently patch Omarchy's KeyboardPanel.qml so full-screen layer-shell
# popups (e.g. Wi-Fi password prompt) exclude the bottom reserved OSK area
# (Squeekboard) from their input mask, dismiss MouseArea, and card height.
set -euo pipefail

TARGET="/usr/share/omarchy/shell/Ui/KeyboardPanel.qml"

if [[ ! -f "$TARGET" ]]; then
  exit 0
fi

python3 - "$TARGET" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")

marker = "RP6_OSK_MASK_PATCH"
if marker in text:
    print(f"OK: {path} already patched ({marker})")
    sys.exit(0)

replacements = [
    (
        "import Quickshell.Wayland\n",
        "import Quickshell.Wayland\nimport Quickshell.Hyprland\n",
    ),
    (
        "  mask: Region {\n"
        "    item: root.yielding ? card : null\n"
        "    width: root.screenW\n"
        "    height: root.screenH\n"
        "  }\n",
        "  // RP6_OSK_MASK_PATCH: exclude bottom reserved OSK area (e.g. Squeekboard) from input mask and card height.\n"
        "  readonly property var hyprMonitor: screen ? Hyprland.monitorFor(screen) : null\n"
        "  readonly property real bottomInset: {\n"
        "    if (barPos === \"bottom\") return 0\n"
        "    var reserved = hyprMonitor && hyprMonitor.lastIpcObject && hyprMonitor.lastIpcObject.reserved\n"
        "    return reserved && reserved.length >= 4 ? Math.max(0, Number(reserved[3]) || 0) : 0\n"
        "  }\n"
        "\n"
        "  Timer {\n"
        "    id: oskReserveRefreshTimer\n"
        "    interval: 100\n"
        "    onTriggered: Hyprland.refreshMonitors()\n"
        "  }\n"
        "\n"
        "  Connections {\n"
        "    target: Hyprland\n"
        "    enabled: root.open\n"
        "    function onRawEvent(event) {\n"
        "      var name = event ? String(event.name) : \"\"\n"
        "      if (name === \"openlayer\" || name === \"closelayer\") {\n"
        "        Hyprland.refreshMonitors()\n"
        "        oskReserveRefreshTimer.restart()\n"
        "      }\n"
        "    }\n"
        "  }\n"
        "\n"
        "  mask: Region {\n"
        "    item: root.yielding ? card : null\n"
        "    width: root.screenW\n"
        "    height: Math.max(0, root.screenH - root.bottomInset)\n"
        "  }\n",
    ),
    (
        "  readonly property real availableCardHeight: screenH > 0\n"
        "    ? Math.max(120, screenH - ((barPos === \"top\" || barPos === \"bottom\") ? barThickness + gap + margin : margin * 2))\n"
        "    : 0\n",
        "  readonly property real availableCardHeight: screenH > 0\n"
        "    ? Math.max(120, screenH - bottomInset - ((barPos === \"top\" || barPos === \"bottom\") ? barThickness + gap + margin : margin * 2))\n"
        "    : 0\n",
    ),
    (
        "    y = Math.max(margin, Math.min(y, screenH - drawnHeight - margin))\n",
        "    y = Math.max(margin, Math.min(y, screenH - bottomInset - drawnHeight - margin))\n",
    ),
    (
        "    if (open) {\n"
        "      heightSettle.restart()\n",
        "    if (open) {\n"
        "      Hyprland.refreshMonitors()\n"
        "      oskReserveRefreshTimer.restart()\n"
        "      heightSettle.restart()\n",
    ),
    (
        "  MouseArea {\n"
        "    id: dismissArea\n"
        "    anchors.fill: parent\n",
        "  MouseArea {\n"
        "    id: dismissArea\n"
        "    anchors.fill: parent\n"
        "    anchors.bottomMargin: root.bottomInset\n",
    ),
]

for idx, (old, new) in enumerate(replacements, start=1):
    count = text.count(old)
    if count != 1:
        print(f"ERROR: anchor #{idx} matched {count} times in {path}", file=sys.stderr)
        sys.exit(1)
    text = text.replace(old, new, 1)

path.write_text(text, encoding="utf-8")
print(f"PATCHED: {path} ({marker})")
PY
