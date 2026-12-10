import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Ui

// SUPER+P overlay: picking a pair connects it, picking a connected pair disconnects it.
Item {
  id: root

  property var shell: null
  property var manifest: null
  readonly property string homePath: Quickshell.env("HOME")
  readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") || (homePath + "/.local/state")
  readonly property string pluginDir: (manifest && manifest.__sourceDir) || (homePath + "/.config/omarchy/plugins/jeffrey.earbuds")
  readonly property string pluginId: (manifest && manifest.id) || "jeffrey.earbuds"

  readonly property var devices: [
    { name: "AirPods Pro", mac: "30:82:16:AF:18:92", status: "librepods" },
    { name: "OnePlus Buds 4", mac: "88:92:CC:F5:93:FD", status: "oneplus-experience" }
  ]

  property bool opened: false
  property var connectedMacs: []
  property var batteries: ["", ""]
  property string lastMac: ""
  property int selectedIndex: 0
  // The fresh probe lands after the panel is up; it may only move a cursor the user hasn't.
  property bool userMoved: false

  readonly property var rows: {
    var out = []
    for (var i = 0; i < devices.length; i++) {
      var on = connectedMacs.indexOf(devices[i].mac) !== -1
      var sub = on ? "Connected" : "Disconnected"
      if (on && batteries[i]) sub += "  ·  " + batteries[i]
      out.push({ icon: on ? "󱡏" : "󱡒", title: devices[i].name, sub: sub, on: on })
    }
    return out
  }

  property color background: Color.menu.background
  property color foreground: Color.menu.text
  property color border: Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Color.menu.scrim
  property color selectedBackground: Color.menu.selectedBackground
  property color selectedText: Color.menu.selectedText
  property string fontFamily: Style.font.menuFamily
  readonly property int cornerRadius: Style.cornerRadius
  readonly property int contentMargin: Style.spacing.panelPadding
  readonly property int rowHeight: Math.max(Style.space(52), Style.font.title + Style.font.caption + Style.spacing.controlPaddingY * 3)

  function open(payloadJson) {
    root.opened = true
    root.userMoved = false
    root.selectedIndex = root.defaultIndex()
    root.refresh()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
  }

  function dismiss() {
    root.opened = false
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide(root.pluginId)
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function refresh() {
    if (!probe.running) probe.running = true
  }

  // A pair that is connected now counts as the latest one, then the last one picked here.
  function defaultIndex() {
    for (var i = 0; i < devices.length; i++)
      if (connectedMacs.indexOf(devices[i].mac) !== -1) return i
    for (var j = 0; j < devices.length; j++)
      if (devices[j].mac === lastMac) return j
    return 0
  }

  function parseConnected(text) {
    var macs = []
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = /^Device ([0-9A-F:]{17}) /.exec(lines[i])
      if (m) macs.push(m[1])
    }
    connectedMacs = macs
    if (!userMoved) selectedIndex = defaultIndex()
  }

  // The OnePlus daemon reports -1 for unknown levels, so anything below 1 is left out.
  function readBattery(index, text) {
    var label = ""
    try {
      var s = JSON.parse(text)
      if (s.connected === true) {
        var parts = []
        if (s.left && s.left.level > 0) parts.push("L " + s.left.level + "%")
        if (s.right && s.right.level > 0) parts.push("R " + s.right.level + "%")
        if (s.case && s.case.available && s.case.level > 0) parts.push("Case " + s.case.level + "%")
        label = parts.join("  ")
      }
    } catch (e) {}
    var next = batteries.slice()
    next[index] = label
    batteries = next
  }

  function select(delta) {
    userMoved = true
    selectedIndex = (selectedIndex + delta + rows.length) % rows.length
  }

  function activate(index) {
    if (index < 0 || index >= rows.length) return
    var device = devices[index]
    root.dismiss()
    Quickshell.execDetached([root.pluginDir + "/connect.sh", rows[index].on ? "disconnect" : "connect", device.mac, device.name])
  }

  Process {
    id: probe
    command: ["bluetoothctl", "devices", "Connected"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.parseConnected(text)
    }
  }

  FileView {
    path: root.stateDir + "/jeffrey.earbuds/last"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.lastMac = text().trim()
  }

  Repeater {
    model: root.devices.length

    Item {
      id: source
      required property int index

      FileView {
        path: root.stateDir + "/" + root.devices[source.index].status + "/status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: {
          reload()
          if (root.opened) root.refresh()
        }
        onLoaded: root.readBattery(source.index, text())
      }
    }
  }

  PanelWindow {
    id: panel
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-earbuds"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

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
      width: Math.min(Style.space(420), panel.width - Style.gapsOut * 2)
      height: list.implicitHeight + card.contentTopInset + card.contentBottomInset
      radius: root.cornerRadius
      anchors.centerIn: parent
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          var k = event.key
          if (k === Qt.Key_Escape) {
            root.dismiss()
          } else if (k === Qt.Key_Up || k === Qt.Key_Backtab || k === Qt.Key_K) {
            root.select(-1)
          } else if (k === Qt.Key_Down || k === Qt.Key_Tab || k === Qt.Key_J) {
            root.select(1)
          } else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
            root.activate(root.selectedIndex)
          } else if (k >= Qt.Key_1 && k <= Qt.Key_9) {
            root.activate(k - Qt.Key_1)
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        id: list
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: card.contentTopInset
        anchors.leftMargin: card.contentLeftInset
        anchors.rightMargin: card.contentRightInset
        spacing: Style.space(4)

        Repeater {
          model: root.rows

          Rectangle {
            id: rowItem
            required property int index
            required property var modelData
            readonly property bool hasCursor: index === root.selectedIndex
            readonly property color ink: hasCursor ? root.selectedText : root.foreground

            width: list.width
            height: root.rowHeight
            radius: root.cornerRadius
            color: hasCursor ? root.selectedBackground : "transparent"

            Text {
              id: icon
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.font.display + Style.space(6)
              text: rowItem.modelData.icon
              color: rowItem.ink
              opacity: rowItem.modelData.on || rowItem.hasCursor ? 1 : 0.6
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
            }

            Column {
              anchors.left: icon.right
              anchors.right: number.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: rowItem.modelData.title
                color: rowItem.ink
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
                font.bold: rowItem.modelData.on
                elide: Text.ElideRight
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: rowItem.modelData.sub
                color: rowItem.ink
                opacity: 0.65
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }

            Text {
              id: number
              textFormat: Text.PlainText
              anchors.right: parent.right
              anchors.rightMargin: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              text: rowItem.hasCursor ? (rowItem.modelData.on ? "Disconnect" : "Connect") : String(rowItem.index + 1)
              color: rowItem.ink
              opacity: rowItem.hasCursor ? 0.75 : 0.45
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              // Only real movement selects: the card can open under a resting pointer.
              onPositionChanged: {
                root.userMoved = true
                root.selectedIndex = rowItem.index
              }
              onClicked: root.activate(rowItem.index)
            }
          }
        }
      }
    }
  }
}
