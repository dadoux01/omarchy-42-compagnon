.pragma library
.import "../Model.js" as Model

// Sample data for the demo mode (screenshots, showing the plugin to
// someone): a fictional student on cub3D. Nothing here is real, and the
// demo never saves anything.

var H = 3600000
var MIN = 60000

function store(now) {
  var d = Model.emptyData()
  var monday = Model.startOfWeek(now)
  var today = Model.startOfDay(now)
  var perDay = [3, 2, 4, 1, 3, 0, 2]
  for (var i = 0; i < 7; i++) {
    var day = Model.addDays(monday, i)
    if (day > today) break
    var n = day === today ? 2 : perDay[i]
    for (var k = 0; k < n; k++)
      d.sessions.push({ end: day + (9 + k * 2) * H, minutes: 25, intention: "cub3D", feeling: k % 3 === 0 ? "good" : "some" })
  }
  d.moods[Model.dayKey(now)] = 4
  d.timer = { phase: "focus", endsAt: now + 17 * MIN + 42000, remaining: 0, paused: false,
              startedAt: now - 7 * MIN, intention: "cub3D: DDA and wall heights", cycle: 2 }
  d.settings = Model.defaultSettings()
  d.settings.deadline = Model.dayKey(Model.addDays(today, 13))
  d.settings.deadlineLabel = "Milestone 3"
  d.onboarded = true
  d.knownReady = true
  d.study = Model.emptyStudy()
  d.study.root = "~/42"
  d.study.project = "/home/student/42/cub3d"
  d.study.leaks = true
  d.study.args = "maps/subject.cub"
  var progress = {
    "cub3d-r1": 4, "cub3d-r2": 3, "cub3d-r3": 3, "cub3d-r4": 2, "cub3d-r5": 1, "cub3d-r7": 4,
    "c-base-c1": 5, "c-base-c2": 4, "c-base-c3": 4, "c-base-c4": 1, "c-base-c5": 3, "c-base-c8": 2,
    "debug-deb1": 3, "debug-deb2": 2, "compil-com2": 1
  }
  for (var key in progress)
    d.study.cards[key] = { box: progress[key], due: now + 86400000, last: progress[key] <= 1 ? "again" : "easy" }
  return d
}

function intra(now) {
  var today = Model.startOfDay(now)
  return {
    userId: 1, campusId: 1, login: "student", displayName: "Demo Student", level: 4.21,
    blackholeAt: null, blackholeDays: null, logtimeWeek: 754, syncedAt: now - 4 * MIN, partial: [],
    projects: [{ name: "cub3D", slug: "cub3d", status: "in_progress", id: 1 },
               { name: "NetPractice", slug: "netpractice", status: "in_progress", id: 2 }],
    items: [
      { key: "eval:1", kind: "eval", role: "corrected", title: "cub3D", with: "jdoe", begin: Model.addDays(today, 1) + 14 * H,
        end: Model.addDays(today, 1) + 14.5 * H, location: "", detail: "", url: "https://profile.intra.42.fr/" },
      { key: "eval:2", kind: "eval", role: "corrector", title: "ft_printf", with: "alex", begin: Model.addDays(today, 1) + 17 * H,
        end: Model.addDays(today, 1) + 17.5 * H, location: "", detail: "", url: "https://profile.intra.42.fr/" },
      { key: "event:3", kind: "event", title: "Talk: Rust for the curious", begin: Model.addDays(today, 3) + 18 * H,
        end: Model.addDays(today, 3) + 20 * H, location: "Auditorium", detail: "", url: "https://profile.intra.42.fr/" },
      { key: "event:4", kind: "exam", title: "Exam Rank 03", begin: Model.addDays(today, 5) + 10 * H,
        end: Model.addDays(today, 5) + 13 * H, location: "Cluster 2", detail: "", url: "https://profile.intra.42.fr/" },
      { key: "event:5", kind: "event", title: "Peer-learning: NetPractice", begin: Model.addDays(today, 8) + 15 * H,
        end: Model.addDays(today, 8) + 17 * H, location: "Cluster 1", detail: "", url: "https://profile.intra.42.fr/" }
    ]
  }
}

function projects() {
  var names = ["cub3d", "ft_printf", "get_next_line", "libft", "minishell", "netpractice", "philosophers", "pipex", "push_swap", "so_long"]
  var out = []
  for (var i = 0; i < names.length; i++)
    out.push({ name: names[i], path: "/home/student/42/" + names[i], make: names[i] !== "netpractice", key: names[i] })
  return out
}

function subjects(now) {
  return { cub3d: { key: "cub3d", project: "cub3d", version: "8.2", importedAt: now - 3 * 86400000, slug: "cub3d",
                    allowed: ["open", "close", "read", "write", "printf", "malloc", "free", "perror", "strerror", "exit",
                              "gettimeofday", "sqrt", "cos", "sin", "mlx_*"], outdated: false, pdf: "", text: "" } }
}

function checkReport(now) {
  return {
    dir: "/home/student/42/cub3d", project: "cub3d", binary: "cub3D", at: now - 2 * MIN, subject: "8.2", copy: true,
    results: [
      { key: "makefile", status: "ok", summary: "", detail: "" },
      { key: "norminette", status: "ok", summary: "", detail: "" },
      { key: "build", status: "ok", summary: "", detail: "" },
      { key: "relink", status: "ok", summary: "", detail: "" },
      { key: "functions", status: "ok", summary: "source:subject@8.2", detail: "" },
      { key: "valgrind", status: "fail", summary: "leaks:48;errors:0",
        detail: "==4242== 48 bytes in 1 blocks are definitely lost\n==4242==    at 0x4846828: malloc\n==4242==    by 0x10A3F1: parse_textures (parse_textures.c:57)" }
    ]
  }
}

function exam(now, bank) {
  var ex = null
  for (var i = 0; bank && i < bank.exercises.length; i++) if (bank.exercises[i].name === "last_word") ex = bank.exercises[i]
  return {
    active: true, finished: false, bank: "rank02", title: "Rank 02 · practice", levels: 4, level: 2,
    startedAt: now - 55 * MIN, endsAt: now + 125 * MIN - 18000,
    exercise: ex ? { name: ex.name, file: ex.file, type: ex.type, allowed: ex.allowed, subject: ex.subject, level: ex.level } : null,
    rendu: "/home/student/42-exam/rendu/last_word", subjectFile: "",
    history: [{ name: "rot_13", level: 1, ok: true, at: now - 30 * MIN }, { name: "last_word", level: 2, ok: false, at: now - 2 * MIN }],
    last: { ok: false, step: "test", test: { args: ["one two three   "], expected: "three\n", got: "\n", error: "" } }
  }
}
