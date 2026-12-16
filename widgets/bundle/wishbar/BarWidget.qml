import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Steam wishlist tracker. Shows current wishlist total in the bar and a small
// stats popup. Data is fetched by a local Python script (stdlib only) that
// calls the official Steamworks financial reporting endpoint using a local
// config file. All remote fields are treated as untrusted and rendered as
// plain text. The widget is opt-in: add {"id":"nugget.wishbar"} to a layout.
BarWidget {
  id: root
  moduleName: "nugget.wishbar"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property bool popupOpen: false
  property bool loading: false
  property bool loadedOnce: false
  property string errorKey: ""
  property string errorDetail: ""
  property var payload: ({})
  property int total: -1
  property int todayNet: 0
  property int net7: 0
  property int net30: 0
  property var history: []
  property string appName: ""
  property string fetchedAtText: ""
  property int fetchedAt: 0
  property bool cached: false
  property var nextMilestone: null
  property int lastCelebratedTotal: -1
  property bool celebrating: false
  property int celebrateQueued: 0

  readonly property bool opened: popupOpen
  readonly property string iconGlyph: "\u{F02D1}" // md-heart (filled)
  readonly property string scriptPath: Quickshell.env("HOME") + "/.config/omarchy/plugins/ramen.bar/scripts/wishbar-watch"
  readonly property string soundDir: Quickshell.env("HOME") + "/.config/omarchy/plugins/ramen.bar/widgets/bundle/wishbar/sounds"
  readonly property string configPathHint: Quickshell.env("HOME") + "/.config/ramen-bar/wishbar.json"
  readonly property string displayTotal: total >= 0 ? Model.formatNumber(total) : "…"
  readonly property string tooltip: {
    var name = appName !== "" ? appName : strings.t("wishbar.tooltip")
    if (total >= 0) return name + " — " + strings.t("wishbar.wishlists").arg(Model.formatNumber(total))
    if (errorKey !== "") return name + " — " + strings.t("wishbar.notConfigured")
    return name
  }

  function open() { popupOpen = true; refresh(false) }
  function close() { popupOpen = false }
  function toggle() { if (popupOpen) close(); else open() }

  function applyPayload(raw) {
    var parsed = Model.parsePayload(raw)
    if (!parsed.ok) {
      errorKey = "wishbar.error.parse"
      errorDetail = ""
      return
    }
    payload = parsed.data
    errorKey = parsed.data.ok ? "" : ("wishbar.error." + Model.errorKey(parsed.data.error))
    errorDetail = parsed.data.message || ""
    appName = parsed.data.appName || appName
    fetchedAt = parsed.data.fetchedAt || fetchedAt
    fetchedAtText = parsed.data.fetchedAtText || fetchedAtText
    cached = parsed.data.cached === true
    if (typeof parsed.data.total === "number") total = parsed.data.total
    todayNet = parsed.data.todayNet || 0
    net7 = parsed.data.net7 || 0
    net30 = parsed.data.net30 || 0
    history = Array.isArray(parsed.data.history) ? parsed.data.history : history
    nextMilestone = parsed.data.nextMilestone || null
    loadedOnce = true

    if (parsed.data.ok && parsed.data.celebrate === true) maybeCelebrate(parsed.data)
  }

  function maybeCelebrate(data) {
    var t = typeof data.total === "number" ? data.total : -1
    if (t < 0) return
    if (t === lastCelebratedTotal) return
    lastCelebratedTotal = t
    var delta = typeof data.delta === "number" ? data.delta : 0
    if (delta <= 0) return
    var soundEnabled = !data.config || data.config.soundEnabled !== false
    if (!soundEnabled) return
    playCelebration(delta, data.crossedMilestone, data.jackpotAt)
  }

  function soundCommand(file) {
    // Fixed local path only. Try pw-play then paplay then aplay.
    var p = soundDir + "/" + file
    return ["sh", "-c", "command -v pw-play >/dev/null 2>&1 && exec pw-play \"$1\" || command -v paplay >/dev/null 2>&1 && exec paplay \"$1\" || command -v aplay >/dev/null 2>&1 && exec aplay -q \"$1\" || true", "sh", p]
  }

  function playCelebration(delta, crossedMilestone, jackpotAt) {
    if (celebrating) return
    celebrating = true
    var plan = Model.celebrationPlan(delta, jackpotAt)
    var ticks = plan.ticks
    var i = 0
    celebrateStep.plan = plan
    celebrateStep.index = 0
    celebrateStep.crossedMilestone = crossedMilestone
    celebrateStep.start()
  }

  Timer {
    id: celebrateStep
    interval: 120
    repeat: true
    property var plan: ({ ticks: 0, intervals: [], jackpot: false })
    property int index: 0
    property var crossedMilestone: null
    onTriggered: {
      if (index >= (plan.ticks || 0)) {
        stop()
        finaleTimer.crossedMilestone = crossedMilestone
        finaleTimer.jackpot = plan.jackpot === true
        finaleTimer.restart()
        return
      }
      var iv = plan.intervals && plan.intervals[index] !== undefined ? plan.intervals[index] : 0.1
      interval = Math.max(40, Math.round(iv * 1000))
      index++
      tickSound.command = root.soundCommand("tick.wav")
      tickSound.running = false
      tickSound.running = true
    }
  }

  Timer {
    id: finaleTimer
    interval: 180
    repeat: false
    property var crossedMilestone: null
    property bool jackpot: false
    onTriggered: {
      var file = "jackpot.wav"
      if (crossedMilestone && crossedMilestone.isMajor) file = "milestone-major.wav"
      else if (crossedMilestone) file = "milestone.wav"
      else if (jackpot) file = "jackpot.wav"
      else { root.celebrating = false; return }
      finaleSound.command = root.soundCommand(file)
      finaleSound.running = false
      finaleSound.running = true
      celebrateDone.restart()
    }
  }

  Timer {
    id: celebrateDone
    interval: 1200
    repeat: false
    onTriggered: root.celebrating = false
  }

  Process { id: tickSound; running: false }
  Process { id: finaleSound; running: false }

  function refresh(force) {
    if (refreshProc.running) return
    loading = true
    refreshProc.command = force ? ["python3", root.scriptPath, "--refresh"] : ["python3", root.scriptPath]
    refreshProc.running = false
    refreshProc.running = true
  }

  Process {
    id: refreshProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.loading = false
        var t = String(text || "").trim()
        if (t !== "") root.applyPayload(t)
        else if (!root.loadedOnce) { root.errorKey = "wishbar.error.fetch"; root.errorDetail = "" }
      }
    }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(code) {
      root.loading = false
      if (code !== 0 && String(refreshProc.stdout.text || "").trim() === "" && !root.loadedOnce) {
        root.errorKey = "wishbar.error.fetch"
        root.errorDetail = ""
      }
    }
  }

  // Poll periodically; the script itself decides whether to hit Steam or use cache.
  Timer {
    interval: 5 * 60 * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh(false)
  }

  ShellIpc {
    target: "nugget.wishbar"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh(true) }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.iconGlyph + " " + root.displayTotal
    foreground: "#ffffff"
    tooltipText: root.tooltip
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.refresh(true)
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    centerOnBar: false
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(column.implicitHeight, Style.space(520))

    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

      Row {
        width: parent.width
        spacing: Style.space(8)
        Text {
          width: Math.max(0, parent.width - actionsRow.implicitWidth - Style.space(6))
          textFormat: Text.PlainText
          text: root.appName !== "" ? root.appName : strings.t("wishbar.title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
          elide: Text.ElideRight
        }
        Row {
          id: actionsRow
          spacing: Style.space(4)
          Button {
            iconText: "󰑐"
            iconSize: Style.font.body
            foreground: Commons.Color.popups.text
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(4)
            tooltipText: strings.t("wishbar.refresh")
            onClicked: root.refresh(true)
          }
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: root.total >= 0 ? strings.t("wishbar.total").arg(Model.formatNumber(root.total)) : strings.t("wishbar.loading")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.bold: true
      }

      Row {
        width: parent.width
        spacing: Style.space(14)
        Repeater {
          model: [
            { label: strings.t("wishbar.today"), value: Model.signed(root.todayNet) },
            { label: strings.t("wishbar.days7"), value: Model.signed(root.net7) },
            { label: strings.t("wishbar.days30"), value: Model.signed(root.net30) }
          ]
          delegate: Column {
            required property var modelData
            spacing: Style.space(2)
            Text {
              textFormat: Text.PlainText
              text: modelData.value
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              text: modelData.label
              color: Commons.Color.popups.text
              opacity: 0.65
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }
        }
      }

      // 14-day history bars
      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: chart.hoveredDay
          ? (chart.hoveredDay.date + "  ·  " + strings.t("wishbar.adds") + ": " + String(chart.hoveredDay.adds || 0)
             + "  " + strings.t("wishbar.removes") + ": " + String((chart.hoveredDay.deletes || 0) + (chart.hoveredDay.purchases || 0) + (chart.hoveredDay.gifts || 0))
             + "  " + strings.t("wishbar.net") + ": " + Model.signed(chart.hoveredDay.net || 0))
          : strings.t("wishbar.history")
        color: Commons.Color.popups.text
        opacity: 0.85
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      Row {
        id: chart
        width: parent.width
        height: Style.space(56)
        spacing: Style.space(3)
        property int maxAbs: Model.maxAbs(root.history)
        property var hoveredDay: null

        Repeater {
          model: root.history
          delegate: Item {
            id: barItem
            required property var modelData
            width: Math.max(2, (chart.width - Style.space(3) * 13) / 14)
            height: chart.height

            Rectangle {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.verticalCenter
              width: parent.width
              radius: 2
              color: Commons.Color.accent
              visible: (modelData.net || 0) > 0
              height: visible ? Math.max(2, (chart.height / 2 - 2) * (modelData.net / Math.max(1, chart.maxAbs))) : 0
            }
            Rectangle {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.top: parent.verticalCenter
              width: parent.width
              radius: 2
              color: Commons.Color.urgent
              visible: (modelData.net || 0) < 0
              height: visible ? Math.max(2, (chart.height / 2 - 2) * (Math.abs(modelData.net) / Math.max(1, chart.maxAbs))) : 0
            }
            Rectangle {
              anchors.centerIn: parent
              width: parent.width
              height: 1
              color: Commons.Color.popups.text
              opacity: 0.15
            }

            MouseArea {
              id: barHover
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.NoButton
              onEntered: chart.hoveredDay = modelData
              onExited: if (chart.hoveredDay === modelData) chart.hoveredDay = null
            }

            Rectangle {
              visible: barHover.containsMouse
              z: 10
              radius: Style.space(4)
              color: Commons.Color.popups.background
              border.width: 1
              border.color: Qt.alpha(Commons.Color.popups.text, 0.15)
              width: tipCol.implicitWidth + Style.space(10)
              height: tipCol.implicitHeight + Style.space(8)
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.top
              anchors.bottomMargin: Style.space(4)

              Column {
                id: tipCol
                anchors.centerIn: parent
                spacing: Style.space(1)
                Text {
                  textFormat: Text.PlainText
                  text: modelData.date || ""
                  color: Commons.Color.popups.text
                  opacity: 0.7
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("wishbar.adds") + ": " + String(modelData.adds || 0)
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("wishbar.removes") + ": " + String((modelData.deletes || 0) + (modelData.purchases || 0) + (modelData.gifts || 0))
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("wishbar.net") + ": " + Model.signed(modelData.net || 0)
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }
            }
          }
        }
      }

      Text {
        width: parent.width
        visible: root.nextMilestone && root.nextMilestone.value
        textFormat: Text.PlainText
        text: root.nextMilestone ? strings.t("wishbar.nextMilestone").arg(Model.formatNumber(root.nextMilestone.value)) : ""
        color: Commons.Color.popups.text
        opacity: 0.8
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        width: parent.width
        visible: root.errorKey !== ""
        textFormat: Text.PlainText
        text: root.errorDetail !== "" ? root.errorDetail : strings.t(root.errorKey)
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        width: parent.width
        visible: root.errorKey !== ""
        textFormat: Text.PlainText
        text: strings.t("wishbar.configHint").arg(root.configPathHint)
        color: Commons.Color.popups.text
        opacity: 0.7
        wrapMode: Text.WordWrap
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        width: parent.width
        visible: root.fetchedAtText !== ""
        textFormat: Text.PlainText
        text: (root.cached ? strings.t("wishbar.cached") + " · " : "") + strings.t("wishbar.updated").arg(root.fetchedAtText)
        color: Commons.Color.popups.text
        opacity: 0.55
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }
}
