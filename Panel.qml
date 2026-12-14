import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "wishes.js" as Wishes

// Wishlist on the bar. Adding and removing go through the omawish script, so
// the agent that files a wish writes the same file under the same lock.
// Triggering a wish does not post it: the script hands it to the default
// agent the way omarchy agent crash hands over a diagnosis.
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
  property string writerKind: ""
  property string schedulingId: ""
  property var firing: ({})
  property bool repoEnabled: false
  property string repoRemote: ""
  property string repoError: ""
  property bool confirmingGithub: false
  property bool repoCmdWasGithub: false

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
  readonly property string iconStar: "\u{F04CE}"
  readonly property string iconPlus: "\u{F0415}"
  readonly property string iconSend: "\u{F0552}"
  readonly property string iconDelete: "\u{F01B4}"
  readonly property string iconOpen: "\u{F03CC}"
  readonly property string iconClock: "\u{F0954}"
  readonly property string iconCheck: "\u{F012C}"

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
    if (draftError === "minutes") return strings.t("composer.minutes")
    return ""
  }
  readonly property string schedulingTitle: {
    for (var i = 0; i < wishes.length; i++)
      if (wishes[i].id === schedulingId) return wishes[i].title
    return ""
  }
  readonly property bool schedulingExisting: {
    for (var i = 0; i < wishes.length; i++)
      if (wishes[i].id === schedulingId && wishes[i].status === "scheduled") return true
    return false
  }
  readonly property string morningTime: {
    var morning = new Date(2026, 0, 1, 9, 0, 0)
    return morning.toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), "HH:mm")
  }
  readonly property string tomorrowLabel: strings.t("schedule.tomorrow").arg(morningTime)
  readonly property bool wishCursorShown: cursorActive && focusSection === "wishes" && wishes.length > 0
  readonly property string hintText: {
    if (schedulingId !== "") return strings.t("hint.schedule")
    if (wishCursorShown) return strings.t("hint")
    return wishes.length > 0 ? strings.t("hint.composer") : strings.t("hint.add")
  }
  readonly property string repoStatusText: {
    if (repoCmd.running) return strings.t("repo.working")
    if (repoRemote !== "") return repoName
    if (repoEnabled) return strings.t("repo.local")
    return ""
  }
  readonly property string repoName: {
    var remote = repoRemote
    var slash = remote.lastIndexOf("/")
    var name = slash >= 0 ? remote.substring(slash + 1) : remote
    if (name.slice(-4) === ".git") name = name.slice(0, -4)
    return name
  }
  readonly property string repoPrimaryLabel: {
    if (!repoEnabled) return strings.t("repo.keep")
    if (repoRemote === "") return strings.t("repo.github")
    return strings.t("repo.sync")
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
    var stillThere = false
    var keep = ({})
    for (var i = 0; i < wishes.length; i++) {
      if (wishes[i].id === schedulingId) stillThere = true
      if (wishes[i].status === "scheduled" && firing[wishes[i].id]) keep[wishes[i].id] = true
    }
    if (!stillThere) schedulingId = ""
    firing = keep
    armSchedule()
  }

  function reloadStore() {
    if (storePath === "") return
    storeFile.reload()
  }

  function runWriter(args, clearOnSuccess, kind) {
    if (writer.running) return false
    clearDraftOnSuccess = clearOnSuccess === true
    writerKind = kind || ""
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
    runWriter(["add", title], true, "add")
  }

  function formatWhen(iso) {
    var ms = Date.parse(String(iso || ""))
    if (isNaN(ms)) return ""
    return new Date(ms).toLocaleString(Qt.locale(Commons.I18n.formatLocale), "ddd HH:mm")
  }

  function minutesUntilTomorrowMorning() {
    var now = new Date()
    var target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 9, 0, 0, 0)
    return Math.max(1, Math.round((target.getTime() - now.getTime()) / 60000))
  }

  function openSchedule(id) {
    var wishId = String(id || "")
    if (!/^w[a-z0-9]+$/.test(wishId)) return
    schedulingId = wishId
    focusSection = "schedule"
    cursorActive = true
    Qt.callLater(function() {
      if (panel.loadedContent) panel.loadedContent.focusMinutes()
    })
  }

  function closeSchedule() {
    schedulingId = ""
    if (focusSection === "schedule") focusSection = "wishes"
  }

  function scheduleMinutes(minutes) {
    var wishId = schedulingId
    if (!/^w[a-z0-9]+$/.test(wishId)) return
    var count = Math.round(Number(minutes))
    if (!(count >= 1 && count <= 10080)) {
      draftError = "minutes"
      return
    }
    draftError = ""
    runWriter(["schedule", wishId, String(count)], false, "schedule")
  }

  function clearSchedule() {
    var wishId = schedulingId
    if (!/^w[a-z0-9]+$/.test(wishId)) return
    runWriter(["unschedule", wishId], false, "unschedule")
    closeSchedule()
  }

  function notifyScheduled(iso) {
    var when = formatWhen(iso)
    if (!when) return
    Util.execArgv([
      "omarchy-notification-send", "--app-name", "Omawish", "-g", iconClock,
      strings.t("notify.scheduledTitle"),
      strings.t("notify.scheduledBody").arg(when)
    ])
  }

  function fireDue() {
    var due = Wishes.dueIds(wishes, Date.now())
    var next = ({})
    for (var key in firing) next[key] = true
    for (var i = 0; i < due.length; i++) {
      if (next[due[i]]) continue
      next[due[i]] = true
      fileWish(due[i])
    }
    firing = next
  }

  // Armed only while a send is waiting. A missed time is sent on the next
  // load. The session timer is the alarm; this catches one the timer missed.
  function armSchedule() {
    if (moduleName === "preview") {
      scheduleTimer.running = false
      return
    }
    var now = Date.now()
    var due = Wishes.dueIds(wishes, now)
    for (var i = 0; i < due.length; i++) {
      if (!firing[due[i]]) {
        fireDue()
        scheduleTimer.interval = 2000
        scheduleTimer.restart()
        return
      }
    }
    var next = Wishes.nextSendAt(wishes, now)
    if (!next) {
      scheduleTimer.running = false
      return
    }
    var wait = Date.parse(next) - now
    if (!(wait > 0)) wait = 1
    if (wait > 2000000000) wait = 2000000000
    scheduleTimer.interval = wait
    scheduleTimer.restart()
  }

  function fileWish(id) {
    var wishId = String(id || "")
    if (!/^w[a-z0-9]+$/.test(wishId)) return false
    Util.execArgv([
      scriptPath, "file", wishId,
      strings.t("notify.title"),
      strings.t("notify.body")
    ])
    reloadSoon.restart()
    return true
  }

  function removeWish(id) {
    var wishId = String(id || "")
    if (!/^w[a-z0-9]+$/.test(wishId)) return
    runWriter(["remove", wishId], false)
  }

  function openDiscussion(url) {
    var safe = Wishes.safeUrl(url)
    if (!safe) return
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
    if (wish) fileWish(wish.id)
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
    if (wish.status === "scheduled") {
      var when = formatWhen(wish.sendAt)
      return when ? strings.t("wish.statusScheduled").arg(when) : strings.t("wish.statusOpen")
    }
    if (wish.status === "sent") return strings.t("wish.statusSent")
    if (wish.status === "filed") return strings.t("wish.statusFiled")
    return strings.t("wish.statusOpen")
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  readonly property real openPanelIndicatorWidth: button.paintedContentWidth

  onOpenedChanged: if (!opened) {
    confirmingGithub = false
  } else {
    cursorActive = false
    reloadStore()
    refreshRepo()
    Qt.callLater(function() { root.focusComposer() })
  }

  function refreshRepo() {
    if (repoProbe.running || scriptPath === "") return
    repoProbe.command = [scriptPath, "repo", "status"]
    repoProbe.running = true
  }

  function applyRepoStatus(raw) {
    var data = ({})
    try { data = JSON.parse(raw || "{}") } catch (e) { data = ({}) }
    repoEnabled = data.enabled === true
    repoRemote = String(data.remote || "")
  }

  function runRepo(args) {
    if (repoCmd.running) return
    repoError = ""
    repoCmdWasGithub = args.length > 1 && args[1] === "github"
    repoCmd.command = [scriptPath].concat(args)
    repoCmd.running = true
  }

  function repoPrimary() {
    if (!repoEnabled) runRepo(["repo", "on"])
    else if (repoRemote === "") confirmingGithub = true
    else runRepo(["repo", "sync"])
  }

  // The script's last error line. It is English diagnostic text, shown as
  // plain text and clipped.
  function lastErrorLine(raw) {
    var lines = String(raw || "").split("\n")
    for (var i = lines.length - 1; i >= 0; i--) {
      var line = lines[i].replace(/^omawish: /, "").replace(/[\u0000-\u001F\u007F]/g, " ").trim()
      if (line.length > 0) return line.length > 160 ? line.slice(0, 160) + "…" : line
    }
    return ""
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
      var kind = root.writerKind
      var printed = String(writerOut.text || "").trim()
      root.writerKind = ""
      root.reloadStore()
      if (code === 0) {
        root.draftError = ""
        if (root.clearDraftOnSuccess && panel.loadedContent) panel.loadedContent.clearDraft()
        if (kind === "schedule") {
          root.notifyScheduled(printed)
          root.closeSchedule()
        }
      } else if (code === 2) {
        root.draftError = "empty"
      } else if (code === 3) {
        root.draftError = "tooLong"
      } else if (code === 4) {
        root.draftError = "full"
      } else if (code === 5) {
        root.draftError = "corrupt"
      } else if (code === 9) {
        root.draftError = "minutes"
      } else {
        root.draftError = "failed"
      }
      root.clearDraftOnSuccess = false
    }
  }

  Process {
    id: repoProbe
    stdout: StdioCollector { id: repoOut; waitForEnd: true }
    onExited: function(code) {
      if (code === 0) root.applyRepoStatus(repoOut.text)
    }
  }

  Process {
    id: repoCmd
    stderr: StdioCollector { id: repoErr; waitForEnd: true }
    onExited: function(code) {
      root.refreshRepo()
      root.reloadStore()
      if (code !== 0) {
        var detail = root.lastErrorLine(repoErr.text)
        root.repoError = detail ? strings.t("repo.failed").arg(detail) : strings.t("repo.failedPlain")
      }
      if (code === 0 && root.repoCmdWasGithub) {
        Util.execArgv([
          "omarchy-notification-send", "--app-name", "Omawish",
          strings.t("notify.repoTitle"),
          strings.t("notify.repoBody")
        ])
      }
      root.repoCmdWasGithub = false
    }
  }

  Timer {
    id: scheduleTimer
    repeat: false
    onTriggered: {
      root.fireDue()
      root.armSchedule()
    }
  }

  Timer {
    id: reloadSoon
    interval: 400
    onTriggered: root.reloadStore()
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function file(id: string): string { return root.fileWish(id) ? "ok" : "unknown" }
    function remove(id: string): string { root.removeWish(id); return "ok" }
    function list(): string { return JSON.stringify(root.wishes) }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.iconStar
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
      implicitHeight: headerColumn.implicitHeight + Style.space(8)
        + Math.max(listColumn.implicitHeight, Style.space(24))
        + Style.space(8) + footerColumn.implicitHeight
      blocked: titleField.activeFocus || minutesField.activeFocus || githubConfirm.opened
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onDeleteRequested: root.deleteCursor()
      onCloseRequested: {
        if (root.schedulingId !== "") root.closeSchedule()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) {
        if (text === "n" || text === "N") root.focusComposer()
        else if ((text === "s" || text === "S") && root.focusSection === "wishes") {
          var wish = root.selectedWish()
          if (wish && wish.status !== "filed" && wish.status !== "sent") root.openSchedule(wish.id)
        }
      }

      function focusComposer() {
        titleField.forceActiveFocus()
      }
      function focusMinutes() {
        minutesField.forceActiveFocus()
        minutesField.selectAll()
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
              text: root.iconStar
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
              if (root.schedulingId !== "") keyCatcher.focusMinutes()
              else if (root.wishes.length > 0) root.setWishCursor(0)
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

        Column {
          visible: root.schedulingId !== ""
          width: parent.width
          spacing: Style.spacing.labelGap

          PanelSectionHeader {
            text: strings.t("schedule.title")
            foreground: root.foreground
            fontFamily: root.fontFamily
            width: parent.width
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.schedulingTitle
            elide: Text.ElideRight
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Row {
            id: chips
            width: parent.width
            spacing: Style.spacing.sm
            readonly property real chipWidth: Math.floor((width - spacing * 3) / 4)

            Button {
              width: chips.chipWidth
              text: strings.t("schedule.15")
              tooltipText: strings.t("schedule.15tip")
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              horizontalPadding: Style.spacing.sm
              onClicked: root.scheduleMinutes(15)
            }
            Button {
              width: chips.chipWidth
              text: strings.t("schedule.60")
              tooltipText: strings.t("schedule.60tip")
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              horizontalPadding: Style.spacing.sm
              onClicked: root.scheduleMinutes(60)
            }
            Button {
              width: chips.chipWidth
              text: strings.t("schedule.240")
              tooltipText: strings.t("schedule.240tip")
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              horizontalPadding: Style.spacing.sm
              onClicked: root.scheduleMinutes(240)
            }
            Button {
              width: chips.chipWidth
              text: root.morningTime
              tooltipText: root.tomorrowLabel
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              horizontalPadding: Style.spacing.sm
              onClicked: root.scheduleMinutes(root.minutesUntilTomorrowMorning())
            }
          }

          Item {
            width: parent.width
            implicitHeight: minutesField.implicitHeight

            TextField {
              id: minutesField
              anchors.fill: parent
              trailingPadding: scheduleButton.width + Style.spacing.sm
              placeholderText: strings.t("schedule.minutes")
              inputMethodHints: Qt.ImhDigitsOnly
              validator: IntValidator { bottom: 1; top: 10080 }
              foreground: root.foreground
              accent: root.accent
              onAccepted: root.scheduleMinutes(text)
              Keys.onEscapePressed: function(event) {
                root.closeSchedule()
                event.accepted = true
              }
              Keys.onUpPressed: function(event) {
                titleField.forceActiveFocus()
                event.accepted = true
              }
              Keys.onDownPressed: function(event) {
                focus = false
                if (root.wishes.length > 0) root.setWishCursor(0)
                event.accepted = true
              }
            }

            PanelActionButton {
              id: scheduleButton
              anchors.right: parent.right
              anchors.rightMargin: Style.spacing.xs
              anchors.verticalCenter: parent.verticalCenter
              iconText: root.iconClock
              tooltipText: strings.t("schedule.set")
              foreground: root.foreground
              fontFamily: root.fontFamily
              enabled: !writer.running
              onClicked: root.scheduleMinutes(minutesField.text)
            }
          }

          Button {
            visible: root.schedulingExisting
            text: strings.t("schedule.clear")
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            onClicked: root.clearSchedule()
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

          Text {
            visible: root.storeOk && root.wishes.length === 0
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("empty")
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Column {
            id: wishColumn
            width: parent.width
            spacing: Style.spacing.rowGap

            Repeater {
              model: root.wishes
              WishRow {
                required property var modelData
                required property int index
                width: wishColumn.width
                wish: modelData
                rowIndex: index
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

        PanelSeparator { foreground: root.foreground }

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

        Item {
          width: parent.width
          implicitHeight: Math.max(repoPrimaryButton.implicitHeight, repoLabel.implicitHeight)

          Row {
            id: repoButtons
            anchors.left: parent.left
            anchors.leftMargin: -Style.spacing.sm
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            Button {
              id: repoPrimaryButton
              text: root.repoPrimaryLabel
              fontSize: Style.font.caption
              foreground: root.dim
              accent: root.accent
              fontFamily: root.fontFamily
              horizontalPadding: Style.spacing.sm
              enabled: !repoCmd.running
              onClicked: root.repoPrimary()
            }

            Button {
              visible: root.repoEnabled
              text: strings.t("repo.stop")
              fontSize: Style.font.caption
              foreground: root.dim
              accent: root.accent
              fontFamily: root.fontFamily
              horizontalPadding: Style.spacing.sm
              enabled: !repoCmd.running
              onClicked: root.runRepo(["repo", "off"])
            }
          }

          Text {
            id: repoLabel
            anchors.right: parent.right
            anchors.left: repoButtons.right
            anchors.leftMargin: Style.spacing.sm
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            textFormat: Text.PlainText
            text: root.repoStatusText
            elide: Text.ElideMiddle
            color: repoCmd.running ? root.accent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        Text {
          visible: root.repoError !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: root.repoError
          wrapMode: Text.WordWrap
          maximumLineCount: 3
          elide: Text.ElideRight
          color: root.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      // Asked once, before a public repo is made and the list pushed to it.
      ConfirmDialog {
        id: githubConfirm
        anchors.fill: parent
        z: 20
        opened: root.confirmingGithub
        message: strings.t("repo.githubConfirm")
        confirmText: strings.t("repo.githubConfirmAction")
        foreground: root.foreground
        background: Commons.Color.popups.background
        fontFamily: root.fontFamily
        onOpenedChanged: {
          selectedIndex = 0
          if (opened) forceActiveFocus()
          else keyCatcher.forceActiveFocus()
        }
        Keys.onPressed: function(event) {
          handleKey(event)
          event.accepted = true
        }
        onCanceled: root.confirmingGithub = false
        onConfirmed: {
          root.confirmingGithub = false
          root.runRepo(["repo", "github"])
        }
      }
    }
  }

  component WishRow: CursorSurface {
    id: row
    property var wish
    property int rowIndex: 0

    readonly property bool filed: wish && wish.status === "filed"
    readonly property bool waiting: wish && (wish.status === "sent" || wish.status === "scheduled")
    readonly property bool canSchedule: wish && wish.status !== "filed" && wish.status !== "sent"
    readonly property string mark: {
      if (!wish) return ""
      if (wish.status === "scheduled") return root.iconClock
      if (wish.status === "sent") return root.iconSend
      if (wish.status === "filed") return root.iconCheck
      return root.iconStar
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
            visible: row.canSchedule
            iconText: root.iconClock
            tooltipText: row.wish && row.wish.status === "scheduled" ? strings.t("wish.reschedule") : strings.t("wish.schedule")
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: if (row.wish) root.openSchedule(row.wish.id)
          }

          PanelActionButton {
            visible: !!row.wish && row.wish.url !== ""
            iconText: root.iconOpen
            tooltipText: strings.t("wish.open")
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.openDiscussion(row.wish.url)
          }

          PanelActionButton {
            iconText: root.iconSend
            tooltipText: row.wish && (row.wish.status === "sent" || row.wish.status === "filed")
              ? strings.t("wish.fileAgain")
              : strings.t("wish.file")
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: if (row.wish) root.fileWish(row.wish.id)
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
