import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Dictionary lookup for the bar. Click the book to open a small search card,
// type a word, press Enter. Definitions come from dictionaryapi.dev over a
// fixed HTTPS endpoint with a hard timeout, a response-size cap, bounded
// collections, and every rendered string treated as plain text. Nothing in
// this plugin runs a shell command or reads a file.
BarWidget {
  id: root
  moduleName: "nugget.dictionary"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property bool popupOpen: false
  // The bar-icon picker stays out of the way until the pencil in the card's
  // top-right corner is clicked, and folds away again whenever the card closes.
  property bool iconPickerOpen: false
  onPopupOpenChanged: if (!popupOpen) iconPickerOpen = false
  property string query: ""
  property string lastQuery: ""
  property string phase: "idle" // idle | loading | ready | empty | error
  property string message: ""
  property var rows: []
  // Every request gets an id; a callback whose id no longer matches the live
  // one is a superseded or aborted request and must not touch the UI.
  property int requestId: 0
  property var activeXhr: null

  readonly property bool busy: phase === "loading"
  readonly property bool hasRows: rows.length > 0
  readonly property bool opened: popupOpen

  // The bar icon follows the `icon` option in shell.json. It may be one of the
  // curated names (book, book-search, text-search, magnify, translate,
  // spellcheck, alphabetical, book-open) or a literal Nerd Font glyph.
  readonly property string iconSetting: settings && typeof settings.icon === "string" ? settings.icon : ""
  // A click in the picker updates the button immediately; the settings write
  // lands just after, so this keeps the two in step without waiting.
  property string iconChoice: ""
  readonly property string activeIcon: Model.resolveIcon(iconChoice !== "" ? iconChoice : iconSetting)
  readonly property string selectedIconName: Model.iconName(iconChoice !== "" ? iconChoice : iconSetting)

  function open() { popupOpen = true }
  function close() { popupOpen = false }
  function toggle() { popupOpen = !popupOpen }

  function chooseIcon(name) {
    if (Model.iconName(name) === "") return
    iconChoice = name
    if (!bar || !bar.shell || typeof bar.shell.updateEntryInline !== "function") return
    var next = JSON.parse(JSON.stringify(settings || {}))
    next.icon = name
    bar.shell.updateEntryInline(moduleName, next)
  }

  function fail(key, arg) {
    phase = "error"
    rows = []
    message = arg === undefined ? strings.t(key) : strings.t(key).arg(arg)
  }

  function clearResults() {
    abort()
    rows = []
    message = ""
    lastQuery = ""
    phase = "idle"
  }

  function abort() {
    requestId++
    timeout.stop()
    if (activeXhr) {
      try { activeXhr.abort() } catch (e) {}
      activeXhr = null
    }
  }

  function lookup() {
    var normalized = Model.normalizeQuery(query)
    if (!normalized.ok) { fail("dictionary.error." + normalized.reason); return }

    abort()
    var id = requestId
    var word = normalized.value
    var xhr = new XMLHttpRequest()

    root.lastQuery = word
    root.rows = []
    root.phase = "loading"
    root.message = strings.t("dictionary.loading").arg(word)
    root.activeXhr = xhr

    xhr.onreadystatechange = function() {
      if (xhr.readyState !== 4) return
      if (id !== root.requestId) return
      root.activeXhr = null
      timeout.stop()

      if (xhr.status === 0) { root.fail("dictionary.error.network"); return }
      if (xhr.status === 404) {
        root.phase = "empty"
        root.rows = []
        root.message = strings.t("dictionary.error.notfound").arg(word)
        return
      }
      if (xhr.status < 200 || xhr.status >= 300) { root.fail("dictionary.error.server"); return }
      if (!Model.isTrustedResponseUrl(xhr.responseURL)) { root.fail("dictionary.error.server"); return }

      var parsed = Model.parse(xhr.responseText)
      if (!parsed.ok) { root.fail("dictionary.error." + parsed.reason, word); return }

      root.rows = Model.rowsFor(parsed.entries)
      if (root.rows.length === 0) { root.fail("dictionary.error.notfound", word); return }
      root.phase = "ready"
      root.message = ""
    }

    xhr.open("GET", Model.endpointFor(word))
    xhr.setRequestHeader("Accept", "application/json")
    xhr.send()
    timeout.restart()
  }

  Timer {
    id: timeout
    interval: 8000
    repeat: false
    onTriggered: {
      root.abort()
      root.fail("dictionary.error.timeout")
    }
  }

  // Lets a hotkey or script summon the card directly, and makes the widget
  // testable without a mouse:
  //   omarchy-shell nugget.dictionary lookup serendipity
  ShellIpc {
    target: "nugget.dictionary"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function lookup(word: string): void {
      root.query = word
      root.open()
      root.lookup()
    }
    function clear(): void {
      root.query = ""
      root.clearResults()
    }
    function setIcon(name: string): void { root.chooseIcon(name) }
  }

  // A CLI or another widget changing the saved icon wins over a stale pick
  // made earlier in this session.
  Connections {
    target: root
    function onIconSettingChanged() { root.iconChoice = "" }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.activeIcon
    tooltipText: strings.t("dictionary.tooltip")
    // The host bar already draws the accent open-panel mark under an icon whose
    // popup is open. Other widgets leave their glyph in the normal foreground,
    // so this one does too instead of turning the icon urgent while open.
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.clearResults()
        root.query = ""
        root.popupOpen = false
      } else {
        root.toggle()
      }
    }
  }

  // A plain PopupWindow is an xdg-popup: it only keeps keyboard focus while
  // the pointer routes focus through the bar, which is why the field sometimes
  // would not accept typing. KeyboardPanel is the shell's layer-shell card
  // built for keyboard-driven popups: it primes focus on open, then settles on
  // OnDemand, so the field is ready to type the moment the card appears.
  KeyboardPanel {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    centerOnBar: false
    focusTarget: field
    contentWidth: popup.fittedContentWidth(Style.space(380))
    contentHeight: popup.fittedContentHeight(column.implicitHeight, Style.space(520))
    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

      Item {
        width: parent.width
        height: Math.max(title.implicitHeight, editButton.implicitHeight)

        Text {
          id: title
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(0, parent.width - editButton.width - Style.space(8))
          textFormat: Text.PlainText
          text: strings.t("dictionary.title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        // Top-right affordance for the icon picker. The Button keeps the
        // card's own padding, so the pencil sits inset from the corner
        // rather than on the border.
        Button {
          id: editButton
          anchors.top: parent.top
          anchors.right: parent.right
          iconText: "󰏫" // md-pencil
          iconSize: Style.font.body
          foreground: Commons.Color.popups.text
          accent: Commons.Color.accent
          active: root.iconPickerOpen
          horizontalPadding: Style.space(5)
          verticalPadding: Style.space(4)
          tooltipText: strings.t("dictionary.customize")
          onClicked: root.iconPickerOpen = !root.iconPickerOpen
        }
      }

      TextField {
        id: field
        width: parent.width
        foreground: Commons.Color.popups.text
        placeholderText: strings.t("dictionary.placeholder")
        text: root.query
        onTextChanged: if (text !== root.query) root.query = text
        // The card grabs the keyboard when it opens; select what is already
        // there so typing replaces the last lookup instead of appending to it.
        onActiveFocusChanged: if (activeFocus) selectAll()
        onAccepted: root.lookup()
        Keys.onEscapePressed: root.close()

        // Keep the field in step when an IPC call changes the query while the
        // card is already open; user edits above break the initial binding.
        Connections {
          target: root
          function onQueryChanged() {
            if (field.text !== root.query) field.text = root.query
          }
        }
      }

      Text {
        width: parent.width
        visible: root.message !== ""
        textFormat: Text.PlainText
        text: root.message
        wrapMode: Text.WordWrap
        color: root.phase === "error" ? Commons.Color.urgent : Commons.Color.popups.text
        opacity: root.phase === "error" ? 1 : 0.75
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      ListView {
        id: results
        width: parent.width
        height: root.hasRows ? Style.space(250) : 0
        visible: root.hasRows
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.rows
        spacing: Style.space(5)

        delegate: Text {
          required property var modelData
          width: results.width
          textFormat: Text.PlainText
          text: modelData.text
          wrapMode: Text.WordWrap
          font.family: Style.font.family
          font.pixelSize: modelData.kind === "word" ? Style.font.subtitle : Style.font.body
          font.bold: modelData.kind === "word" || modelData.kind === "pos"
          color: modelData.kind === "phonetic"
            ? Qt.alpha(Commons.Color.popups.text, 0.65)
            : modelData.kind === "pos"
              ? Commons.Color.accent
              : Commons.Color.popups.text
          topPadding: modelData.kind === "word" ? Style.space(2) : 0
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: strings.t("dictionary.source")
        color: Commons.Color.popups.text
        opacity: 0.55
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Rectangle {
        width: parent.width
        height: 1
        visible: root.iconPickerOpen
        color: Commons.Color.popups.text
        opacity: 0.12
      }

      Text {
        width: parent.width
        visible: root.iconPickerOpen
        textFormat: Text.PlainText
        text: strings.t("dictionary.icon")
        color: Commons.Color.popups.text
        opacity: 0.55
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Row {
        width: parent.width
        visible: root.iconPickerOpen
        spacing: Style.space(6)

        Repeater {
          model: Model.ICONS

          delegate: Item {
            id: iconOption
            required property var modelData
            readonly property bool selected: root.selectedIconName === modelData.name
            width: Style.space(30)
            height: Style.space(30)

            Rectangle {
              anchors.fill: parent
              radius: Style.space(6)
              color: iconOption.selected
                ? Qt.alpha(Commons.Color.accent, 0.22)
                : hover.hovered ? Qt.alpha(Commons.Color.popups.text, 0.10) : "transparent"
              border.width: iconOption.selected ? 1 : 0
              border.color: Commons.Color.accent
            }

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: iconOption.modelData.glyph
              color: iconOption.selected ? Commons.Color.accent : Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.icon
            }

            HoverHandler { id: hover }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.chooseIcon(iconOption.modelData.name)
            }
          }
        }
      }
    }
  }
}
