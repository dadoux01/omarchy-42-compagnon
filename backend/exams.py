"""Exam simulator: a timed session of exercises by level, graded locally.

Like the real exam: one exercise at a time, its subject in a folder, the
student writes the file in `rendu/<name>/`, then asks for grading. A pass
moves to the next level; a fail keeps the same exercise. Grading compiles
with -Wall -Wextra -Werror, checks the allowed functions on the student's
object file, then compares the output of each test with the reference.

Unlike the real exam, a failed grading shows the first failing test (a
"trace"): this is practice, the point is to learn.

The exercise banks (exams/*.json) are original exercises in the style of
the exam, with outputs computed by a reference implementation.
"""

import json
import os
import random
import shutil
import subprocess
import tempfile
import time

BANKS = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "exams")
RUNTIME = ("__libc_start_main", "__cxa_finalize", "__gmon_start__", "__stack_chk_fail", "_ITM_")


class ExamError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(code)
        self.code = code
        self.detail = str(detail)[:2000]


def banks():
    out = []
    if not os.path.isdir(BANKS):
        return out
    for name in sorted(os.listdir(BANKS)):
        if name.endswith(".json"):
            with open(os.path.join(BANKS, name), encoding="utf-8") as fh:
                b = json.load(fh)
            out.append(b)
    return out


def bank(bank_id):
    for b in banks():
        if b.get("id") == bank_id:
            return b
    raise ExamError("unknown_bank", bank_id)


def exercise(b, name):
    for ex in b["exercises"]:
        if ex["name"] == name:
            return ex
    raise ExamError("unknown_exercise", name)


def pick(b, level, exclude=()):
    choices = [ex for ex in b["exercises"] if ex["level"] == level and ex["name"] not in exclude]
    if not choices:
        choices = [ex for ex in b["exercises"] if ex["level"] == level]
    return random.choice(choices)


def localized(b, ex, lang):
    """(title, subject) in French, or in English for any other language."""
    en = not str(lang or "fr").startswith("fr")
    title = b.get("title_en") if en and b.get("title_en") else b["title"]
    subject = ex.get("subject_en") if en and ex and ex.get("subject_en") else (ex or {}).get("subject", "")
    return title, subject


class Exam:
    """The session, saved in <state>/exam.json; files in <home>/rendu and
    <home>/subjects."""

    def __init__(self, state_dir, home, lang="fr"):
        self.path = os.path.join(state_dir, "exam.json")
        self.home = home
        self.lang = lang

    def load(self):
        try:
            with open(self.path, encoding="utf-8") as fh:
                data = json.load(fh)
            return data if isinstance(data, dict) else None
        except (OSError, ValueError):
            return None

    def save(self, data):
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        tmp = self.path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(data, fh, ensure_ascii=False, indent=1)
        os.replace(tmp, self.path)

    def public(self, data):
        """What the panel shows: never the tests."""
        if not data:
            return {"active": False, "banks": [{"id": b["id"], "title": localized(b, None, self.lang)[0],
                                                 "duration": b["duration"], "levels": b["levels"]} for b in banks()]}
        b = bank(data["bank"])
        ex = exercise(b, data["exercise"]) if data.get("exercise") else None
        title, subject = localized(b, ex, self.lang)
        return {
            "active": not data.get("finished"),
            "finished": bool(data.get("finished")),
            "bank": data["bank"], "title": title, "levels": b["levels"],
            "level": data["level"], "startedAt": data["startedAt"], "endsAt": data["endsAt"],
            "exercise": ex and {"name": ex["name"], "file": ex["file"], "type": ex["type"], "allowed": ex["allowed"],
                                "subject": subject, "level": ex["level"]},
            "rendu": os.path.join(self.home, "rendu", ex["name"]) if ex else "",
            "subjectFile": os.path.join(self.home, "subjects", ex["name"], "subject.txt") if ex else "",
            "history": data.get("history", []),
            "last": data.get("last"),
        }

    def write_subject(self, ex):
        folder = os.path.join(self.home, "subjects", ex["name"])
        os.makedirs(folder, exist_ok=True)
        os.makedirs(os.path.join(self.home, "rendu", ex["name"]), exist_ok=True)
        _, subject = localized({"title": ""}, ex, self.lang)
        if str(self.lang or "fr").startswith("fr"):
            head = "Exercice : %s (niveau %d)\nFichier à rendre : rendu/%s/%s\nFonctions autorisées : %s\n\n"
            none = "aucune"
        else:
            head = "Exercise: %s (level %d)\nFile to turn in: rendu/%s/%s\nAllowed functions: %s\n\n"
            none = "none"
        with open(os.path.join(folder, "subject.txt"), "w", encoding="utf-8") as fh:
            fh.write(head % (ex["name"], ex["level"], ex["name"], ex["file"], ", ".join(ex["allowed"]) or none) + subject + "\n")

    def start(self, bank_id, now_ms):
        b = bank(bank_id)
        ex = pick(b, 1)
        data = {"bank": bank_id, "level": 1, "exercise": ex["name"], "startedAt": now_ms,
                "endsAt": now_ms + int(b["duration"]) * 60000, "history": [], "last": None, "finished": False}
        self.write_subject(ex)
        self.save(data)
        return self.public(data)

    def stop(self):
        data = self.load()
        if data:
            data["finished"] = True
            self.save(data)
        return self.public(data)

    def reset(self):
        try:
            os.unlink(self.path)
        except OSError:
            pass
        return self.public(None)

    def grade(self, now_ms):
        data = self.load()
        if not data or data.get("finished"):
            raise ExamError("no_exam")
        if now_ms > data["endsAt"]:
            data["finished"] = True
            self.save(data)
            raise ExamError("time_over")
        b = bank(data["bank"])
        ex = exercise(b, data["exercise"])
        src = os.path.join(self.home, "rendu", ex["name"], ex["file"])
        result = grade_exercise(ex, src)
        entry = {"name": ex["name"], "level": ex["level"], "ok": result["ok"], "at": now_ms}
        data["history"].append(entry)
        data["last"] = result
        if result["ok"]:
            if data["level"] >= b["levels"]:
                data["finished"] = True
                data["exercise"] = None
            else:
                data["level"] += 1
                done = [h["name"] for h in data["history"] if h["ok"]]
                nxt = pick(b, data["level"], done)
                data["exercise"] = nxt["name"]
                self.write_subject(nxt)
        self.save(data)
        return self.public(data)


def run(argv, cwd, timeout=10, stdin=None):
    try:
        res = subprocess.run(argv, cwd=cwd, capture_output=True, timeout=timeout, check=False,
                             stdin=subprocess.DEVNULL if stdin is None else stdin)
        return res.returncode, res.stdout.decode("utf-8", "replace"), res.stderr.decode("utf-8", "replace")
    except subprocess.TimeoutExpired:
        return None, "", "timeout"


def undefined(obj):
    code, out, _ = run(["nm", "-u", obj], os.path.dirname(obj))
    if code != 0:
        return []
    syms = []
    for line in out.splitlines():
        parts = line.split()
        if parts:
            sym = parts[-1].split("@")[0]
            if sym and not sym.startswith(RUNTIME):
                syms.append(sym)
    return sorted(set(syms))


def grade_exercise(ex, src):
    """{ok, step, detail, test} — step is missing, compile, forbidden or test."""
    if not os.path.isfile(src):
        return {"ok": False, "step": "missing", "detail": src}
    cc = shutil.which("cc") or shutil.which("gcc")
    if not cc:
        raise ExamError("no_compiler")
    work = tempfile.mkdtemp(prefix="42-exam-")
    try:
        shutil.copyfile(src, os.path.join(work, ex["file"]))
        obj = os.path.join(work, "student.o")
        code, out, err = run([cc, "-Wall", "-Wextra", "-Werror", "-c", ex["file"], "-o", obj], work, 30)
        if code != 0:
            return {"ok": False, "step": "compile", "detail": (out + err)[-2000:]}
        allowed = set(ex["allowed"])
        if ex["type"] == "program":
            allowed |= set()  # a program may only call what the subject allows
        bad = [s for s in undefined(obj) if s not in allowed]
        # The compiler turns some calls into others (printf -> puts/putchar).
        bad = [s for s in bad if not (s in ("putchar", "puts") and "printf" in allowed)]
        if bad:
            return {"ok": False, "step": "forbidden", "detail": ", ".join(bad)}
        binary = os.path.join(work, "a.out")
        objs = [obj]
        if ex["type"] == "function":
            with open(os.path.join(work, "main.c"), "w", encoding="utf-8") as fh:
                fh.write(ex["harness"])
            code, out, err = run([cc, "-Wall", "-Wextra", "-Werror", "-c", "main.c", "-o", "main.o"], work, 30)
            if code != 0:
                return {"ok": False, "step": "compile", "detail": (out + err)[-2000:]}
            objs.append(os.path.join(work, "main.o"))
        code, out, err = run([cc] + objs + ["-o", binary], work, 30)
        if code != 0:
            return {"ok": False, "step": "compile", "detail": (out + err)[-2000:]}
        for test in ex["tests"]:
            code, out, err = run([binary] + test["args"], work, 5)
            if code is None:
                return {"ok": False, "step": "test", "test": {"args": test["args"], "expected": test["stdout"], "got": "", "error": "timeout"}}
            if code < 0:
                return {"ok": False, "step": "test", "test": {"args": test["args"], "expected": test["stdout"], "got": out[:2000],
                                                             "error": "signal %d" % -code}}
            if out != test["stdout"]:
                return {"ok": False, "step": "test", "test": {"args": test["args"], "expected": test["stdout"], "got": out[:2000], "error": ""}}
        return {"ok": True, "step": "done", "detail": ""}
    finally:
        shutil.rmtree(work, ignore_errors=True)
