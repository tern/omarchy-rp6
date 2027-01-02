#!/usr/bin/env bash
# Idempotently patch Omarchy shell so:
#   1. Desktop entries with StartupNotify=false (e.g. rp6-launcher, rp6-screen-off)
#      do not trigger the "Launching <app>…" OSD pill or Dock pulse animation.
#   2. Opening any overlay panel other than omarchy.osd clears pending launch
#      feedback immediately.
set -euo pipefail

DESKTOP_ENTRIES="/usr/share/omarchy/shell/services/desktop-entries.sh"
APP_LIBRARY="/usr/share/omarchy/shell/services/AppLibrary.qml"
DOCK_QML="/usr/share/omarchy/shell/plugins/dock/Dock.qml"

for f in "$DESKTOP_ENTRIES" "$APP_LIBRARY" "$DOCK_QML"; do
  if [[ ! -f "$f" ]]; then
    echo "SKIP: $f not found"
    exit 0
  fi
done

python3 - "$DESKTOP_ENTRIES" "$APP_LIBRARY" "$DOCK_QML" <<'PY'
from pathlib import Path
import sys

marker = "RP6_LAUNCH_FEEDBACK_PATCH"

def apply_patch(path_str: str, replacements: list[tuple[str, str]]) -> None:
    path = Path(path_str)
    text = path.read_text(encoding="utf-8")
    if marker in text:
        print(f"OK: {path} already patched ({marker})")
        return
    for idx, (old, new) in enumerate(replacements, start=1):
        count = text.count(old)
        if count != 1:
            print(f"ERROR: anchor #{idx} matched {count} times in {path}", file=sys.stderr)
            sys.exit(1)
        text = text.replace(old, new, 1)
    path.write_text(text, encoding="utf-8")
    print(f"PATCHED: {path} ({marker})")

desktop_entries_path, app_library_path, dock_qml_path = sys.argv[1:4]

apply_patch(
    desktop_entries_path,
    [
        (
            '    dock_click = ""\n',
            f'    dock_click = ""\n    no_startup_notify = 0 # {marker}\n',
        ),
        (
            '    } else if (key == "X-Omarchy-Dock-Click") {\n'
            '      dock_click = value\n'
            '    }\n',
            '    } else if (key == "X-Omarchy-Dock-Click") {\n'
            '      dock_click = value\n'
            '    } else if (key == "StartupNotify" && value == "false") {\n'
            '      no_startup_notify = 1\n'
            '    }\n',
        ),
        (
            '      if (dock_click != "") printf "dock-click\\t%s\\t%s\\n", dock_click, id\n',
            '      if (dock_click != "") printf "dock-click\\t%s\\t%s\\n", dock_click, id\n'
            '      if (no_startup_notify) printf "no-startup-notify\\t%s\\n", id\n',
        ),
    ],
)

apply_patch(
    app_library_path,
    [
        (
            '  property var dockClickModes: ({})\n',
            f'  property var dockClickModes: ({{}})\n'
            f'  // {marker}: track StartupNotify=false entries.\n'
            f'  property var noStartupNotifyIds: ({{}})\n',
        ),
        (
            '    var dockClicks = ({})\n',
            '    var dockClicks = ({})\n'
            '    var noStartupNotify = ({})\n',
        ),
        (
            '      else if (fields[0] === "dock-click") dockClicks[id] = fields[1]\n',
            '      else if (fields[0] === "dock-click") dockClicks[id] = fields[1]\n'
            '      else if (fields[0] === "no-startup-notify") noStartupNotify[id] = true\n',
        ),
        (
            '    root.dockClickModes = dockClicks\n',
            '    root.dockClickModes = dockClicks\n'
            '    root.noStartupNotifyIds = noStartupNotify\n',
        ),
        (
            '  function dockClickMode(desktopId) {\n'
            '    return root.dockClickModes[root.normalizeDesktopId(desktopId)] || ""\n'
            '  }\n',
            '  function dockClickMode(desktopId) {\n'
            '    return root.dockClickModes[root.normalizeDesktopId(desktopId)] || ""\n'
            '  }\n'
            '\n'
            '  function noStartupNotify(desktopId) {\n'
            '    return root.noStartupNotifyIds[root.normalizeDesktopId(desktopId)] === true\n'
            '  }\n',
        ),
        (
            '    root.beginLaunchFeedback(name)\n',
            '    if (!root.noStartupNotify(id)) root.beginLaunchFeedback(name)\n',
        ),
        (
            '  Connections {\n'
            '    target: root.shell ? root.shell.bar : null\n'
            '    ignoreUnknownSignals: true\n'
            '    function onActivePopoutChanged() {\n'
            '      if (root.shell.bar.activePopout) root.closeLaunchFeedback(root.launchSerial)\n'
            '    }\n'
            '  }\n',
            '  Connections {\n'
            '    target: root.shell ? root.shell.bar : null\n'
            '    ignoreUnknownSignals: true\n'
            '    function onActivePopoutChanged() {\n'
            '      if (root.shell.bar.activePopout) root.closeLaunchFeedback(root.launchSerial)\n'
            '    }\n'
            '  }\n'
            '\n'
            '  Connections {\n'
            '    target: root.shell || null\n'
            '    ignoreUnknownSignals: true\n'
            '    function onOpenPanelIdsChanged() {\n'
            '      var ids = root.shell && root.shell.openPanelIds ? root.shell.openPanelIds : null\n'
            '      if (!ids) return\n'
            '      for (var k in ids) {\n'
            '        if (k !== "omarchy.osd" && ids[k]) {\n'
            '          root.closeLaunchFeedback(root.launchSerial)\n'
            '          return\n'
            '        }\n'
            '      }\n'
            '    }\n'
            '  }\n',
        ),
    ],
)

apply_patch(
    dock_qml_path,
    [
        (
            '    var next = Object.assign({}, root.launches)\n'
            '    next[item.key] = { at: Date.now(), windows: item.windows.length }\n'
            '    root.launches = next\n',
            f'    // {marker}: skip pulse animation for StartupNotify=false entries.\n'
            '    if (!(root.appLibrary && typeof root.appLibrary.noStartupNotify === "function" && root.appLibrary.noStartupNotify(entry.id))) {\n'
            '      var next = Object.assign({}, root.launches)\n'
            '      next[item.key] = { at: Date.now(), windows: item.windows.length }\n'
            '      root.launches = next\n'
            '    }\n',
        ),
        (
            '  Connections {\n'
            '    target: root.shell ? root.shell.bar : null\n'
            '    ignoreUnknownSignals: true\n'
            '    function onActivePopoutChanged() {\n'
            '      if (root.shell.bar.activePopout && Object.keys(root.launches).length > 0) root.launches = ({})\n'
            '    }\n'
            '  }\n',
            '  Connections {\n'
            '    target: root.shell ? root.shell.bar : null\n'
            '    ignoreUnknownSignals: true\n'
            '    function onActivePopoutChanged() {\n'
            '      if (root.shell.bar.activePopout && Object.keys(root.launches).length > 0) root.launches = ({})\n'
            '    }\n'
            '  }\n'
            '\n'
            '  Connections {\n'
            '    target: root.shell || null\n'
            '    ignoreUnknownSignals: true\n'
            '    function onOpenPanelIdsChanged() {\n'
            '      if (Object.keys(root.launches).length === 0) return\n'
            '      var ids = root.shell && root.shell.openPanelIds ? root.shell.openPanelIds : null\n'
            '      if (!ids) return\n'
            '      for (var k in ids) {\n'
            '        if (k !== "omarchy.osd" && ids[k]) {\n'
            '          root.launches = ({})\n'
            '          return\n'
            '        }\n'
            '      }\n'
            '    }\n'
            '  }\n',
        ),
    ],
)
PY
