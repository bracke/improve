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
    def test_inventory_recovers_only_exact_current_case(self):
        import json
        import tempfile
        from unittest.mock import patch
        inventory = api["inventory"]
        unit = "images"
        catalog = Path(__file__).with_name("model_coverage_cases.json").read_bytes()
        cases = json.loads(catalog)
        marker = cases[unit + "_marker"]
        before = "begin\n" + marker + "end;\n"
        after = before.replace(marker, cases[unit + "_insert"] + "\n" + marker)
        target = api["TARGETS"][unit]
        diff_bytes = "".join(api["difflib"].unified_diff(
            before.splitlines(True), after.splitlines(True), "a/" + str(target), "b/" + str(target))).encode()
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            spool, config = root / "spool", root / "config"
            spool.mkdir()
            config.mkdir()
            for flag in api["FLAGS"]:
                (config / flag).touch()
            (root / "isolated-assessment.enabled").touch()
            (root / target).parent.mkdir(parents=True)
            (root / target).write_text(before)
            launch = root / "launcher"
            launch.write_bytes(b"fixture")
            profile = root / "profile"
            profile.write_text(json.dumps(dict(root4=str(root), root3=str(Path(__file__).resolve().parents[1]),
                                               launcher_sha=api["sha"](launch.read_bytes()),
                                               coverage_cases_sha=api["sha"](catalog))))
            argv = ["test", str(profile), api["sha"](profile.read_bytes()), str(launch),
                    api["sha"](launch.read_bytes()), "", ""]
            first, second, current = [spool / (name * 64) for name in "abc"]
            for directory in (first, second, current):
                directory.mkdir()
            for directory in (first, second):
                (directory / "unverified.patch").write_bytes(diff_bytes)
            with patch.dict(inventory.__globals__, SPOOL=spool, CONFIG=config, LAUNCH=str(launch)), \
                    patch("sys.argv", argv), patch.object(Path, "cwd", return_value=root), \
                    patch("subprocess.check_output") as scan:
                scan.return_value = b"skip 4 stale evidence\n"
                self.assertEqual(inventory(), {})
                self.assertFalse((current / "unverified.patch").exists())
                scan.return_value = f"case 4 {current.name} images\n".encode()
                (root / target).write_text("different\n" + before)
                self.assertEqual(inventory(), {})
                (root / target).write_text(before)
                self.assertEqual(inventory(), {"4": [current.name]})
                self.assertEqual((current / "unverified.patch").read_bytes(), diff_bytes)
                self.assertFalse((current / "verification.json").exists())
                scan.return_value = f"pending 4 {current.name}\n".encode()
                self.assertEqual(inventory(), {"4": [current.name]})
                scan.return_value = b"pending 4 ../out\n"
                with self.assertRaises(ValueError):
                    inventory()
                self.assertEqual(scan.call_count, 5)

    def test_literal_insertions(self):
        target = Path("tests/src/example_cases.adb")
        verify = api["literal_rows"]
        for helper in ("Reject", "Rejects", "Refuse", "Check", "Expect_Rejected"):
            first = f'   {helper} ("before", "message");\n'
            before = ("procedure Example is\nbegin\n" + first + "end;\n").encode()

            def make_patch(row):
                new = before.replace(first.encode(), (first + row).encode())
                return "".join(api["difflib"].unified_diff(
                    before.decode().splitlines(True), new.decode().splitlines(True),
                    "a/" + str(target), "b/" + str(target))).encode()

            add = first.replace("before", 'an ""input""')
            good = make_patch(add)
            self.assertIn(add.encode(), verify(target, before, good))
            for bad in (good * 2, good.replace(b"tests/src/", b"src/"), good.replace(b"tests/", b"../"),
                        make_patch(first), make_patch(add * 2), make_patch(add.replace(helper, "Write")),
                        make_patch(add.replace(helper, "Must_Reject")), make_patch(add + "   null;\n"),
                        make_patch(add.replace("message", "../../path")),
                        make_patch(add.replace('"message"', "Read_File (Name)")),
                        good.replace(b" begin\n", b"-begin\n")):
                with self.assertRaises(ValueError):
                    verify(target, before, bad)

    def test_multi_step_and_named_blocks(self):
        target = Path("tests/src/case_tests.adb")
        check = api["assertion_blocks"]
        anchor = '   Assert (Codec.Is_Valid ("ok"), "valid");\n'
        block = '''   declare
      procedure Test_Edge is
         Input : constant String := "bad";
         Accepted : constant Boolean := Codec.Is_Valid (Input);
      begin
         Assert (not Accepted, "reject malformed input");
         Assert (Codec.Is_Valid ("good") and then not Codec.Is_Valid ("bad"), "independent calls");
      end Test_Edge;
   begin
      Test_Edge;
   end;
'''
        old = 'begin\n' + anchor + '   null;\n' * 9 + '   Expect (Text.Trim ("x") = "x", "plain");\nend;\n'
        second = '   Expect (Text.Trim (" y ") = "y", "spaces");\n'

        def patch(text, source=old):
            return "".join(api["difflib"].unified_diff(
                source.splitlines(True), text.splitlines(True), "a/" + str(target), "b/" + str(target))).encode()

        new = old.replace("end;\n", second + "end;\n").replace(anchor, anchor + block)
        self.assertEqual(check(target, old.encode(), patch(new)), new.encode())
        simple = '''   declare
      Input : constant String := "trial";
      Result : constant Boolean := Codec.Is_Valid (Input);
   begin
      Assert (Result = False, "unexpected acceptance");
   end;
'''
        for b in (simple, '   Assert (not Codec.Is_Valid ("bad"),\n           "bad input");\n'):
            text = old.replace(anchor, b + anchor)
            self.assertEqual(check(target, old.encode(), patch(text)), text.encode())
        for bad in (block.replace("Test_Edge;", "Different;"),
                    block.replace("      Test_Edge;\n", ""),
                    block.replace("not Accepted", "True"), block.replace("not Accepted", 'Codec.Is_Valid ("ok")'),
                    block.replace("Input);", "Other);"), block.replace("Input);", "42);"),
                    block.replace("Codec.Is_Valid", "Run"),
                    block.replace("bad", 'x"" & Run (Secret) & ""y').replace("not Accepted", "Read_File (Path)"),
                    block.replace("constant String", "String"),
                    block.replace("      Test_Edge;", "      Test_Edge; return;"),
                    block.replace("      Test_Edge;", "      Test_Edge; exception when others => null;"),
                    block + "   pragma Suppress (All_Checks);\n",
                    "   -- nothing tested\n", second):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                check(target, old.encode(), patch(old.replace(anchor, anchor + bad)))
        for bad in (new.replace(anchor, ""), new.replace("null;", "return;", 1)):
            with self.assertRaises(ValueError):
                check(target, old.encode(), patch(bad))
        for operation in ("Run", "Ada.Directories.Delete_File", "Spawn", "Read", "Write"):
            source = old.replace("Codec.Is_Valid", operation)
            test = source.replace("begin\n", "begin\n" + block.replace("Codec.Is_Valid", operation))
            with self.assertRaises(ValueError):
                check(target, source.encode(), patch(test, source))

    def test_generic_gain_requires_same_unit(self):
        old = api["report"](sample)
        ref = dict(old, covered="4", file_other_covered="3", **{"file_model_runner-tools_covered": "1"})
        candidate = dict(old, source_fingerprint="c" * 16, covered="5", file_other_covered="3")
        compare = api["measured_unit"]
        self.assertFalse(compare(old, ref, candidate)[1])
        candidate.update(covered="6", file_other_covered="4")
        self.assertEqual(compare(old, ref, candidate), ("other", True))
        self.assertFalse(compare(old, ref, candidate, "model_runner-tools")[1])
        with self.assertRaises(ValueError):
            compare(old, ref, dict(candidate, file_other_total="7"))

    def test_registered_project_isolation(self):
        import contextlib
        import io
        import tempfile
        from unittest.mock import patch

        verify = api["verify"]
        for project in "12345":
            with self.subTest(project=project), tempfile.TemporaryDirectory() as work:
                root = Path(work).resolve()
                flags = ("enrolled",)
                folder = root / ("1" * 64)
                folder.mkdir()
                relative = Path("tests/src/contract.adb")
                old = 'begin\n   Assert (Is_Valid ("ok"), "valid");\nend;\n'
                new = old.replace("end;", '   Assert (not Is_Valid ("bad"), "invalid");\nend;')
                diff = "".join(api["difflib"].unified_diff(old.splitlines(True), new.splitlines(True),
                                                            "a/" + str(relative), "b/" + str(relative)))
                (folder / "unverified.patch").write_text(diff)
                settings = {f"root{n}": str(root / str(n)) for n in range(1, 6)}
                settings.update(toolchain="b"*16, home=work, path="/usr/bin", quality=str(root / "quality"))
                for n in range(1, 6):
                    base = root / str(n)
                    (base / relative).parent.mkdir(parents=True)
                    (base / relative).write_text(old)
                    (base / "coverage").mkdir()
                    (base / api["REPORT"]).write_bytes(sample)
                for flag in (root / "isolated-assessment.enabled", root / "config/enrolled"):
                    flag.parent.mkdir(exist_ok=True)
                    flag.touch()
                digest = api["sha"](b"")
                for key in ("launcher_sha", "coverage_refresh_sha", "coverage_project_sha",
                            "coverage_report_sha", "quality_sha"):
                    settings[key] = digest
                for name in ("runner", "stage", "quality", api["LAUNCH"], "tools/phase12-coverage-refresh",
                             "tools/automatic_integration/coverage_report.gpr",
                             "tools/automatic_integration/qm_coverage_report.adb"):
                    path = root / "4" / name if name.startswith("tools/") else root / name
                    path.parent.mkdir(exist_ok=True, parents=True)
                    path.touch()
                profile = root / "profile"
                profile.write_text(api["json"].dumps(settings))
                args = ["verify", profile, api["sha"](profile.read_bytes()), root/"runner", digest, root/"stage", digest]

                def output(cmd, **kwargs):
                    if "--pending" in cmd:
                        self.assertEqual(cmd[-1], project)
                        return (folder.name + " " + "a"*16).encode()
                    self.assertEqual(cmd[-3], project)
                    self.assertEqual("PHASE12_RENDER_DEVICE" in kwargs["env"], project == "4")
                    data = sample
                    if cmd[-4] == "candidate":
                        data = sample.replace(b"a"*16, b"c"*16).replace(b"covered=3", b"covered=4")
                        data = data.replace(b"covered=1", b"covered=2")
                    return api["sha"](kwargs["input"]).encode() + b"\n" + data

                with contextlib.chdir(root / "4"), contextlib.redirect_stdout(io.StringIO()), \
                     patch.dict(verify.__globals__, CONFIG=root/"config", SPOOL=root), \
                     patch.object(api["sys"], "argv", args), patch.object(api["subprocess"], "check_output", output):
                    self.assertTrue(verify(project, flags))
                for n in "12345":
                    self.assertEqual((root/n/relative).read_text(), new if n == project else old)
                receipt = api["json"].loads((folder/"verification.json").read_bytes())
                self.assertEqual((receipt["project"], receipt["target"], receipt["accepted"]), (project, "other", True))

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
