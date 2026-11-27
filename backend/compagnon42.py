"""42 Compagnon backend: the 42 intra API, read only.

Spoken to by Service.qml as JSON lines over stdin/stdout:

  -> {"id": 1, "op": "connect", "params": {"clientId": "...", "clientSecret": "..."}}
  <- {"id": 1, "ok": true, "result": {...}}
  <- {"event": "state", "state": {...}}          pushed after every change

Each student registers their own OAuth application on the intra, with
REDIRECT_URI as its redirect URI; the plugin ships no credentials. The
client secret and tokens go to the system keyring through `secret-tool`
(on stdin, never on a command line), or to a 0600 file when there is no
keyring. Nothing is ever written to the intra: the only scope asked is
"public".
"""

import base64
import datetime as dt
import http.server
import json
import os
import queue
import secrets as _random
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

# -I keeps the script's folder off sys.path: add this plugin's own folder.
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import precheck  # noqa: E402
import subjects  # noqa: E402
import exams  # noqa: E402

API = "https://api.intra.42.fr"
AUTH_URL = API + "/oauth/authorize"
TOKEN_URL = API + "/oauth/token"
PORT = 4242
REDIRECT_URI = "http://localhost:%d/callback" % PORT
SCOPE = "public"
LOGIN_TIMEOUT = 300
SYNC_EVERY = 15 * 60
HORIZON_DAYS = 60
MAX_BODY = 8 * 1024 * 1024
# Cloudflare in front of the intra rejects urllib's default User-Agent
# (error 1010), so every request names the plugin.
USER_AGENT = "42-compagnon/0.2 (+omarchy plugin)"
KEYRING_ATTRS = ["service", "42-compagnon", "account", "intra"]
ACTIVE_STATUSES = ("in_progress", "waiting_for_correction", "searching_a_group", "creating_group")


class ApiError(Exception):
    def __init__(self, code, detail=""):
        super().__init__(code)
        self.code = code
        self.detail = str(detail)[:300]


# --------------------------------------------------------------------------
# storage


def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    path = os.path.join(base, "42-compagnon")
    os.makedirs(path, mode=0o700, exist_ok=True)
    return path


def read_json(path, default):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    except OSError:
        return default
    try:
        st = os.fstat(fd)
        if st.st_uid != os.getuid() or not stat.S_ISREG(st.st_mode) or st.st_size > 32 * 1024 * 1024:
            return default
        with os.fdopen(fd, "r", encoding="utf-8") as fh:
            fd = None
            return json.load(fh)
    except (ValueError, OSError):
        return default
    finally:
        if fd is not None:
            os.close(fd)


def write_json(path, data):
    directory = os.path.dirname(path)
    fd, tmp = tempfile.mkstemp(prefix=".tmp-", dir=directory)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh, ensure_ascii=False, indent=1)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


class Vault:
    """Credentials: keyring first, a 0600 file otherwise."""

    def __init__(self, directory):
        self.file = os.path.join(directory, "credentials.json")

    def _tool(self):
        return shutil.which("secret-tool")

    def load(self):
        tool = self._tool()
        if tool:
            try:
                res = subprocess.run([tool, "lookup"] + KEYRING_ATTRS, capture_output=True,
                                     text=True, timeout=15, check=False)
                if res.returncode == 0 and res.stdout.strip():
                    data = json.loads(res.stdout)
                    if isinstance(data, dict):
                        return data
            except (OSError, subprocess.SubprocessError, ValueError):
                pass
        data = read_json(self.file, None)
        return data if isinstance(data, dict) else None

    def save(self, data):
        blob = json.dumps(data)
        tool = self._tool()
        if tool:
            try:
                res = subprocess.run([tool, "store", "--label=42 Compagnon (intra)"] + KEYRING_ATTRS,
                                     input=blob, capture_output=True, text=True, timeout=15, check=False)
                if res.returncode == 0:
                    self._delete_file()
                    return
            except (OSError, subprocess.SubprocessError):
                pass
        write_json(self.file, data)

    def clear(self):
        tool = self._tool()
        if tool:
            try:
                subprocess.run([tool, "clear"] + KEYRING_ATTRS, capture_output=True, timeout=15, check=False)
            except (OSError, subprocess.SubprocessError):
                pass
        self._delete_file()

    def _delete_file(self):
        try:
            os.unlink(self.file)
        except OSError:
            pass


# --------------------------------------------------------------------------
# HTTP


def http_request(method, url, body=None, headers=None, timeout=20):
    """Returns (status, headers, parsed JSON or None)."""
    hdrs = dict(headers or {})
    hdrs.setdefault("User-Agent", USER_AGENT)
    req = urllib.request.Request(url, data=body, method=method, headers=hdrs)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read(MAX_BODY + 1)
            status, hdrs = resp.status, dict(resp.headers)
    except urllib.error.HTTPError as exc:
        raw = exc.read(MAX_BODY + 1) if exc.fp else b""
        status, hdrs = exc.code, dict(exc.headers or {})
    except (urllib.error.URLError, OSError) as exc:
        raise ApiError("network", exc)
    if len(raw) > MAX_BODY:
        raise ApiError("too_large")
    try:
        data = json.loads(raw.decode("utf-8")) if raw else None
    except ValueError:
        data = None
    return status, hdrs, data


def iso_to_ms(value):
    if not isinstance(value, str) or not value:
        return 0
    try:
        d = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return 0
    if d.tzinfo is None:
        d = d.replace(tzinfo=dt.timezone.utc)
    return int(d.timestamp() * 1000)


def ms_to_iso(ms):
    return dt.datetime.fromtimestamp(ms / 1000, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def text(value, limit):
    if value is None:
        return ""
    return str(value).replace("\r", "")[:limit]


# --------------------------------------------------------------------------
# OAuth


DONE_PAGE = """<!doctype html><meta charset="utf-8"><title>42 Compagnon</title>
<body style="font-family:monospace;background:#111;color:#ddd;display:grid;place-items:center;height:90vh">
<p>%s</p></body>"""


class _Callback(http.server.BaseHTTPRequestHandler):
    def setup(self):
        super().setup()
        self.request.settimeout(5.0)

    def do_GET(self):
        parts = urllib.parse.urlsplit(self.path)
        query = urllib.parse.parse_qs(parts.query)
        state = (query.get("state") or [""])[0]
        if parts.path != "/callback" or not state or state != self.server.expected_state:
            self.send_response(404)
            self.end_headers()
            return
        self.server.result = {k: v[0] for k, v in query.items() if v}
        ok = "code" in self.server.result
        body = (DONE_PAGE % ("42 Compagnon est connecté. Tu peux fermer cet onglet." if ok
                             else "Connexion annulée.")).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


def open_url(url):
    tool = shutil.which("xdg-open")
    if not tool:
        raise ApiError("no_browser")
    subprocess.Popen([tool, url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)


def authorize(client_id, client_secret, cancel, opener=open_url, port=PORT, timeout=LOGIN_TIMEOUT):
    """Browser sign-in; returns the token response."""
    try:
        server = http.server.HTTPServer(("127.0.0.1", port), _Callback)
    except OSError:
        raise ApiError("port_busy", str(port))
    server.timeout = 0.5
    server.expected_state = _random.token_urlsafe(24)
    server.result = None
    try:
        opener(AUTH_URL + "?" + urllib.parse.urlencode({
            "client_id": client_id,
            "redirect_uri": REDIRECT_URI,
            "response_type": "code",
            "scope": SCOPE,
            "state": server.expected_state,
        }))
        deadline = time.time() + timeout
        while server.result is None:
            if cancel.is_set():
                raise ApiError("cancelled")
            if time.time() > deadline:
                raise ApiError("login_timeout")
            server.handle_request()
    finally:
        server.server_close()
    if "code" not in server.result:
        raise ApiError("cancelled", server.result.get("error", ""))
    return token_request({
        "grant_type": "authorization_code",
        "client_id": client_id,
        "client_secret": client_secret,
        "code": server.result["code"],
        "redirect_uri": REDIRECT_URI,
    })


def token_request(fields, request=http_request):
    status, _, data = request("POST", TOKEN_URL, body=urllib.parse.urlencode(fields).encode("ascii"),
                              headers={"Content-Type": "application/x-www-form-urlencoded",
                                       "Accept": "application/json"})
    if status != 200 or not isinstance(data, dict) or not data.get("access_token"):
        err = data.get("error", "") if isinstance(data, dict) else ""
        if err in ("invalid_client", "unauthorized_client"):
            raise ApiError("bad_client", err)
        if err == "invalid_grant":
            raise ApiError("reauth_required", err)
        raise ApiError("token_failed", "%s %s" % (status, err))
    return data


# --------------------------------------------------------------------------
# the intra


class Intra:
    def __init__(self, vault, request=http_request, sleep=time.sleep, clock=time.time):
        self.vault = vault
        self.request = request
        self.sleep = sleep
        self.clock = clock
        self.creds = None
        self.last_call = 0.0

    def load(self):
        self.creds = self.vault.load()
        return self.creds is not None

    def store_tokens(self, client_id, client_secret, tokens):
        self.creds = {
            "clientId": client_id,
            "clientSecret": client_secret,
            "accessToken": tokens["access_token"],
            "refreshToken": tokens.get("refresh_token") or "",
            "expiresAt": self.clock() + float(tokens.get("expires_in") or 7200) - 60,
        }
        self.vault.save(self.creds)

    def refresh(self):
        c = self.creds
        if not c or not c.get("refreshToken"):
            raise ApiError("reauth_required")
        tokens = token_request({
            "grant_type": "refresh_token",
            "client_id": c["clientId"],
            "client_secret": c["clientSecret"],
            "refresh_token": c["refreshToken"],
        }, self.request)
        if not tokens.get("refresh_token"):
            tokens["refresh_token"] = c["refreshToken"]
        self.store_tokens(c["clientId"], c["clientSecret"], tokens)

    def get(self, path, params=None):
        if not self.creds:
            raise ApiError("not_connected")
        if self.clock() >= float(self.creds.get("expiresAt") or 0):
            self.refresh()
        url = API + path + ("?" + urllib.parse.urlencode(params) if params else "")
        for attempt in range(3):
            # The intra allows 2 requests a second per application.
            wait = 0.55 - (self.clock() - self.last_call)
            if wait > 0:
                self.sleep(wait)
            self.last_call = self.clock()
            status, hdrs, data = self.request("GET", url, headers={
                "Authorization": "Bearer " + self.creds["accessToken"], "Accept": "application/json"})
            if status == 200:
                return data
            if status == 401 and attempt == 0:
                self.refresh()
                continue
            if status == 429:
                try:
                    delay = float(hdrs.get("Retry-After") or hdrs.get("retry-after") or 1)
                except ValueError:
                    delay = 1
                self.sleep(min(10.0, max(0.5, delay)))
                continue
            if status == 401:
                raise ApiError("reauth_required")
            raise ApiError("http_%d" % status, path)
        raise ApiError("rate_limited", path)

    def get_all(self, path, params=None, pages=5):
        out = []
        for page in range(1, pages + 1):
            p = dict(params or {})
            p["page[size]"] = 100
            p["page[number]"] = page
            data = self.get(path, p)
            if not isinstance(data, list):
                break
            out.extend(data)
            if len(data) < 100:
                break
        return out


# --------------------------------------------------------------------------
# turning API objects into what the panel shows


def pick_cursus(cursus_users):
    best = None
    for cu in cursus_users or []:
        if not isinstance(cu, dict):
            continue
        slug = (cu.get("cursus") or {}).get("slug", "")
        if slug == "42cursus":
            return cu
        if best is None or float(cu.get("level") or 0) > float(best.get("level") or 0):
            best = cu
    return best


def summarize_me(me, now_ms):
    cu = pick_cursus(me.get("cursus_users")) or {}
    cursus_id = (cu.get("cursus") or {}).get("id")
    projects = []
    names = {}
    for pu in me.get("projects_users") or []:
        if not isinstance(pu, dict):
            continue
        proj = pu.get("project") or {}
        if proj.get("id") is not None:
            names[proj["id"]] = text(proj.get("name"), 80)
        if pu.get("status") not in ACTIVE_STATUSES:
            continue
        ids = pu.get("cursus_ids") or []
        if cursus_id is not None and ids and cursus_id not in ids:
            continue
        projects.append({
            "name": text(proj.get("name"), 80),
            "slug": text(proj.get("slug"), 80),
            "status": pu.get("status"),
            "id": proj.get("id"),
        })
    blackhole = iso_to_ms(cu.get("blackholed_at"))
    days = None
    if blackhole > now_ms:
        days = int((blackhole - now_ms) // 86400000)
    campus_id = None
    for cu in me.get("campus_users") or []:
        if isinstance(cu, dict) and cu.get("is_primary"):
            campus_id = cu.get("campus_id")
    return {
        "userId": me.get("id"),
        "campusId": campus_id,
        "login": text(me.get("login"), 40),
        "displayName": text(me.get("usual_full_name") or me.get("displayname") or me.get("login"), 80),
        "level": round(float(cu.get("level") or 0), 2),
        "blackholeAt": blackhole or None,
        "blackholeDays": days,
        "projects": projects,
    }, names


def event_item(ev):
    begin = iso_to_ms(ev.get("begin_at"))
    if not begin:
        return None
    kind = "exam" if str(ev.get("kind", "")).lower() == "exam" else "event"
    return {
        "key": "event:%s" % ev.get("id"),
        "kind": kind,
        "title": text(ev.get("name"), 120),
        "begin": begin,
        "end": iso_to_ms(ev.get("end_at")) or begin + 3600000,
        "location": text(ev.get("location"), 120),
        "detail": text(ev.get("description"), 2000),
        "url": "https://profile.intra.42.fr/events/%s" % ev.get("id"),
    }


def exam_item(ex):
    begin = iso_to_ms(ex.get("begin_at"))
    if not begin:
        return None
    return {
        "key": "exam:%s" % ex.get("id"),
        "kind": "exam",
        "title": text(ex.get("name"), 120) or "Exam",
        "begin": begin,
        "end": iso_to_ms(ex.get("end_at")) or begin + 3 * 3600000,
        "location": text(ex.get("location"), 120),
        "detail": "",
        "url": "https://profile.intra.42.fr/",
    }


def eval_item(st, role, names):
    begin = iso_to_ms(st.get("begin_at"))
    if not begin:
        return None
    team = st.get("team") or {}
    project = names.get(team.get("project_id")) or text(team.get("name"), 80)
    duration = int((st.get("scale") or {}).get("duration") or 900)
    who = ""
    if role == "corrector":
        logins = [text(c.get("login"), 40) for c in st.get("correcteds") or [] if isinstance(c, dict)]
        who = ", ".join(l for l in logins if l)
    else:
        corrector = st.get("corrector")
        if isinstance(corrector, dict):
            who = text(corrector.get("login"), 40)
    return {
        "key": "eval:%s" % st.get("id"),
        "kind": "eval",
        "role": role,
        "title": project,
        "with": who,
        "begin": begin,
        "end": begin + duration * 1000,
        "location": "",
        "detail": "",
        "url": "https://profile.intra.42.fr/",
    }


def logtime_minutes(stats):
    total = 0
    for value in (stats or {}).values():
        try:
            h, m, s = str(value).split(":")
            total += int(h) * 60 + int(m) + float(s) / 60
        except ValueError:
            continue
    return int(round(total))


def monday(now_ms):
    d = dt.datetime.fromtimestamp(now_ms / 1000).date()
    return d - dt.timedelta(days=d.weekday())


def sync(intra, now_ms):
    me = intra.get("/v2/me")
    if not isinstance(me, dict):
        raise ApiError("bad_response", "/v2/me")
    profile, names = summarize_me(me, now_ms)
    uid = profile["userId"]
    since = ms_to_iso(now_ms - 86400000)
    until = ms_to_iso(now_ms + HORIZON_DAYS * 86400000)
    window = {"range[begin_at]": since + "," + until, "sort": "begin_at"}
    items, partial = [], []

    def soft(name, fn):
        try:
            return fn()
        except ApiError as exc:
            if exc.code in ("reauth_required", "network"):
                raise
            partial.append(name)
            return []

    for ev in soft("events", lambda: intra.get_all("/v2/users/%s/events" % uid, window)):
        it = event_item(ev) if isinstance(ev, dict) else None
        if it:
            items.append(it)
    # Exams themselves (/v2/users/:id/exams, /v2/campus/:id/exams) answer 403
    # to the "public" scope: only exam-kind events show up here. Registration
    # reminders are handled by the shell, every Friday.
    for role, path in (("corrected", "/v2/me/scale_teams/as_corrected"),
                       ("corrector", "/v2/me/scale_teams/as_corrector")):
        for st in soft("evals", lambda p=path: intra.get_all(p, window)):
            it = eval_item(st, role, names) if isinstance(st, dict) else None
            if it:
                items.append(it)

    seen, unique = set(), []
    for it in sorted(items, key=lambda i: i["begin"]):
        if it["key"] not in seen:
            seen.add(it["key"])
            unique.append(it)

    stats = soft("logtime", lambda: intra.get("/v2/users/%s/locations_stats" % uid,
                                              {"begin_at": monday(now_ms).isoformat()}))
    profile["logtimeWeek"] = logtime_minutes(stats if isinstance(stats, dict) else {})
    profile["items"] = unique
    profile["partial"] = sorted(set(partial))
    profile["syncedAt"] = now_ms
    return profile


# --------------------------------------------------------------------------
# calendars


def ics_escape(value):
    return (value.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,")
            .replace("\n", "\\n"))


def ics_fold(line):
    raw = line.encode("utf-8")
    if len(raw) <= 75:
        return line
    out, cur = [], b""
    for ch in line:
        b = ch.encode("utf-8")
        if len(cur) + len(b) > (75 if not out else 74):
            out.append(cur.decode("utf-8"))
            cur = b""
        cur += b
    out.append(cur.decode("utf-8"))
    return "\r\n ".join(out)


def ics_stamp(ms):
    return dt.datetime.fromtimestamp(ms / 1000, dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")


def item_description(it):
    parts = []
    if it.get("with"):
        parts.append(it["with"])
    if it.get("detail"):
        parts.append(it["detail"])
    if it.get("url"):
        parts.append(it["url"])
    return "\n\n".join(parts)[:1500]


def item_title(it):
    if it["kind"] == "eval":
        return ("Correction (corrigé) : " if it.get("role") == "corrected" else "Correction (correcteur) : ") + it["title"]
    return it["title"]


def to_ics(items, now_ms):
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//42 Compagnon//FR", "CALSCALE:GREGORIAN"]
    for it in items:
        lines += [
            "BEGIN:VEVENT",
            "UID:%s@42-compagnon" % it["key"].replace(":", "-"),
            "DTSTAMP:" + ics_stamp(now_ms),
            "DTSTART:" + ics_stamp(it["begin"]),
            "DTEND:" + ics_stamp(it["end"]),
            "SUMMARY:" + ics_escape(item_title(it)),
        ]
        if it.get("location"):
            lines.append("LOCATION:" + ics_escape(it["location"]))
        desc = item_description(it)
        if desc:
            lines.append("DESCRIPTION:" + ics_escape(desc))
        lines += ["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:" + ics_escape(item_title(it)),
                  "TRIGGER:-PT15M", "END:VALARM", "END:VEVENT"]
    lines.append("END:VCALENDAR")
    return "\r\n".join(ics_fold(l) for l in lines) + "\r\n"


def google_url(it):
    return "https://calendar.google.com/calendar/render?" + urllib.parse.urlencode({
        "action": "TEMPLATE",
        "text": item_title(it),
        "dates": ics_stamp(it["begin"]) + "/" + ics_stamp(it["end"]),
        "details": item_description(it)[:800],
        "location": it.get("location", ""),
    })


def download_dir():
    tool = shutil.which("xdg-user-dir")
    if tool:
        try:
            res = subprocess.run([tool, "DOWNLOAD"], capture_output=True, text=True, timeout=5, check=False)
            path = res.stdout.strip()
            if res.returncode == 0 and path and os.path.isdir(path):
                return path
        except (OSError, subprocess.SubprocessError):
            pass
    path = os.path.join(os.path.expanduser("~"), "Downloads")
    return path if os.path.isdir(path) else os.path.expanduser("~")


def safe_name(value):
    keep = "".join(c if c.isalnum() or c in "-_" else "-" for c in value.lower())
    return "-".join(p for p in keep.split("-") if p)[:50] or "42"


MENTOR = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "mentor")
AGENTS = ("tuteur-concepts", "evaluateur", "chasseur-bugs", "gardien-conformite", "testeur", "explicateur-sujet")
AI_CLIS = ("claude", "codex", "opencode", "gemini")
FICHES = [("cpp", "cpp"), ("netpractice", "netpractice"), ("inception", "inception"), ("webserv", "webserv-irc"),
          ("ft_irc", "webserv-irc"), ("irc", "webserv-irc"), ("transcendence", "transcendence"),
          ("asm", "asm-x86-64")]


def split_frontmatter(content):
    """(frontmatter dict, body) for a Markdown file with a --- header."""
    meta = {}
    if content.startswith("---\n"):
        end = content.find("\n---", 4)
        if end > 0:
            for line in content[4:end].splitlines():
                key, _, value = line.partition(":")
                if key.strip():
                    meta[key.strip()] = value.strip()
            content = content[end + 4:].lstrip("\n")
    return meta, content


def read_text(path, limit=256 * 1024):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read(limit)
    except OSError:
        return ""


def fiche_for(state, project):
    """The user's own fiche first, then the plugin's."""
    name = os.path.basename(project.rstrip("/")).lower()
    user = os.path.join(state, "fiches")
    for candidate in [name] + [f for k, f in FICHES if k in name]:
        path = os.path.join(user, candidate + ".md")
        if os.path.isfile(path):
            return path
    for key, fiche in FICHES:
        if key in name:
            return os.path.realpath(os.path.join(MENTOR, "fiches", fiche + ".md"))
    return os.path.realpath(os.path.join(MENTOR, "fiches", "c.md"))


def launch_message(state, agent, project, request):
    """The first message, readable by any agentic CLI: what to read, where
    things are, and what the student asked."""
    name = os.path.basename(project.rstrip("/")) or "projet"
    workspace = os.path.join(state, "workspace", precheck_safe(name))
    os.makedirs(os.path.join(workspace, "tests"), exist_ok=True)
    os.makedirs(os.path.join(state, "fiches"), exist_ok=True)
    journal = os.path.join(state, "journal.md")
    if not os.path.exists(journal):
        with open(journal, "w", encoding="utf-8") as fh:
            fh.write("# Journal d'apprentissage — 42 Compagnon\n\n")
    last = os.path.join(state, "last-check.json")
    check = read_json(last, None)
    same = isinstance(check, dict) and os.path.realpath(str(check.get("dir", ""))) == os.path.realpath(project)
    mentor = os.path.realpath(MENTOR)
    lines = [
        "Tu es lancé par 42 Compagnon, rôle « %s ». Avant de répondre, lis et applique ces fichiers :" % agent,
        "- règles communes : " + os.path.join(mentor, "MENTOR.md"),
        "- ton rôle : " + os.path.join(mentor, "agents", agent + ".md"),
        "- fiche du projet : " + fiche_for(state, project),
        subject_line(state, project),
        "",
        "Contexte :",
        "- projet : %s (dossier courant : %s)" % (name, project),
        "- progression : " + os.path.join(state, "progression.json"),
        "- dernière pré-correction : " + (last if same else "aucune pour ce projet"),
        "- journal : " + journal,
        "- workspace (tes fichiers de travail, hors du rendu) : " + workspace,
        "- fiches de l'étudiant : " + os.path.join(state, "fiches"),
        "",
        "Demande de l'étudiant : " + (request or "présente-toi en une phrase et demande-moi ce que je veux travailler."),
    ]
    return "\n".join(lines)


def subject_line(state, project):
    index = read_json(os.path.join(state, "sujets", "index.json"), {})
    entry = index.get(subject_key(project)) if isinstance(index, dict) else None
    if entry and os.path.isfile(entry.get("text", "")):
        line = "- sujet officiel (fait foi) : %s, version %s" % (entry["text"], entry.get("version") or "?")
        if entry.get("outdated"):
            line += " — ATTENTION : mis à jour sur l'intra depuis l'import, demande à l'étudiant de le retélécharger"
        return line
    return "- sujet officiel : aucun importé. Si un point dépend du sujet, demande-le à l'étudiant (PDF de l'intra)."


def precheck_safe(name):
    return "".join(c if c.isalnum() or c in "-_." else "-" for c in name)[:60] or "projet"


def claude_agents():
    """Every mentor agent as a Claude Code sub-agent: {name: {description, prompt}}."""
    out = {}
    for agent in AGENTS:
        meta, body = split_frontmatter(read_text(os.path.join(MENTOR, "agents", agent + ".md")))
        if body:
            out[agent] = {"description": meta.get("description", agent), "prompt": body}
    return out


def ai_args(cli, agent, message, state):
    if cli == "claude":
        # The role becomes the system prompt; the other roles are sub-agents
        # it can delegate to.
        _, common = split_frontmatter(read_text(os.path.join(MENTOR, "MENTOR.md")))
        _, role = split_frontmatter(read_text(os.path.join(MENTOR, "agents", agent + ".md")))
        run_dir = os.path.join(state, "run")
        os.makedirs(run_dir, exist_ok=True)
        system = os.path.join(run_dir, agent + ".md")
        with open(system, "w", encoding="utf-8") as fh:
            fh.write(common + "\n\n" + role)
        return ["--append-system-prompt-file", system, "--agents", json.dumps(claude_agents(), ensure_ascii=False), message]
    if cli == "codex":
        return [message]
    if cli == "opencode":
        return ["--prompt", message]
    if cli == "gemini":
        return ["--prompt-interactive", message]
    return [message]


SUBJECT_CHECK_EVERY = 6 * 3600 * 1000


def subject_key(name):
    base = os.path.basename(str(name).rstrip("/"))
    return precheck.project_key(base) or precheck_safe(base.lower())


def pick_session(project, campus_id):
    """The project session that applies to this student: their campus and
    the 42cursus first."""
    sessions = [x for x in project.get("project_sessions") or [] if isinstance(x, dict)]
    def score(x):
        return (x.get("campus_id") == campus_id and campus_id is not None,
                x.get("cursus_id") == 21, x.get("campus_id") is None, x.get("updated_at") or "")
    if not sessions:
        return None
    best = max(sessions, key=score)
    return {"id": best.get("id"), "commit": text(best.get("commit"), 80), "updatedAt": text(best.get("updated_at"), 40)}


def intra_project(intra, key, cached_projects):
    """(project id, slug) on the intra for a subject key, or (None, "")."""
    want = key.replace("-", "").replace("_", "")
    for p in cached_projects or []:
        slug = str(p.get("slug") or "")
        if slug.replace("-", "").replace("_", "") == want or (precheck.project_key(slug) or "") == key:
            return p.get("id"), slug
    # Slugs vary ("cub3d", "42cursus-ft_printf"): search by name.
    try:
        found = intra.get("/v2/projects", {"search[name]": key.replace("-", " ").replace("_", " ") if key.startswith("cpp") else key,
                                            "page[size]": 30})
    except ApiError:
        found = []
    best = None
    for p in found if isinstance(found, list) else []:
        slug = str(p.get("slug") or "")
        norm = slug.replace("-", "").replace("_", "")
        if norm == want or norm.endswith(want):
            if best is None or len(slug) < len(str(best.get("slug") or "")):
                best = p
    if best:
        return best.get("id"), str(best.get("slug") or "")
    return None, ""


# --------------------------------------------------------------------------
# server


class Server:
    def __init__(self, out=sys.stdout):
        self.out = out
        self.lock = threading.Lock()
        self.dir = state_dir()
        self.cache_path = os.path.join(self.dir, "intra.json")
        self.intra = Intra(Vault(self.dir))
        self.jobs = queue.Queue()
        self.cancel = threading.Event()
        self.subjects_dir = os.path.join(self.dir, "sujets")
        self.subjects_index = os.path.join(self.subjects_dir, "index.json")
        self.state = {"connected": False, "syncing": False, "connecting": False, "error": "", "data": None,
                      "subjects": {}}

    def emit(self, msg):
        with self.lock:
            self.out.write(json.dumps(msg, ensure_ascii=False) + "\n")
            self.out.flush()

    def push(self):
        self.emit({"event": "state", "state": self.state})

    def set(self, **kw):
        self.state.update(kw)
        self.push()

    # ---- ops

    def op_connect(self, p):
        client_id = str(p.get("clientId") or "").strip()
        client_secret = str(p.get("clientSecret") or "").strip()
        if not client_id or not client_secret or len(client_id) > 200 or len(client_secret) > 200:
            raise ApiError("missing_client")
        self.cancel.clear()
        self.set(connecting=True, error="")
        try:
            tokens = authorize(client_id, client_secret, self.cancel)
            self.intra.store_tokens(client_id, client_secret, tokens)
        finally:
            self.set(connecting=False)
        self.set(connected=True)
        self.op_sync({})
        return {}

    def op_disconnect(self, p):
        self.intra.vault.clear()
        self.intra.creds = None
        try:
            os.unlink(self.cache_path)
        except OSError:
            pass
        self.set(connected=False, data=None, error="")
        return {}

    def op_sync(self, p):
        if not self.intra.creds:
            return {}
        self.set(syncing=True)
        try:
            data = sync(self.intra, int(time.time() * 1000))
            write_json(self.cache_path, data)
            self.set(data=data, error="")
            self.check_subjects(int(time.time() * 1000))
        except ApiError as exc:
            if exc.code == "reauth_required":
                self.set(connected=False)
            self.set(error=exc.code)
            raise
        finally:
            self.set(syncing=False)
        return {}

    def find(self, key):
        data = self.state.get("data") or {}
        for it in data.get("items") or []:
            if it["key"] == key:
                return it
        raise ApiError("unknown_item")

    def op_google(self, p):
        open_url(google_url(self.find(str(p.get("key") or ""))))
        return {}

    def op_open(self, p):
        url = self.find(str(p.get("key") or "")).get("url") or ""
        if url.startswith("https://"):
            open_url(url)
        return {}

    def op_ics(self, p):
        keys = p.get("keys")
        data = self.state.get("data") or {}
        if keys == "all":
            items = [it for it in data.get("items") or [] if it["end"] > time.time() * 1000]
            name = "42-agenda"
        else:
            items = [self.find(str(keys))]
            name = "42-" + safe_name(items[0]["title"])
        if not items:
            raise ApiError("nothing_to_export")
        path = os.path.join(download_dir(), name + ".ics")
        with open(path, "w", encoding="utf-8", newline="") as fh:
            fh.write(to_ics(items, int(time.time() * 1000)))
        return {"path": path}

    # ---- study

    def op_guessRoot(self, p):
        return {"root": precheck.guess_root()}

    def op_projects(self, p):
        root = str(p.get("root") or "")[:512] or precheck.guess_root()
        return {"root": root, "projects": precheck.list_projects(root)}

    def op_check(self, p):
        d = str(p.get("dir") or "")[:1024]
        if not d:
            raise ApiError("no_dir")
        subject = self.subject_for(d) or {}
        name = str(p.get("name") or "")[:80]
        run_args = None
        if p.get("leaks"):
            try:
                run_args = shlex.split(str(p.get("args") or ""))[:40]
            except ValueError:
                raise ApiError("bad_args")
        build_dir = os.path.join(self.dir, "workspace", precheck_safe(os.path.basename(d.rstrip("/"))), "build")
        report = precheck.check_project(d, name, subject.get("allowed"), subject.get("version", ""),
                                        build_dir=build_dir, run_args=run_args)
        # Read by the mentor agents (see mentor/MENTOR.md).
        write_json(os.path.join(self.dir, "last-check.json"), report)
        return report

    def op_decks(self, p):
        """The flashcard decks shipped in decks/*.json."""
        folder = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "decks")
        out = []
        for name in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
            if not name.endswith(".json"):
                continue
            d = read_json(os.path.join(folder, name), None)
            if not isinstance(d, dict) or not isinstance(d.get("cards"), list):
                continue
            # Decks are written in French with an "en" translation, used for
            # every other language.
            tr = d.get("en") if not str(p.get("lang") or "fr").startswith("fr") and isinstance(d.get("en"), dict) else None
            tr_cards = tr.get("cards") if tr and isinstance(tr.get("cards"), dict) else {}
            cards = []
            for c in d["cards"]:
                if not isinstance(c, dict) or not c.get("id"):
                    continue
                t = tr_cards.get(c["id"]) if isinstance(tr_cards.get(c["id"]), dict) else c
                cards.append({"id": text(c.get("id"), 20), "notion": text(t.get("notion"), 60),
                              "q": text(t.get("q"), 600), "a": text(t.get("a"), 1200)})
            out.append({"id": text(d.get("id"), 40), "title": text((tr or d).get("title"), 80),
                        "category": "fundamentals" if d.get("category") == "fundamentals" else "project",
                        "circle": int(d.get("circle") or 0) if str(d.get("circle") or 0).isdigit() else 0,
                        "projects": [text(x, 40) for x in d.get("projects") or []][:30], "cards": cards[:200]})
        return {"decks": out}

    def op_ai(self, p):
        """Opens a terminal in the project with an AI coding agent, primed with
        one of the plugin's mentor agents (mentor/agents/*.md)."""
        cli = str(p.get("cli") or "claude")
        if cli not in AI_CLIS:
            raise ApiError("bad_cli")
        tool = shutil.which(cli)
        if not tool:
            raise ApiError("no_cli", cli)
        agent = str(p.get("agent") or "tuteur-concepts")
        if agent not in AGENTS:
            raise ApiError("bad_agent")
        directory = os.path.realpath(os.path.expanduser(str(p.get("dir") or "~")))
        if not os.path.isdir(directory):
            directory = os.path.expanduser("~")
        argv = [tool] + ai_args(cli, agent, launch_message(self.dir, agent, directory, text(p.get("prompt"), 4000)), self.dir)
        term = shutil.which("xdg-terminal-exec")
        if not term:
            raise ApiError("no_terminal")
        launcher = [term, "--dir=" + directory] + argv
        if shutil.which("uwsm-app"):
            launcher = ["uwsm-app", "--"] + launcher
        subprocess.Popen(launcher, cwd=directory, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        return {"cli": cli, "agent": agent}

    # ---- subjects

    def load_subjects(self):
        data = read_json(self.subjects_index, {})
        return data if isinstance(data, dict) else {}

    def save_subjects(self, data):
        os.makedirs(self.subjects_dir, mode=0o700, exist_ok=True)
        write_json(self.subjects_index, data)
        self.set(subjects=data)

    def op_findSubjects(self, p):
        project = str(p.get("project") or "")[:120]
        return {"dir": download_dir(), "pdfs": subjects.recent_pdfs(download_dir(), os.path.basename(project))}

    def op_importSubject(self, p):
        project = str(p.get("project") or "")[:1024]
        if not project:
            raise ApiError("no_project")
        key = subject_key(project)
        try:
            entry = subjects.import_subject(self.subjects_dir, key, str(p.get("path") or ""),
                                            os.path.basename(project.rstrip("/")), p.get("force") is True)
        except subjects.SubjectError as exc:
            raise ApiError(exc.code, exc.detail)
        entry["project"] = os.path.basename(project.rstrip("/"))
        if self.intra.creds:
            try:
                cached = (self.state.get("data") or {}).get("projects")
                pid, slug = intra_project(self.intra, key, cached)
                if pid:
                    proj = self.intra.get("/v2/projects/%s" % pid)
                    entry.update({"projectId": pid, "slug": slug,
                                  "session": pick_session(proj, (self.state.get("data") or {}).get("campusId")),
                                  "checkedAt": int(time.time() * 1000), "outdated": False})
            except ApiError:
                pass
        data = self.load_subjects()
        data[key] = entry
        self.save_subjects(data)
        return entry

    def op_openSubject(self, p):
        entry = self.load_subjects().get(str(p.get("key") or ""))
        if not entry or not os.path.isfile(entry.get("pdf", "")):
            raise ApiError("no_subject")
        open_url(entry["pdf"])
        return {}

    def check_subjects(self, now_ms, force=False):
        """Flags subjects whose project session changed on the intra since import."""
        data = self.load_subjects()
        changed = False
        campus = (self.state.get("data") or {}).get("campusId")
        for key, entry in data.items():
            if not entry.get("projectId") or not entry.get("session"):
                continue
            if not force and now_ms - int(entry.get("checkedAt") or 0) < SUBJECT_CHECK_EVERY:
                continue
            try:
                proj = self.intra.get("/v2/projects/%s" % entry["projectId"])
            except ApiError:
                continue
            latest = pick_session(proj, campus)
            entry["checkedAt"] = now_ms
            if latest and (latest["commit"] != entry["session"].get("commit")
                           or latest["updatedAt"] != entry["session"].get("updatedAt")):
                entry["outdated"] = True
                entry["latest"] = latest
            changed = True
        if changed:
            self.save_subjects(data)

    def subject_for(self, project_dir):
        return self.load_subjects().get(subject_key(project_dir))

    # ---- exam simulator

    lang = "fr"

    def exam(self):
        return exams.Exam(self.dir, os.path.expanduser("~/42-exam"), self.lang)

    def op_setLang(self, p):
        self.lang = str(p.get("lang") or "fr")[:10]
        return {}

    def op_examBank(self, p):
        """Exercises of a bank, without their tests (for the demo)."""
        try:
            b = exams.bank(str(p.get("bank") or "rank02"))
        except exams.ExamError as exc:
            raise ApiError(exc.code)
        lang = str(p.get("lang") or self.lang)
        out = []
        for ex in b["exercises"]:
            out.append({"name": ex["name"], "file": ex["file"], "type": ex["type"], "allowed": ex["allowed"],
                        "level": ex["level"], "subject": exams.localized(b, ex, lang)[1]})
        return {"title": exams.localized(b, None, lang)[0], "exercises": out}

    def op_examState(self, p):
        return self.exam().public(self.exam().load())

    def op_examStart(self, p):
        try:
            return self.exam().start(str(p.get("bank") or "rank02"), int(time.time() * 1000))
        except exams.ExamError as exc:
            raise ApiError(exc.code, exc.detail)

    def op_examGrade(self, p):
        try:
            return self.exam().grade(int(time.time() * 1000))
        except exams.ExamError as exc:
            raise ApiError(exc.code, exc.detail)

    def op_examStop(self, p):
        return self.exam().stop()

    def op_examReset(self, p):
        return self.exam().reset()

    def op_examOpen(self, p):
        """Opens the subject file, or a terminal in the rendu folder."""
        pub = self.exam().public(self.exam().load())
        if not pub.get("exercise"):
            raise ApiError("no_exam")
        if p.get("what") == "terminal":
            term = shutil.which("xdg-terminal-exec")
            if not term:
                raise ApiError("no_terminal")
            launcher = [term, "--dir=" + pub["rendu"]]
            if shutil.which("uwsm-app"):
                launcher = ["uwsm-app", "--"] + launcher
            subprocess.Popen(launcher, cwd=pub["rendu"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, start_new_session=True)
        else:
            open_url(pub["subjectFile"])
        return {}

    # ---- icon

    def op_installIcon(self, p):
        """Installs the notification icon in the user's icon theme, so the
        notification center can show it by name (42-compagnon)."""
        src = os.path.realpath(os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "assets", "42.svg"))
        if not os.path.isfile(src):
            return {}
        base = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "icons", "hicolor")
        dst = os.path.join(base, "scalable", "apps", "42-compagnon.svg")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if not os.path.isfile(dst) or os.path.getmtime(dst) < os.path.getmtime(src):
            shutil.copyfile(src, dst)
        tool = shutil.which("rsvg-convert")
        for size in (48, 128, 256):
            png = os.path.join(base, "%dx%d" % (size, size), "apps", "42-compagnon.png")
            if tool and (not os.path.isfile(png) or os.path.getmtime(png) < os.path.getmtime(src)):
                os.makedirs(os.path.dirname(png), exist_ok=True)
                subprocess.run([tool, "-w", str(size), "-h", str(size), src, "-o", png],
                               capture_output=True, timeout=15, check=False)
        return {"icon": dst}

    def op_progression(self, p):
        """Writes the notion summary shared with AI agents."""
        data = p.get("data")
        if not isinstance(data, dict):
            raise ApiError("bad_progression")
        path = os.path.join(self.dir, "progression.json")
        write_json(path, data)
        return {"path": path}

    # ---- loop

    def worker(self):
        while True:
            msg = self.jobs.get()
            if msg is None:
                return
            mid, op, params = msg.get("id"), msg.get("op"), msg.get("params") or {}
            fn = getattr(self, "op_" + str(op), None)
            try:
                if fn is None:
                    raise ApiError("unknown_op", op)
                result = fn(params)
                reply = {"ok": True, "result": result}
            except ApiError as exc:
                reply = {"ok": False, "error": {"code": exc.code, "detail": exc.detail}}
            except Exception as exc:  # keep serving whatever happens
                reply = {"ok": False, "error": {"code": "internal", "detail": repr(exc)[:300]}}
            if mid is not None:
                reply["id"] = mid
                self.emit(reply)

    def ticker(self):
        while True:
            time.sleep(SYNC_EVERY)
            if self.intra.creds and not self.state["connecting"]:
                self.jobs.put({"op": "sync"})

    def serve(self):
        self.state["subjects"] = self.load_subjects()
        if self.intra.load():
            cached = read_json(self.cache_path, None)
            self.state.update(connected=True, data=cached if isinstance(cached, dict) else None)
        self.push()
        threading.Thread(target=self.worker, daemon=True).start()
        threading.Thread(target=self.ticker, daemon=True).start()
        if self.intra.creds:
            self.jobs.put({"op": "sync"})
        for line in sys.stdin:
            if len(line) > 64 * 1024:
                continue
            try:
                msg = json.loads(line)
            except ValueError:
                continue
            if not isinstance(msg, dict):
                continue
            if msg.get("op") == "cancel":
                self.cancel.set()
                continue
            self.jobs.put(msg)
        self.jobs.put(None)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "serve":
        Server().serve()
    else:
        print("usage: compagnon42.py serve", file=sys.stderr)
        sys.exit(2)
