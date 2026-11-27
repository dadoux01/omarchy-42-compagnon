"""python3 -I -m unittest discover -s backend/tests"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import precheck as p  # noqa: E402

GOOD_MAKE = """NAME = demo
CC = cc
CFLAGS = -Wall -Wextra -Werror
all: $(NAME)
$(NAME): main.o
\t$(CC) $(CFLAGS) main.o -o $(NAME)
main.o: main.c
\t$(CC) $(CFLAGS) -c main.c -o main.o
clean:
\trm -f main.o
fclean: clean
\trm -f $(NAME)
re: fclean all
.PHONY: all clean fclean re
"""
# Always relinks: the binary depends on a phony target.
RELINK_MAKE = GOOD_MAKE.replace("$(NAME): main.o", "$(NAME): main.o force").replace(
    ".PHONY: all clean fclean re", ".PHONY: all clean fclean re force\nforce:")

MAIN = '#include <unistd.h>\n#include <stdio.h>\nint main(void){ write(1, "x", 1); printf("y"); return (0); }\n'


@unittest.skipUnless(shutil.which("make") and shutil.which("cc") and shutil.which("nm"), "needs make, cc, nm")
class ProjectTest(unittest.TestCase):
    def make_project(self, makefile, allowed=None):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        with open(os.path.join(d, "Makefile"), "w") as fh:
            fh.write(makefile)
        with open(os.path.join(d, "main.c"), "w") as fh:
            fh.write(MAIN)
        if allowed is not None:
            with open(os.path.join(d, ".allowed_functions"), "w") as fh:
                fh.write(allowed)
        return d

    def by_key(self, report):
        return {r["key"]: r for r in report["results"]}

    def test_clean_project(self):
        r = self.by_key(p.check_project(self.make_project(GOOD_MAKE, "write\nprintf\n"), "demo"))
        self.assertEqual(r["makefile"]["status"], "ok")
        self.assertEqual(r["build"]["status"], "ok")
        self.assertEqual(r["relink"]["status"], "ok")
        self.assertEqual(r["functions"]["status"], "ok")
        self.assertIn("source:file", r["functions"]["summary"])

    def test_relink_and_forbidden(self):
        r = self.by_key(p.check_project(self.make_project(RELINK_MAKE, "write  # only write\n"), "demo"))
        self.assertEqual(r["relink"]["status"], "fail")
        self.assertEqual(r["functions"]["status"], "fail")
        self.assertIn("putchar(printf)", r["functions"]["summary"])

    def test_missing_flags_and_rules(self):
        d = self.make_project(GOOD_MAKE.replace(" -Werror", "").replace("re: fclean all\n", ""))
        r = self.by_key(p.check_project(d, "demo"))
        self.assertEqual(r["makefile"]["status"], "fail")
        self.assertIn("-Werror", r["makefile"]["summary"])
        self.assertIn("re", r["makefile"]["summary"])

    def test_build_in_copy_leaves_project_clean(self):
        d = self.make_project(GOOD_MAKE, "write\nprintf\n")
        before = sorted(os.listdir(d))
        build = os.path.join(tempfile.mkdtemp(), "build")
        self.addCleanup(shutil.rmtree, os.path.dirname(build))
        r = self.by_key(p.check_project(d, "demo", build_dir=build))
        self.assertEqual(r["build"]["status"], "ok")
        self.assertEqual(r["relink"]["status"], "ok")
        self.assertEqual(sorted(os.listdir(d)), before)          # no .o, no binary
        self.assertTrue(os.path.isfile(os.path.join(build, "demo")))

    @unittest.skipUnless(p.valgrind_works() if hasattr(p, "valgrind_works") else False, "valgrind can't run here")
    def test_leaks(self):
        leak = GOOD_MAKE
        d = self.make_project(leak, "write\nprintf\nmalloc\n")
        with open(os.path.join(d, "main.c"), "w") as fh:
            fh.write('#include <stdlib.h>\nint main(void){ char *p = malloc(42); p[0] = 1; return (p[0] - 1); }\n')
        r = self.by_key(p.check_project(d, "demo", run_args=[]))
        self.assertEqual(r["valgrind"]["status"], "fail")
        self.assertIn("leaks:42", r["valgrind"]["summary"])

    def test_broken_valgrind_is_not_a_pass(self):
        d = self.make_project(GOOD_MAKE, "write\nprintf\n")
        if p.valgrind_works():
            self.skipTest("valgrind works here")
        r = self.by_key(p.check_project(d, "demo", run_args=[]))
        self.assertNotEqual(r["valgrind"]["status"], "ok")

    def test_unknown_project_lists_functions(self):
        r = self.by_key(p.check_project(self.make_project(GOOD_MAKE), "demo"))
        self.assertEqual(r["functions"]["status"], "info")
        self.assertIn("putchar", r["functions"]["detail"])


class KeyTest(unittest.TestCase):
    def test_keys(self):
        self.assertEqual(p.project_key("cub3D"), "cub3d")
        self.assertEqual(p.project_key("Libft"), "libft")
        self.assertEqual(p.project_key("philo"), "philosophers")
        self.assertEqual(p.project_key("pipex_git"), "pipex")
        self.assertEqual(p.project_key("minishell-test"), "minishell")
        self.assertIsNone(p.project_key("random"))

    def test_runtime_symbols_are_ignored(self):
        self.assertTrue(p.matches("__printf_chk", p.RUNTIME))
        self.assertTrue(p.matches("mlx_init", p.ALLOWED["cub3d"]))
        self.assertFalse(p.matches("strcpy", p.ALLOWED["cub3d"]))

    def test_compiler_memset_is_to_check(self):
        self.assertIsNone(p.COMPILER_SUBS["memset"])

    def test_missing_dir(self):
        self.assertEqual(p.check_project("/nonexistent/x")["results"][0]["status"], "fail")


if __name__ == "__main__":
    unittest.main()
