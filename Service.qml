import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model
import "demo/Demo.js" as Demo
import "service"
import "components"

// The part of 42 Compagnon that runs once for the whole session.
//
// Omarchy builds one bar per monitor, so state and side effects live here,
// not in the widget. This file holds the saved data and the settings, and
// puts the modules together:
//   service/FocusTimer.qml  the pomodoro timer
//   service/Backend.qml     the Python helper (intra, checks, subjects, AI)
//   service/Notifier.qml    reminders, news, deadline, daily recap
//   service/Study.qml       projects, pre-evaluation, decks, subjects
// Pages and the bar talk to this object only. Everything is stored under
// ~/.local/state/42-compagnon/; nothing leaves the machine except the
// student's own requests to the intra.
Item {
  id: root
  width: 0
  height: 0
  visible: false

  // Injected by the shell.
  property var shell: null
  property var manifest: null
  property var pluginRegistry: null
  property var barWidgetRegistry: null
  property string omarchyPath: ""

  signal openRequested(string page)

  Strings { id: translations; directory: Qt.resolvedUrl("i18n"); forceEnglish: root.demo }
  readonly property alias strings: translations
  readonly property string pluginDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/$/, "")

  // ------------------------------------------------------------ data

  property var store: Model.emptyData()
  property bool loaded: false
  property double now: Date.now()

  // Commit a change: a new object, so every binding on `store` re-evaluates.
  function commit(d) {
    root.store = Object.assign({}, d)
    save()
  }
  function copy() { return JSON.parse(JSON.stringify(root.store)) }

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/42-compagnon"

  function load(text) {
    var raw = null
    try { raw = JSON.parse(text) } catch (e) { raw = null }
    root.store = Model.prune(Model.sanitize(raw), Date.now())
    root.now = Date.now()
    root.loaded = true
    if (!root.study.project && studyModule.projects.length) studyModule.autoSelectProject()
    // A session that ended while the shell was down.
    if (root.phase !== "idle" && !root.paused && root.now >= root.timer.endsAt) focusTimer.finishPhase()
  }

  function save() {
    if (!root.loaded || root.demo) return
    dataFile.setText(JSON.stringify(Model.prune(copy(), Date.now()), null, 1) + "\n")
  }

  Process {
    id: mkdir
    command: ["mkdir", "-p", root.stateDir]
    onExited: dataFile.path = root.stateDir + "/data.json"
  }
  FileView {
    id: dataFile
    atomicWrites: true
    printErrors: false
    onLoaded: if (!root.loaded) root.load(text())
    onLoadFailed: if (!root.loaded) root.load("")
  }
  Component.onCompleted: mkdir.running = true

  // ------------------------------------------------------------ demo
  // Sample data in English, for screenshots and showing the plugin: the real
  // data is put aside, nothing is saved and no notification is sent.
  // omarchy-shell 42-compagnon demo on | off

  property bool demo: false
  property var realStore: null
  property var demoIntra: null
  property var demoBank: null
  property var demoReport: null
  property var demoSubjects: ({})
  // The open panel's card on screen, for the screenshot script.
  property string panelRect: ""
  property var panelOwner: null

  function setDemo(on) {
    if (on === root.demo || !root.loaded) return
    if (on) {
      var t = Date.now()
      root.realStore = root.store
      root.demoIntra = Demo.intra(t)
      root.demoReport = Demo.checkReport(t)
      root.demoSubjects = Demo.subjects(t)
      root.store = Demo.store(t)
      root.now = t
      root.demo = true
      backend.request("examBank", { bank: "rank02", lang: "en" }, function(msg) { if (msg.ok) root.demoBank = msg.result })
    } else {
      root.demo = false
      root.store = root.realStore
      root.realStore = null
      root.now = Date.now()
    }
    backend.request("setLang", { lang: root.lang }, null)
    studyModule.load()
  }

  readonly property string lang: demo ? "en" : Commons.I18n.language
  onLangChanged: backend.request("setLang", { lang: root.lang }, null)

  // ------------------------------------------------------------ settings
  // Kept in the store and edited in the panel (pages/SettingsPage.qml).

  readonly property var settings: store.settings || Model.defaultSettings()
  readonly property int focusMinutes: settings.focusMinutes
  readonly property int shortMinutes: settings.shortMinutes
  readonly property int longMinutes: settings.longMinutes
  readonly property int longEvery: settings.longEvery
  readonly property int longDayMinutes: settings.longDayHours * 60
  readonly property string aiCli: settings.aiCli

  function setSetting(key, value) {
    var d = copy()
    d.settings[key] = value
    d.settings = Model.sanitizeSettings(d.settings)
    commit(d)
  }

  function finishOnboarding() {
    var d = copy()
    d.onboarded = true
    commit(d)
  }

  // Kept for older bar widgets: settings now live in the panel.
  function configure(s) {}

  // The deadline that matters: the Milestone deadline the student entered,
  // else the intra's Blackhole when still ahead.
  readonly property var deadline: Model.deadline(settings, intra, now)

  // ------------------------------------------------------------ timer

  FocusTimer { id: focusTimer; service: root }

  readonly property var timer: store.timer
  readonly property string phase: timer.phase
  readonly property bool paused: timer.paused
  readonly property bool running: phase !== "idle" && !paused
  readonly property double remaining: Model.remainingMs(timer, now)

  function start(intention) { focusTimer.start(intention) }
  function togglePause() { focusTimer.togglePause() }
  function stop() { focusTimer.stop() }
  function skipBreak() { focusTimer.skipBreak() }

  function review(feeling) {
    var d = copy()
    if (d.pendingReview >= 0 && d.pendingReview < d.sessions.length) d.sessions[d.pendingReview].feeling = feeling
    d.pendingReview = -1
    commit(d)
  }
  function setMood(value) {
    var d = copy()
    d.moods[Model.dayKey(Date.now())] = value
    commit(d)
  }
  function clearMood() {
    var d = copy()
    delete d.moods[Model.dayKey(Date.now())]
    commit(d)
  }

  // ------------------------------------------------------------ backend and intra

  Backend {
    id: backend
    pluginDir: root.pluginDir
    onReady: {
      backend.request("setLang", { lang: root.lang }, null)
      studyModule.load()
      backend.request("installIcon", { source: root.pluginDir + "/assets/42.svg" }, null)
    }
  }

  readonly property var intra: demo ? demoIntra : backend.intra
  readonly property var subjects: demo ? demoSubjects : backend.subjects
  readonly property bool intraConnected: demo || backend.connected
  readonly property bool intraConnecting: !demo && backend.connecting
  readonly property bool intraSyncing: !demo && backend.syncing
  readonly property string intraError: demo ? "" : backend.error
  readonly property string redirectUri: "http://localhost:4242/callback"

  function request(op, params, cb) { backend.request(op, params, cb) }
  function connectIntra(clientId, clientSecret, cb) { backend.request("connect", { clientId: clientId, clientSecret: clientSecret }, cb) }
  function cancelConnect() { backend.cancel() }
  function disconnectIntra() { backend.request("disconnect", {}, null) }
  function syncIntra() { backend.request("sync", {}, null) }
  function addToGoogle(key) { backend.request("google", { key: key }, null) }
  function openOnIntra(key) { backend.request("open", { key: key }, null) }
  function exportIcs(keys, cb) { backend.request("ics", { keys: keys }, cb) }

  onIntraChanged: {
    if (root.demo) return
    if (root.loaded && root.intra) Qt.callLater(notifierModule.checkIntraNews)
    if (root.loaded && !root.study.project && studyModule.projects.length) studyModule.autoSelectProject()
  }
  onSubjectsChanged: if (root.loaded && !root.demo) Qt.callLater(notifierModule.checkSubjectNews)

  // ------------------------------------------------------------ notifications

  Notifier { id: notifierModule; service: root }
  readonly property alias notifier: notifierModule

  function notify42(title, body, target, urgency) { notifierModule.notify42(title, body, target, urgency) }

  // ------------------------------------------------------------ study

  Study { id: studyModule; service: root; backend: backend }

  readonly property var study: store.study || Model.emptyStudy()
  readonly property alias decks: studyModule.decks
  readonly property var projects: demo ? Demo.projects() : studyModule.projects
  readonly property string projectsRoot: demo ? "~/42" : studyModule.projectsRoot
  readonly property var checkReport: demo ? demoReport : studyModule.checkReport
  readonly property alias checking: studyModule.checking
  readonly property alias studyError: studyModule.error

  function projectSlugs() { return studyModule.projectSlugs() }
  function setRoot(dir) { studyModule.setRoot(dir) }
  function setProject(path) { studyModule.setProject(path) }
  function setRunArgs(args) { studyModule.setRunArgs(args) }
  function setLeaks(on) { studyModule.setLeaks(on) }

  readonly property var exam: demo ? Demo.exam(now, demoBank) : studyModule.exam
  function examCall(op, params, cb) { studyModule.examCall(op, params, cb) }
  function toggleDeck(deckId, on) { studyModule.toggleDeck(deckId, on) }
  function setAutoDecks(on) { studyModule.setAutoDecks(on) }
  function rateCard(key, rating) { studyModule.rateCard(key, rating) }
  function runCheck() { studyModule.runCheck() }
  function askAi(agent, prompt, cb) { studyModule.askAi(agent, prompt, cb) }
  function subjectKey(path) { return studyModule.subjectKey(path) }
  function subjectFor(path) { return studyModule.subjectFor(path) }
  function findSubjects(project, cb) { studyModule.findSubjects(project, cb) }
  function importSubject(path, project, cb, force) { studyModule.importSubject(path, project, cb, force) }
  function openSubject(key) { studyModule.openSubject(key) }

  // ------------------------------------------------------------ IPC
  // omarchy-shell 42-compagnon <function> [argument]

  ShellIpc {
    target: "42-compagnon"

    function toggle(): void { root.openRequested("toggle") }
    function close(): void { root.openRequested("close") }
    function agenda(): void { root.openRequested("agenda") }
    function study(): void { root.openRequested("study") }
    function exam(): void { root.openRequested("exam") }
    function settings(): void { root.openRequested("settings") }
    function start(): void { if (root.phase === "idle") root.start("") }
    function pause(): void { root.togglePause() }
    function stop(): void { root.stop() }
    function sync(): void { root.syncIntra() }
    // omarchy-shell 42-compagnon selectProject "$PWD"
    function selectProject(path: string): void { root.setProject(String(path)); root.openRequested("study") }
    function check(): void { root.runCheck(); root.openRequested("study") }
    // omarchy-shell 42-compagnon importSubject ~/Téléchargements/en.subject.pdf
    // Refused (with a notification) when the PDF doesn't name the project.
    function importSubject(path: string): void {
      if (!root.study.project) return
      root.importSubject(String(path), root.study.project, function(msg) {
        if (msg.ok) root.notify42(root.strings.t("subject.imported").arg(msg.result.version || "?").arg(msg.result.allowed ? msg.result.allowed.length : 0), msg.result.project, "panel", "normal")
        else root.notify42(root.strings.t("subject.error.generic"), root.strings.t("subject.error." + msg.error.code, msg.error.code).arg(root.study.project.split("/").pop()), "panel", "normal")
      })
    }
    // Previews.
    function testReminder(): void {
      root.notify42(root.strings.t("notify.examSoonTitle"), root.strings.t("notify.examSoonBody"), "https://profile.intra.42.fr/", "critical")
    }
    function recap(): void { notifierModule.sendRecap(Date.now()) }
    // Screenshots: omarchy-shell 42-compagnon demo on, then tab <name> and panelRect.
    function demo(on: string): void { root.setDemo(on === "on" || on === "true" || on === "1") }
    function tab(name: string): void { root.openRequested("tab:" + String(name)) }
    function panelRect(): string { return root.panelRect }
    function state(): string {
      return JSON.stringify({ loaded: root.loaded, demo: root.demo, onboarded: root.store.onboarded === true, lang: root.lang })
    }
  }
}
