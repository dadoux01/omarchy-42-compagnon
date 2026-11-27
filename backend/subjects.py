"""Project subjects (the PDFs from the intra), kept on the student's machine.

The subject is the authority. 42 updates subjects, and the plugin never
ships or publishes them: each student downloads the current PDF from the
intra and imports it here. From it we read the version and the list of
allowed external functions, used by the pre-evaluation and by the agents.

Layout of a 42 subject's summary table, as `pdftotext -layout` prints it:

  Program name           libftprintf.a
  External functs.       malloc, free, write,
                         va_start, va_arg, va_copy, va_end
  Libft authorized       Yes

Labels vary ("External functs.", "External Function", French "Fonctions
externes autorisées", sometimes hyphenated over two lines), so the parser
works on the table's columns rather than on exact labels.
"""

import os
import re
import shutil
import subprocess
import time

MAX_PDF = 30 * 1024 * 1024
LABEL = re.compile(r"(extern|fonctions\s+ex)", re.I)
STOP = {"none", "aucune", "detailed", "below", "yes", "no", "oui", "non", "and", "et", "or", "ou", "the", "all",
        "functions", "function", "fonctions", "of", "de", "la", "du", "des", "library", "man", "see"}
MATH = ["sin", "cos", "tan", "asin", "acos", "atan", "atan2", "sqrt", "pow", "floor", "ceil", "round", "fabs",
        "fmod", "exp", "log", "fmin", "fmax", "sinf", "cosf", "sqrtf", "floorf", "ceilf", "roundf", "fabsf",
        "powf", "tanf", "atan2f", "hypot", "hypotf", "lround", "trunc"]
MLX = ["mlx_*", "X*", "XShm*", "shm*"]


class SubjectError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(code)
        self.code = code
        self.detail = str(detail)[:300]


def pdf_text(path):
    tool = shutil.which("pdftotext")
    if not tool:
        raise SubjectError("no_pdftotext", "sudo pacman -S poppler")
    try:
        res = subprocess.run([tool, "-layout", path, "-"], capture_output=True, text=True, timeout=60,
                             check=False, errors="replace")
    except (OSError, subprocess.SubprocessError) as exc:
        raise SubjectError("pdf_failed", exc)
    if res.returncode != 0 or not res.stdout.strip():
        raise SubjectError("pdf_failed", res.stderr[:200])
    return res.stdout


def version(text):
    m = re.search(r"Version\s*:\s*([0-9][0-9.]*)", text)
    return m.group(1).rstrip(".") if m else ""


def _value_column(line, start):
    """Index where the value starts: after the label and a run of 2+ spaces.
    A hyphenated label fragment ("Fonctions      ex-     read") is skipped."""
    for m in re.compile(r"(?<=\S)(\s{2,})(\S+)").finditer(line, start):
        if not m.group(2).endswith("-"):
            return m.start(2)
    return -1


def allowed_functions(text):
    """Names (and patterns, for the math library or the MiniLibX) from every
    'external functions' row of the subject. None when there is no such row."""
    lines = text.splitlines()
    values = []
    found = False
    i = 0
    while i < len(lines):
        line = lines[i]
        m = LABEL.search(line)
        if not m or len(line) - len(line.lstrip()) > 12:
            i += 1
            continue
        col = _value_column(line, m.start())
        if col < 0:
            i += 1
            continue
        found = True
        chunk = [line[col:]]
        j = i + 1
        while j < len(lines):
            nxt = lines[j]
            if not nxt.strip():
                break
            label_part = nxt[:col].strip()
            value_part = nxt[col:].strip() if len(nxt) > col else ""
            if label_part and value_part:
                break                     # the next row of the table
            if value_part:
                chunk.append(value_part)  # the value goes on
            j += 1                        # or the label wraps ("ternes autorisées")
        values.append(" ".join(chunk))
        i = j
    if not found:
        return None
    out = []
    for value in values:
        low = value.lower()
        if "math" in low:
            out += MATH
        if "minilibx" in low or "mlx" in low:
            out += MLX
        for seg in re.split(r"[,•;\n]|\s+-\s+", value):
            seg = seg.strip().rstrip(".").replace("()", "").strip()
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", seg) and seg.lower() not in STOP:
                out.append(seg)
    seen, unique = set(), []
    for name in out:
        if name not in seen:
            seen.add(name)
            unique.append(name)
    return unique


def _norm(name):
    return re.sub(r"[^a-z0-9]", "", name.lower())


def mentions(text, project):
    """True when the subject's first page names the project."""
    head = _norm(" ".join(text.splitlines()[:60]))
    want = _norm(project)
    return bool(want) and want in head


def check_pdf(path):
    path = os.path.realpath(os.path.expanduser(path))
    if not os.path.isfile(path):
        raise SubjectError("not_found", path)
    if os.path.getsize(path) > MAX_PDF:
        raise SubjectError("too_large")
    with open(path, "rb") as fh:
        if fh.read(5) != b"%PDF-":
            raise SubjectError("not_pdf")
    return path


def import_subject(folder, key, pdf, project="", force=False):
    """Copies the PDF into `folder` as <key>.pdf and its text as <key>.txt.
    Returns what was learned from it. Refuses a PDF whose first page does
    not name the project, unless `force`."""
    src = check_pdf(pdf)
    text = pdf_text(src)
    if project and not force and not mentions(text, project) and not mentions(text, key):
        raise SubjectError("wrong_project", project)
    os.makedirs(folder, mode=0o700, exist_ok=True)
    dst = os.path.join(folder, key + ".pdf")
    if os.path.realpath(src) != os.path.realpath(dst):
        shutil.copyfile(src, dst)
    with open(os.path.join(folder, key + ".txt"), "w", encoding="utf-8") as fh:
        fh.write(text)
    return {
        "key": key,
        "pdf": dst,
        "text": os.path.join(folder, key + ".txt"),
        "version": version(text),
        "allowed": allowed_functions(text),
        "importedAt": int(time.time() * 1000),
    }


def recent_pdfs(directory, project, days=14, limit=20):
    """PDFs in `directory` changed in the last `days`, the ones naming
    `project` first."""
    directory = os.path.realpath(os.path.expanduser(directory))
    if not os.path.isdir(directory):
        return []
    cutoff = time.time() - days * 86400
    found = []
    for name in os.listdir(directory):
        p = os.path.join(directory, name)
        if not name.lower().endswith(".pdf") or not os.path.isfile(p):
            continue
        st = os.stat(p)
        if st.st_mtime < cutoff or st.st_size > MAX_PDF:
            continue
        found.append((st.st_mtime, p))
    found.sort(reverse=True)
    out = []
    for mtime, p in found[:limit]:
        try:
            text = pdf_text(p)
        except SubjectError:
            continue
        out.append({"path": p, "name": os.path.basename(p), "mtime": int(mtime * 1000),
                    "version": version(text), "match": mentions(text, project)})
    out.sort(key=lambda x: (not x["match"], -x["mtime"]))
    return out
