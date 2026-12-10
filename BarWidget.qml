import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui

// Hosts the upstream omapods or OnePlus Experience panel straight from its
// installed plugin folder, so `omarchy plugin update` keeps both current.
Panel {
  id: root
  moduleName: "jeffrey.earbuds"
  ipcTarget: "earbuds"

  readonly property var sources: ({
    pods: Qt.resolvedUrl("../io.github.thisisgm.omapods/Panel.qml"),
    oneplus: Qt.resolvedUrl("../io.github.buildscript-dev.oneplus-experience/Panel.qml")
  })
  readonly property var names: ({ pods: "AirPods", oneplus: "OnePlus Buds" })
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME")
    || Quickshell.env("HOME") + "/.local/state")

  property bool podsConnected: false
  property bool oneplusConnected: false
  property real podsSince: 0
  property real oneplusSince: 0
  property string lastActive: "pods"
  // Picked by hand from the panel; any connect or disconnect hands control back.
  property string viewOverride: ""

  // With both pairs up, the one that connected last is the one in your ears.
  readonly property string active: {
    if (viewOverride !== "") return viewOverride
    if (podsConnected && oneplusConnected) return oneplusSince > podsSince ? "oneplus" : "pods"
    if (oneplusConnected) return "oneplus"
    if (podsConnected) return "pods"
    return lastActive
  }
  readonly property string other: active === "pods" ? "oneplus" : "pods"

  readonly property bool hideWhenDisconnected: setting("hideWhenDisconnected", false) === true
  readonly property var innerSettings: ({
    hideWhenDisconnected: false,
    showBatteryInBar: false,
    ctlPath: setting(active === "pods" ? "podsCtlPath" : "oneplusCtlPath", "")
  })

  visible: loader.status === Loader.Ready && (!hideWhenDisconnected || podsConnected || oneplusConnected)
  implicitWidth: loader.item ? loader.item.implicitWidth : 0
  implicitHeight: loader.item ? loader.item.implicitHeight : 0

  onPodsConnectedChanged: viewOverride = ""
  onOneplusConnectedChanged: viewOverride = ""

  function readConnected(text) {
    try { return JSON.parse(text).connected === true } catch (e) { return false }
  }

  function setPods(on) {
    if (on && !podsConnected) podsSince = Date.now()
    podsConnected = on
  }

  function setOneplus(on) {
    if (on && !oneplusConnected) oneplusSince = Date.now()
    oneplusConnected = on
  }

  function showOther() {
    viewOverride = other
  }

  property bool reopenAfterLoad: false

  function load() {
    reopenAfterLoad = opened
    if (opened) close()
    wiredCatchers = []
    loader.setSource(sources[active], { bar: root.bar, settings: root.innerSettings })
  }

  onInnerSettingsChanged: if (loader.item) loader.item.settings = innerSettings
  onBarChanged: if (loader.item) loader.item.bar = bar
  Component.onCompleted: load()
  onActiveChanged: {
    lastActive = active
    load()
  }

  // The bar matches its open-panel dot and Tab order against this item, so the
  // inner panel's popup has to report to it rather than to itself.
  property var wiredCatchers: []
  property var injectedInto: null

  function findAll(node, test, out, depth) {
    if (!node || depth > 12) return out
    if (test(node)) out.push(node)
    var kids = []
    if (node.data) for (var i = 0; i < node.data.length; i++) kids.push(node.data[i])
    if (node.contentItem) kids.push(node.contentItem)
    for (var j = 0; j < kids.length; j++) findAll(kids[j], test, out, depth + 1)
    return out
  }

  function rewire() {
    var inner = loader.item
    if (!inner) return
    var popups = findAll(inner, function (o) { return o.coordinatorKey !== undefined && o.owner !== undefined }, [], 0)
    for (var i = 0; i < popups.length; i++) if (popups[i].owner !== root) popups[i].owner = root

    var catchers = findAll(inner, function (o) { return typeof o.tabRequested === "function" }, [], 0)
    for (var j = 0; j < catchers.length; j++) {
      if (wiredCatchers.indexOf(catchers[j]) >= 0) continue
      // The inner panel's own Tab handler stays, and finds no slot of its own.
      catchers[j].tabRequested.connect(function (direction) { root.switchPanel(direction) })
      catchers[j].textKey.connect(function (t) { if (String(t).toLowerCase() === "p") root.showOther() })
      wiredCatchers.push(catchers[j])
    }

    if (injectedInto !== inner) {
      var flicks = findAll(inner, function (o) { return o.flickableDirection !== undefined && !!o.contentItem }, [], 0)
      var column = flicks.length > 0 ? flicks[0].contentItem.children[0] : null
      if (column) {
        switchRow.createObject(column, { width: Qt.binding(function () { return column.width }) })
        injectedInto = inner
      }
    }

    // Omarchy can rename these internals in any update; say so instead of breaking quietly.
    if (popups.length === 0) console.warn("jeffrey.earbuds: no popup found in " + loader.source + ", the open-panel dot won't follow it")
    if (catchers.length === 0) console.warn("jeffrey.earbuds: no key catcher found in " + loader.source + ", Tab and P won't work")
    if (injectedInto !== inner) console.warn("jeffrey.earbuds: no content column found in " + loader.source + ", the switch row is missing")
  }

  Component {
    id: switchRow
    SwitchRow {
      label: "Show " + root.names[root.other]
      foreground: loader.item.foreground
      dim: loader.item.dim
      fontFamily: loader.item.fontFamily
      onActivated: root.showOther()
    }
  }

  Loader {
    id: loader
    anchors.fill: parent
    onLoaded: {
      root.rewire()
      if (root.reopenAfterLoad) Qt.callLater(root.open)
    }
    onStatusChanged: if (status === Loader.Error) console.warn("jeffrey.earbuds: could not load " + source)
  }

  onOpenedChanged: if (loader.item && loader.item.opened !== opened) opened ? loader.item.open() : loader.item.close()

  Connections {
    target: loader.item
    ignoreUnknownSignals: true
    function onOpenedChanged() {
      root.rewire()
      if (loader.item.opened !== root.opened) loader.item.opened ? root.open() : root.close()
    }
  }

  FileView {
    path: root.stateDir + "/librepods/status.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.setPods(root.readConnected(text()))
    onLoadFailed: root.setPods(false)
  }

  FileView {
    path: root.stateDir + "/oneplus-experience/status.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.setOneplus(root.readConnected(text()))
    onLoadFailed: root.setOneplus(false)
  }
}
