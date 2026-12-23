"""Run with python3 -IB tools/test_accept_model_coverage.py."""
from pathlib import Path
import runpy
import unittest

api = runpy.run_path(str(Path(__file__).with_name("accept_model_coverage.py")))
before = ("begin\n" + api["MARKER"] + "end;\n").encode()
block = ('   Tools.Read (Offered, "[1]", Status);\n'
         '   Assert (Status.Code = E.Tools_Not_An_Object, "expected object");\n')
sample = b"""covered=3
total=10
complete=true
inventory=gcov-production-lines-v3
source_fingerprint=aaaaaaaaaaaaaaaa
toolchain_fingerprint=bbbbbbbbbbbbbbbb
file_model_runner-tools_covered=2
file_model_runner-tools_total=6
file_other_covered=1
file_other_total=4
"""


def diff(text):
    new = before.replace(b"begin\n", b"begin\n" + text.encode())
    return "".join(api["difflib"].unified_diff(
        before.decode().splitlines(True), new.decode().splitlines(True),
        "a/" + str(api["TARGET"]), "b/" + str(api["TARGET"]))).encode()


class Acceptance(unittest.TestCase):
    def test_scoped(self):
        self.assertIn(block.encode(), api["proposal"](before, diff(block)))

    def test_unsafe(self):
        for bad in (diff(block) * 2, diff(block).replace(b"tests/src/", b"src/"),
                    diff(block.replace("Status);", "Status); Abort_Test;")),
                    diff(block.replace("[1]", '" & Read_Secret & "')),
                    diff(block.replace("expected object", '" & Read_Secret & "')),
                    diff(block + "   return;\n"), diff(block.splitlines(True)[0]),
                    diff(block).replace(b" begin\n", b"-begin\n")):
            with self.subTest(patch=bad), self.assertRaises(ValueError):
                api["proposal"](before, bad)

    def test_evidence(self):
        report, improved = api["report"], api["improved"]
        old = report(sample)
        new = sample.replace(b"a" * 16, b"c" * 16).replace(b"covered=3", b"covered=4")
        self.assertTrue(improved(old, report(new.replace(b"covered=2", b"covered=3"))))
        self.assertFalse(improved(old, report(new.replace(b"covered=1", b"covered=2"))))
        self.assertFalse(improved(old, report(sample.replace(b"a" * 16, b"c" * 16))))
        for bad in (new, sample + sample, sample.replace(b"true", b"false"),
                    sample.replace(b"total=6", b"total=5")):
            with self.assertRaises(ValueError):
                report(bad)
        with self.assertRaises(ValueError):
            improved(old, old)
        with self.assertRaises(ValueError):
            improved(old, report(sample.replace(b"a" * 16, b"c" * 16).replace(b"b" * 16, b"d" * 16)))


if __name__ == "__main__":
    unittest.main()
