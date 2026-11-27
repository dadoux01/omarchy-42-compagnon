"""python3 -I -m unittest discover -s backend/tests"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import exams as e  # noqa: E402

SOLUTIONS = os.path.join(os.path.dirname(__file__), "solutions")


@unittest.skipUnless(shutil.which("cc") and shutil.which("nm"), "needs cc and nm")
class BankTest(unittest.TestCase):
    """Every exercise of every bank passes with a correct solution: the
    expected outputs are right."""

    def test_reference_solutions_pass(self):
        for b in e.banks():
            for ex in b["exercises"]:
                with self.subTest(exercise=ex["name"]):
                    r = e.grade_exercise(ex, os.path.join(SOLUTIONS, ex["file"]))
                    self.assertTrue(r["ok"], r)

    def tmp_src(self, name, code):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        p = os.path.join(d, name)
        with open(p, "w") as fh:
            fh.write(code)
        return p

    def test_wrong_output_is_traced(self):
        ex = e.exercise(e.bank("rank02"), "rev_print")
        src = self.tmp_src("rev_print.c", '#include <unistd.h>\nint main(int ac, char **av){ (void)ac; (void)av; write(1, "\\n", 1); return (0); }\n')
        r = e.grade_exercise(ex, src)
        self.assertEqual(r["step"], "test")
        self.assertEqual(r["test"]["args"], ["abc"])
        self.assertEqual(r["test"]["expected"], "cba\n")

    def test_forbidden_function(self):
        ex = e.exercise(e.bank("rank02"), "first_word")
        src = self.tmp_src("first_word.c", '#include <stdio.h>\nint main(void){ printf("x %d\\n", 1); return (0); }\n')
        r = e.grade_exercise(ex, src)
        self.assertEqual(r["step"], "forbidden")
        self.assertIn("printf", r["detail"])

    def test_warning_fails_compilation(self):
        ex = e.exercise(e.bank("rank02"), "ft_strlen")
        src = self.tmp_src("ft_strlen.c", "int ft_strlen(char *str){ int unused; return (0); }\n")
        self.assertEqual(e.grade_exercise(ex, src)["step"], "compile")

    def test_missing_file(self):
        ex = e.exercise(e.bank("rank02"), "ft_strlen")
        self.assertEqual(e.grade_exercise(ex, "/nonexistent/ft_strlen.c")["step"], "missing")

    def test_session_moves_up_on_success(self):
        state, home = tempfile.mkdtemp(), tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, state)
        self.addCleanup(shutil.rmtree, home)
        exam = e.Exam(state, home)
        pub = exam.start("rank02", 1000)
        self.assertEqual(pub["level"], 1)
        self.assertTrue(os.path.isfile(pub["subjectFile"]))
        # Fail first: same exercise.
        pub = exam.grade(2000)
        self.assertEqual(pub["last"]["step"], "missing")
        self.assertEqual(pub["level"], 1)
        name = pub["exercise"]["name"]
        shutil.copyfile(os.path.join(SOLUTIONS, name + ".c"), os.path.join(pub["rendu"], name + ".c"))
        pub = exam.grade(3000)
        self.assertTrue(pub["last"]["ok"])
        self.assertEqual(pub["level"], 2)
        self.assertNotIn("tests", str(pub["exercise"]))   # tests never reach the panel
        self.assertEqual(exam.grade(4000)["level"], 2)

    def test_time_over(self):
        state, home = tempfile.mkdtemp(), tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, state)
        self.addCleanup(shutil.rmtree, home)
        exam = e.Exam(state, home)
        exam.start("rank02", 0)
        with self.assertRaises(e.ExamError) as ctx:
            exam.grade(10 ** 12)
        self.assertEqual(ctx.exception.code, "time_over")


if __name__ == "__main__":
    unittest.main()
