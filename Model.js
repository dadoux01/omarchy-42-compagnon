.pragma library

// Pure logic for 42 Compagnon: no QML, no I/O, so it can be tested with node
// (tests/model.test.mjs). Every time value is a millisecond timestamp.

var MINUTE = 60 * 1000
var DAY = 24 * 60 * MINUTE
var KEEP_DAYS = 120

// ------------------------------------------------------------------ dates

function pad(n) { return (n < 10 ? "0" : "") + n }

// Local calendar day, "YYYY-MM-DD".
function dayKey(ms) {
  var d = new Date(ms)
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate())
}

function startOfDay(ms) {
  var d = new Date(ms)
  d.setHours(0, 0, 0, 0)
  return d.getTime()
}

// Monday of the week containing ms, at midnight.
function startOfWeek(ms) {
  var d = new Date(startOfDay(ms))
  var shift = (d.getDay() + 6) % 7
  d.setDate(d.getDate() - shift)
  return d.getTime()
}

function addDays(ms, n) {
  var d = new Date(ms)
  d.setDate(d.getDate() + n)
  return d.getTime()
}

// "mm:ss", or "h:mm:ss" past an hour.
function clock(ms) {
  var s = Math.max(0, Math.ceil(ms / 1000))
  var h = Math.floor(s / 3600)
  var m = Math.floor((s % 3600) / 60)
  var r = s % 60
  return h > 0 ? h + ":" + pad(m) + ":" + pad(r) : pad(m) + ":" + pad(r)
}

// [hours, minutes] from a number of minutes.
function hoursMinutes(minutes) {
  var m = Math.max(0, Math.round(minutes))
  return [Math.floor(m / 60), m % 60]
}

// ------------------------------------------------------------------ data

function emptyData() {
  return {
    version: 1,
    timer: emptyTimer(0),
    sessions: [],
    moods: {},
    pendingReview: -1,
    fired: [],
    known: [],
    knownReady: false,
    study: emptyStudy(),
    settings: defaultSettings(),
    onboarded: false
  }
}

function emptyTimer(cycle) {
  return { phase: "idle", endsAt: 0, remaining: 0, paused: false, startedAt: 0, intention: "", cycle: cycle || 0 }
}

var PHASES = ["idle", "focus", "short", "long"]
var FEELINGS = ["stuck", "some", "good"]

function clampString(v, max) {
  return String(v === undefined || v === null ? "" : v).replace(/[\r\n\t]+/g, " ").slice(0, max)
}

// Whatever is on disk is untrusted: keep only well-formed fields.
function sanitize(raw) {
  var out = emptyData()
  if (!raw || typeof raw !== "object") return out

  var t = raw.timer
  if (t && typeof t === "object" && PHASES.indexOf(t.phase) >= 0) {
    out.timer = {
      phase: t.phase,
      endsAt: Number(t.endsAt) || 0,
      remaining: Math.max(0, Number(t.remaining) || 0),
      paused: t.paused === true,
      startedAt: Number(t.startedAt) || 0,
      intention: clampString(t.intention, 120),
      cycle: Math.max(0, Math.min(99, Math.floor(Number(t.cycle) || 0)))
    }
  }

  if (Array.isArray(raw.sessions)) {
    var list = raw.sessions.slice(-5000)
    for (var i = 0; i < list.length; i++) {
      var s = list[i]
      if (!s || typeof s !== "object") continue
      var end = Number(s.end)
      var minutes = Number(s.minutes)
      if (!isFinite(end) || end <= 0 || !isFinite(minutes) || minutes <= 0 || minutes > 600) continue
      out.sessions.push({
        end: end,
        minutes: minutes,
        intention: clampString(s.intention, 120),
        feeling: FEELINGS.indexOf(s.feeling) >= 0 ? s.feeling : ""
      })
    }
  }

  if (raw.moods && typeof raw.moods === "object") {
    for (var k in raw.moods) {
      var v = Math.floor(Number(raw.moods[k]))
      if (/^\d{4}-\d{2}-\d{2}$/.test(k) && v >= 1 && v <= 5) out.moods[k] = v
    }
  }

  if (Array.isArray(raw.fired))
    for (var f = Math.max(0, raw.fired.length - 300); f < raw.fired.length; f++)
      if (typeof raw.fired[f] === "string" && raw.fired[f].length < 64) out.fired.push(raw.fired[f])

  if (Array.isArray(raw.known))
    for (var kn = Math.max(0, raw.known.length - 1000); kn < raw.known.length; kn++)
      if (typeof raw.known[kn] === "string" && raw.known[kn].length < 64) out.known.push(raw.known[kn])
  out.knownReady = raw.knownReady === true
  out.study = sanitizeStudy(raw.study)
  out.settings = sanitizeSettings(raw.settings)
  out.onboarded = raw.onboarded === true

  var p = Math.floor(Number(raw.pendingReview))
  out.pendingReview = p >= 0 && p < out.sessions.length ? p : -1
  return out
}

// Drops sessions and moods older than KEEP_DAYS. Returns the shifted
// pendingReview index alongside.
function prune(data, now) {
  var limit = startOfDay(now) - KEEP_DAYS * DAY
  var kept = []
  var pending = -1
  for (var i = 0; i < data.sessions.length; i++) {
    if (data.sessions[i].end < limit) continue
    if (i === data.pendingReview) pending = kept.length
    kept.push(data.sessions[i])
  }
  var moods = {}
  var limitKey = dayKey(limit)
  for (var k in data.moods) if (k >= limitKey) moods[k] = data.moods[k]
  data.sessions = kept
  data.moods = moods
  data.pendingReview = pending
  return data
}

// ------------------------------------------------------------------ stats

function minutesBetween(sessions, from, to) {
  var total = 0
  for (var i = 0; i < sessions.length; i++)
    if (sessions[i].end >= from && sessions[i].end < to) total += sessions[i].minutes
  return total
}

function countBetween(sessions, from, to) {
  var n = 0
  for (var i = 0; i < sessions.length; i++)
    if (sessions[i].end >= from && sessions[i].end < to) n++
  return n
}

function today(sessions, now) {
  var from = startOfDay(now)
  var to = addDays(from, 1)
  return { minutes: minutesBetween(sessions, from, to), count: countBetween(sessions, from, to) }
}

// Seven days, Monday first: { start, minutes, isToday, isFuture }.
function week(sessions, now) {
  var monday = startOfWeek(now)
  var todayStart = startOfDay(now)
  var out = []
  for (var i = 0; i < 7; i++) {
    var from = addDays(monday, i)
    var to = addDays(monday, i + 1)
    out.push({ start: from, minutes: minutesBetween(sessions, from, to), isToday: from === todayStart, isFuture: from > todayStart })
  }
  return out
}

function weekTotal(days) {
  var t = 0
  for (var i = 0; i < days.length; i++) t += days[i].minutes
  return t
}

function activeDays(days) {
  var n = 0
  for (var i = 0; i < days.length; i++) if (days[i].minutes > 0) n++
  return n
}

// Feelings over the last `days` days: { stuck, some, good }.
function feelings(sessions, now, days) {
  var from = addDays(startOfDay(now), -(days - 1))
  var out = { stuck: 0, some: 0, good: 0 }
  for (var i = 0; i < sessions.length; i++)
    if (sessions[i].end >= from && sessions[i].feeling) out[sessions[i].feeling]++
  return out
}

// ------------------------------------------------------------------ care

// True when at least 3 of the last 5 mood check-ins, all within 10 days,
// were 1 or 2 out of 5. Deliberately simple: it only decides whether to show
// where to find help, never what the person feels.
function needsSupport(moods, now) {
  var limitKey = dayKey(addDays(startOfDay(now), -9))
  var keys = []
  for (var k in moods) if (k >= limitKey) keys.push(k)
  keys.sort()
  keys = keys.slice(-5)
  var low = 0
  for (var i = 0; i < keys.length; i++) if (moods[keys[i]] <= 2) low++
  return low >= 3
}

// Between 1:00 and 4:59 local time.
function lateNight(now) {
  var h = new Date(now).getHours()
  return h >= 1 && h < 5
}

// The one contextual note the panel shows above the timer. The most
// important wins; "" means show the daily quote instead.
function careNote(data, now, longDayMinutes) {
  if (needsSupport(data.moods, now)) return "support"
  if (lateNight(now)) return "late"
  if (today(data.sessions, now).minutes >= longDayMinutes) return "longDay"
  var f = feelings(data.sessions, now, 3)
  if (f.stuck >= 3 && f.stuck > f.some + f.good) return "stuckStreak"
  return ""
}

// Same quote all day, a different one tomorrow.
function dailyIndex(now, count) {
  if (count <= 0) return 0
  var days = Math.floor((startOfDay(now) - new Date(2024, 0, 1).getTime()) / DAY)
  return ((days % count) + count) % count
}

// ------------------------------------------------------------------ timer

// What the next phase is once `phase` ends. `cycle` counts focus sessions
// finished in the current set, after the one that just ended.
function nextPhase(phase, cycle, longEvery) {
  if (phase === "focus") return cycle > 0 && cycle % longEvery === 0 ? "long" : "short"
  return "idle"
}

function remainingMs(timer, now) {
  if (timer.phase === "idle") return 0
  if (timer.paused) return timer.remaining
  return Math.max(0, timer.endsAt - now)
}

// ------------------------------------------------------------------ exam registration

// Daylight saving time in the local zone: the offset is smaller than the
// zone's winter offset.
function isSummerTime(ms) {
  var y = new Date(ms).getFullYear()
  var winter = Math.max(new Date(y, 0, 1).getTimezoneOffset(), new Date(y, 6, 1).getTimezoneOffset())
  return new Date(ms).getTimezoneOffset() < winter
}

function parseTime(t, fallback) {
  var m = /^(\d{1,2}):(\d{2})$/.exec(String(t || ""))
  if (!m || Number(m[1]) > 23 || Number(m[2]) > 59) return fallback
  return [Number(m[1]), Number(m[2])]
}

// Exam registration: by default Fridays at 18:42 in winter, 17:42 in summer
// (Paris). Each campus sets its own in the settings.
// Returns that moment for the day of `ms`, or 0 if it is not that weekday.
function examRegistrationAt(ms, cfg) {
  var c = cfg || defaultSettings()
  var d = new Date(ms)
  if (d.getDay() !== c.examDay) return 0
  var winter = parseTime(c.examTimeWinter, [18, 42])
  var summer = parseTime(c.examTimeSummer, winter)
  var at = new Date(d.getFullYear(), d.getMonth(), d.getDate(), winter[0], winter[1], 0, 0)
  if (isSummerTime(at.getTime())) at.setHours(summer[0], summer[1])
  return at.getTime()
}

// Reminders due now and not yet sent: 5 minutes before, and on the dot.
// A reminder stays due for 3 minutes, so a busy or restarting shell still
// catches it, but a late one never fires.
var REMINDER_WINDOW = 3 * MINUTE

function dueExamReminders(now, fired, cfg) {
  var at = examRegistrationAt(now, cfg)
  if (!at) return []
  var out = []
  var slots = [{ kind: "soon", time: at - 5 * MINUTE }, { kind: "now", time: at }]
  for (var i = 0; i < slots.length; i++) {
    var key = "exam:" + dayKey(at) + ":" + slots[i].kind
    if (now >= slots[i].time && now < slots[i].time + REMINDER_WINDOW && (fired || []).indexOf(key) < 0)
      out.push({ key: key, kind: slots[i].kind, at: at })
  }
  return out
}

// Next registration opening from now (this Friday if still ahead).
function nextExamRegistration(now, cfg) {
  for (var i = 0; i < 8; i++) {
    var at = examRegistrationAt(addDays(startOfDay(now), i), cfg)
    if (at && at + REMINDER_WINDOW > now) return at
  }
  return 0
}

// ------------------------------------------------------------------ calendar

// 42 cells, Monday first, covering the month `offset` months from now.
function monthGrid(now, offset) {
  var d = new Date(now)
  var first = new Date(d.getFullYear(), d.getMonth() + offset, 1)
  var start = startOfWeek(first.getTime())
  var todayStart = startOfDay(now)
  var out = []
  for (var i = 0; i < 42; i++) {
    var day = addDays(start, i)
    out.push({ start: day, inMonth: new Date(day).getMonth() === first.getMonth(), isToday: day === todayStart })
  }
  return { month: first.getTime(), days: out }
}

function itemsOn(items, dayStart) {
  var end = addDays(dayStart, 1)
  var out = []
  for (var i = 0; i < (items || []).length; i++)
    if (items[i].begin < end && items[i].end > dayStart) out.push(items[i])
  return out
}

function upcoming(items, now, limit) {
  var out = []
  for (var i = 0; i < (items || []).length && out.length < limit; i++)
    if (items[i].end > now) out.push(items[i])
  return out
}

function nextEval(items, now) {
  for (var i = 0; i < (items || []).length; i++)
    if (items[i].kind === "eval" && items[i].end > now) return items[i]
  return null
}

// "cpp-module-02" -> "cpp02", "ft_printf" stays.
function shortProject(slug, name) {
  var s = String(slug || name || "").toLowerCase().replace(/-module-/, "").replace(/-/g, "")
  return s.slice(0, 14)
}

// ------------------------------------------------------------------ 42 notifications

// Reminders `leadMinutes` before each intra item starts. A reminder stays due
// for REMINDER_WINDOW so a busy or restarting shell still sends it, never
// later. The key carries the start time: a rescheduled item reminds again.
function dueItemReminders(items, now, fired, leadMinutes) {
  var out = []
  var lead = Math.max(0, leadMinutes) * MINUTE
  for (var i = 0; i < (items || []).length; i++) {
    var it = items[i]
    var at = it.begin - lead
    var key = "rem:" + it.key + ":" + it.begin
    if (now >= at && now < at + REMINDER_WINDOW && now < it.end && (fired || []).indexOf(key) < 0)
      out.push({ key: key, item: it })
  }
  return out
}

// Items seen for the first time, still ahead. `known` holds every item key
// seen before; on the very first sync everything is "known" without a word.
function newItems(items, known, now) {
  var out = []
  for (var i = 0; i < (items || []).length; i++)
    if ((known || []).indexOf(items[i].key) < 0 && items[i].end > now) out.push(items[i])
  return out
}

function mergeKnown(known, items) {
  var out = (known || []).slice()
  for (var i = 0; i < (items || []).length; i++)
    if (out.indexOf(items[i].key) < 0) out.push(items[i].key)
  return out.slice(-1000)
}

// Blackhole alerts at 14, 7, 3 and 1 day(s) left, once each per Blackhole
// date (it moves when a project is validated).
var BLACKHOLE_STEPS = [14, 7, 3, 1]

function dueBlackholeAlert(days, blackholeAt, fired) {
  if (days === null || days === undefined || !blackholeAt) return null
  for (var i = BLACKHOLE_STEPS.length - 1; i >= 0; i--) {
    var step = BLACKHOLE_STEPS[i]
    if (days <= step) {
      var key = "bh:" + dayKey(blackholeAt) + ":" + step
      return (fired || []).indexOf(key) < 0 ? { key: key, step: step } : null
    }
  }
  return null
}

// ------------------------------------------------------------------ daily recap

// Due once a day, from `hour` for four hours: a shell started late in the
// morning still gets it, one started in the evening doesn't.
function dueRecap(now, hour, fired) {
  var d = new Date(now)
  var h = d.getHours()
  if (h < hour || h >= hour + 4) return null
  var key = "recap:" + dayKey(now)
  return (fired || []).indexOf(key) < 0 ? key : null
}

// What today holds and how yesterday went.
function recapSummary(items, sessions, now, cfg) {
  var today = startOfDay(now)
  var its = itemsOn(items || [], today)
  var c = cfg || defaultSettings()
  var out = { evals: 0, events: 0, exams: 0, first: null, yesterdayMinutes: 0,
              registration: c.examReminders ? examRegistrationAt(now, c) : 0 }
  for (var i = 0; i < its.length; i++) {
    if (its[i].kind === "eval") out.evals++
    else if (its[i].kind === "exam") out.exams++
    else out.events++
    if (its[i].end > now && (!out.first || its[i].begin < out.first.begin)) out.first = its[i]
  }
  out.yesterdayMinutes = minutesBetween(sessions || [], addDays(today, -1), today)
  return out
}

// ------------------------------------------------------------------ study

function emptyStudy() {
  return { cards: {}, decks: [], excluded: [], auto: true, root: "", project: "", args: "", leaks: false }
}

function sanitizeStudy(raw) {
  var out = emptyStudy()
  if (!raw || typeof raw !== "object") return out
  if (raw.cards && typeof raw.cards === "object") {
    var n = 0
    for (var id in raw.cards) {
      if (n++ > 5000 || !/^[a-z0-9_-]{1,60}$/.test(id)) continue
      var c = raw.cards[id]
      if (!c || typeof c !== "object") continue
      out.cards[id] = {
        box: Math.max(0, Math.min(6, Math.floor(Number(c.box) || 0))),
        due: Number(c.due) || 0,
        last: ["again", "hard", "easy"].indexOf(c.last) >= 0 ? c.last : ""
      }
    }
  }
  if (Array.isArray(raw.decks))
    for (var i = 0; i < raw.decks.length && out.decks.length < 20; i++)
      if (typeof raw.decks[i] === "string" && /^[a-z0-9_-]{1,40}$/.test(raw.decks[i])) out.decks.push(raw.decks[i])
  if (Array.isArray(raw.excluded))
    for (var e = 0; e < raw.excluded.length && out.excluded.length < 60; e++)
      if (typeof raw.excluded[e] === "string" && /^[a-z0-9_-]{1,40}$/.test(raw.excluded[e])) out.excluded.push(raw.excluded[e])
  // Choices saved before "auto" existed were a full manual selection.
  out.auto = raw.auto === undefined ? out.decks.length === 0 : raw.auto !== false
  out.root = clampString(raw.root, 512)
  out.project = clampString(raw.project, 1024)
  out.args = clampString(raw.args, 400)
  out.leaks = raw.leaks === true
  return out
}

// Days until the next review, by Leitner box.
var INTERVALS = [0, 1, 2, 4, 8, 16, 32]
var SESSION_SIZE = 5

function cardKey(deckId, cardId) { return deckId + "-" + cardId }

function normSlug(v) { return String(v || "").toLowerCase().replace(/-/g, "_") }

// Decks that fit the projects in progress: a project's own deck, and the
// fundamentals that list it.
function matchingDecks(decks, projectSlugs) {
  var out = []
  for (var i = 0; i < (decks || []).length; i++) {
    var d = decks[i]
    var hit = false
    for (var j = 0; j < (projectSlugs || []).length && !hit; j++) {
      var slug = normSlug(projectSlugs[j])
      for (var k = 0; k < (d.projects || []).length; k++)
        if (slug.indexOf(normSlug(d.projects[k])) === 0) { hit = true; break }
    }
    if (hit) out.push(d)
  }
  return out
}

// What the student studies: the decks following their projects (unless
// auto is off or they removed one), plus the decks they added themselves.
function activeDecks(decks, study, projectSlugs) {
  var st = study || emptyStudy()
  var ids = []
  if (st.auto !== false) {
    var auto = matchingDecks(decks, projectSlugs)
    for (var i = 0; i < auto.length; i++)
      if ((st.excluded || []).indexOf(auto[i].id) < 0) ids.push(auto[i].id)
  }
  for (var j = 0; j < (st.decks || []).length; j++)
    if (ids.indexOf(st.decks[j]) < 0) ids.push(st.decks[j])
  var out = []
  for (var k = 0; k < (decks || []).length; k++)
    if (ids.indexOf(decks[k].id) >= 0) out.push(decks[k])
  return out
}

function isAutoDeck(deck, decks, projectSlugs) {
  var m = matchingDecks(decks, projectSlugs)
  for (var i = 0; i < m.length; i++) if (m[i].id === deck.id) return true
  return false
}

// Turns a deck on or off, keeping auto decks and hand-picked decks apart.
function toggleDeck(study, deckId, on, isAuto) {
  var st = JSON.parse(JSON.stringify(study || emptyStudy()))
  st.decks = (st.decks || []).filter(function(x) { return x !== deckId })
  st.excluded = (st.excluded || []).filter(function(x) { return x !== deckId })
  if (isAuto && st.auto !== false) {
    if (!on) st.excluded.push(deckId)
  } else if (on) {
    st.decks.push(deckId)
  }
  return st
}

// Cards in a deck, seen and mastered (box 3 or more).
function deckStats(deck, cards) {
  var out = { total: deck.cards.length, seen: 0, mastered: 0 }
  for (var i = 0; i < deck.cards.length; i++) {
    var st = cards[cardKey(deck.id, deck.cards[i].id)]
    if (!st) continue
    out.seen++
    if (st.box >= 3) out.mastered++
  }
  return out
}

// Today's session: cards due for review first, then new ones, `size` at most.
function sessionCards(decks, cards, now, size) {
  var due = [], fresh = []
  for (var i = 0; i < decks.length; i++)
    for (var j = 0; j < decks[i].cards.length; j++) {
      var c = decks[i].cards[j]
      var key = cardKey(decks[i].id, c.id)
      var st = cards[key]
      var item = { key: key, deck: decks[i].id, deckTitle: decks[i].title, notion: c.notion, q: c.q, a: c.a }
      if (!st) fresh.push(item)
      else if (st.due <= now) due.push({ item: item, due: st.due })
    }
  due.sort(function(a, b) { return a.due - b.due })
  var out = []
  for (var d = 0; d < due.length && out.length < size; d++) out.push(due[d].item)
  for (var f = 0; f < fresh.length && out.length < size; f++) out.push(fresh[f])
  return out
}

// again: back to box 1, seen again in 10 minutes
// hard:  same box (at least 1), tomorrow
// easy:  next box, after its interval
function rate(state, rating, now) {
  var box = state ? state.box : 0
  if (rating === "again") return { box: 1, due: now + 10 * MINUTE, last: "again" }
  if (rating === "hard") return { box: Math.max(1, box), due: startOfDay(addDays(now, 1)), last: "hard" }
  var next = Math.min(6, box + 1)
  return { box: next, due: startOfDay(addDays(now, INTERVALS[next])), last: "easy" }
}

// Per notion: "new" (never seen), "fragile" (last answer was "again", or
// still in box 1), "learning", or "mastered" (every card in box 3 or more).
function notions(decks, cards) {
  var map = {}, order = []
  for (var i = 0; i < decks.length; i++)
    for (var j = 0; j < decks[i].cards.length; j++) {
      var c = decks[i].cards[j]
      var name = c.notion
      if (!map[name]) { map[name] = { notion: name, deck: decks[i].id, total: 0, seen: 0, fragile: 0, mastered: 0 }; order.push(name) }
      var st = cards[cardKey(decks[i].id, c.id)]
      var n = map[name]
      n.total++
      if (!st) continue
      n.seen++
      if (st.last === "again" || st.box <= 1) n.fragile++
      if (st.box >= 3) n.mastered++
    }
  var out = []
  for (var k = 0; k < order.length; k++) {
    var x = map[order[k]]
    x.status = x.seen === 0 ? "new" : (x.fragile > 0 ? "fragile" : (x.mastered === x.total ? "mastered" : "learning"))
    out.push(x)
  }
  return out
}

// The file shared with AI agents (~/.local/state/42-compagnon/progression.json).
function progressionDoc(notionList, projects, now) {
  var out = { version: 1, updatedAt: new Date(now).toISOString(), projects: projects || [], fragile: [], learning: [], mastered: [] }
  for (var i = 0; i < notionList.length; i++) {
    var n = notionList[i]
    if (n.status === "fragile") out.fragile.push(n.notion)
    else if (n.status === "learning") out.learning.push(n.notion)
    else if (n.status === "mastered") out.mastered.push(n.notion)
  }
  return out
}

// ------------------------------------------------------------------ settings

function defaultSettings() {
  return {
    focusMinutes: 25, shortMinutes: 5, longMinutes: 15, longEvery: 4, longDayHours: 6,
    examReminders: true, examDay: 5, examTimeWinter: "18:42", examTimeSummer: "17:42",
    notifyItems: true, reminderMinutes: 15, notifyNew: true, notifyDeadline: true,
    dailyRecap: true, recapHour: 9, checkIn: true,
    aiCli: "claude",
    deadline: "", deadlineLabel: ""
  }
}

function clampNum(v, lo, hi, fallback) {
  var n = Math.round(Number(v))
  return isFinite(n) && v !== "" && v !== null && v !== undefined ? Math.max(lo, Math.min(hi, n)) : fallback
}

function sanitizeSettings(raw) {
  var d = defaultSettings()
  if (!raw || typeof raw !== "object") return d
  var bools = ["examReminders", "notifyItems", "notifyNew", "notifyDeadline", "dailyRecap", "checkIn"]
  for (var i = 0; i < bools.length; i++) if (typeof raw[bools[i]] === "boolean") d[bools[i]] = raw[bools[i]]
  d.focusMinutes = clampNum(raw.focusMinutes, 5, 120, d.focusMinutes)
  d.shortMinutes = clampNum(raw.shortMinutes, 1, 30, d.shortMinutes)
  d.longMinutes = clampNum(raw.longMinutes, 5, 60, d.longMinutes)
  d.longEvery = clampNum(raw.longEvery, 2, 8, d.longEvery)
  d.longDayHours = clampNum(raw.longDayHours, 2, 14, d.longDayHours)
  d.examDay = clampNum(raw.examDay, 0, 6, d.examDay)
  d.reminderMinutes = clampNum(raw.reminderMinutes, 0, 240, d.reminderMinutes)
  d.recapHour = clampNum(raw.recapHour, 5, 20, d.recapHour)
  if (parseTime(raw.examTimeWinter, null)) d.examTimeWinter = String(raw.examTimeWinter)
  if (parseTime(raw.examTimeSummer, null)) d.examTimeSummer = String(raw.examTimeSummer)
  if (["claude", "codex", "opencode", "gemini"].indexOf(raw.aiCli) >= 0) d.aiCli = raw.aiCli
  if (/^\d{4}-\d{2}-\d{2}$/.test(String(raw.deadline || ""))) d.deadline = String(raw.deadline)
  d.deadlineLabel = clampString(raw.deadlineLabel, 40)
  return d
}

// "2026-12-10" -> local midnight, or 0.
function parseDay(s) {
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s || ""))
  if (!m) return 0
  var d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
  return d.getMonth() === Number(m[2]) - 1 ? d.getTime() : 0
}

// The deadline that matters: the one the student entered (Milestone
// Deadline on the intra), else the intra's Blackhole when still ahead.
// { at, days, label, source } or null.
function deadline(settings, intra, now) {
  var at = parseDay(settings ? settings.deadline : "")
  if (at) {
    at = addDays(at, 1) - 1          // the end of that day
    if (at > now)
      return { at: at, days: Math.floor((startOfDay(at) - startOfDay(now)) / DAY), label: settings.deadlineLabel || "", source: "manual" }
  }
  if (intra && intra.blackholeAt && intra.blackholeAt > now)
    return { at: intra.blackholeAt, days: intra.blackholeDays, label: "Blackhole", source: "intra" }
  return null
}
