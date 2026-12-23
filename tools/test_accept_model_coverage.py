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

    def test_reviewed_targets(self):
        cases = api["json"].loads(Path(__file__).with_name("model_coverage_cases.json").read_bytes())
        for unit, path in api["TARGETS"].items():
            anchor = cases[unit + "_marker"]
            block = cases[unit + "_insert"]
            old = "begin\n" + anchor + "\nend;\n"
            new = "begin\n" + block + "\n" + anchor + "\nend;\n"
            patch = "".join(api["difflib"].unified_diff(
                old.splitlines(True), new.splitlines(True), "a/" + str(path), "b/" + str(path))).encode()
            verify = api["reviewed_case"]
            with self.subTest(unit=unit):
                self.assertEqual(verify(unit, cases, old.encode(), patch), new.encode())
                self.assertEqual(verify(unit, cases, old.encode(), patch[:-1]), new.encode())
                for bad in (patch + b"+   null;\n", patch.replace(b"tests/src/", b"src/"), patch * 2,
                            patch[:-2], patch + b"\n", patch.replace(b"\n", b"\r\n")):
                    with self.assertRaises(ValueError):
                        verify(unit, cases, old.encode(), bad)
                with self.assertRaises(ValueError):
                    verify(unit, cases, new.encode(), patch)

    def test_model_literals(self):
        cases = api["json"].loads(Path(__file__).with_name("model_coverage_cases.json").read_bytes())
        samples = {
            "images": '      Expect_Refusal (Bytes_Of ("GIF87a"), "format");',
            "templates": '''   Check ("{{ 'zip'|upper }}", "ZIP");''',
            "conversation": '   Assert (Cv.Unescaped ("hi") = "hi", "plain input");',
        }
        for unit, line in samples.items():
            path = api["TARGETS"][unit]
            old = cases[unit + "_marker"] + "\n"
            for text in (line, line + " Abort_Test;", line.replace("(", "(Read_Secret & ", 1),
                         line + "\n   null;", line + "\n" + line):
                new = text + "\n" + old
                patch = "".join(api["difflib"].unified_diff(
                    old.splitlines(True), new.splitlines(True), "a/" + str(path), "b/" + str(path))).encode()
                verify = api["literal_case"]
                if text == line:
                    self.assertEqual(verify(unit, cases, old.encode(), patch), new.encode())
                else:
                    with self.assertRaises(ValueError):
                        verify(unit, cases, old.encode(), patch)

    def test_project_independent_gain(self):
        data = sample.replace(b"model_runner-tools", b"sample-codec") + b"excluded_driver=coverage-driver\n"
        extra = data.replace(b"a" * 16, b"c" * 16).replace(b"covered=3", b"covered=4")
        new = extra.replace(b"covered=2", b"covered=3")
        old = api["report"](data)
        self.assertTrue(api["gained"](old, api["report"](new), "sample-codec"))
        with self.assertRaises(ValueError):
            api["gained"](old, api["report"](new), "absent")
        with self.assertRaises(ValueError):
            api["gained"](old, api["report"](new.split(b"excluded_")[0]), "sample-codec")

    def test_target_gain(self):
        for unit in api["TARGETS"]:
            data = sample.replace(b"file_other", b"file_model_runner-" + unit.encode())
            old = api["report"](data)
            extra = data.replace(b"a" * 16, b"c" * 16).replace(b"covered=3", b"covered=4")
            self.assertTrue(api["improved"](old, api["report"](extra.replace(b"covered=1", b"covered=2")), unit))
            self.assertFalse(api["improved"](old, api["report"](extra.replace(b"covered=2", b"covered=3")), unit))
        with self.assertRaises(ValueError):
            api["improved"](old, old, "unknown")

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
