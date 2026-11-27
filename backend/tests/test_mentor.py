"""python3 -I -m unittest discover -s backend/tests"""

import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import compagnon42 as c  # noqa: E402


class MentorTest(unittest.TestCase):
    def setUp(self):
        self.state = tempfile.mkdtemp()
        self.project = tempfile.mkdtemp(suffix="cub3d")

    def test_every_agent_has_frontmatter_and_body(self):
        for agent in c.AGENTS:
            meta, body = c.split_frontmatter(c.read_text(os.path.join(c.MENTOR, "agents", agent + ".md")))
            self.assertEqual(meta.get("name"), agent)
            self.assertTrue(meta.get("description"))
            self.assertIn("MENTOR.md", body)
        self.assertEqual(len(c.claude_agents()), len(c.AGENTS))

    def test_launch_message_points_to_real_files(self):
        msg = c.launch_message(self.state, "tuteur-concepts", self.project, "explique DDA")
        paths = [l.split(": ", 1)[1] for l in msg.splitlines() if l.startswith("- ") and ": /" in l]
        for p in paths[:3]:
            self.assertTrue(os.path.isfile(p), p)
        self.assertIn("explique DDA", msg)
        self.assertIn("aucune pour ce projet", msg)
        self.assertTrue(os.path.isdir(os.path.join(self.state, "workspace")))
        self.assertTrue(os.path.isfile(os.path.join(self.state, "journal.md")))

    def test_last_check_only_for_same_project(self):
        c.write_json(os.path.join(self.state, "last-check.json"), {"dir": self.project})
        self.assertIn("last-check.json", c.launch_message(self.state, "evaluateur", self.project, ""))

    def test_fiche_choice(self):
        self.assertTrue(c.fiche_for(self.state, "/x/cub3d").endswith("/c.md"))
        self.assertTrue(c.fiche_for(self.state, "/x/NetPractice").endswith("/netpractice.md"))
        self.assertTrue(c.fiche_for(self.state, "/x/cpp-module-02").endswith("/cpp.md"))
        os.makedirs(os.path.join(self.state, "fiches"), exist_ok=True)
        own = os.path.join(self.state, "fiches", "cub3d.md")
        open(own, "w").write("# mine")
        self.assertEqual(c.fiche_for(self.state, "/x/cub3d"), own)

    def test_cli_arguments(self):
        msg = "hello"
        claude = c.ai_args("claude", "evaluateur", msg, self.state)
        self.assertEqual(claude[0], "--append-system-prompt-file")
        self.assertIn("Rôle : évaluateur", c.read_text(claude[1]))
        self.assertIn("evaluateur", json.loads(claude[3]))
        self.assertEqual(claude[-1], msg)
        self.assertEqual(c.ai_args("codex", "evaluateur", msg, self.state), [msg])
        self.assertEqual(c.ai_args("opencode", "evaluateur", msg, self.state), ["--prompt", msg])
        self.assertEqual(c.ai_args("gemini", "evaluateur", msg, self.state), ["--prompt-interactive", msg])


if __name__ == "__main__":
    unittest.main()
