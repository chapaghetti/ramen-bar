import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Hue light controls for the bar. Mirrors ~/bin/hue-tui.sh without the terminal:
// the icon reads state from `openhue get light --json`, and the popup issues
// `openhue set light ...` directly.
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
  property bool refreshPending: false
  property string lastResponse: ""

  // Absent openhue means this opt-in module contributes nothing to the bar.
  // A present-but-unreachable bridge keeps a dimmed icon with an explanation.
  visible: root.installed

  readonly property string icon: "󰚵"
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

  function close() {
    popup.open = false
  }

  function parseLights(raw) {
    var data = JSON.parse(raw)
    if (!Array.isArray(data)) throw new Error("unexpected Hue response")

    var parsed = []
    for (var i = 0; i < data.length; i++) {
      var entry = data[i] || {}
      var hue = entry.HueData || {}
      var on = hue.on && typeof hue.on.on === "boolean" ? hue.on.on : false
      var brightness = hue.dimming && typeof hue.dimming.brightness === "number"
        ? hue.dimming.brightness : 0
      var temperature = hue.color_temperature && typeof hue.color_temperature.mirek === "number"
        ? hue.color_temperature.mirek : 366

      parsed.push({
        id: entry.Id || "",
        name: entry.Name || ("Light " + (i + 1)),
        on: on,
        brightness: brightness,
        temperature: temperature
      })
    }
    return parsed
  }

  function refresh() {
    if (stateProc.running) {
      root.refreshPending = true
      return
    }
    root.lastResponse = ""
    stateProc.running = true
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

  function command(parts, patchId, patch) {
    if (!parts || parts.length === 0 || !root.available) return
    // Wrap in bash so a missing openhue binary still produces an exit code
    // instead of QProcess silently failing to start.
    var shellCommand = parts.map(function(part) {
      return Util.shellQuote(String(part))
    }).join(" ")
    Util.execDetached(shellCommand)
    if (patchId) root.patchLight(patchId, patch || {})
    afterCommandTimer.restart()
  }

  function setLight(light, args, patch) {
    if (!light || !light.id) return
    root.command(["openhue", "set", "light", light.id].concat(args), light.id, patch)
  }

  function setAll(on) {
    var ids = []
    for (var i = 0; i < root.lights.length; i++) {
      if (root.lights[i].id) ids.push(root.lights[i].id)
    }
    if (ids.length === 0) return

    var args = on ? ["--on"] : ["--off"]
    root.command(["openhue", "set", "light"].concat(ids, args))
    for (var j = 0; j < root.lights.length; j++) {
      root.patchLight(root.lights[j].id, { on: on })
    }
  }

  function toggleExpanded(id) {
    root.expandedLightId = root.expandedLightId === id ? "" : id
  }

  Timer {
    id: pollTimer
    interval: 10000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: afterCommandTimer
    interval: 700
    onTriggered: root.refresh()
  }

  Process {
    id: stateProc
    // bash -c makes a missing binary observable as exit 127. A bare
    // ["openhue", ...] would fail at QProcess start and onExited would never
    // fire, leaving the widget stuck in its loading state.
    command: ["bash", "-lc", "openhue get light --json"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.lastResponse = text
    }

    onExited: function(exitCode) {
      // bash -lc reports a missing openhue binary as 127. Hide the module in
      // that case so a machine without the AUR dependency sees no dead icon.
      root.installed = exitCode !== 127

      if (exitCode === 0) {
        try {
          root.lights = root.parseLights(root.lastResponse)
          root.available = true
        } catch (error) {
          root.available = false
          console.warn("Hue: could not parse openhue output: " + error)
        }
      } else {
        root.available = false
      }
      root.loaded = true

      if (root.refreshPending) {
        root.refreshPending = false
        Qt.callLater(root.refresh)
      }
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
    dimmed: !root.available
    tooltipText: root.loaded && root.available
      ? "Hue lights (" + root.onCount + "/" + root.totalCount + " on)"
      : "Hue lights unavailable"

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        popup.open = !popup.open
      } else if (mouseButton === Qt.MiddleButton || mouseButton === Qt.RightButton) {
        root.refresh()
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
    contentHeight: fittedContentHeight(Math.min(pane.implicitHeight, Style.space(520)))

    onOpenChanged: if (popup.open) root.refresh()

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
          onClicked: root.refresh()
        }
      }

      Text {
        id: statusLine
        width: parent.width
        visible: !root.loaded || !root.available
        text: !root.loaded
          ? "Reading Hue lights…"
          : "openhue is unavailable or the bridge is unreachable."
        color: Qt.darker(Commons.Color.foreground, 1.35)
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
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
    height: content.implicitHeight + Style.space(4)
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
          onToggled: root.setLight(row.light,
            row.light.on ? ["--off"] : ["--on"],
            { on: !row.light.on })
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
            root.setLight(row.light, ["--on", "-b", String(Math.round(value))],
              { on: true, brightness: Math.round(value) })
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
            root.setLight(row.light, ["--on", "-t", String(Math.round(value))],
              { on: true, temperature: Math.round(value) })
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
              onClicked: root.setLight(row.light, ["--on", "-c", modelData.key], { on: true })
            }
          }
        }
      }
    }
  }
}
