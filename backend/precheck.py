"""Pre-evaluation checks for a 42 C project, run on the student's own folder.

Everything here is read only, except `make`, which builds the project the way
an evaluator would (twice, to catch a relink). Commands run with an argv list,
never through a shell, with timeouts.

The allowed-function lists below are a starting point copied from common
subjects: the subject PDF is the authority. A project can override its list
with a `.allowed_functions` file at its root (one name per line, `*` as a
trailing wildcard, `#` comments).
"""

import fnmatch
import os
import re
import shutil
import subprocess
import time

MAKE_TIMEOUT = 240
TOOL_TIMEOUT = 60
MAX_OUT = 64 * 1024

MATH = ["sin", "cos", "tan", "asin", "acos", "atan", "atan2", "sqrt", "pow", "floor", "ceil",
        "round", "fabs", "fmod", "exp", "log", "fmin", "fmax", "sinf", "cosf", "sqrtf", "floorf",
        "ceilf", "roundf", "fabsf", "powf", "tanf", "atan2f", "hypot", "hypotf", "lround", "trunc"]
# MiniLibX is linked statically and pulls in X11 and XShm.
MLX = ["mlx_*", "X*", "XShm*", "shm*", "gettimeofday", "bzero", "strlen", "memcpy", "memset",
       "strncmp", "getenv", "strerror", "fprintf", "puts", "putchar", "fwrite", "stderr", "stdout",
       "calloc", "realloc", "abort", "__fprintf_chk"]

ALLOWED = {
    "libft": ["write", "malloc", "free"],
    "ft_printf": ["malloc", "free", "write"],
    "get_next_line": ["read", "malloc", "free"],
    "push_swap": ["read", "write", "malloc", "free", "exit"],
    "pipex": ["open", "close", "read", "write", "malloc", "free", "perror", "strerror", "access",
              "dup", "dup2", "execve", "exit", "fork", "pipe", "unlink", "wait", "waitpid"],
    "so_long": ["open", "close", "read", "write", "malloc", "free", "perror", "strerror", "exit"] + MATH + MLX,
    "fdf": ["open", "close", "read", "write", "malloc", "free", "perror", "strerror", "exit"] + MATH + MLX,
    "fract-ol": ["open", "close", "read", "write", "malloc", "free", "perror", "strerror", "exit"] + MATH + MLX,
    "cub3d": ["open", "close", "read", "write", "printf", "malloc", "free", "perror", "strerror",
              "exit", "gettimeofday"] + MATH + MLX,
    "philosophers": ["memset", "printf", "malloc", "free", "write", "usleep", "gettimeofday",
                     "pthread_create", "pthread_detach", "pthread_join", "pthread_mutex_init",
                     "pthread_mutex_destroy", "pthread_mutex_lock", "pthread_mutex_unlock"],
    "minishell": ["readline", "rl_clear_history", "rl_on_new_line", "rl_replace_line", "rl_redisplay",
                  "add_history", "printf", "malloc", "free", "write", "access", "open", "read", "close",
                  "fork", "wait", "waitpid", "wait3", "wait4", "signal", "sigaction", "sigemptyset",
                  "sigaddset", "kill", "exit", "getcwd", "chdir", "stat", "lstat", "fstat", "unlink",
                  "execve", "dup", "dup2", "pipe", "opendir", "readdir", "closedir", "strerror",
                  "perror", "isatty", "ttyname", "ttyslot", "ioctl", "getenv", "tcsetattr", "tcgetattr",
                  "tgetent", "tgetflag", "tgetnum", "tgetstr", "tgoto", "tputs", "rl_*"],
}

ALIASES = {"philo": "philosophers", "cub3d": "cub3d", "cube3d": "cub3d", "gnl": "get_next_line",
           "printf": "ft_printf", "fractol": "fract-ol", "solong": "so_long"}

# Put there by the compiler, the C runtime or a sanitizer, never by the student.
RUNTIME = ["__libc_start_main", "__cxa_finalize", "__gmon_start__", "_ITM_*", "__stack_chk_fail",
           "__errno_location", "__*_chk", "__asan_*", "__ubsan_*", "__lsan_*", "__tsan_*",
           "__sanitizer_*", "_Unwind_*", "__assert_fail", "__ctype_b_loc", "__ctype_*_loc",
           "_IO_*", "__isoc99_*", "__xstat*", "__fxstat*", "__lxstat*", "__memcpy_chk", "_dl_*",
           "__libc_*", "dlopen", "dlsym", "dlclose", "dlerror"]


# The compiler rewrites some calls: printf("x\n") becomes puts, printf("x")
# becomes putchar, and a struct copy or zeroing may call memcpy / memset with
# no such call in the source. A symbol here is fine when the function it
# stands for is allowed; with None it can come from the compiler alone, so it
# is reported as "to check" rather than forbidden.
COMPILER_SUBS = {"putchar": "printf", "puts": "printf", "fwrite": "fprintf", "fputs": "fprintf",
                 "fputc": "fprintf", "memcpy": None, "memset": None, "memmove": None}


def project_key(name):
    n = re.sub(r"[^a-z0-9_-]", "", name.lower())
    n = ALIASES.get(n.replace("-", "").replace("_", ""), n)
    for key in ALLOWED:
        if n == key or n.startswith(key) or key.replace("_", "") == n.replace("_", "").replace("-", ""):
            return key
    return None


ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


def run(argv, cwd, timeout):
    try:
        res = subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=timeout,
                             stdin=subprocess.DEVNULL, check=False, errors="replace")
        out = ANSI.sub("", (res.stdout or "") + (res.stderr or ""))   # norminette colours its output
        return res.returncode, out[-MAX_OUT:]
    except subprocess.TimeoutExpired:
        return None, "timeout"
    except OSError as exc:
        return None, str(exc)


def result(key, status, summary="", detail=""):
    return {"key": key, "status": status, "summary": summary[:300], "detail": detail[-4000:]}


def read_makefile(d):
    for name in ("Makefile", "makefile", "GNUmakefile"):
        p = os.path.join(d, name)
        if os.path.isfile(p):
            with open(p, encoding="utf-8", errors="replace") as fh:
                return name, fh.read(256 * 1024)
    return None, ""


def make_name(text):
    m = re.search(r"^\s*NAME\s*[:+?]?=\s*(\S+)", text, re.M)
    return m.group(1) if m else ""


def check_makefile(d):
    name, text = read_makefile(d)
    if not name:
        return result("makefile", "fail", "no_makefile"), "", ""
    missing = []
    for rule in ("all", "clean", "fclean", "re"):
        if not re.search(r"^\s*%s\s*:" % re.escape(rule), text, re.M) and \
           not re.search(r"^[^\n#]*\b%s\b[^\n=]*:" % re.escape(rule), text, re.M):
            missing.append(rule)
    if not re.search(r"^\s*\$\(NAME\)\s*:", text, re.M) and not re.search(r"^\s*\$\{NAME\}\s*:", text, re.M):
        missing.append("$(NAME)")
    flags = [f for f in ("-Wall", "-Wextra", "-Werror") if f not in text]
    status = "ok" if not missing and not flags else "fail"
    summary = []
    if missing:
        summary.append("missing_rules:" + ",".join(missing))
    if flags:
        summary.append("missing_flags:" + ",".join(flags))
    return result("makefile", status, ";".join(summary)), make_name(text), text


def norm_targets(d):
    """Everything the student wrote: skip vendored libraries like the MLX."""
    skip = re.compile(r"(mlx|minilibx|\.git|build|obj)", re.I)
    out = []
    for entry in sorted(os.listdir(d)):
        p = os.path.join(d, entry)
        if entry.startswith(".") or skip.search(entry):
            continue
        if os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [x for x in dirs if not skip.search(x) and not x.startswith(".")]
                if any(f.endswith((".c", ".h")) for f in files):
                    out.append(os.path.relpath(root, d))
                    dirs[:] = []
        elif entry.endswith((".c", ".h")):
            out.append(entry)
    return out


def check_norm(d):
    tool = shutil.which("norminette")
    if not tool:
        return result("norminette", "missing", "pipx install norminette")
    targets = norm_targets(d)
    if not targets:
        return result("norminette", "skip", "no_sources")
    code, out = run([tool] + targets, d, TOOL_TIMEOUT)
    if code is None:
        return result("norminette", "fail", "error", out)
    bad = [l for l in out.splitlines() if l.rstrip().endswith(": Error!")]
    errors = [l for l in out.splitlines() if l.strip().startswith("Error:")]
    if not bad:
        return result("norminette", "ok", "")
    return result("norminette", "fail", "files:%d;errors:%d" % (len(bad), len(errors)),
                  "\n".join(l for l in out.splitlines() if "Error" in l)[:4000])


def check_build(d, name):
    if not shutil.which("make"):
        return result("build", "missing", "make"), result("relink", "skip")
    code, out = run(["make"], d, MAKE_TIMEOUT)
    if code != 0:
        return result("build", "fail", "make_failed", out), result("relink", "skip")
    warnings = [l for l in out.splitlines() if "warning:" in l]
    build = result("build", "fail" if warnings else "ok", "warnings:%d" % len(warnings) if warnings else "",
                   "\n".join(warnings))
    binary = os.path.join(d, name) if name else ""
    before = os.stat(binary).st_mtime_ns if binary and os.path.isfile(binary) else None
    time.sleep(1.1)
    code2, out2 = run(["make"], d, MAKE_TIMEOUT)
    after = os.stat(binary).st_mtime_ns if binary and os.path.isfile(binary) else None
    compiled = [l for l in out2.splitlines() if re.search(r"\b(cc|gcc|clang|ar)\b\s", l)]
    if code2 != 0:
        relink = result("relink", "fail", "second_make_failed", out2)
    elif (before is not None and after != before) or compiled:
        relink = result("relink", "fail", "relink", out2)
    else:
        relink = result("relink", "ok")
    return build, relink


def allowed_for(d, key, subject_allowed=None, subject_version=""):
    """The project's own .allowed_functions, then the imported subject, then
    the plugin's default list."""
    p = os.path.join(d, ".allowed_functions")
    if os.path.isfile(p):
        with open(p, encoding="utf-8", errors="replace") as fh:
            names = [l.split("#")[0].strip() for l in fh.read(64 * 1024).splitlines()]
        return [n for n in names if n], "file"
    if subject_allowed:
        # Linked statically with the MLX: its X11 calls are not the student's.
        extra = MLX if key in ("so_long", "fdf", "fract-ol", "cub3d") else []
        return list(subject_allowed) + extra, "subject@" + (subject_version or "?")
    if key:
        return ALLOWED[key], "default"
    return None, ""


def undefined_symbols(binary):
    tool = shutil.which("nm")
    if not tool:
        return None
    code, out = run([tool, "-u", binary], os.path.dirname(binary), TOOL_TIMEOUT)
    if code != 0:
        return None
    syms = set()
    for line in out.splitlines():
        parts = line.split()
        if not parts:
            continue
        sym = parts[-1].split("@")[0]
        if sym:
            syms.add(sym)
    return sorted(syms)


def matches(sym, patterns):
    return any(fnmatch.fnmatchcase(sym, p) for p in patterns)


def check_functions(d, name, key, subject_allowed=None, subject_version=""):
    binary = os.path.join(d, name) if name else ""
    if not binary or not os.path.isfile(binary):
        return result("functions", "skip", "no_binary")
    if binary.endswith(".a"):
        return result("functions", "skip", "library")
    syms = undefined_symbols(binary)
    if syms is None:
        return result("functions", "skip", "nm_failed")
    allowed, source = allowed_for(d, key, subject_allowed, subject_version)
    used = [s for s in syms if not matches(s, RUNTIME)]
    if allowed is None:
        return result("functions", "info", "no_list", " ".join(used))
    bad, maybe = [], []
    for sym in used:
        if matches(sym, allowed):
            continue
        if sym in COMPILER_SUBS:
            origin = COMPILER_SUBS[sym]
            if origin and matches(origin, allowed):
                continue
            if origin is None:
                maybe.append(sym)
                continue
            bad.append("%s(%s)" % (sym, origin))
            continue
        bad.append(sym)
    if bad:
        return result("functions", "fail", "forbidden:" + ",".join(bad[:20]) + ";source:" + source, " ".join(used))
    if maybe:
        return result("functions", "warn", "check:" + ",".join(maybe) + ";source:" + source, " ".join(used))
    return result("functions", "ok", "source:" + source, " ".join(used))


def copy_project(d, build_dir):
    """A fresh copy of the project to build in, so the check never leaves
    objects or binaries in the student's repository. Timestamps are kept,
    so make sees the same state as in the original."""
    if os.path.exists(build_dir):
        shutil.rmtree(build_dir)
    shutil.copytree(d, build_dir, symlinks=True, ignore=shutil.ignore_patterns(".git"))
    return build_dir


def valgrind_works():
    """True when valgrind can actually run a program on this machine."""
    tool = shutil.which("valgrind")
    if not tool:
        return False
    code, out = run([tool, "--error-exitcode=42", "true"], "/", 60)
    return code == 0 and "Cannot continue" not in out


def check_leaks(build_dir, name, args):
    """valgrind on the built program with the student's arguments."""
    tool = shutil.which("valgrind")
    if not tool:
        return result("valgrind", "missing", "sudo pacman -S valgrind")
    binary = os.path.join(build_dir, name) if name else ""
    if not binary or not os.path.isfile(binary) or binary.endswith(".a"):
        return result("valgrind", "skip", "no_binary")
    argv = [tool, "--leak-check=full", "--show-leak-kinds=definite,indirect", "--track-fds=yes",
            "--errors-for-leak-kinds=definite,indirect", "--error-exitcode=42", "./" + name] + args
    code, out = run(argv, build_dir, 40)
    if code is None:
        return result("valgrind", "warn", "timeout", out)
    # Arch: without debug symbols for ld.so, valgrind stops before running
    # anything. Saying "no leaks" then would be a lie.
    if "Cannot continue" in out or "ld.so" in out and "valgrind:" in out and "ERROR SUMMARY" not in out:
        return result("valgrind", "missing", "valgrind_broken", out[-1500:])
    lost = re.search(r"definitely lost: ([\d,]+) bytes", out)
    errors = re.search(r"ERROR SUMMARY: ([\d,]+) errors", out)
    lost_b = int(lost.group(1).replace(",", "")) if lost else 0
    n_err = int(errors.group(1).replace(",", "")) if errors else 0
    detail = "\n".join(l for l in out.splitlines() if l.startswith("==") and any(
        w in l for w in ("lost", "ERROR SUMMARY", "Invalid", "uninitialised", "FILE DESCRIPTORS", "at 0x", "by 0x")))
    if lost_b or n_err:
        return result("valgrind", "fail", "leaks:%d;errors:%d" % (lost_b, n_err), detail)
    return result("valgrind", "ok", "args:" + " ".join(args)[:80] if args else "", detail)


def check_project(d, name_hint="", subject_allowed=None, subject_version="", build_dir=None, run_args=None):
    d = os.path.realpath(os.path.expanduser(d))
    if not os.path.isdir(d):
        return {"dir": d, "results": [result("project", "fail", "not_a_dir")]}
    key = project_key(name_hint or os.path.basename(d))
    out = []
    mk, name, _ = check_makefile(d)
    out.append(mk)
    out.append(check_norm(d))
    where = d
    if build_dir and mk["summary"] != "no_makefile":
        try:
            where = copy_project(d, build_dir)
        except OSError as exc:
            out.append(result("build", "fail", "copy_failed", str(exc)))
            return {"dir": d, "results": out, "at": int(time.time() * 1000)}
    built = False
    if mk["summary"] == "no_makefile":
        out += [result("build", "skip"), result("relink", "skip"), result("functions", "skip")]
    else:
        build, relink = check_build(where, name)
        out += [build, relink]
        built = build["status"] != "fail" or "warnings" in build["summary"]
        out.append(check_functions(where, name, key, subject_allowed, subject_version) if built
                   else result("functions", "skip", "no_binary"))
    if run_args is None:
        out.append(result("valgrind", "ok" if shutil.which("valgrind") else "missing",
                          "not_run" if shutil.which("valgrind") else "sudo pacman -S valgrind"))
    elif built:
        out.append(check_leaks(where, name, run_args))
    else:
        out.append(result("valgrind", "skip", "no_binary"))
    return {"dir": d, "project": key or "", "binary": name, "results": out, "at": int(time.time() * 1000),
            "subject": subject_version or "", "copy": where != d}


def list_projects(root):
    root = os.path.realpath(os.path.expanduser(root))
    if not os.path.isdir(root):
        return []
    out = []
    for entry in sorted(os.listdir(root), key=str.lower):
        p = os.path.join(root, entry)
        if entry.startswith(".") or not os.path.isdir(p):
            continue
        has_make = any(os.path.isfile(os.path.join(p, m)) for m in ("Makefile", "makefile"))
        out.append({"name": entry, "path": p, "make": has_make, "key": project_key(entry) or ""})
    return out[:80]


CANDIDATE_ROOTS = ["~/42", "~/Documents/42", "~/Documents/42-Projets", "~/42-projects", "~/projects/42", "~/Projets/42"]


def guess_root():
    for c in CANDIDATE_ROOTS:
        p = os.path.expanduser(c)
        if os.path.isdir(p):
            return c
    return "~/42"
