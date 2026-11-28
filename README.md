# 42 Compagnon

A study companion for [42](https://42.fr) students on [Omarchy](https://omarchy.org): it sits in your bar, keeps you focused, prepares you for evaluations and exams, and looks after you when the cursus gets hard.

*[Version française](README.fr.md)*

> **Beta.** Used daily by its author, not yet by many others. Bugs and ideas are welcome in the [issues](https://github.com/dadoux01/omarchy-42-compagnon/issues).

<p>
  <img src="assets/screenshots/focus.png" width="260" alt="Focus">
  <img src="assets/screenshots/study.png" width="260" alt="Study">
  <img src="assets/screenshots/agenda.png" width="260" alt="Agenda">
</p>
<p>
  <img src="assets/screenshots/exam.png" width="260" alt="Exam mode">
  <img src="assets/screenshots/settings.png" width="260" alt="Settings">
  <img src="assets/screenshots/welcome.png" width="260" alt="Welcome">
</p>

*Screenshots use the built-in demo data (`omarchy-shell 42-compagnon demo on`).*

## What it does

**In the bar**: `42 cub3d · 13d`. Your project and the days left before your deadline. Click to open the panel, right-click to start a focus session, middle-click to pause.

**Focus**
- Pomodoro sessions with a progress ring, what you're working on, short and long breaks.
- Your day and week at a glance. No streaks to break: time stopped early still counts.
- An optional daily mood check-in. If several days in a row are hard, the panel shows where to find help (free helplines, campus staff). Everything stays on your machine.

**Study**
- **Pre-evaluation** of a project folder, in a copy (your repository stays clean): Makefile rules and flags, norminette, build without warnings, no relink, allowed functions (`nm`), and optional leak testing with valgrind.
- **Subjects**: import the current PDF from the intra; its allowed-function list is used by the checks and by the agents. You're warned when the subject changes on the intra.
- **Flashcards**: 193 cards in 33 decks, one per common-core project plus fundamentals (C, Unix, threads, algorithms, Git, shell, compiling, debugging, binary, networking, web security), with spaced repetition. French and English.
- **Exam mode**: timed exercises by level, graded locally with `-Wall -Wextra -Werror` and the allowed functions, like the exam.
- **AI tutor**: opens your agentic CLI (Claude Code, Codex, OpenCode or Gemini CLI) in the project, primed with a mentor agent: tutor, bug hunter, compliance check, tester, subject explainer or mock evaluator. They guide with questions and hints; they don't do the project for you.

**Agenda** (needs your intra account, read only)
- Your evaluations and the events you signed up for, in a month calendar.
- Add any of them to Google Calendar, or export `.ics` files (Apple Calendar, Outlook…).

**Notifications** (Omarchy's own)
- Reminders before evaluations and events, new items on the intra, exam registration (your campus's day and time), deadline alerts at 14, 7, 3 and 1 day(s), and a short daily recap (at 10:00, or when your computer starts if later).

## Install

```sh
omarchy plugin add https://github.com/dadoux01/omarchy-42-compagnon --enable
```

Then click **42** in the bar: a short welcome sets your deadline, your campus's exam registration time and what you want to be notified about. Everything can be changed later with the gear.

**Needs**: Python 3 (shipped with Omarchy). Optional: `norminette` (`pipx install norminette`), `valgrind` and `poppler` for subjects (`sudo pacman -S valgrind poppler`), an agentic CLI for the AI tutor.

**Valgrind on Arch** needs the glibc debug symbols of the exact same version as `glibc` (`pacman -Q glibc glibc-debug`). If they differ, valgrind stops with "Cannot continue" and the panel says so instead of reporting a false success.

## Connecting your intra account

The plugin ships no credentials: you create your own application on the intra.

1. In the **Agenda** tab, open the intra page and register a new application.
2. Redirect URI: `http://localhost:4242/callback`. Scope: `public` only.
3. Paste the application's UID and SECRET in the panel, then approve in your browser.

The secret and tokens go to your system keyring (`secret-tool`), or to a file only you can read. The plugin only reads from the intra.

**Note**: the intra API doesn't expose the Milestone deadline of the current curriculum, nor exam registrations. Enter your deadline once (welcome or settings); exam reminders follow the day and time you set for your campus.

## Commands

```sh
omarchy-shell 42-compagnon toggle               # open or close the panel
omarchy-shell 42-compagnon start | pause | stop # focus timer
omarchy-shell 42-compagnon study | agenda | exam | settings
omarchy-shell 42-compagnon selectProject "$PWD" # point the pre-evaluation at this folder
omarchy-shell 42-compagnon check                # run the pre-evaluation
omarchy-shell 42-compagnon importSubject ~/Downloads/en.subject.pdf
omarchy-shell 42-compagnon demo on | off        # sample data in English, nothing saved
```

## Your data

Everything lives in `~/.local/state/42-compagnon/` on your machine:

| File | What |
|---|---|
| `data.json` | focus sessions, moods, settings, flashcard progress |
| `intra.json` | the last intra sync |
| `progression.json` | fragile / learning / mastered notions, read by the agents |
| `journal.md` | what the agents learned about your progress |
| `sujets/` | imported subjects (PDF and text), never published |
| `workspace/` | builds for the checks, the agents' tests and examples |
| `exam.json` | the exam in progress; your files are in `~/42-exam/` |

## Development

```
Service.qml            data, settings, IPC; puts the modules together
service/               FocusTimer, Backend, Notifier, Study
BarWidget.qml          the bar pill
Panel.qml, pages/      the panel and its tabs
Model.js               pure logic (tested with node)
backend/               Python helper: intra API, checks, subjects, exams
mentor/                the AI mentor agents and domain sheets
decks/, exams/         flashcards and exam exercises
```

```sh
node --test tests/                                   # Model.js
python3 -I -B -m unittest discover -s backend/tests  # backend
omarchy plugin validate .
```

The exam exercises are checked against reference solutions in `backend/tests/solutions/`.

Screenshots: `tools/screenshots.sh` switches to the demo, opens each tab, crops to the panel and saves the images in `assets/screenshots/`. Your own data comes back at the end.

## License

MIT. Not affiliated with 42. Subjects belong to 42 and are never shipped with the plugin: each student imports their own copy.
