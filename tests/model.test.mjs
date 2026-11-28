// node --test tests/
// Loads Model.js (a QML .pragma library) as a plain script.
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import vm from "node:vm"

const src = readFileSync(fileURLToPath(new URL("../Model.js", import.meta.url)), "utf8").replace(".pragma library", "")
const M = {}
vm.runInNewContext(src + "\nObject.assign(M, { dayKey, startOfDay, startOfWeek, clock, hoursMinutes, emptyData, sanitize, prune, today, week, weekTotal, activeDays, needsSupport, lateNight, careNote, nextPhase, remainingMs, dailyIndex, MINUTE, DAY })", { M })

const at = (y, mo, d, h = 12, mi = 0) => new Date(y, mo - 1, d, h, mi).getTime()

test("clock", () => {
  assert.equal(M.clock(25 * 60000), "25:00")
  assert.equal(M.clock(61000), "01:01")
  assert.equal(M.clock(500), "00:01")
  assert.equal(M.clock(-5), "00:00")
  assert.equal(M.clock(3723000), "1:02:03")
})

test("sanitize drops junk and keeps valid data", () => {
  const d = M.sanitize({
    timer: { phase: "focus", endsAt: 5, intention: "<b>x</b>\nlibft", cycle: 2 },
    sessions: [{ end: 10, minutes: 25 }, { end: "x", minutes: 25 }, { end: 10, minutes: 9999 }, null],
    moods: { "2026-11-27": 4, "bad": 3, "2026-11-26": 9 },
    pendingReview: 0
  })
  assert.equal(d.timer.phase, "focus")
  assert.equal(d.timer.intention, "<b>x</b> libft")
  assert.equal(d.sessions.length, 1)
  assert.deepEqual(Object.keys(d.moods), ["2026-11-27"])
  assert.equal(d.pendingReview, 0)
  assert.equal(M.sanitize("nope").timer.phase, "idle")
  assert.equal(M.sanitize({ timer: { phase: "rm -rf" } }).timer.phase, "idle")
})

test("week starts Monday and sums per day", () => {
  const now = at(2026, 11, 27) // Friday
  const sessions = [
    { end: at(2026, 11, 23, 10), minutes: 25 },
    { end: at(2026, 11, 23, 11), minutes: 25 },
    { end: at(2026, 11, 27, 9), minutes: 25 },
    { end: at(2026, 11, 22, 9), minutes: 25 } // previous Sunday
  ]
  const w = M.week(sessions, now)
  assert.equal(w.length, 7)
  assert.equal(M.dayKey(w[0].start), "2026-11-23")
  assert.equal(w[0].minutes, 50)
  assert.equal(w[4].minutes, 25)
  assert.ok(w[4].isToday)
  assert.ok(w[5].isFuture)
  assert.equal(M.weekTotal(w), 75)
  assert.equal(M.activeDays(w), 2)
  assert.equal(JSON.stringify(M.today(sessions, now)), JSON.stringify({ minutes: 25, count: 1 }))
})

test("support shows after 3 low check-ins out of the last 5", () => {
  const now = at(2026, 11, 27)
  assert.equal(M.needsSupport({ "2026-11-25": 2, "2026-11-26": 1 }, now), false)
  assert.equal(M.needsSupport({ "2026-11-23": 4, "2026-11-25": 2, "2026-11-26": 1, "2026-11-27": 2 }, now), true)
  // Old low moods don't count.
  assert.equal(M.needsSupport({ "2026-11-01": 1, "2026-11-02": 1, "2026-11-03": 1 }, now), false)
  // Recent good days outweigh.
  assert.equal(M.needsSupport({ "2026-11-21": 1, "2026-11-22": 1, "2026-11-25": 4, "2026-11-26": 4, "2026-11-27": 5 }, now), false)
})

test("care note priority", () => {
  const d = M.emptyData()
  assert.equal(M.careNote(d, at(2026, 11, 27, 2), 360), "late")
  assert.equal(M.careNote(d, at(2026, 11, 27, 14), 360), "")
  d.sessions = Array.from({ length: 15 }, (_, i) => ({ end: at(2026, 11, 27, 8, i), minutes: 25, feeling: "" }))
  assert.equal(M.careNote(d, at(2026, 11, 27, 18), 360), "longDay")
  d.moods = { "2026-11-25": 1, "2026-11-26": 2, "2026-11-27": 1 }
  assert.equal(M.careNote(d, at(2026, 11, 27, 2), 360), "support")
})

test("long break every N sessions", () => {
  assert.equal(M.nextPhase("focus", 1, 4), "short")
  assert.equal(M.nextPhase("focus", 4, 4), "long")
  assert.equal(M.nextPhase("short", 1, 4), "idle")
})

test("remaining time when paused or running", () => {
  assert.equal(M.remainingMs({ phase: "focus", paused: true, remaining: 1000, endsAt: 0 }, 99), 1000)
  assert.equal(M.remainingMs({ phase: "focus", paused: false, endsAt: 5000 }, 2000), 3000)
  assert.equal(M.remainingMs({ phase: "idle" }, 2000), 0)
})

test("prune keeps the pending review pointing at the same session", () => {
  const now = at(2026, 11, 27)
  const d = M.emptyData()
  d.sessions = [{ end: at(2025, 1, 1), minutes: 25 }, { end: at(2026, 11, 27, 9), minutes: 25 }]
  d.pendingReview = 1
  d.moods = { "2025-01-01": 3, "2026-11-27": 4 }
  M.prune(d, now)
  assert.equal(d.sessions.length, 1)
  assert.equal(d.pendingReview, 0)
  assert.deepEqual(Object.keys(d.moods), ["2026-11-27"])
})

const N = {}
vm.runInNewContext(src + "\nObject.assign(N, { examRegistrationAt, dueExamReminders, nextExamRegistration, isSummerTime, monthGrid, itemsOn, shortProject, dayKey })", { N })

test("exam registration: Friday 18:42 in winter, 17:42 in summer", () => {
  const winter = new Date(N.examRegistrationAt(at(2026, 11, 27)))
  assert.equal(winter.getHours() + ":" + winter.getMinutes(), "18:42")
  const summer = new Date(N.examRegistrationAt(at(2026, 6, 12)))
  assert.equal(summer.getHours() + ":" + summer.getMinutes(), "17:42")
  assert.equal(N.examRegistrationAt(at(2026, 11, 26)), 0) // Thursday
})

test("exam reminders fire 5 min before and on time, once", () => {
  assert.equal(N.dueExamReminders(at(2026, 11, 27, 18, 30), []).length, 0)
  const soon = N.dueExamReminders(at(2026, 11, 27, 18, 37), [])
  assert.equal(soon.length, 1)
  assert.equal(soon[0].kind, "soon")
  assert.equal(N.dueExamReminders(at(2026, 11, 27, 18, 38), [soon[0].key]).length, 0)
  const now = N.dueExamReminders(at(2026, 11, 27, 18, 42), [soon[0].key])
  assert.equal(now[0].kind, "now")
  assert.equal(N.dueExamReminders(at(2026, 11, 27, 18, 50), []).length, 0)
  assert.equal(N.dueExamReminders(at(2026, 6, 12, 17, 42), []).length, 1)
})

test("next registration", () => {
  assert.equal(N.dayKey(N.nextExamRegistration(at(2026, 11, 25))), "2026-11-27")
  assert.equal(N.dayKey(N.nextExamRegistration(at(2026, 11, 27, 20))), "2026-12-04")
})

test("month grid and items", () => {
  const g = N.monthGrid(at(2026, 11, 27), 0)
  assert.equal(g.days.length, 42)
  assert.equal(N.dayKey(g.days[0].start), "2026-10-26")
  assert.ok(g.days.some(d => d.isToday))
  const items = [{ begin: at(2026, 11, 27, 10), end: at(2026, 11, 27, 11) }, { begin: at(2026, 11, 28, 10), end: at(2026, 11, 28, 11) }]
  assert.equal(N.itemsOn(items, N.monthGrid(at(2026, 11, 27), 0).days[32].start).length, 1)
  assert.equal(N.shortProject("cpp-module-02"), "cpp02")
  assert.equal(N.shortProject("ft_printf"), "ft_printf")
})

const K = {}
vm.runInNewContext(src + "\nObject.assign(K, { dueItemReminders, newItems, mergeKnown, dueBlackholeAlert, sanitize })", { K })

test("item reminders fire once, lead minutes before", () => {
  const it = { key: "eval:1", begin: at(2026, 11, 28, 14), end: at(2026, 11, 28, 14, 30) }
  assert.equal(K.dueItemReminders([it], at(2026, 11, 28, 13, 40), [], 15).length, 0)
  const due = K.dueItemReminders([it], at(2026, 11, 28, 13, 45), [], 15)
  assert.equal(due.length, 1)
  assert.equal(K.dueItemReminders([it], at(2026, 11, 28, 13, 46), [due[0].key], 15).length, 0)
  assert.equal(K.dueItemReminders([it], at(2026, 11, 28, 13, 50), [], 15).length, 0) // too late
  const moved = Object.assign({}, it, { begin: at(2026, 11, 28, 16), end: at(2026, 11, 28, 16, 30) })
  assert.equal(K.dueItemReminders([moved], at(2026, 11, 28, 15, 45), [due[0].key], 15).length, 1)
})

test("new items and known keys", () => {
  const now = at(2026, 11, 27)
  const items = [{ key: "a", end: now + 1000 }, { key: "b", end: now + 1000 }, { key: "old", end: now - 1000 }]
  assert.equal(K.newItems(items, ["a"], now).map(i => i.key).join(), "b")
  assert.equal(K.mergeKnown(["a"], items).length, 3)
})

test("blackhole alerts", () => {
  const bh = at(2026, 12, 20)
  assert.equal(K.dueBlackholeAlert(20, bh, []), null)
  assert.equal(K.dueBlackholeAlert(14, bh, []).step, 14)
  assert.equal(K.dueBlackholeAlert(6, bh, []).step, 7)
  const k = K.dueBlackholeAlert(6, bh, []).key
  assert.equal(K.dueBlackholeAlert(5, bh, [k]), null)
  assert.equal(K.dueBlackholeAlert(2, bh, [k]).step, 3)
  assert.equal(K.dueBlackholeAlert(null, bh, []), null)
})

test("sanitize keeps known keys and the ready flag", () => {
  const d = K.sanitize({ known: ["eval:1", 5, "x".repeat(80)], knownReady: true, fired: ["a"] })
  assert.equal(JSON.stringify(d.known), JSON.stringify(["eval:1"]))
  assert.equal(d.knownReady, true)
  assert.equal(d.fired.length, 1)
})

const R = {}
vm.runInNewContext(src + "\nObject.assign(R, { dueRecap, recapSummary })", { R })

test("daily recap: once a day, at its hour or at a later startup", () => {
  assert.equal(R.dueRecap(at(2026, 11, 27, 9, 59), 10, []), null)
  const k = R.dueRecap(at(2026, 11, 27, 10, 0), 10, [])
  assert.equal(k, "recap:2026-11-27")
  assert.equal(R.dueRecap(at(2026, 11, 27, 11), 10, [k]), null)
  // computer started in the evening, no recap yet today
  assert.equal(R.dueRecap(at(2026, 11, 27, 21, 30), 10, []), "recap:2026-11-27")
  // next day: due again
  assert.equal(R.dueRecap(at(2026, 11, 28, 10, 5), 10, [k]), "recap:2026-11-28")
})

test("recap summary", () => {
  const now = at(2026, 11, 27, 9)
  const items = [
    { kind: "eval", begin: at(2026, 11, 27, 14), end: at(2026, 11, 27, 14, 30) },
    { kind: "event", begin: at(2026, 11, 27, 11), end: at(2026, 11, 27, 12) },
    { kind: "exam", begin: at(2026, 11, 28, 10), end: at(2026, 11, 28, 13) }
  ]
  const s = R.recapSummary(items, [{ end: at(2026, 11, 26, 15), minutes: 50 }], now)
  assert.equal(s.evals + "," + s.events + "," + s.exams, "1,1,0")
  assert.equal(s.first.kind, "event")
  assert.equal(s.yesterdayMinutes, 50)
  assert.ok(s.registration > 0) // Friday
})

const T = {}
vm.runInNewContext(src + "\nObject.assign(T, { activeDecks, toggleDeck, deckStats, isAutoDeck, sessionCards, rate, notions, progressionDoc, sanitize, startOfDay, addDays, emptyStudy })", { T })

const DECKS = [
  { id: "c-base", title: "C", projects: ["libft", "cub3d"], cards: [{ id: "c1", notion: "Pointeurs", q: "q", a: "a" }, { id: "c2", notion: "Pointeurs", q: "q", a: "a" }, { id: "c3", notion: "Allocation", q: "q", a: "a" }] },
  { id: "cub3d", title: "cub", projects: ["cub3d"], cards: [{ id: "r1", notion: "DDA", q: "q", a: "a" }] },
  { id: "netpractice", title: "net", projects: ["netpractice"], cards: [{ id: "n1", notion: "Masque", q: "q", a: "a" }] }
]

test("decks: auto follows projects, plus added, minus removed", () => {
  const st = T.emptyStudy()
  assert.equal(T.activeDecks(DECKS, st, ["cub3d"]).map(d => d.id).join(), "c-base,cub3d")
  assert.equal(T.activeDecks(DECKS, st, ["unknown"]).length, 0) // no silent default deck
  let s2 = T.toggleDeck(st, "netpractice", true, false)
  assert.equal(T.activeDecks(DECKS, s2, ["cub3d"]).map(d => d.id).join(), "c-base,cub3d,netpractice")
  s2 = T.toggleDeck(s2, "c-base", false, true)
  assert.equal(T.activeDecks(DECKS, s2, ["cub3d"]).map(d => d.id).join(), "cub3d,netpractice")
  s2.auto = false
  assert.equal(T.activeDecks(DECKS, s2, ["cub3d"]).map(d => d.id).join(), "netpractice")
  assert.ok(T.isAutoDeck(DECKS[1], DECKS, ["cub3d"]))
})

test("deck stats", () => {
  const s = T.deckStats(DECKS[0], { "c-base-c1": { box: 3 }, "c-base-c2": { box: 1 } })
  assert.equal(s.total + "," + s.seen + "," + s.mastered, "3,2,1")
})

test("old saved choices turn auto off", () => {
  assert.equal(T.sanitize({ study: { decks: ["cub3d"] } }).study.auto, false)
  assert.equal(T.sanitize({ study: {} }).study.auto, true)
  assert.equal(T.sanitize({ study: { cards: { "ft_printf-ft_1": { box: 2 } } } }).study.cards["ft_printf-ft_1"].box, 2)
})

test("session: due reviews first, then new cards", () => {
  const now = at(2026, 11, 27, 10)
  const cards = { "c-base-c3": { box: 2, due: now - 1000, last: "easy" }, "c-base-c1": { box: 3, due: now + 86400000, last: "easy" } }
  const s = T.sessionCards(DECKS.slice(0, 2), cards, now, 5)
  assert.equal(s.map(c => c.key).join(), "c-base-c3,c-base-c2,cub3d-r1")
})

test("leitner rating", () => {
  const now = at(2026, 11, 27, 10)
  assert.equal(T.rate(null, "easy", now).box, 1)
  assert.equal(T.rate({ box: 2 }, "easy", now).due, T.startOfDay(T.addDays(now, 4)))
  assert.equal(T.rate({ box: 4 }, "again", now).box, 1)
  assert.equal(T.rate({ box: 0 }, "hard", now).box, 1)
})

test("notion status and progression doc", () => {
  const cards = { "c-base-c1": { box: 3, due: 0, last: "easy" }, "c-base-c2": { box: 4, due: 0, last: "easy" }, "c-base-c3": { box: 1, due: 0, last: "again" } }
  const n = T.notions(DECKS.slice(0, 2), cards)
  const by = Object.fromEntries(n.map(x => [x.notion, x.status]))
  assert.equal(by.Pointeurs, "mastered")
  assert.equal(by.Allocation, "fragile")
  assert.equal(by.DDA, "new")
  const doc = T.progressionDoc(n, ["cub3d"], at(2026, 11, 27))
  assert.equal(doc.fragile.join(), "Allocation")
  assert.equal(doc.mastered.join(), "Pointeurs")
})

test("sanitize study", () => {
  const d = T.sanitize({ study: { cards: { "c-base-c1": { box: 9, due: 5, last: "x" }, "../bad": { box: 1 } }, decks: ["cub3d", 3], root: "~/42" } })
  assert.equal(d.study.cards["c-base-c1"].box, 6)
  assert.equal(d.study.cards["c-base-c1"].last, "")
  assert.equal(Object.keys(d.study.cards).length, 1)
  assert.equal(d.study.decks.join(), "cub3d")
})

const S = {}
vm.runInNewContext(src + "\nObject.assign(S, { examRegistrationAt, dueExamReminders, nextExamRegistration, defaultSettings, sanitizeSettings, deadline, parseDay, dayKey, sanitize })", { S })

test("exam registration follows the campus settings", () => {
  const cfg = Object.assign(S.defaultSettings(), { examDay: 3, examTimeWinter: "14:00", examTimeSummer: "14:00" })
  assert.equal(S.examRegistrationAt(at(2026, 11, 27), cfg), 0)            // Friday: not Wednesday
  const wed = new Date(S.examRegistrationAt(at(2026, 11, 25), cfg))
  assert.equal(wed.getHours() + ":" + wed.getMinutes(), "14:0")
  assert.equal(S.dueExamReminders(at(2026, 11, 25, 13, 55), [], cfg).length, 1)
  assert.equal(S.dayKey(S.nextExamRegistration(at(2026, 11, 27), cfg)), "2026-12-02")
})

test("settings are validated", () => {
  const s = S.sanitizeSettings({ focusMinutes: 999, examTimeWinter: "25:00", aiCli: "rm", deadline: "2026-12-10", checkIn: false })
  assert.equal(s.focusMinutes, 120)
  assert.equal(s.examTimeWinter, "18:42")
  assert.equal(s.aiCli, "claude")
  assert.equal(s.deadline, "2026-12-10")
  assert.equal(s.checkIn, false)
  assert.equal(S.sanitize({}).onboarded, false)
})

test("deadline: manual first, then a live blackhole", () => {
  const now = at(2026, 11, 27, 12)
  const cfg = Object.assign(S.defaultSettings(), { deadline: "2026-12-10", deadlineLabel: "Milestone 3" })
  const d = S.deadline(cfg, null, now)
  assert.equal(d.days, 13)
  assert.equal(d.label, "Milestone 3")
  assert.equal(S.deadline(S.defaultSettings(), { blackholeAt: now + 3 * 86400000, blackholeDays: 3 }, now).source, "intra")
  assert.equal(S.deadline(Object.assign(S.defaultSettings(), { deadline: "2026-11-01" }), null, now), null)
  assert.equal(S.parseDay("2026-02-31"), 0)
})
