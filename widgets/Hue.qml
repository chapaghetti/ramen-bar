import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Hue light controls for the bar. The bundled `hue-bridge` adapter speaks to
// the local Hue bridge directly; no third-party CLI or package is required.
// The icon reads state via `hue-bridge status` and the popup sends updates
// through `hue-bridge set` / `hue-bridge set-all`.
Item {
  id: root

  property var bar: null
  property string moduleName: "hue"
  property var settings: ({})

  property var lights: []
  property string expandedLightId: ""
  property bool installed: false
  property bool available: false
  property bool loaded: false
  property bool pairing: false
  property string phase: "loading"
  property string bridge: ""
  property string message: ""
  property bool refreshPending: false
  property string lastResponse: ""
  property string lastPairResponse: ""
  property int pairSecondsLeft: 0

  // Hide only when the adapter itself is missing. A bridge that is present but
  // unpaired keeps a dimmed icon so the popup can guide the user through it.
  visible: root.installed

  readonly property string icon: "󰚵"
  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string adapterPath: {
    var value = root.settings && root.settings.adapter ? String(root.settings.adapter) : ""
    if (!value) value = root.home + "/.config/omarchy/bar/modules/hue-bridge"
    return value.replace(/^~\//, root.home + "/")
  }
  readonly property string configPath: {
    var value = root.settings && root.settings.config ? String(root.settings.config) : ""
    if (!value) value = root.home + "/.config/ramen-bar/hue.json"
    return value.replace(/^~\//, root.home + "/")
  }
  readonly property string subnet: root.settings && root.settings.subnet
    ? String(root.settings.subnet) : ""

  // Panel interface used by the bar's keyboard/IPC routing. Exposing these
  // lets `omarchy.bar toggleModule hue` open the popup on the focused monitor.
  readonly property bool opened: popup.open

  readonly property int totalCount: lights.length
  readonly property int onCount: {
    var count = 0
    for (var i = 0; i < root.lights.length; i++) {
      if (root.lights[i].on) count++
    }
    return count
  }

  readonly property var colors: [
    { key: "white", label: "White" },
    { key: "red", label: "Red" },
    { key: "orange", label: "Orange" },
    { key: "yellow", label: "Yellow" },
    { key: "lime", label: "Lime" },
    { key: "green", label: "Green" },
    { key: "blue", label: "Blue" },
    { key: "purple", label: "Purple" },
    { key: "pink", label: "Pink" }
  ]

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  width: button.implicitWidth
  height: button.implicitHeight

  function open() {
    popup.open = true
  }

  function close() {
    popup.open = false
  }

  function adapterArgs(parts) {
    var args = [root.adapterPath, "--config", root.configPath]
    if (root.subnet) args = args.concat(["--subnet", root.subnet])
    return args.concat(parts)
  }

  function shellCommand(parts) {
    return root.adapterArgs(parts).map(function(part) {
      return Util.shellQuote(String(part))
    }).join(" ")
  }

  function refresh(manual) {
    if (manual !== true && (root.pairing || root.phase === "need_bridge")) return
    if (stateProc.running) {
      root.refreshPending = true
      return
    }
    root.lastResponse = ""
    stateProc.command = ["bash", "-lc", root.shellCommand(["status"])]
    stateProc.running = true
  }

  function discover() {
    if (stateProc.running) {
      root.refreshPending = true
      return
    }
    root.lastResponse = ""
    stateProc.command = ["bash", "-lc", root.shellCommand(["discover"])]
    stateProc.running = true
  }

  function applyStatus(raw, allowPair) {
    var data
    try {
      data = JSON.parse(raw)
    } catch (error) {
      root.phase = "error"
      root.message = "Could not read the Hue adapter response."
      root.available = false
      root.loaded = true
      return
    }

    var state = data.state || "error"
    root.loaded = true
    root.bridge = data.bridge || ""

    if (state === "ok") {
      root.phase = "ready"
      root.lights = Array.isArray(data.lights) ? data.lights : []
      root.available = true
      root.message = ""
    } else if (state === "need_pairing") {
      root.phase = "pairing"
      root.available = false
      root.message = data.message || ""
      if (allowPair !== false) root.startPair()
    } else if (state === "need_bridge") {
      root.phase = "need_bridge"
      root.available = false
      root.message = data.message || "No Hue bridge found."
    } else {
      root.phase = "error"
      root.available = false
      root.message = data.message || "Hue bridge error."
    }
  }

  function startPair() {
    if (pairProc.running) return
    root.pairing = true
    root.pairSecondsLeft = 75
    root.lastPairResponse = ""
    pairProc.command = ["bash", "-lc", root.shellCommand(["pair"])]
    pairProc.running = true
    pairCountdown.start()
  }

  function cancelPair() {
    pairProc.running = false
    pairCountdown.stop()
    root.pairing = false
    root.phase = "error"
    root.message = "Pairing cancelled. Press Refresh to try again."
  }

  function patchLight(id, patch) {
    var next = []
    for (var i = 0; i < root.lights.length; i++) {
      var light = root.lights[i]
      if (light.id === id) {
        var updated = {}
        for (var key in light) updated[key] = light[key]
        for (var changed in patch) updated[changed] = patch[changed]
        next.push(updated)
      } else {
        next.push(light)
      }
    }
    root.lights = next
  }

  function command(id, patch) {
    if (!id || !root.available) return
    Util.execDetached(root.shellCommand(["set", id, JSON.stringify(patch)]))
    root.patchLight(id, patch)
    afterCommandTimer.restart()
  }

  function setLight(light, patch) {
    if (!light || !light.id) return
    root.command(light.id, patch)
  }

  function setAll(on) {
    if (!root.available) return
    Util.execDetached(root.shellCommand(["set-all", JSON.stringify({ on: on })]))
    for (var i = 0; i < root.lights.length; i++) {
      root.patchLight(root.lights[i].id, { on: on })
    }
    afterCommandTimer.restart()
  }

  function toggleExpanded(id) {
    root.expandedLightId = root.expandedLightId === id ? "" : id
  }

  function statusText() {
    if (root.phase === "loading") return "Looking for a Hue bridge…"
    if (root.phase === "pairing") {
      return "Press the link button on " + (root.bridge || "your Hue bridge")
        + "… " + root.pairSecondsLeft + "s left"
    }
    if (root.phase === "need_bridge") {
      return root.message || "No Hue bridge found. Scan the network or set 'bridge' in the Hue config."
    }
    if (root.phase === "error") return root.message || "Hue bridge error."
    if (root.phase === "ready" && root.lights.length === 0) return "No lights found on this bridge."
    return ""
  }

  Timer {
    id: pollTimer
    interval: 10000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh(false)
  }

  Timer {
    id: afterCommandTimer
    interval: 700
    onTriggered: root.refresh(false)
  }

  Timer {
    id: pairCountdown
    interval: 1000
    repeat: true
    onTriggered: {
      root.pairSecondsLeft = Math.max(0, root.pairSecondsLeft - 1)
      if (root.pairSecondsLeft === 0) pairCountdown.stop()
    }
  }

  Process {
    id: stateProc
    // bash -c makes a missing adapter observable as exit 127 instead of
    // failing at QProcess start, which would never emit onExited.
    command: ["bash", "-lc", "true"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.lastResponse = text
    }

    onExited: function(exitCode) {
      root.installed = exitCode !== 127
      if (!root.installed) {
        root.phase = "error"
        root.message = "Hue adapter not found. Install widgets/hue-bridge beside hue.qml."
        root.available = false
        root.loaded = true
        return
      }
      if (exitCode !== 0) {
        root.phase = "error"
        root.message = "Hue adapter failed."
        root.available = false
        root.loaded = true
      } else {
        root.applyStatus(root.lastResponse, true)
      }
      if (root.refreshPending) {
        root.refreshPending = false
        Qt.callLater(function() { root.refresh(false) })
      }
    }
  }

  Process {
    id: pairProc
    command: ["bash", "-lc", "true"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.lastPairResponse = text
    }

    onExited: function(exitCode) {
      pairCountdown.stop()
      root.pairing = false
      if (exitCode !== 0) {
        root.phase = "error"
        root.message = "Hue pairing failed."
        root.loaded = true
        return
      }
      root.applyStatus(root.lastPairResponse, false)
    }
  }

  WidgetButton {
    id: button
    bar: root.bar
    text: root.icon
    // Tray symbols paint with bar.foreground and never switch to bar.urgent
    // when active, which is what the indicator-style widgets do.
    active: false
    useActiveColor: false
    foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
    dimmed: root.phase !== "ready"
    tooltipText: {
      if (root.phase === "ready") return "Hue lights (" + root.onCount + "/" + root.totalCount + " on)"
      if (root.phase === "pairing") return "Press the Hue bridge link button"
      return "Hue lights setup required"
    }

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        popup.open = !popup.open
      } else if (mouseButton === Qt.MiddleButton || mouseButton === Qt.RightButton) {
        root.refresh(true)
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    owner: root
    bar: root.bar
    triggerMode: "click"
    padding: Style.space(8)
    contentWidth: fittedContentWidth(Style.space(360))
    contentHeight: fittedContentHeight(Math.min(pane.implicitHeight, Style.space(560)))

    onOpenChanged: if (popup.open) root.refresh(true)

    Column {
      id: pane
      width: parent.width
      spacing: Style.space(6)

      Row {
        id: headerRow
        width: parent.width
        spacing: Style.space(6)

        Text {
          id: titleText
          anchors.verticalCenter: parent.verticalCenter
          text: "Hue lights"
          color: Commons.Color.foreground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Text {
          id: countText
          anchors.verticalCenter: parent.verticalCenter
          text: root.totalCount > 0 ? root.onCount + "/" + root.totalCount + " on" : "no lights"
          color: Qt.darker(Commons.Color.foreground, 1.35)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }

        Item {
          width: Math.max(0, headerRow.width - titleText.implicitWidth - countText.implicitWidth
            - allOnButton.implicitWidth - allOffButton.implicitWidth - refreshButton.implicitWidth
            - headerRow.spacing * 5)
          height: 1
        }

        Button {
          id: allOnButton
          anchors.verticalCenter: parent.verticalCenter
          text: "All on"
          enabled: root.available && root.totalCount > 0 && root.onCount < root.totalCount
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(3)
          onClicked: root.setAll(true)
        }

        Button {
          id: allOffButton
          anchors.verticalCenter: parent.verticalCenter
          text: "All off"
          enabled: root.available && root.onCount > 0
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(3)
          onClicked: root.setAll(false)
        }

        Button {
          id: refreshButton
          anchors.verticalCenter: parent.verticalCenter
          iconText: "󰅱"
          tooltipText: "Refresh"
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(5)
          verticalPadding: Style.space(3)
          onClicked: root.refresh(true)
        }
      }

      Text {
        id: statusLine
        width: parent.width
        text: root.statusText()
        visible: text !== ""
        color: Qt.darker(Commons.Color.foreground, 1.35)
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
      }

      Row {
        id: setupRow
        width: parent.width
        spacing: Style.space(6)
        visible: root.phase !== "ready"

        Button {
          text: "Scan network"
          visible: root.phase === "need_bridge"
          enabled: !stateProc.running
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(3)
          onClicked: root.discover()
        }

        Button {
          text: "Cancel"
          visible: root.pairing
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(3)
          onClicked: root.cancelPair()
        }

        Button {
          text: "Retry"
          visible: root.phase === "error"
          enabled: !stateProc.running
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(3)
          onClicked: root.refresh(true)
        }
      }

      Flickable {
        id: lightFlick
        width: parent.width
        height: Math.min(lightColumn.implicitHeight, Style.space(420))
        implicitWidth: width
        implicitHeight: height
        contentWidth: width
        contentHeight: lightColumn.implicitHeight
        clip: true
        interactive: contentHeight > height
        visible: root.available && root.lights.length > 0

        Column {
          id: lightColumn
          width: parent.width
          spacing: Style.space(6)

          Repeater {
            model: root.lights
            delegate: LightRow {}
          }
        }
      }
    }
  }

  component LightRow: Item {
    id: row
    property var light: modelData
    property bool expanded: root.expandedLightId === row.light.id

    width: lightColumn.width
    // `content` is inset by Style.space(6) at the top and bottom. Account for
    // both insets so the capsule contains the toggle's hover ring and centers
    // the track vertically.
    height: content.implicitHeight + Style.space(12)
    implicitHeight: height

    BorderSurface {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: Style.controlFill(false, false, Commons.Color.foreground, Commons.Color.accent)
      borderSpec: Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)
    }

    Column {
      id: content
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(6)
      spacing: Style.space(4)

      Row {
        id: header
        width: parent.width
        spacing: Style.space(6)

        ToggleSwitch {
          id: toggle
          anchors.verticalCenter: parent.verticalCenter
          checked: row.light.on
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          accent: Commons.Color.accent
          onToggled: root.setLight(row.light, { on: !row.light.on })

          // ToggleSwitch's own selected fill is only ~18% opaque. Paint a
          // stronger accent layer behind its track while the light is on.
          // Keeping `foreground` as the text color preserves knob contrast.
          Rectangle {
            z: -1
            anchors.centerIn: parent
            width: toggle.trackWidth
            height: toggle.trackHeight
            radius: toggle.rounded ? height / 2 : 0
            color: Qt.alpha(Commons.Color.accent, 0.6)
            opacity: toggle.checked ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
          }
        }

        Button {
          id: nameButton
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(Style.space(48), header.width - toggle.width - stateText.implicitWidth
            - expandButton.implicitWidth - header.spacing * 3)
          height: Math.max(toggle.implicitHeight, expandButton.implicitHeight)
          text: row.light.name
          leftAlign: true
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(2)
          onClicked: root.toggleExpanded(row.light.id)
        }

        Text {
          id: stateText
          anchors.verticalCenter: parent.verticalCenter
          text: row.light.on ? Math.round(row.light.brightness) + "%" : "off"
          color: row.light.on
            ? Commons.Color.accent
            : Qt.darker(Commons.Color.foreground, 1.4)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }

        Button {
          id: expandButton
          anchors.verticalCenter: parent.verticalCenter
          iconText: row.expanded ? "󰅀" : "󰅂"
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(2)
          onClicked: root.toggleExpanded(row.light.id)
        }
      }

      Column {
        id: details
        width: parent.width
        visible: row.expanded
        spacing: Style.space(2)

        Text {
          width: parent.width
          text: "Brightness · " + Math.round(row.light.brightness) + "%"
          color: Qt.darker(Commons.Color.foreground, 1.25)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }

        PanelSlider {
          width: parent.width
          bar: root.bar
          minimum: 0
          maximum: 100
          step: 1
          integer: true
          value: row.light.brightness
          onReleased: function(value) {
            root.setLight(row.light, { on: true, brightness: Math.round(value) })
          }
        }

        Text {
          width: parent.width
          text: "Warmth · " + Math.round(row.light.temperature) + " mrd"
          color: Qt.darker(Commons.Color.foreground, 1.25)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }

        PanelSlider {
          width: parent.width
          bar: root.bar
          minimum: 153
          maximum: 500
          step: 1
          integer: true
          value: row.light.temperature
          onReleased: function(value) {
            root.setLight(row.light, { on: true, temperature: Math.round(value) })
          }
        }

        Text {
          width: parent.width
          text: "Color"
          color: Qt.darker(Commons.Color.foreground, 1.25)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }

        Grid {
          anchors.horizontalCenter: parent.horizontalCenter
          columns: 5
          spacing: Style.space(4)

          Repeater {
            model: root.colors
            delegate: Button {
              required property var modelData
              width: Style.space(58)
              text: modelData.label
              foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
              fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
              fontSize: Style.font.caption
              horizontalPadding: Style.space(4)
              verticalPadding: Style.space(3)
              onClicked: root.setLight(row.light, { on: true, color: modelData.key })
            }
          }
        }
      }
    }
  }
}
