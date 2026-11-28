import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "../Model.js" as Model

// Everything sent to Omarchy's notification daemon (notify-send), each one
// once (its key goes to store.fired):
//   exam registration  the campus's weekday and time, 5 min before and on time
//   item reminders     `reminderMinutes` before each evaluation, event or exam
//   new items          an evaluation or event that appears on the intra
//   deadline           at 14, 7, 3 and 1 day(s) before the Milestone deadline
//   daily recap        once a day at `recapHour`, or at startup if later
//   subject updated    when a project session changes on the intra
Item {
  id: notifier
  required property var service
  visible: false

  readonly property var strings: service.strings
  readonly property var s: service.settings
  readonly property var items: service.intra && service.intra.items ? service.intra.items : []

  Timer {
    interval: 20000
    repeat: true
    running: notifier.service.loaded && !notifier.service.demo
    triggeredOnStart: true
    onTriggered: notifier.checkReminders()
  }

  function kindLabel(it) {
    if (it.kind === "eval") return it.role === "corrector" ? strings.t("kind.evalCorrector") : strings.t("kind.evalCorrected")
    return strings.t("kind." + it.kind)
  }

  function timeText(ms) {
    var loc = Qt.locale(Commons.I18n.formatLocale)
    return new Date(ms).toLocaleTimeString(loc, /a/i.test(loc.timeFormat(Locale.ShortFormat)) ? "h:mm AP" : "HH:mm")
  }

  function dayTimeText(ms) {
    var loc = Qt.locale(Commons.I18n.formatLocale)
    var day = Model.startOfDay(ms), today = Model.startOfDay(Date.now())
    var prefix = day === today ? strings.t("when.today")
      : (day === Model.addDays(today, 1) ? strings.t("when.tomorrow") : new Date(ms).toLocaleDateString(loc, "dddd d MMM"))
    return prefix + " " + timeText(ms)
  }

  function deadlineName(dl) {
    return dl.label || (dl.source === "intra" ? "Blackhole" : strings.t("deadline.default"))
  }

  function checkReminders() {
    var now = Date.now()
    var fired = service.store.fired
    var sent = []

    if (s.examReminders) {
      var exams = Model.dueExamReminders(now, fired, s)
      for (var i = 0; i < exams.length; i++) {
        sent.push(exams[i].key)
        if (exams[i].kind === "soon")
          notify42(strings.t("notify.examSoonTitle"), strings.t("notify.examSoonBody"), "https://profile.intra.42.fr/", "critical")
        else
          notify42(strings.t("notify.examNowTitle"), strings.t("notify.examNowBody"), "https://profile.intra.42.fr/", "critical")
      }
    }

    if (s.notifyItems) {
      var due = Model.dueItemReminders(items, now, fired, s.reminderMinutes)
      for (var j = 0; j < due.length; j++) {
        var it = due[j].item
        sent.push(due[j].key)
        var mins = Math.max(0, Math.round((it.begin - now) / Model.MINUTE))
        var title = mins <= 1 ? strings.t("notify.itemNowTitle").arg(kindLabel(it))
                              : strings.t("notify.itemSoonTitle").arg(kindLabel(it)).arg(mins)
        var body = it.title + (it.with ? " · " + strings.t("item.with").arg(it.with) : "") + (it.location ? " · " + it.location : "")
        notify42(title, body, it.url || "agenda", it.kind === "exam" ? "critical" : "normal")
      }
    }

    if (s.notifyDeadline) {
      var dl = service.deadline
      var alert = dl ? Model.dueBlackholeAlert(dl.days, dl.at, fired) : null
      if (alert) {
        sent.push(alert.key)
        notify42(strings.tn("notify.deadlineTitle", dl.days).arg(deadlineName(dl)).arg(dl.days),
                 strings.t("notify.deadlineBody." + alert.step), "panel", alert.step <= 3 ? "critical" : "normal")
      }
    }

    if (s.dailyRecap) {
      var recapKey = Model.dueRecap(now, s.recapHour, fired)
      if (recapKey) {
        sent.push(recapKey)
        sendRecap(now)
      }
    }

    if (sent.length > 0) markFired(sent)
  }

  // New intra items, checked after every sync.
  function checkIntraNews() {
    if (!service.intra) return
    var now = Date.now()
    var d = service.copy()
    if (!d.knownReady) {
      // First sync: learn what is already there, say nothing.
      d.known = Model.mergeKnown(d.known, items)
      d.knownReady = true
      service.commit(d)
      return
    }
    if (s.notifyNew) {
      var fresh = Model.newItems(items, d.known, now)
      if (fresh.length === 1) {
        var it = fresh[0]
        notify42(strings.t("notify.newTitle").arg(kindLabel(it)), it.title + " · " + dayTimeText(it.begin), it.url || "agenda", "normal")
      } else if (fresh.length > 1) {
        var lines = []
        for (var i = 0; i < fresh.length && i < 5; i++)
          lines.push(dayTimeText(fresh[i].begin) + " · " + fresh[i].title)
        notify42(strings.t("notify.newManyTitle").arg(fresh.length), lines.join("\n"), "agenda", "normal")
      }
    }
    d.known = Model.mergeKnown(d.known, items)
    service.commit(d)
  }

  // A subject updated on the intra since it was imported: say so once.
  function checkSubjectNews() {
    var sent = []
    var subjects = service.subjects
    for (var k in subjects) {
      var e = subjects[k]
      if (!e.outdated || !e.latest) continue
      var key = "subject:" + k + ":" + (e.latest.commit || e.latest.updatedAt)
      if (service.store.fired.indexOf(key) >= 0) continue
      sent.push(key)
      notify42(strings.t("notify.subjectTitle").arg(e.project || k), strings.t("notify.subjectBody"),
               e.slug ? "https://projects.intra.42.fr/projects/" + e.slug : "https://profile.intra.42.fr/", "normal")
    }
    if (sent.length) markFired(sent)
  }

  function sendRecap(now) {
    var r = Model.recapSummary(items, service.store.sessions, now, s)
    var lines = []
    var parts = []
    if (r.evals) parts.push(strings.tn("recap.evals", r.evals).arg(r.evals))
    if (r.events) parts.push(strings.tn("recap.events", r.events).arg(r.events))
    if (r.exams) parts.push(strings.tn("recap.exams", r.exams).arg(r.exams))
    lines.push(parts.length ? strings.t("recap.today").arg(parts.join(", ")) : strings.t("recap.nothing"))
    if (r.first) lines.push(strings.t("recap.first").arg(timeText(r.first.begin)).arg(r.first.title))
    if (r.registration) lines.push(strings.t("recap.registration").arg(timeText(r.registration)))
    var dl = service.deadline
    if (dl) lines.push(strings.tn("recap.deadline", dl.days).arg(deadlineName(dl)).arg(dl.days))
    if (r.yesterdayMinutes > 0) {
      var hm = Model.hoursMinutes(r.yesterdayMinutes)
      var dur = hm[0] ? strings.t("time.hoursMinutes").arg(hm[0]).arg(hm[1] < 10 ? "0" + hm[1] : hm[1]) : strings.t("time.minutes").arg(hm[1])
      lines.push(strings.t("recap.yesterday").arg(dur))
    }
    lines.push(strings.t("recap.nudge"))
    notify42(strings.t("recap.title"), lines.join("\n"), "panel", "normal")
  }

  function markFired(keys) {
    var d = service.copy()
    d.fired = d.fired.concat(keys).slice(-300)
    service.commit(d)
  }

  // argv only, never a shell string: texts can come from the user or the intra.
  function notify(title, body) {
    Quickshell.execDetached(["notify-send", "-a", "42 Compagnon", "-i", "42-compagnon", String(title), String(body)])
  }

  // A notification with one button. notify-send prints the action name when
  // it is clicked; each notification gets its own process. `target` is a
  // https URL, "agenda" (the Agenda tab) or "panel" (the Focus tab).
  Component {
    id: actionNotification
    Process {
      id: proc
      property string target: ""
      stdout: StdioCollector {
        waitForEnd: true
        onStreamFinished: {
          if (String(text).trim() !== "open") return
          if (proc.target === "agenda") notifier.service.openRequested("agenda")
          else if (proc.target === "panel") notifier.service.openRequested("focus")
          else if (proc.target.indexOf("https://") === 0) Quickshell.execDetached(["xdg-open", proc.target])
        }
      }
      onExited: destroy()
    }
  }

  function notify42(title, body, target, urgency) {
    var label = target === "agenda" ? strings.t("notify.openAgenda")
      : (target === "panel" ? strings.t("notify.openPanel") : strings.t("notify.openIntra"))
    var p = actionNotification.createObject(notifier, { target: target })
    p.command = ["notify-send", "-a", "42 Compagnon", "-u", urgency || "normal", "-i", "42-compagnon",
                 "-A", "open=" + label, String(title), String(body)]
    p.running = true
  }
}
