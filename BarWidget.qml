import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "components"

// The bar pill. Idle it reads "42"; during a session it shows the time left.
//
// Left click opens the panel, middle click pauses or resumes, right click
// starts a focus session straight away. The panel lives in Panel.qml and
// the timer in Service.qml, shared by every monitor's bar.
BarWidget {
  id: root
  moduleName: "42-compagnon"

  Strings { id: strings; directory: Qt.resolvedUrl("i18n"); forceEnglish: root.service ? root.service.demo : false }

  // ------------------------------------------------------------- service

  property var service: null

  function bindService() {
    if (service) return
    var host = bar && bar.shell ? bar.shell : null
    var s = host && typeof host.serviceFor === "function" ? host.serviceFor("42-compagnon") : null
    if (s) {
      service = s
      pushSettings()
      injectPanel()
    }
  }

  // Settings live in the panel now (pages/SettingsPage.qml).
  function pushSettings() {}

  onBarChanged: { bindService(); injectPanel() }
  onSettingsChanged: { pushSettings(); injectPanel() }

  Timer {
    interval: 250
    repeat: true
    running: root.service === null
    onTriggered: root.bindService()
  }

  Connections {
    target: root.service
    function onOpenRequested(page) {
      if (page === "close") {             // every monitor
        if (panelLoader.item) panelLoader.item.close()
        return
      }
      if (!root.onFocusedMonitor() || !panelLoader.item) return
      if (page.indexOf("tab:") === 0) {
        panelLoader.item.tab = page.slice(4)
        panelLoader.item.open()
      } else if (["agenda", "focus", "study", "exam", "settings"].indexOf(page) >= 0) {
        panelLoader.item.tab = page
        panelLoader.item.open()
      } else {
        panelLoader.item.toggle()
      }
    }
  }

  function onFocusedMonitor() {
    var win = button.QsWindow ? button.QsWindow.window : null
    var mine = win && win.screen ? win.screen.name : ""
    var focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    if (!mine) return true
    if (focused) return mine === focused
    return Quickshell.screens.length === 0 || mine === Quickshell.screens[0].name
  }

  // ------------------------------------------------------------- label

  readonly property string phase: service ? service.phase : "idle"
  readonly property bool paused: service ? service.paused : false
  readonly property double remaining: service ? service.remaining : 0

  readonly property string focusGlyph: "\u{F051B}"   // timer-outline
  readonly property string breakGlyph: "\u{F0176}"   // coffee
  readonly property string pauseGlyph: "\u{F03E4}"   // pause

  // The landmark: current project and days left before the deadline (the
  // Milestone deadline entered in the panel, else the intra's Blackhole).
  readonly property var intra: service ? service.intra : null
  readonly property bool showLandmark: setting("showLandmark", true) !== false
  readonly property var mainProject: intra && intra.projects && intra.projects.length ? intra.projects[0] : null
  readonly property var deadline: service ? service.deadline : null
  readonly property var deadlineDays: deadline ? deadline.days : null
  readonly property string deadlineName: deadline ? (deadline.label || (deadline.source === "intra" ? "Blackhole" : strings.t("deadline.default"))) : ""
  readonly property string landmark: {
    if (!showLandmark) return ""
    var parts = []
    if (mainProject) parts.push(Model.shortProject(mainProject.slug, mainProject.name))
    if (deadlineDays !== null) parts.push(strings.t("bar.days").arg(deadlineDays))
    return parts.join(" · ")
  }

  readonly property string label: {
    if (phase === "idle") return landmark && !root.vertical ? "42 " + landmark : "42"
    var glyph = paused ? pauseGlyph : (phase === "focus" ? focusGlyph : breakGlyph)
    return root.vertical ? glyph : glyph + " " + Model.clock(remaining)
  }

  readonly property string tooltip: {
    if (phase === "idle") {
      var lines = []
      if (mainProject) lines.push(mainProject.name)
      if (deadlineDays !== null) lines.push(strings.tn("bar.deadline", deadlineDays).arg(deadlineName).arg(deadlineDays))
      lines.push(strings.t("bar.idleTip"))
      return lines.join("\n")
    }
    var intention = service ? service.timer.intention : ""
    var what = phase === "focus" ? strings.t("phase.focus") : strings.t("phase.break")
    if (paused) what = strings.t("phase.paused").arg(what)
    return intention ? what + " · " + intention : what
  }

  // ------------------------------------------------------------- panel

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    target.bar = root.bar
    target.settings = root.settings
    target.anchorItem = button
    target.hostWidget = root
    target.service = root.service
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.label
    dimmed: root.paused
    // Urgent colour only in the last week: a reminder, not a siren.
    active: root.phase === "idle" && root.deadlineDays !== null && root.deadlineDays <= 7
    tooltipText: root.tooltip
    pressFeedbackButtons: Qt.NoButton

    onPressed: function(b) {
      if (!root.service) return
      if (b === Qt.MiddleButton) {
        if (root.phase !== "idle") root.service.togglePause()
      } else if (b === Qt.RightButton) {
        if (root.phase === "idle") root.service.start("")
        else if (panelLoader.item) panelLoader.item.toggle()
      } else if (panelLoader.item) {
        panelLoader.item.toggle()
      }
    }
  }
}
