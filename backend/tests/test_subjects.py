"""python3 -I -m unittest discover -s backend/tests"""

import io
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import compagnon42 as c  # noqa: E402
import subjects as s  # noqa: E402

EN = """                                   Version: 11.0
  Program name           libftprintf.a
  External functs.       malloc, free, write,
                         va_start, va_arg, va_copy, va_end
  Libft authorized       Yes
"""
FR = """                                  Version: 10
  Fichiers de rendu      get_next_line.h, get_next_line.c,
                         get_next_line_utils.c
  Fonctions      ex-     read, malloc, free
  ternes autorisées
  Description            Écrire une fonction
"""
LIBFT = """  External Function       Detailed below
    External Function      malloc
    External Function   None
    External Function   write
"""
CUB = """  External functs.       • open, close, read, write,
                         printf, malloc, free, perror,
                         strerror, exit, gettimeofday.
                         • All functions of the math
                         library (-lm man man 3 math).
                         • All functions of the MinilibX
  Libft authorized       Yes
"""


def make_pdf(lines):
    """A tiny one-page PDF with the given text lines (Courier)."""
    body = "BT /F1 10 Tf 40 760 Td 12 TL " + " ".join("(%s) '" % l.replace("(", "\\(").replace(")", "\\)") for l in lines) + " ET"
    objs = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
            "<< /Length %d >>\nstream\n%s\nendstream" % (len(body), body),
            "<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>"]
    out = io.BytesIO()
    out.write(b"%PDF-1.4\n")
    offsets = []
    for i, o in enumerate(objs, 1):
        offsets.append(out.tell())
        out.write(("%d 0 obj\n%s\nendobj\n" % (i, o)).encode("latin-1"))
    xref = out.tell()
    out.write(("xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)).encode())
    for off in offsets:
        out.write(("%010d 00000 n \n" % off).encode())
    out.write(("trailer << /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)).encode())
    return out.getvalue()


class ParserTest(unittest.TestCase):
    def test_english(self):
        self.assertEqual(s.version(EN), "11.0")
        self.assertEqual(s.allowed_functions(EN), ["malloc", "free", "write", "va_start", "va_arg", "va_copy", "va_end"])

    def test_french_hyphenated_label(self):
        self.assertEqual(s.version(FR), "10")
        self.assertEqual(s.allowed_functions(FR), ["read", "malloc", "free"])

    def test_libft_rows(self):
        self.assertEqual(s.allowed_functions(LIBFT), ["malloc", "write"])

    def test_math_and_mlx(self):
        got = s.allowed_functions(CUB)
        for name in ("open", "gettimeofday", "sqrt", "mlx_*"):
            self.assertIn(name, got)
        self.assertNotIn("All", got)

    def test_no_table(self):
        self.assertIsNone(s.allowed_functions("nothing here"))


@unittest.skipUnless(shutil.which("pdftotext"), "needs pdftotext")
class ImportTest(unittest.TestCase):
    def test_import_and_find(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        pdf = os.path.join(d, "en.subject.pdf")
        with open(pdf, "wb") as fh:
            fh.write(make_pdf(["ft_printf", "Version: 11.0", "External functs.       malloc, free, write",
                               "Libft authorized       Yes"]))
        entry = s.import_subject(os.path.join(d, "store"), "ft_printf", pdf)
        self.assertEqual(entry["version"], "11.0")
        self.assertEqual(entry["allowed"], ["malloc", "free", "write"])
        self.assertTrue(os.path.isfile(entry["pdf"]) and os.path.isfile(entry["text"]))
        with self.assertRaises(s.SubjectError) as ctx:
            s.import_subject(os.path.join(d, "store"), "cub3d", pdf, "cub3d")
        self.assertEqual(ctx.exception.code, "wrong_project")
        self.assertEqual(s.import_subject(os.path.join(d, "store"), "cub3d", pdf, "cub3d", force=True)["version"], "11.0")
        found = s.recent_pdfs(d, "ft_printf")
        self.assertTrue(found and found[0]["match"])

    def test_rejects_non_pdf(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        p = os.path.join(d, "x.pdf")
        open(p, "w").write("not a pdf")
        with self.assertRaises(s.SubjectError) as ctx:
            s.import_subject(os.path.join(d, "store"), "x", p)
        self.assertEqual(ctx.exception.code, "not_pdf")


class SessionTest(unittest.TestCase):
    PROJECT = {"project_sessions": [
        {"id": 1, "campus_id": None, "cursus_id": 21, "commit": "a", "updated_at": "2025"},
        {"id": 2, "campus_id": 1, "cursus_id": 21, "commit": "b", "updated_at": "2026"},
        {"id": 3, "campus_id": 9, "cursus_id": 21, "commit": "c", "updated_at": "2027"}]}

    def test_pick_session(self):
        self.assertEqual(c.pick_session(self.PROJECT, 1)["id"], 2)
        self.assertEqual(c.pick_session(self.PROJECT, None)["id"], 1)

    def test_subject_key(self):
        self.assertEqual(c.subject_key("/x/cub3d"), "cub3d")
        self.assertEqual(c.subject_key("/x/pipex_git"), "pipex")
        self.assertEqual(c.subject_key("/x/cpp-module-02"), "cpp-module-02")

    def test_outdated_detection(self):
        from test_backend import FakeApi, FakeVault, creds
        srv = c.Server.__new__(c.Server)
        srv.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, srv.dir)
        srv.subjects_dir = os.path.join(srv.dir, "sujets")
        srv.subjects_index = os.path.join(srv.subjects_dir, "index.json")
        srv.state = {"data": {"campusId": 1}, "subjects": {}}
        srv.emit = lambda msg: None
        project = {"project_sessions": [{"id": 2, "campus_id": 1, "cursus_id": 21, "commit": "new", "updated_at": "2026-12"}]}
        srv.intra = c.Intra(FakeVault(creds()), request=FakeApi({"/v2/projects/7": project}), sleep=lambda x: None)
        srv.intra.load()
        srv.save_subjects({"cub3d": {"projectId": 7, "session": {"commit": "old", "updatedAt": "2026-01"}, "checkedAt": 0}})
        srv.check_subjects(10 ** 13)
        entry = srv.load_subjects()["cub3d"]
        self.assertTrue(entry["outdated"])
        self.assertEqual(entry["latest"]["commit"], "new")

    def test_subject_line(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        self.assertIn("aucun importé", c.subject_line(d, "/x/cub3d"))
        os.makedirs(os.path.join(d, "sujets"))
        txt = os.path.join(d, "sujets", "cub3d.txt")
        open(txt, "w").write("x")
        c.write_json(os.path.join(d, "sujets", "index.json"), {"cub3d": {"text": txt, "version": "8.1", "outdated": True}})
        line = c.subject_line(d, "/x/cub3d")
        self.assertIn("version 8.1", line)
        self.assertIn("ATTENTION", line)


if __name__ == "__main__":
    unittest.main()
