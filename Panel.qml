import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "wishes.js" as Wishes

// Your list of things you want in Omarchy, on the bar. Every change goes
// through the omawish script, so the agent that reports back writes the same
// file under the same lock. Sending an item posts nothing: the script hands it
// to an agent with the omarchy-contribute skill, the way omarchy agent crash
// hands a crash to omarchy-diagnose-crash, and the agent records what it
// filed back on the item.
Panel {
  id: root
  moduleName: "yamz8.omawish"
  ipcTarget: "yamz8.omawish"
  manageIpc: false

  // Look-tool hook. -1 uses the real list.
  property int previewCount: -1

  property var wishes: []
  property bool storeOk: true
  property int wishIndex: 0
  property string focusSection: "wishes"
  property bool cursorActive: false
  property string draftError: ""
  property bool clearDraftOnSuccess: false

  readonly property string pluginDir: decodedUrl(Qt.resolvedUrl("."))
  readonly property string scriptPath: pluginDir + "omawish"
  readonly property string stateHome: {
    var xdg = String(Quickshell.env("XDG_STATE_HOME") || "")
    if (xdg.length > 0) return xdg
    var home = String(Quickshell.env("HOME") || "")
    return home.length > 0 ? home + "/.local/state" : ""
  }
  readonly property string storePath: stateHome.length > 0 ? stateHome + "/omarchy/omawish/wishes.json" : ""
  readonly property int openCount: Wishes.openCount(wishes)
  readonly property int shownCount: previewCount >= 0 ? previewCount : openCount
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property color foreground: bar ? bar.foreground : Commons.Color.popups.text
  readonly property color dim: Qt.darker(foreground, 1.4)
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string iconBulb: "\u{F06E9}"
  readonly property string iconPlus: "\u{F0415}"
  readonly property string iconSend: "\u{F0552}"
  readonly property string iconDelete: "\u{F01B4}"
  readonly property string iconOpen: "\u{F03CC}"
  readonly property string iconCheck: "\u{F012C}"
  readonly property string iconPutBack: "\u{F054C}"

  readonly property string barTooltip: shownCount === 0
    ? strings.t("bar.tooltipEmpty")
    : strings.tn("bar.tooltip", shownCount).arg(Commons.I18n.formatNumber(shownCount))
  readonly property string heroMeta: openCount === 0
    ? strings.t("panel.none")
    : strings.tn("panel.count", openCount).arg(Commons.I18n.formatNumber(openCount))
  readonly property string draftErrorText: {
    if (draftError === "empty") return strings.t("composer.empty")
    if (draftError === "tooLong") return strings.t("composer.tooLong")
    if (draftError === "full") return strings.t("composer.full")
    if (draftError === "corrupt") return strings.t("store.corrupt")
    if (draftError === "failed") return strings.t("composer.failed")
    return ""
  }
  readonly property bool wishCursorShown: cursorActive && focusSection === "wishes" && wishes.length > 0
  readonly property string hintText: {
    if (wishCursorShown) {
      var group = Wishes.group(selectedWish())
      if (group === "agent") return strings.t("hint.sent")
      if (group === "filed") return strings.t("hint.filed")
      return strings.t("hint")
    }
    return wishes.length > 0 ? strings.t("hint.composer") : strings.t("hint.add")
  }
  // Section headers only once there is more than one kind of item.
  readonly property bool sectioned: {
    var seen = ({})
    var kinds = 0
    for (var i = 0; i < wishes.length; i++) {
      var group = Wishes.group(wishes[i])
      if (!seen[group]) { seen[group] = true; kinds++ }
    }
    return kinds > 1
  }

  function decodedUrl(url) {
    var path = String(url || "").replace(/^file:\/\//, "")
    try { path = decodeURIComponent(path) } catch (e) {}
    return path
  }

  function applyStore(raw) {
    var parsed = Wishes.parse(raw)
    storeOk = parsed.ok
    wishes = parsed.wishes
  }

  onWishesChanged: {
    if (wishIndex >= wishes.length) wishIndex = Math.max(0, wishes.length - 1)
  }

  function reloadStore() {
    if (storePath === "") return
    storeFile.reload()
  }

  function runWriter(args, clearOnSuccess) {
    if (writer.running) return false
    clearDraftOnSuccess = clearOnSuccess === true
    writer.command = [scriptPath].concat(args)
    writer.running = true
    return true
  }

  function addDraft() {
    if (!storeOk) {
      draftError = "corrupt"
      return
    }
    var content = panel.loadedContent
    if (!content) return
    var title = String(content.titleText || "").trim()
    if (title.length === 0) {
      draftError = "empty"
      return
    }
    if (title.length > 200) {
      draftError = "tooLong"
      return
    }
    if (wishes.length >= 100) {
      draftError = "full"
      return
    }
    draftError = ""
    runWriter(["add", title], true)
  }

  // The agent opens in its own terminal, like the agents panel's starters.
  function contribute(id) {
    var wishId = String(id || "")
    if (!/^w[a-z0-9]+$/.test(wishId)) return false
    root.close()
    Util.execArgv([scriptPath, "contribute", wishId])
    return true
  }

  function putBack(id) {
    var wishId = String(id || "")
    if (!/^w[a-z0-9]+$/.test(wishId)) return
    runWriter(["mark-open", wishId], false)
  }

  function removeWish(id) {
    var wishId = String(id || "")
    if (!/^w[a-z0-9]+$/.test(wishId)) return
    runWriter(["remove", wishId], false)
  }

  function openLink(link) {
    var safe = link ? Wishes.safeUrl(link.url) : ""
    if (!safe) return
    root.close()
    Util.execArgv(["xdg-open", safe])
  }

  function selectedWish() {
    if (wishes.length === 0) return null
    return wishes[Math.max(0, Math.min(wishIndex, wishes.length - 1))]
  }

  function setWishCursor(index) {
    cursorActive = true
    focusSection = "wishes"
    wishIndex = index
    scrollCursorIntoView()
  }

  function moveCursor(dy) {
    cursorActive = true
    if (wishes.length === 0) {
      focusComposer()
      return
    }
    if (focusSection !== "wishes") {
      setWishCursor(dy < 0 ? wishes.length - 1 : 0)
      return
    }
    if (dy < 0 && wishIndex === 0) {
      focusComposer()
      return
    }
    wishIndex = Math.max(0, Math.min(wishes.length - 1, wishIndex + dy))
    scrollCursorIntoView()
  }

  function activateCursor() {
    if (focusSection !== "wishes") {
      addDraft()
      return
    }
    var wish = selectedWish()
    if (!wish) return
    if (wish.status === "filed") openLink(Wishes.latestLink(wish))
    else contribute(wish.id)
  }

  function deleteCursor() {
    var wish = selectedWish()
    if (focusSection === "wishes" && wish) removeWish(wish.id)
  }

  function focusComposer() {
    cursorActive = true
    focusSection = "composer"
    if (panel.loadedContent) panel.loadedContent.focusComposer()
  }

  function scrollCursorIntoView() {
    var content = panel.loadedContent
    if (!content || focusSection !== "wishes") return
    content.scrollToIndex(wishIndex)
  }

  function statusText(wish) {
    if (!wish) return ""
    if (wish.status === "sent") return strings.t("wish.statusSent")
    if (wish.status === "filed") return linksText(wish)
    return strings.t("wish.statusOpen")
  }

  // "PR #34 · Discussion #12": newest first, so a long line loses the oldest.
  // Numbers stay as GitHub writes them; they are names, not amounts.
  function linksText(wish) {
    var parts = []
    var links = wish && wish.links ? wish.links : []
    for (var i = links.length - 1; i >= 0; i--)
      parts.push(strings.t("link." + links[i].kind).arg(links[i].number))
    return parts.join(" · ")
  }

  function sectionTitle(group) {
    if (group === "agent") return strings.t("section.agent")
    if (group === "filed") return strings.t("section.filed")
    return strings.t("section.open")
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  readonly property real openPanelIndicatorWidth: button.paintedContentWidth

  onOpenedChanged: if (opened) {
    cursorActive = false
    reloadStore()
    Qt.callLater(function() { root.focusComposer() })
  }

  onWishIndexChanged: scrollCursorIntoView()

  FileView {
    id: storeFile
    path: root.storePath
    watchChanges: path !== ""
    printErrors: false
    onLoaded: root.applyStore(text())
    onLoadFailed: root.applyStore("")
  }

  Process {
    id: writer
    stdout: StdioCollector { id: writerOut; waitForEnd: true }
    stderr: StdioCollector { id: writerErr; waitForEnd: true }
    onExited: function(code) {
      root.reloadStore()
      if (code === 0) {
        root.draftError = ""
        if (root.clearDraftOnSuccess && panel.loadedContent) panel.loadedContent.clearDraft()
      } else if (code === 2) {
        root.draftError = "empty"
      } else if (code === 3) {
        root.draftError = "tooLong"
      } else if (code === 4) {
        root.draftError = "full"
      } else if (code === 5) {
        root.draftError = "corrupt"
      } else {
        root.draftError = "failed"
      }
      root.clearDraftOnSuccess = false
    }
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function contribute(id: string): string { return root.contribute(id) ? "ok" : "unknown" }
    function remove(id: string): string { root.removeWish(id); return "ok" }
    function list(): string { return JSON.stringify(root.wishes) }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.iconBulb
    labelText: !root.vertical && root.shownCount > 0 ? Commons.I18n.formatNumber(root.shownCount) : ""
    tooltipText: root.barTooltip
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.reloadStore()
      else if (mouseButton === Qt.LeftButton) root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(560))

    content: PanelKeyCatcher {
      id: keyCatcher
      property string titleText: titleField.text
      anchors.fill: parent
      // An empty list takes no room: the hero already says nothing is
      // waiting, and the hint says what Enter does.
      readonly property bool listShown: !root.storeOk || root.wishes.length > 0
      implicitHeight: headerColumn.implicitHeight + Style.space(8)
        + (listShown ? Math.max(listColumn.implicitHeight, Style.space(24)) + Style.space(8) : 0)
        + footerColumn.implicitHeight
      blocked: titleField.activeFocus
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onDeleteRequested: root.deleteCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) {
        if (text === "n" || text === "N") root.focusComposer()
        else if (root.focusSection === "wishes") {
          var wish = root.selectedWish()
          if (!wish) return
          if ((text === "p" || text === "P") && wish.status === "sent") root.putBack(wish.id)
        }
      }

      function focusComposer() {
        titleField.forceActiveFocus()
      }
      function clearDraft() {
        titleField.text = ""
        titleField.forceActiveFocus()
      }
      function scrollToIndex(index) {
        if (index < 0 || index >= wishColumn.children.length) return
        var item = wishColumn.children[index]
        Qt.callLater(function() {
          if (!item) return
          var margin = Style.space(6)
          var point = item.mapToItem(wishFlick.contentItem, 0, 0)
          var top = point.y
          var bottom = top + item.height
          var viewTop = wishFlick.contentY
          var viewBottom = viewTop + wishFlick.height
          var maxY = Math.max(0, wishFlick.contentHeight - wishFlick.height)
          if (top < viewTop + margin) wishFlick.contentY = Math.max(0, top - margin)
          else if (bottom > viewBottom - margin) wishFlick.contentY = Math.min(maxY, bottom + margin - wishFlick.height)
        })
      }

      Column {
        id: headerColumn
        width: parent.width
        spacing: Style.spacing.panelGap

        PanelHero {
          width: parent.width
          title: strings.t("panel.title")
          meta: root.heroMeta
          foreground: root.foreground
          fontFamily: root.fontFamily
          iconComponent: Component {
            Text {
              textFormat: Text.PlainText
              text: root.iconBulb
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
            }
          }
        }

        Item {
          width: parent.width
          implicitHeight: titleField.implicitHeight

          TextField {
            id: titleField
            anchors.fill: parent
            trailingPadding: addButton.width + Style.spacing.sm
            placeholderText: strings.t("composer.title")
            maximumLength: 200
            foreground: root.foreground
            accent: root.accent
            onAccepted: root.addDraft()
            Keys.onEscapePressed: function(event) {
              focus = false
              event.accepted = true
            }
            Keys.onDownPressed: function(event) {
              focus = false
              if (root.wishes.length > 0) root.setWishCursor(0)
              event.accepted = true
            }
          }

          PanelActionButton {
            id: addButton
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.xs
            anchors.verticalCenter: parent.verticalCenter
            iconText: root.iconPlus
            tooltipText: strings.t("composer.add")
            foreground: root.foreground
            fontFamily: root.fontFamily
            enabled: !writer.running && root.storeOk
            onClicked: root.addDraft()
          }
        }

        Text {
          visible: root.draftErrorText !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: root.draftErrorText
          wrapMode: Text.WordWrap
          color: root.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        PanelSeparator { foreground: root.foreground }
      }

      Flickable {
        id: wishFlick
        visible: keyCatcher.listShown
        anchors.top: headerColumn.bottom
        anchors.topMargin: Style.space(8)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footerColumn.top
        anchors.bottomMargin: Style.space(8)
        contentWidth: width
        contentHeight: listColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: listColumn
          width: wishFlick.width
          spacing: Style.spacing.rowGap

          Text {
            visible: !root.storeOk
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("store.corrupt")
            wrapMode: Text.WordWrap
            color: root.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Column {
            id: wishColumn
            width: parent.width
            spacing: Style.spacing.rowGap

            // One child per item, so an item's index is its child's index.
            // The first item of each section carries the section's header.
            Repeater {
              model: root.wishes
              Column {
                id: entry
                required property var modelData
                required property int index
                readonly property string group: Wishes.group(modelData)
                readonly property bool startsSection: root.sectioned
                  && (index === 0 || Wishes.group(root.wishes[index - 1]) !== group)
                width: wishColumn.width
                spacing: Style.spacing.labelGap

                Item {
                  visible: entry.startsSection
                  width: parent.width
                  implicitHeight: sectionHeader.implicitHeight + (entry.index > 0 ? Style.spacing.md : 0)

                  PanelSectionHeader {
                    id: sectionHeader
                    anchors.bottom: parent.bottom
                    width: parent.width
                    text: root.sectionTitle(entry.group)
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                  }
                }

                WishRow {
                  width: parent.width
                  wish: entry.modelData
                  rowIndex: entry.index
                }
              }
            }
          }
        }
      }

      Column {
        id: footerColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: Style.spacing.labelGap

        PanelSeparator { visible: keyCatcher.listShown; foreground: root.foreground }

        // The keys for wherever the keyboard is. Its room stays the same so
        // nothing shifts as the cursor moves.
        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.hintText
          wrapMode: Text.WordWrap
          maximumLineCount: 2
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

      }
    }
  }

  component WishRow: CursorSurface {
    id: row
    property var wish
    property int rowIndex: 0

    readonly property bool filed: wish && wish.status === "filed"
    readonly property bool waiting: wish && wish.status === "sent"
    readonly property string mark: {
      if (!wish) return ""
      if (wish.status === "sent") return root.iconSend
      if (wish.status === "filed") return root.iconCheck
      return root.iconBulb
    }

    hasCursor: root.cursorActive && root.focusSection === "wishes" && root.wishIndex === rowIndex
    foreground: root.foreground
    accent: root.accent
    implicitHeight: textCol.implicitHeight + Style.spacing.rowPaddingX + Style.spacing.xs

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton
      cursorShape: Qt.PointingHandCursor
      onEntered: root.setWishCursor(row.rowIndex)
      onClicked: root.setWishCursor(row.rowIndex)
    }

    // A fixed box, so every title starts at the same edge whatever the
    // status glyph's width. It sits on the title's first line.
    Text {
      id: mark
      width: Style.font.icon + Style.spacing.xs
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.rowPaddingX
      anchors.top: textCol.top
      height: titleText.font.pixelSize * 1.4
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      textFormat: Text.PlainText
      text: row.mark
      color: row.waiting ? root.accent : root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.icon
    }

    Column {
      id: textCol
      anchors.left: mark.right
      anchors.leftMargin: Style.spacing.controlGap
      anchors.right: parent.right
      anchors.rightMargin: Style.spacing.sm
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.spacing.xxs

      Text {
        id: titleText
        width: parent.width - Style.spacing.xs
        textFormat: Text.PlainText
        text: row.wish ? row.wish.title : ""
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        lineHeight: 1.1
        color: row.filed ? root.dim : root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }

      // Status on the left, the row's actions on the right. The actions are
      // hidden by opacity, not removed, so the row keeps its height as the
      // cursor moves and nothing jumps.
      Item {
        width: parent.width
        // Sized to the status text; the buttons are taller and spill into
        // the row's padding instead of spacing every row out.
        implicitHeight: statusLine.implicitHeight

        Text {
          id: statusLine
          anchors.left: parent.left
          anchors.right: actions.left
          anchors.rightMargin: Style.spacing.sm
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.statusText(row.wish)
          elide: Text.ElideRight
          color: row.waiting ? root.accent : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        Row {
          id: actions
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.xxs
          opacity: row.hasCursor ? 1 : 0
          enabled: row.hasCursor

          PanelActionButton {
            visible: !!Wishes.latestLink(row.wish)
            iconText: root.iconOpen
            tooltipText: strings.t("wish.openLink")
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.openLink(Wishes.latestLink(row.wish))
          }

          PanelActionButton {
            visible: !!row.wish && row.wish.status === "sent"
            iconText: root.iconPutBack
            tooltipText: strings.t("wish.putBack")
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: if (row.wish) root.putBack(row.wish.id)
          }

          PanelActionButton {
            iconText: root.iconSend
            tooltipText: row.wish && (row.wish.status === "sent" || row.wish.status === "filed")
              ? strings.t("wish.fileAgain")
              : strings.t("wish.file")
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: if (row.wish) root.contribute(row.wish.id)
          }

          PanelActionButton {
            iconText: root.iconDelete
            tooltipText: strings.t("wish.remove")
            foreground: root.foreground
            hoverColor: root.urgent
            fontFamily: root.fontFamily
            onClicked: if (row.wish) root.removeWish(row.wish.id)
          }
        }
      }
    }
  }
}
