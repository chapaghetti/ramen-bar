import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// CVE/advisory watch. Shows a small "new items" indicator in the bar and a
// popup list of recent advisories from fixed official HTTPS sources (CISA KEV,
// Arch, Microsoft MSRC, Ubuntu). Data is fetched/normalized by a local script
// (stdlib python3, no AUR deps) into a bounded local cache. All remote fields
// are treated as untrusted and rendered as plain text.
BarWidget {
  id: root
  moduleName: "nugget.cve"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property bool popupOpen: false
  property bool loading: false
  property bool loadedOnce: false
  property string errorKey: ""
  property var items: []
  property var sourceStatus: []
  property int newCount: 0
  property int fetchedAt: 0
  property string fetchedAtText: ""
  property bool cached: false
  property bool stale: false
  property string osFilter: "all" // all | linux | windows | multi
  property string sortMode: "severity" // severity | date | unread
  property bool showMeta: true

  readonly property bool opened: popupOpen
  readonly property string iconGlyph: "\u{F0483}" // md-shield_alert_outline
  readonly property string scriptPath: Quickshell.env("HOME") + "/.config/omarchy/plugins/ramen.bar/scripts/cve-watch"
  readonly property var visibleItems: Model.visibleItems(root.items, root.osFilter, root.sortMode)
  readonly property int visibleNewCount: Model.countNew(root.visibleItems)
  readonly property bool severityVaries: Model.hasSeverityVariation(root.visibleItems)

  function open() { popupOpen = true; refresh(false) }
  function close() { popupOpen = false }
  function toggle() { if (popupOpen) close(); else open() }

  function sourceErrorText(s) {
    if (!s || s.ok === true) return ""
    var name = s.name || s.id || "source"
    var err = s.error || "error"
    return strings.t("cve.sourceError").arg(name).arg(err)
  }

  function applyPayload(raw) {
    var parsed = Model.parsePayload(raw)
    if (!parsed.ok) {
      errorKey = "cve.error"
      return
    }
    items = parsed.items
    sourceStatus = parsed.sources
    newCount = parsed.newCount
    fetchedAt = parsed.fetchedAt
    fetchedAtText = parsed.fetchedAtText
    cached = parsed.cached
    stale = parsed.stale
    errorKey = ""
    loadedOnce = true
  }

  function refresh(force) {
    if (refreshProc.running || markProc.running) return
    loading = true
    errorKey = ""
    refreshProc.command = force ? ["python3", root.scriptPath, "--refresh"] : ["python3", root.scriptPath]
    refreshProc.running = false
    refreshProc.running = true
  }

  function markSeen() {
    if (refreshProc.running || markProc.running) return
    loading = true
    markProc.command = ["python3", root.scriptPath, "--mark-seen"]
    markProc.running = false
    markProc.running = true
  }

  function markOne(item) {
    if (!item || !item.id) return
    if (refreshProc.running || markProc.running) return
    loading = true
    markProc.command = ["python3", root.scriptPath, "--mark-id", String(item.id)]
    markProc.running = false
    markProc.running = true
  }

  function unmarkOne(item) {
    if (!item || !item.id) return
    if (refreshProc.running || markProc.running) return
    loading = true
    markProc.command = ["python3", root.scriptPath, "--unmark-id", String(item.id)]
    markProc.running = false
    markProc.running = true
  }

  Process {
    id: refreshProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.loading = false
        if (String(text || "").trim() !== "") root.applyPayload(text)
        else if (!root.loadedOnce) root.errorKey = "cve.error"
      }
    }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(code) {
      root.loading = false
      if (code !== 0 && String(refreshProc.stdout.text || "").trim() === "" && !root.loadedOnce)
        root.errorKey = "cve.error"
    }
  }

  Process {
    id: markProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (String(text || "").trim() !== "") root.applyPayload(text)
      }
    }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(code) { root.loading = false }
  }

  // Periodic refresh (slow). Keeps the badge useful without spamming sources.
  Timer {
    interval: 30 * 60 * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh(false)
  }

  ShellIpc {
    target: "nugget.cve"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh(true) }
    function markSeen(): void { root.markSeen() }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.iconGlyph
    tooltipText: root.visibleNewCount > 0
      ? strings.t("cve.tooltip") + " — " + strings.t("cve.new").arg(String(root.visibleNewCount))
      : strings.t("cve.tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.refresh(true)
      else root.toggle()
    }

    // Small count overlay; plain text, bounded.
    Rectangle {
      visible: root.visibleNewCount > 0
      radius: height / 2
      color: Commons.Color.urgent
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: Style.space(2)
      anchors.rightMargin: Style.space(2)
      width: Math.max(height, badgeLabel.implicitWidth + Style.space(6))
      height: Style.space(14)

      Text {
        id: badgeLabel
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: Model.badgeText(root.visibleNewCount)
        color: "white"
        font.family: Style.font.family
        font.pixelSize: Style.font.caption - 1
        font.bold: true
      }
    }
  }

  KeyboardPanel {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    centerOnBar: false
    contentWidth: popup.fittedContentWidth(Style.space(460))
    contentHeight: popup.fittedContentHeight(column.implicitHeight, Style.space(560))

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
          text: strings.t("cve.title")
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
            iconText: "󰋽"
            iconSize: Style.font.body
            foreground: Commons.Color.popups.text
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(4)
            tooltipText: root.showMeta ? strings.t("cve.hideInfo") : strings.t("cve.showInfo")
            onClicked: root.showMeta = !root.showMeta
          }
          Button {
            text: strings.t("cve.markSeen")
            horizontalPadding: Style.space(8)
            verticalPadding: Style.space(4)
            onClicked: root.markSeen()
          }
          Button {
            iconText: "󰑐"
            iconSize: Style.font.body
            foreground: Commons.Color.popups.text
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(4)
            tooltipText: strings.t("cve.refresh")
            onClicked: root.refresh(true)
          }
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: {
          var age = Model.formatAge(root.fetchedAt)
          var parts = []
          if (age !== "") parts.push(strings.t("cve.updated").arg(age))
          if (root.cached) parts.push(strings.t("cve.cached"))
          if (root.stale) parts.push(strings.t("cve.stale"))
          if (root.newCount > 0) parts.push(strings.t("cve.new").arg(String(root.newCount)))
          else parts.push(strings.t("cve.nonew"))
          if (root.sortMode === "severity" && root.visibleItems.length > 1 && !root.severityVaries)
            parts.push(strings.t("cve.sort.noSeverity"))
          return parts.join(" · ")
        }
        color: Commons.Color.popups.text
        opacity: 0.7
        wrapMode: Text.WordWrap
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Row {
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: [
            { key: "all", label: strings.t("cve.filter.all") },
            { key: "linux", label: strings.t("cve.filter.linux") },
            { key: "windows", label: strings.t("cve.filter.windows") },
            { key: "multi", label: strings.t("cve.filter.multi") }
          ]

          delegate: Button {
            required property var modelData
            readonly property bool selected: root.osFilter === modelData.key
            text: modelData.label
            horizontalPadding: Style.space(8)
            verticalPadding: Style.space(4)
            active: selected
            onClicked: root.osFilter = modelData.key
          }
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: strings.t("cve.sort.label")
          color: Commons.Color.popups.text
          opacity: 0.65
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          anchors.verticalCenter: parent.verticalCenter
        }

        Repeater {
          model: [
            { key: "severity", label: strings.t("cve.sort.severity") },
            { key: "date", label: strings.t("cve.sort.date") },
            { key: "unread", label: strings.t("cve.sort.unread") }
          ]

          delegate: Button {
            required property var modelData
            readonly property bool selected: root.sortMode === modelData.key
            text: modelData.label
            horizontalPadding: Style.space(8)
            verticalPadding: Style.space(4)
            active: selected
            onClicked: root.sortMode = modelData.key
          }
        }
      }

      Text {
        width: parent.width
        visible: root.loading
        textFormat: Text.PlainText
        text: strings.t("cve.loading")
        color: Commons.Color.popups.text
        opacity: 0.8
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      Text {
        width: parent.width
        visible: root.errorKey !== "" && !root.loading
        textFormat: Text.PlainText
        text: strings.t(root.errorKey)
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      Repeater {
        model: root.sourceStatus
        delegate: Text {
          required property var modelData
          width: column.width
          visible: modelData && modelData.ok === false
          textFormat: Text.PlainText
          text: root.sourceErrorText(modelData)
          color: Commons.Color.popups.text
          opacity: 0.6
          wrapMode: Text.WordWrap
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      ListView {
        id: list
        width: parent.width
        height: root.visibleItems.length > 0 ? Style.space(360) : 0
        visible: root.visibleItems.length > 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.visibleItems
        spacing: Style.space(8)

        delegate: Rectangle {
          required property var modelData
          width: list.width
          radius: Style.space(6)
          color: rowMouse.containsMouse ? Qt.alpha(Commons.Color.popups.text, 0.08) : "transparent"
          implicitHeight: contentCol.implicitHeight + Style.space(8)

          Column {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(6)
            spacing: Style.space(2)
            opacity: modelData.isNew === true ? 1.0 : 0.5

            Row {
              width: parent.width
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: Model.sourceLabel(modelData.source)
                color: Commons.Color.accent
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Text {
                textFormat: Text.PlainText
                text: Model.osLabel(modelData.os)
                color: Commons.Color.popups.text
                opacity: 0.65
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }

              Text {
                textFormat: Text.PlainText
                text: Model.severityLabel(modelData.severity) !== "" ? Model.severityLabel(modelData.severity) : "\u2014"
                color: modelData.severity === "critical" || modelData.severity === "exploited" ? Commons.Color.urgent : Commons.Color.popups.text
                opacity: Model.severityLabel(modelData.severity) !== "" ? 0.9 : 0.35
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Text {
                visible: modelData.isNew === true
                textFormat: Text.PlainText
                text: "●"
                color: Commons.Color.accent
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }

              Text {
                textFormat: Text.PlainText
                text: modelData.dateText || ""
                color: Commons.Color.popups.text
                opacity: 0.6
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: modelData.title || ""
              color: Commons.Color.popups.text
              wrapMode: Text.WordWrap
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }
          }

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: modelData.url ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: function(mouse) {
              if (!modelData) return
              if (mouse.button === Qt.RightButton) {
                if (modelData.isNew) root.markOne(modelData)
                else root.unmarkOne(modelData)
                return
              }
              if (modelData.url) Qt.openUrlExternally(modelData.url)
            }
          }
        }
      }

      Text {
        width: parent.width
        visible: !root.loading && root.visibleItems.length === 0 && root.errorKey === ""
        textFormat: Text.PlainText
        text: root.items.length > 0 ? strings.t("cve.emptyFilter") : strings.t("cve.empty")
        color: Commons.Color.popups.text
        opacity: 0.7
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      Text {
        width: parent.width
        visible: root.showMeta
        textFormat: Text.PlainText
        text: strings.t("cve.markOneHint")
        color: Commons.Color.popups.text
        opacity: 0.6
        wrapMode: Text.WordWrap
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        width: parent.width
        visible: root.showMeta
        textFormat: Text.PlainText
        text: strings.t("cve.sources")
        color: Commons.Color.popups.text
        opacity: 0.55
        wrapMode: Text.WordWrap
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }
}
