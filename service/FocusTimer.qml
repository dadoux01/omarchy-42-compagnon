import QtQuick
import "../Model.js" as Model

// The pomodoro timer. State lives in the service's store (store.timer), so
// a session survives a shell restart; this module only moves it forward.
Item {
  id: timer
  required property var service
  visible: false

  readonly property var s: service.settings

  function start(intention) {
    var d = service.copy()
    var t = Date.now()
    d.timer = Model.emptyTimer(d.timer.cycle)
    d.timer.phase = "focus"
    d.timer.startedAt = t
    d.timer.endsAt = t + s.focusMinutes * Model.MINUTE
    d.timer.intention = Model.clampString(intention, 120)
    service.now = t
    service.commit(d)
  }

  function pause() {
    if (service.phase === "idle" || service.paused) return
    var d = service.copy()
    d.timer.paused = true
    d.timer.remaining = Math.max(0, d.timer.endsAt - Date.now())
    service.commit(d)
  }

  function resume() {
    if (!service.paused) return
    var d = service.copy()
    d.timer.paused = false
    d.timer.endsAt = Date.now() + d.timer.remaining
    d.timer.remaining = 0
    service.now = Date.now()
    service.commit(d)
  }

  function togglePause() { service.paused ? resume() : pause() }

  // Stopping a focus session early still counts the time spent, from five
  // minutes on: effort made is never thrown away.
  function stop() {
    var d = service.copy()
    if (d.timer.phase === "focus") {
      var spent = s.focusMinutes * Model.MINUTE - Model.remainingMs(d.timer, Date.now())
      var minutes = Math.floor(spent / Model.MINUTE)
      if (minutes >= 5) {
        d.sessions.push({ end: Date.now(), minutes: minutes, intention: d.timer.intention, feeling: "" })
        d.pendingReview = d.sessions.length - 1
      }
    }
    d.timer = Model.emptyTimer(d.timer.cycle)
    service.commit(d)
  }

  function skipBreak() {
    var d = service.copy()
    d.timer = Model.emptyTimer(d.timer.cycle)
    service.commit(d)
  }

  function finishPhase() {
    var d = service.copy()
    var t = d.timer
    var late = Date.now() - t.endsAt
    if (t.phase === "focus") {
      d.sessions.push({ end: t.endsAt, minutes: s.focusMinutes, intention: t.intention, feeling: "" })
      d.pendingReview = d.sessions.length - 1
      var cycle = t.cycle + 1
      var next = Model.nextPhase("focus", cycle, s.longEvery)
      var breakMs = (next === "long" ? s.longMinutes : s.shortMinutes) * Model.MINUTE
      d.timer = Model.emptyTimer(next === "long" ? 0 : cycle)
      // A focus session that ended while the shell was down: count it, but
      // don't start a break that is already over.
      if (t.endsAt + breakMs > Date.now()) {
        d.timer.phase = next
        d.timer.startedAt = t.endsAt
        d.timer.endsAt = t.endsAt + breakMs
      }
      service.commit(d)
      if (late < 60000) {
        if (next === "long") service.notifier.notify(service.strings.t("notify.longTitle"), service.strings.t("notify.longBody").arg(s.longMinutes))
        else service.notifier.notify(service.strings.t("notify.focusDoneTitle"), service.strings.t("notify.focusDoneBody").arg(s.shortMinutes))
      }
    } else {
      d.timer = Model.emptyTimer(t.cycle)
      service.commit(d)
      if (late < 60000) service.notifier.notify(service.strings.t("notify.breakDoneTitle"), service.strings.t("notify.breakDoneBody"))
    }
  }

  Timer {
    interval: 1000
    repeat: true
    running: timer.service.loaded && timer.service.running
    triggeredOnStart: true
    onTriggered: {
      timer.service.now = Date.now()
      if (timer.service.now >= timer.service.timer.endsAt) timer.finishPhase()
    }
  }

  // Once a minute while idle, so day changes and the late-night note follow.
  Timer {
    interval: 60000
    repeat: true
    running: timer.service.loaded && !timer.service.running
    onTriggered: timer.service.now = Date.now()
  }
}
