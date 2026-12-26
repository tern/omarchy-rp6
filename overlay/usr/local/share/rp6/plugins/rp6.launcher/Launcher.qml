import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Big-icon touch/gamepad handheld launcher and quick-control hub for RP6.
Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  property bool opened: false
  property int currentTab: 0
  property int selectedIndex: 0
  property double lastWheelSwitchMs: 0
  property double lastWheelEventMs: 0
  property int lastWheelDir: 0
  property string inputModeLabel: "desktop"
  property string fanModeLabel: "balanced"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color borderColor: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", borderColor, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily

  readonly property var tabKeys: ["apps", "gaming", "controls"]

  readonly property var tabItems: {
    if (root.currentTab === 0) {
      return [
        { key: "app.firefox", icon: "firefox", glyph: "\u{F0239}", cmd: "firefox" },
        { key: "app.terminal", icon: "foot", glyph: "\u{F018D}", cmd: "omarchy-launch-terminal" },
        { key: "app.files", icon: "system-file-manager", glyph: "\u{F024B}", cmd: "omarchy-launch-files" },
        { key: "app.editor", icon: "accessories-text-editor", glyph: "\u{F03EB}", cmd: "omarchy-launch-editor" },
        { key: "app.osk", icon: "input-keyboard", glyph: "\u{F030C}", cmd: "rp6-osk-toggle" },
        { key: "app.all_apps", icon: "applications-other", glyph: "\u{F003B}", cmd: "omarchy-shell omarchy.dock apps" },
        { key: "app.menu", icon: "preferences-system", glyph: "\u{F035C}", cmd: "omarchy-shell shell toggle omarchy.menu '{\"menu\":\"root\"}'" },
        { key: "app.screen_off", icon: "/usr/local/share/icons/rp6-screen-off.svg", glyph: "\u{F0379}", cmd: "rp6-screen-off" }
      ]
    }
    if (root.currentTab === 1) {
      return [
        { key: "game.steam_bp", icon: "steam", glyph: "\u{F04D3}", cmd: "rp6-gaming-mode steam" },
        { key: "game.retroarch", icon: "com.libretro.RetroArch", glyph: "\u{F0297}", cmd: "rp6-gaming-mode retroarch" },
        { key: "game.ppsspp", icon: "ppsspp", glyph: "\u{F05BA}", cmd: "rp6-gaming-mode ppsspp" },
        { key: "game.vibes", icon: "applications-games", glyph: "\u{F0298}", cmd: "omarchy-games-vibes-launch" },
        { key: "game.steam_desktop", icon: "steam", glyph: "\u{F04D3}", cmd: "steam" },
        { key: "game.exit", icon: "user-desktop", glyph: "\u{F0379}", cmd: "rp6-gaming-mode desktop" }
      ]
    }
    return [
      { key: "ctl.input", icon: "", glyph: "\u{F0297}", cmd: "rp6-input-mode toggle" },
      { key: "ctl.scale", icon: "", glyph: "\u{F06E2}", cmd: "rp6-ui-scale toggle" },
      { key: "ctl.fan_quiet", icon: "", glyph: "\u{F0210}", cmd: "rp6-fan-mode quiet" },
      { key: "ctl.fan_balanced", icon: "", glyph: "\u{F0210}", cmd: "rp6-fan-mode balanced" },
      { key: "ctl.fan_perf", icon: "", glyph: "\u{F04C5}", cmd: "rp6-fan-mode performance" },
      { key: "ctl.fan_auto", icon: "", glyph: "\u{F006A}", cmd: "rp6-fan-mode auto" },
      { key: "ctl.screen_off", icon: "/usr/local/share/icons/rp6-screen-off.svg", glyph: "\u{F0379}", cmd: "rp6-screen-off" },
      { key: "ctl.suspend", icon: "", glyph: "\u{F04B2}", cmd: "systemctl suspend" }
    ]
  }

  readonly property int columns: root.currentTab === 1 ? 3 : 4
  readonly property int rows: 2
  readonly property int cardWidth: Math.min(Style.space(1160), panel.width - Style.space(48))
  readonly property int cardHeight: Math.min(Style.space(610), panel.height - Style.space(64))
  readonly property int cardPadding: Style.space(22)
  readonly property int headerHeight: Style.space(54)
  readonly property int footerHeight: Style.space(34)
  readonly property int gridGap: Style.space(14)

  function open(payloadJson) {
    root.selectedIndex = 0
    root.lastWheelSwitchMs = 0
    root.lastWheelEventMs = 0
    root.lastWheelDir = 0
    root.opened = true
    refreshStatus()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
  }

  function dismiss() {
    root.opened = false
    if (root.shell && typeof root.shell.hide === "function") {
      root.shell.hide((root.manifest && root.manifest.id) || "rp6.launcher")
    }
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function refreshStatus() {
    statusProbe.running = false
    statusProbe.running = true
  }

  function switchTab(nextTab) {
    var count = root.tabKeys.length
    root.currentTab = ((nextTab % count) + count) % count
    root.selectedIndex = 0
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function handleWheelTab(deltaY) {
    if (!root.opened || deltaY === 0) return
    var dir = deltaY > 0 ? 1 : -1
    var now = Date.now()
    var sinceEvent = now - root.lastWheelEventMs
    var sinceSwitch = now - root.lastWheelSwitchMs
    root.lastWheelEventMs = now

    if (dir === root.lastWheelDir) {
      // Suppress repeat ticks from a single press-and-hold; allow a new tap
      // once there is a >=260ms quiet gap, or slow repeat after >=500ms hold.
      if (sinceEvent < 260 && sinceSwitch < 500) return
      if (sinceSwitch < 260) return
    } else if (sinceSwitch < 100) {
      return
    }

    root.lastWheelDir = dir
    root.lastWheelSwitchMs = now
    root.switchTab(root.currentTab + dir)
  }

  function moveSelection(delta) {
    var count = root.tabItems.length
    if (count === 0) return
    root.selectedIndex = (root.selectedIndex + delta + count) % count
  }

  function moveRow(delta) {
    var count = root.tabItems.length
    if (count === 0) return
    var next = root.selectedIndex + delta * root.columns
    if (next < 0) next = 0
    if (next >= count) next = count - 1
    root.selectedIndex = next
  }

  function launchItem(item) {
    if (!item || !item.cmd) return
    root.dismiss()
    Quickshell.execDetached(["sh", "-c", String(item.cmd)])
  }

  function resolveIcon(name) {
    if (!name) return ""
    if (name.indexOf("/") === 0) return "file://" + name
    var p = Quickshell.iconPath(name, true)
    return p ? p : ""
  }

  Process {
    id: statusProbe
    command: ["sh", "-c", "mode=desktop; if rp6-input-mode status 2>/dev/null | grep -qi gamepad; then mode=gamepad; fi; fan=$(cat /var/lib/rp6/fan-mode 2>/dev/null || echo balanced); printf '%s|%s\n' \"$mode\" \"$fan\""]
    stdout: SplitParser {
      onRead: function(line) {
        var parts = String(line || "").trim().split("|")
        if (parts.length >= 2) {
          root.inputModeLabel = parts[0] || "desktop"
          root.fanModeLabel = parts[1] || "balanced"
        }
      }
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "rp6-launcher"

    Item {
      anchors.fill: parent

      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        target: null
        onWheel: function(event) {
          root.handleWheelTab(event.angleDelta.y)
          event.accepted = true
        }
      }

      Rectangle {
        anchors.fill: parent
        color: root.scrim
      }

      MouseArea {
        anchors.fill: parent
        onClicked: root.dismiss()
      }

      BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      radius: root.cornerRadius
      anchors.centerIn: parent
      color: root.background
      borderSpec: root.borderSpec
      padding: root.cardPadding

      opacity: root.opened ? 1 : 0
      scale: root.opened ? 1 : 0.97
      Behavior on opacity {
        NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
      }
      Behavior on scale {
        NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }

      MouseArea {
        anchors.fill: parent
        onClicked: {}
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            root.dismiss()
          } else if (event.key === Qt.Key_Left) {
            root.moveSelection(-1)
          } else if (event.key === Qt.Key_Right) {
            root.moveSelection(1)
          } else if (event.key === Qt.Key_Up) {
            root.moveRow(-1)
          } else if (event.key === Qt.Key_Down) {
            root.moveRow(1)
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.launchItem(root.tabItems[root.selectedIndex])
          } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backspace) {
            root.switchTab(root.currentTab + 1)
          } else if (event.key === Qt.Key_Backtab) {
            root.switchTab(root.currentTab - 1)
          } else if (event.key === Qt.Key_1) {
            root.switchTab(0)
          } else if (event.key === Qt.Key_2) {
            root.switchTab(1)
          } else if (event.key === Qt.Key_3) {
            root.switchTab(2)
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: Style.space(14)

        // Header: title, big touch tabs, and live status badge
        Item {
          id: headerRow
          width: parent.width
          height: root.headerHeight

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(12)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: strings.t("title")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.space(22)
              font.bold: true
            }

            Row {
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(8)

              Repeater {
                model: root.tabKeys
                delegate: Rectangle {
                  required property int index
                  required property string modelData
                  readonly property bool isActiveTab: root.currentTab === index

                  width: Style.space(140)
                  height: Style.space(44)
                  radius: root.cornerRadius
                  color: isActiveTab ? root.selectedBackground : Util.alpha(root.foreground, 0.08)
                  border.width: isActiveTab ? 2 : 1
                  border.color: isActiveTab ? root.selectedText : Util.alpha(root.foreground, 0.16)

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: strings.t("tab." + modelData)
                    color: isActiveTab ? root.selectedText : root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.space(16)
                    font.bold: isActiveTab
                  }

                  MouseArea {
                    anchors.fill: parent
                    onClicked: root.switchTab(index)
                  }
                }
              }
            }
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: strings.t("status.line").arg(root.inputModeLabel).arg(root.fanModeLabel)
            color: Util.alpha(root.foreground, 0.72)
            font.family: root.fontFamily
            font.pixelSize: Style.space(13)
          }
        }

        // Big-icon card grid
        Grid {
          id: tileGrid
          width: parent.width
          height: parent.height - root.headerHeight - root.footerHeight - Style.space(28)
          columns: root.columns
          rows: root.rows
          columnSpacing: root.gridGap
          rowSpacing: root.gridGap

          readonly property real tileW: (width - (columns - 1) * columnSpacing) / columns
          readonly property real tileH: (height - (rows - 1) * rowSpacing) / rows
          readonly property int iconPx: root.currentTab === 1 ? Style.space(84) : Style.space(72)

          Repeater {
            model: root.tabItems
            delegate: Rectangle {
              id: tile
              required property int index
              required property var modelData
              readonly property bool isSelected: root.selectedIndex === index
              readonly property string resolvedIcon: root.resolveIcon(String(modelData.icon || ""))

              width: tileGrid.tileW
              height: tileGrid.tileH
              radius: root.cornerRadius + Style.space(2)
              color: isSelected ? root.selectedBackground : Util.alpha(root.foreground, 0.06)
              border.width: isSelected ? 3 : 1
              border.color: isSelected ? root.selectedText : Util.alpha(root.foreground, 0.14)
              scale: tileMouse.pressed ? 0.97 : 1

              Behavior on scale {
                NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic }
              }

              Column {
                anchors.centerIn: parent
                width: parent.width - Style.space(20)
                spacing: Style.space(10)

                Item {
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: tileGrid.iconPx
                  height: tileGrid.iconPx

                  Image {
                    id: tileImg
                    anchors.fill: parent
                    source: tile.resolvedIcon
                    sourceSize: Qt.size(tileGrid.iconPx * 2, tileGrid.iconPx * 2)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    visible: tile.resolvedIcon !== "" && status === Image.Ready
                  }

                  Text {
                    anchors.centerIn: parent
                    visible: !tileImg.visible
                    textFormat: Text.PlainText
                    text: String(tile.modelData.glyph || "\u{F0297}")
                    color: tile.isSelected ? root.selectedText : root.foreground
                    font.family: Style.font.family
                    font.pixelSize: Math.round(tileGrid.iconPx * 0.72)
                  }
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: strings.t(String(tile.modelData.key))
                  color: tile.isSelected ? root.selectedText : root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.space(18)
                  font.bold: true
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideRight
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: strings.t(String(tile.modelData.key) + ".sub")
                  color: tile.isSelected ? Util.alpha(root.selectedText, 0.85) : Util.alpha(root.foreground, 0.68)
                  font.family: root.fontFamily
                  font.pixelSize: Style.space(13)
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideRight
                }
              }

              MouseArea {
                id: tileMouse
                anchors.fill: parent
                hoverEnabled: true
                onEntered: root.selectedIndex = tile.index
                onClicked: {
                  root.selectedIndex = tile.index
                  root.launchItem(tile.modelData)
                }
              }
            }
          }
        }

        // Footer hint bar
        Item {
          width: parent.width
          height: root.footerHeight

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("hint")
            color: Util.alpha(root.foreground, 0.62)
            font.family: root.fontFamily
            font.pixelSize: Style.space(13)
          }
        }
      }
      }
    }
  }
}
