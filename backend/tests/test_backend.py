"""python3 -I -m unittest discover -s backend/tests"""

import os
import sys
import tempfile
import threading
import time
import unittest
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import compagnon42 as c  # noqa: E402

NOW = c.iso_to_ms("2026-11-27T12:00:00Z")


class FakeVault:
    def __init__(self, creds=None):
        self.creds = creds
        self.saved = []

    def load(self):
        return self.creds

    def save(self, data):
        self.saved.append(dict(data))
        self.creds = data

    def clear(self):
        self.creds = None


class FakeApi:
    """Answers GET by path; records every call."""

    def __init__(self, routes, token_status=200):
        self.routes = routes
        self.calls = []
        self.token_status = token_status

    def __call__(self, method, url, body=None, headers=None, timeout=20):
        self.calls.append((method, url, headers or {}))
        if method == "POST":
            if self.token_status != 200:
                return self.token_status, {}, {"error": "invalid_grant"}
            return 200, {}, {"access_token": "new", "refresh_token": "r2", "expires_in": 7200}
        path = urllib.parse.urlsplit(url).path
        answer = self.routes.get(path)
        if callable(answer):
            return answer(url, headers)
        if answer is None:
            return 404, {}, None
        return 200, {}, answer


def creds(expires=10 ** 12):
    return {"clientId": "id", "clientSecret": "s", "accessToken": "a", "refreshToken": "r", "expiresAt": expires}


ME = {
    "id": 7, "login": "mfo", "usual_full_name": "M F",
    "cursus_users": [
        {"cursus": {"id": 9, "slug": "c-piscine"}, "level": 3.2},
        {"cursus": {"id": 21, "slug": "42cursus"}, "level": 4.567, "blackholed_at": "2026-12-20T12:00:00Z"},
    ],
    "projects_users": [
        {"status": "in_progress", "cursus_ids": [21], "project": {"id": 1, "name": "CPP Module 02", "slug": "cpp-module-02"}},
        {"status": "finished", "cursus_ids": [21], "project": {"id": 2, "name": "libft", "slug": "libft"}},
        {"status": "in_progress", "cursus_ids": [9], "project": {"id": 3, "name": "C 05", "slug": "c-05"}},
    ],
}


class SummaryTest(unittest.TestCase):
    def test_me(self):
        profile, names = c.summarize_me(ME, NOW)
        self.assertEqual(profile["login"], "mfo")
        self.assertEqual(profile["level"], 4.57)
        self.assertEqual(profile["blackholeDays"], 23)
        self.assertEqual([p["name"] for p in profile["projects"]], ["CPP Module 02"])
        self.assertEqual(names[2], "libft")

    def test_no_blackhole(self):
        me = dict(ME, cursus_users=[{"cursus": {"id": 21, "slug": "42cursus"}, "level": 1, "blackholed_at": None}])
        profile, _ = c.summarize_me(me, NOW)
        self.assertIsNone(profile["blackholeDays"])

    def test_eval_item(self):
        st = {"id": 5, "begin_at": "2026-11-28T14:00:00.000Z", "scale": {"duration": 1800},
              "team": {"project_id": 2, "name": "mfo's group"}, "correcteds": [{"login": "abc"}]}
        it = c.eval_item(st, "corrector", {2: "libft"})
        self.assertEqual(it["title"], "libft")
        self.assertEqual(it["with"], "abc")
        self.assertEqual(it["end"] - it["begin"], 1800000)

    def test_logtime(self):
        self.assertEqual(c.logtime_minutes({"2026-11-24": "02:30:00.0", "2026-11-25": "00:15:30"}), 166)
        self.assertEqual(c.logtime_minutes({"x": "garbage"}), 0)


class SyncTest(unittest.TestCase):
    def test_sync_collects_everything_and_tolerates_missing(self):
        api = FakeApi({
            "/v2/me": ME,
            "/v2/users/7/events": [{"id": 1, "name": "Talk", "begin_at": "2026-11-29T17:00:00Z", "end_at": "2026-11-29T18:00:00Z", "location": "Amphi"}],
            "/v2/me/scale_teams/as_corrected": [{"id": 9, "begin_at": "2026-11-28T10:00:00Z", "team": {"project_id": 1}, "corrector": {"login": "zz"}}],
            # as_corrector missing (404): must not break the sync
            "/v2/users/7/locations_stats": {"2026-11-24": "01:00:00"},
        })
        intra = c.Intra(FakeVault(creds()), request=api, sleep=lambda s: None)
        intra.load()
        data = c.sync(intra, NOW)
        self.assertEqual([i["key"] for i in data["items"]], ["eval:9", "event:1"])
        self.assertEqual(data["items"][0]["title"], "CPP Module 02")
        self.assertEqual(data["partial"], ["evals"])
        self.assertEqual(data["logtimeWeek"], 60)
        self.assertTrue(all(h.get("Authorization") == "Bearer a" for m, u, h in api.calls if m == "GET"))

    def test_expired_token_is_refreshed(self):
        api = FakeApi({"/v2/me": ME})
        vault = FakeVault(creds(expires=0))
        intra = c.Intra(vault, request=api, sleep=lambda s: None)
        intra.load()
        intra.get("/v2/me")
        self.assertEqual(api.calls[0][0], "POST")
        self.assertEqual(vault.creds["accessToken"], "new")
        self.assertEqual(api.calls[1][2]["Authorization"], "Bearer new")

    def test_refresh_refused_means_reauth(self):
        api = FakeApi({"/v2/me": ME}, token_status=400)
        intra = c.Intra(FakeVault(creds(expires=0)), request=api, sleep=lambda s: None)
        intra.load()
        with self.assertRaises(c.ApiError) as ctx:
            intra.get("/v2/me")
        self.assertEqual(ctx.exception.code, "reauth_required")

    def test_rate_limit_retries(self):
        hits = []

        def limited(url, headers):
            hits.append(1)
            return (429, {"Retry-After": "1"}, None) if len(hits) == 1 else (200, {}, ME)

        sleeps = []
        intra = c.Intra(FakeVault(creds()), request=FakeApi({"/v2/me": limited}), sleep=sleeps.append)
        intra.load()
        self.assertEqual(intra.get("/v2/me")["id"], 7)
        self.assertIn(1.0, sleeps)


class CalendarTest(unittest.TestCase):
    ITEM = {"key": "event:1", "kind": "event", "title": "Talk, with; commas", "begin": NOW, "end": NOW + 3600000,
            "location": "Amphi", "detail": "Line 1\nLine 2 " + "x" * 200, "url": "https://profile.intra.42.fr/events/1"}

    def test_ics(self):
        out = c.to_ics([self.ITEM], NOW)
        self.assertIn("SUMMARY:Talk\\, with\\; commas", out)
        self.assertIn("DTSTART:20261127T120000Z", out)
        self.assertTrue(all(len(l.encode()) <= 75 for l in out.split("\r\n")))
        self.assertTrue(out.endswith("END:VCALENDAR\r\n"))

    def test_google(self):
        url = c.google_url(self.ITEM)
        q = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query)
        self.assertEqual(q["dates"], ["20261127T120000Z/20261127T130000Z"])
        self.assertEqual(q["text"], ["Talk, with; commas"])

    def test_safe_name(self):
        self.assertEqual(c.safe_name("../../etc/passwd"), "etc-passwd")


class OAuthTest(unittest.TestCase):
    def test_callback_checks_state(self):
        cancel = threading.Event()
        seen = {}

        def opener(url):
            q = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query)
            seen.update(q)

            def hit():
                time.sleep(0.2)
                base = "http://127.0.0.1:%d/callback?" % 42421
                for state in ("wrong", q["state"][0]):
                    try:
                        urllib.request.urlopen(base + urllib.parse.urlencode({"code": "C", "state": state}), timeout=3).read()
                    except Exception:
                        pass
            threading.Thread(target=hit, daemon=True).start()

        orig = c.token_request
        c.token_request = lambda fields, request=None: {"access_token": "t", "code": fields["code"]}
        try:
            tokens = c.authorize("id", "s", cancel, opener=opener, port=42421, timeout=10)
        finally:
            c.token_request = orig
        self.assertEqual(tokens["code"], "C")
        self.assertEqual(seen["scope"], ["public"])
        self.assertEqual(seen["redirect_uri"], [c.REDIRECT_URI])


class StorageTest(unittest.TestCase):
    def test_write_is_private(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "x.json")
            c.write_json(p, {"a": 1})
            self.assertEqual(os.stat(p).st_mode & 0o777, 0o600)
            self.assertEqual(c.read_json(p, None), {"a": 1})


if __name__ == "__main__":
    unittest.main()
