import QtQuick
import qs.Commons as Commons
import "../Model.js" as Model

// Projects on disk, pre-evaluation, flashcard decks, subjects and the AI
// tutor (pages/StudyPage.qml). State that must persist lives in
// service.store.study; the rest is what the backend reports.
Item {
  id: study
  required property var service
  required property var backend
  visible: false

  property var decks: []
  property var projects: []
  property string projectsRoot: ""
  property var checkReport: null
  property bool checking: false
  property string error: ""

  readonly property var state: service.store.study || Model.emptyStudy()
  readonly property string language: Commons.I18n.language
  onLanguageChanged: if (backend.up && !service.demo) load()

  function load() {
    backend.request("decks", { lang: service.lang }, function(msg) { if (msg.ok) study.decks = msg.result.decks })
    if (!service.demo) listProjects(state.root)
  }

  function listProjects(dir) {
    backend.request("projects", { root: dir || "" }, function(msg) {
      if (!msg.ok) return
      study.projectsRoot = msg.result.root
      study.projects = msg.result.projects
      if (service.loaded && !study.state.project) autoSelectProject()
    })
  }

  function projectSlugs() {
    var out = []
    var list = service.intra && service.intra.projects ? service.intra.projects : []
    for (var i = 0; i < list.length; i++) out.push(list[i].slug || list[i].name)
    return out
  }

  // The folder matching the intra project in progress, if there is one.
  function autoSelectProject() {
    var slugs = projectSlugs()
    for (var i = 0; i < slugs.length; i++) {
      var want = String(slugs[i]).toLowerCase().replace(/[-_]/g, "")
      for (var j = 0; j < projects.length; j++) {
        var p = projects[j]
        if ((p.key && p.key.replace(/[-_]/g, "") === want) || p.name.toLowerCase().replace(/[-_]/g, "") === want) {
          setProject(p.path)
          return
        }
      }
    }
  }

  function setRoot(dir) {
    var d = service.copy()
    d.study.root = Model.clampString(dir, 512)
    service.commit(d)
    listProjects(dir)
  }

  function setProject(path) {
    var d = service.copy()
    d.study.project = Model.clampString(path, 1024)
    service.commit(d)
    study.checkReport = null
  }

  function toggleDeck(deckId, on) {
    var deck = null
    for (var i = 0; i < decks.length; i++) if (decks[i].id === deckId) deck = decks[i]
    if (!deck) return
    var d = service.copy()
    d.study = Model.toggleDeck(d.study, deckId, on, Model.isAutoDeck(deck, decks, projectSlugs()))
    service.commit(d)
    writeProgression()
  }

  function setAutoDecks(on) {
    var d = service.copy()
    d.study.auto = on
    service.commit(d)
    writeProgression()
  }

  function rateCard(key, rating) {
    var d = service.copy()
    d.study.cards[key] = Model.rate(d.study.cards[key], rating, Date.now())
    service.commit(d)
    writeProgression()
  }

  function writeProgression() {
    var active = Model.activeDecks(decks, state, projectSlugs())
    var doc = Model.progressionDoc(Model.notions(active, state.cards), projectSlugs(), Date.now())
    backend.request("progression", { data: doc }, null)
  }

  function runCheck() {
    if (!state.project || checking) return
    checking = true
    error = ""
    backend.request("check", { dir: state.project, name: state.project.split("/").pop(),
                               leaks: state.leaks === true, args: state.args || "" },
                    function(msg) {
      study.checking = false
      if (msg.ok) study.checkReport = msg.result
      else study.error = msg.error ? msg.error.code : "error"
    })
  }

  function setRunArgs(args) {
    var d = service.copy()
    d.study.args = Model.clampString(args, 400)
    service.commit(d)
  }

  function setLeaks(on) {
    var d = service.copy()
    d.study.leaks = on === true
    service.commit(d)
  }

  // ---- exam simulator (backend/exams.py)
  property var exam: null
  function examCall(op, params, cb) {
    backend.request(op, params || {}, function(msg) {
      if (msg.ok) study.exam = msg.result
      if (cb) cb(msg)
    })
  }

  // agent: tuteur-concepts | evaluateur | chasseur-bugs ...
  function askAi(agent, prompt, cb) {
    backend.request("ai", { cli: service.settings.aiCli, agent: agent, prompt: prompt, dir: state.project || "~" },
                    function(msg) { if (cb) cb(msg) })
  }

  // ---- subjects (backend/subjects.py)
  function subjectKey(path) {
    var base = String(path || "").replace(/\/+$/, "").split("/").pop().toLowerCase()
    var subjects = service.subjects
    for (var k in subjects)
      if (subjects[k].project && subjects[k].project.toLowerCase() === base) return k
    return ""
  }
  function subjectFor(path) {
    var k = subjectKey(path)
    return k ? service.subjects[k] : null
  }
  function findSubjects(project, cb) { backend.request("findSubjects", { project: project }, cb) }
  function importSubject(path, project, cb, force) {
    backend.request("importSubject", { path: path, project: project, force: force === true }, cb)
  }
  function openSubject(key) { backend.request("openSubject", { key: key }, null) }
}
