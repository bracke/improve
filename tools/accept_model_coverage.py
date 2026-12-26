#!/usr/bin/python3
"""Independent, opt-in installation of measured coverage tests for registered projects."""
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

TARGET = Path("tests/src/tests-coverage_cases-memory_and_tool_contracts.adb")
REPORT = Path("coverage/gcov-summary.txt")
MARKER = "   Tp.Close (Template);\n   Tools.Close (Offered);\n"
CONFIG = Path.home() / ".config/quality-manager/automatic"
SPOOL = Path.home() / ".local/share/quality-manager/coverage-candidates"
LAUNCH = "tools/phase12-run"
FLAGS = ("enabled", "coverage-enabled", "integration-enabled",
         "model-runner-proposals.enabled", "model-runner-tests.enabled")
LITERAL = r'"(?:[^"\r\n]|"")*"'
PADDING = r" & String'\(1 \.\. Tools.Max_Definition_Bytes - [1-9][0-9]{0,3} => 'x'\) & "
READ = re.compile(r"   Tools\.Read \(Offered, " + LITERAL + "(?:" + PADDING + LITERAL + r")?, Status\);")
ASSERT = re.compile(r"   Assert \((?:Status\.Code = E\.Tools_[A-Za-z_]+|E\.Is_Ok \(Status\)"
                    r"|Tools\.Count \(Offered\) = [0-9]{1,3}), " + LITERAL + r"\);")


def need(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path, limit=262144):
    need(path.resolve() == path.absolute() and path.is_file() and path.stat().st_size <= limit,
         f"unsafe input {path}")
    return path.read_bytes()


def same_diff(expected, patch):
    # GNAT.Expect can consume the final LF during command capture.
    # Preserve the reservation bytes and compare every other byte exactly.
    return expected.encode() == (patch if patch.endswith(b"\n") else patch + b"\n")


def proposal(before, patch):
    # Reconstruct a single insertion. No deletion, registration, arbitrary
    # statement, renamed file or additional hunk can reach the compiler.
    old = before.decode()
    lines = [line[1:] for line in patch.decode("ascii").splitlines()[2:] if line.startswith("+")]
    need(old.count(MARKER) == 1 and 2 <= len(lines) <= 24, "unexpected test shape")
    calls = 0
    checked = True
    for line in lines:
        need(line.isprintable() and len(line) <= 512, "invalid line")
        if READ.fullmatch(line):
            need(checked, "unchecked input")
            checked = False
            calls += 1
        else:
            need(calls and ASSERT.fullmatch(line), "statement outside parser test grammar")
            checked = True
    need(calls and checked, "missing parser assertion")
    block = "\n".join(lines) + "\n"
    need(block not in old, "duplicate test")
    new = old.replace(MARKER, block + MARKER, 1)
    expected = "".join(difflib.unified_diff(old.splitlines(True), new.splitlines(True),
                                            "a/" + str(TARGET), "b/" + str(TARGET)))
    need(same_diff(expected, patch), "unexpected diff")
    # Only wrap at a validated concatenation boundary outside a string.
    # Preserve the exported bytes as evidence and test the rendered bytes.
    formatted = []
    for line in lines:
        if len(line) > 120 and READ.fullmatch(line):
            parts = re.fullmatch(r"(   Tools\.Read \(Offered, " + LITERAL + ")(" + PADDING
                                 + ")(" + LITERAL + r", Status\);)", line)
            need(parts, "cannot safely format long parser input")
            formatted.extend([parts[1], "     " + parts[2].strip()[:-2], "     & " + parts[3]])
        else:
            formatted.append(line)
    need(all(len(line) <= 120 for line in formatted), "line too long")
    rendered = "\n".join(formatted) + "\n"
    need(rendered not in old, "duplicate formatted test")
    return old.replace(MARKER, rendered + MARKER, 1).encode()


TARGETS = {
    "images": Path("tests/src/tests-vision_cases.adb"),
    "templates": Path("tests/src/tests-coverage_cases-template_value_contracts.adb"),
    "conversation": TARGET,
}


def reviewed_case(unit, catalog, before, patch):
    target = TARGETS[unit]
    need(catalog[unit + "_target"] == str(target), "unexpected test file")
    old = before.decode()
    marker = catalog[unit + "_marker"]
    block = catalog[unit + "_insert"]
    need(marker and old.count(marker) == 1 and block not in old, "duplicate or stale test")
    need(0 < len(block) <= 4096 and all(0 < len(line) <= 120 and line.isprintable()
                                      for line in block.split("\n")), "invalid test lines")
    new = old.replace(marker, block + "\n" + marker, 1)
    expected = "".join(difflib.unified_diff(
        old.splitlines(True), new.splitlines(True), "a/" + str(target), "b/" + str(target)))
    need(same_diff(expected, patch), "proposal differs from the pinned test")
    return new.encode()


RULES = {
    # Only finite expressions over literals and existing fixture values.
    "templates": re.compile(
        r"   Check \(" + r'''"{{ [a-zA-Z0-9_.'|,\[\]() :+-]{1,72} }}"''' + ", " + LITERAL
        + r"(?:, E\.Template_[A-Za-z_]+)?\);"),
    "conversation": re.compile(
        r"   Assert \(Cv\.Unescaped \(" + LITERAL + r"\) = " + LITERAL + ", " + LITERAL + r"\);"),
    "images": re.compile(
        r"      Expect_Refusal \(Bytes_Of \(" + LITERAL + r'\), "(?:format|(?:ppm|png) [a-z ]+)"\);'),
}


def literal_case(unit, catalog, before, patch):
    lines = [line[1:] for line in patch.decode("ascii").splitlines()[2:] if line.startswith("+")]
    need(1 <= len(lines) <= 16 and len(set(lines)) == len(lines), "invalid case count")
    for line in lines:
        need(len(line) <= 120 and RULES[unit].fullmatch(line) and line.encode() not in before,
             "outside literal test grammar")
    return reviewed_case(unit, {**catalog, unit + "_insert": "\n".join(lines)}, before, patch)


# Admit literal rows beside an existing test of the same shape. Never
# infer permission to introduce a new call or executable expression.
TEST_FILE = re.compile(r"tests/src/[a-z][a-z0-9_-]*\.adb")
ROW = re.compile(r" +(?:Rejects?|Refuses?|Refused|Rejected|Must_Reject|Must_Refuse|"
                 r"Expect_Rejected|Expect_Refusal|Expect_Error|Reject_Response|Check)"
                 r" \(" + LITERAL + r"(?:, (?:" + LITERAL + r"|[0-9]{1,6})){0,4}\);")


def test_path(patch):
    header = patch.split(b"\n", 1)[0].decode("ascii")
    need(header.startswith("--- a/") and TEST_FILE.fullmatch(header[6:]), "invalid test path")
    return Path(header[6:])


def literal_rows(target, before, patch):
    need(test_path(patch) == target, "different test file")
    lines = patch.decode().splitlines()
    need(len(lines) > 3, "missing hunk")
    hunk = re.fullmatch(r"@@ -([1-9][0-9]*)(?:,\d+)? \+\d+(?:,\d+)? @@", lines[2])
    need(hunk, "invalid hunk")
    old = before.decode().splitlines(True)
    pos = int(hunk[1]) - 1
    additions = []
    for line in lines[3:]:
        if line.startswith("+"):
            additions.append(line[1:])
        elif not additions:
            pos += 1
    need(0 <= pos <= len(old) and 1 <= len(additions) <= 16 and len(set(additions)) == len(additions),
         "invalid insertion")
    adjacent = [s.rstrip("\n") for s in old[max(0, pos - 1):pos + 1]]
    for line in additions:
        need(len(line) <= 120 and line.isascii() and line.isprintable() and ROW.fullmatch(line)
             and line + "\n" not in old, "invalid literal test")
        need(not any(c in line for c in ("/", "\\", "..", chr(96), "$", "; ")), "unsafe literal")
        shape = re.sub(LITERAL, '""', line)
        need(any(ROW.fullmatch(s) and re.sub(LITERAL, '""', s) == shape for s in adjacent),
             "no matching adjacent test")
    new = old[:pos] + [s + "\n" for s in additions] + old[pos:]
    expected = "".join(difflib.unified_diff(old, new, "a/" + str(target), "b/" + str(target)))
    need(same_diff(expected, patch), "unexpected diff")
    return "".join(new).encode()


# A witness is a complete assertion already in the test. Match both the
# function and the literal argument types. No project names or file maps.
NAME = r"[A-Za-z][A-Za-z0-9_]*"
QUALIFIED = NAME + r"(?:\." + NAME + r")*"
SCALAR = rf"(?:{LITERAL}|[0-9]{{1,6}}|True|False)"
WITNESS = re.compile(
    rf" +(?P<assert>Assert|Expect) *\( *(?:not +)?(?P<call>{QUALIFIED}) *\("
    rf" *(?P<args>{SCALAR}(?: *, *{SCALAR})*) *\) *(?:(?:=|/=|<=|>=|<|>) *{SCALAR})? *, *{LITERAL} *\);",
    re.I)
# An assertion can itself run an external command. Restrict new inputs
# to existing predicate, conversion and text operations.
QUERY = re.compile(r"(?:Is|Has|Safe|Valid|Validate|Normalize|Normalise|Parse|Match|Matches|"
                   r"Conforms|Against|Trim|Bounded|Pad|Fit|Starts_With|Ends_With|"
                   r"Recognise|Recognize|Unescaped|Escaped|Syntax_Of|Text_Of|Allows)(?:_\w+)?", re.I)
TOKEN = re.compile(rf"{LITERAL}|{QUALIFIED}|[0-9]{{1,6}}|:=|/=|<=|>=|[(),;:=<>]")


def scalar(token):
    if token.startswith('"'):
        return "string"
    if token.isdigit():
        return "integer"
    if token.lower() in ("true", "false"):
        return "boolean"
    return None


def witnesses(old, pos):
    # Only look immediately across an insertion boundary, never through
    # another statement, comment, or subprogram.
    for width in range(1, 7):
        for start in (pos - width, pos):
            if start < 0 or start + width > len(old):
                continue
            line = " ".join(s.rstrip("\n") for s in old[start:start + width])
            if not line.isascii() or len(line) > 720:
                continue
            match = WITNESS.fullmatch(line)
            if match and QUERY.fullmatch(match["call"].split(".")[-1]):
                args = tuple(scalar(t) for t in TOKEN.findall(match["args"]) if t != ",")
                yield match["assert"].lower(), match["call"].lower(), args


def check_block(old, pos, lines):
    need(1 <= len(lines) <= 64 and all(len(s) <= 120 and s.isascii() and s.isprintable()
                                      for s in lines), "invalid test block")
    trusted = set(witnesses(old, pos))
    need(trusted, "missing adjacent assertion")
    code = " ".join(s for s in lines if not s.lstrip().startswith("--"))
    tokens = []
    offset = 0
    while offset < len(code):
        if code[offset] == " ":
            offset += 1
            continue
        token = TOKEN.match(code, offset)
        need(token, "unexpected Ada token")
        value = token[0]
        if value.startswith('"'):
            need(not any(c in value for c in ("..", "\\", "$", chr(96))), "unsafe string")
            need(not value.startswith('"/'), "absolute path")
        else:
            value = value.lower()
        tokens.append(value)
        offset = token.end()
    index = 0
    locals_ = {}
    computed = set()
    observed = set()
    reserved = {name.split(".")[0] for _, name, _ in trusted} | {"assert", "expect", "true", "false"}

    def peek():
        return tokens[index] if index < len(tokens) else ""

    def take(expected=None):
        nonlocal index
        value = peek()
        need(value and (expected is None or value == expected), "unexpected test syntax")
        index += 1
        return value

    def constant():
        name = take()
        need(re.fullmatch(NAME, name) and name not in reserved and name not in locals_, "invalid local")
        take(":")
        take("constant")
        kind = take()
        need(kind in ("string", "boolean", "natural", "positive", "integer"), "unsupported type")
        take(":=")
        if scalar(peek()):
            actual = scalar(take())
            need(actual == kind or (actual == "integer" and kind in ("natural", "positive")), "wrong type")
        else:
            call()
            computed.add(name)
        take(";")
        locals_[name] = kind if kind not in ("natural", "positive") else "integer"

    def call(assertion=None):
        name = take()
        take("(")
        args = []
        while True:
            arg = take()
            kind = scalar(arg) or locals_.get(arg)
            need(kind and arg not in computed, "unexpected argument")
            args.append(kind)
            if peek() != ",":
                break
            take(",")
        take(")")
        need(any((not assertion or check == assertion) and name == func and tuple(args) == types
                 for check, func, types in trusted), "unwitnessed call")

    def condition(assertion):
        if peek() == "not":
            take()
        if peek() in computed:
            observed.add(take())
        else:
            call(assertion)
        if peek() in ("=", "/=", "<", ">", "<=", ">="):
            take()
            rhs = take()
            need(scalar(rhs) or (rhs in locals_ and rhs not in computed), "invalid expectation")

    block = peek() == "declare"
    procedure = None
    if block:
        take()
        if peek() == "procedure":
            take()
            procedure = take()
            need(re.fullmatch(r"test_[a-z][a-z0-9_]*", procedure) and procedure not in reserved,
                 "invalid test procedure")
            reserved.add(procedure)
            take("is")
        while peek() != "begin":
            constant()
        take("begin")
    count = 0
    while peek() in ("assert", "expect"):
        assertion = take()
        need(any(check == assertion for check, _, _ in trusted), "unknown assertion")
        take("(")
        condition(assertion)
        while peek() in ("and", "or"):
            take("then" if take() == "and" else "else")
            condition(assertion)
        take(",")
        message = take()
        need(scalar(message) == "string" and len(message) > 2, "missing diagnostic")
        take(")")
        take(";")
        count += 1
    need(count and observed == computed, "missing assertion on a result")
    if procedure:
        take("end")
        take(procedure)
        take(";")
        take("begin")
        take(procedure)
        take(";")
    if block:
        take("end")
        take(";")
    need(not peek(), "unexpected statement")


def assertion_blocks(target, before, patch):
    need(test_path(patch) == target, "different test file")
    old = before.decode().splitlines(True)
    new = old.copy()
    pos = None
    added = []
    shift = 0

    def insert():
        nonlocal shift
        if added:
            check_block(old, pos, added)
            block = [s + "\n" for s in added]
            need("".join(block).encode() not in before, "duplicate test block")
            new[pos+shift:pos+shift] = block
            shift += len(block)
            added.clear()

    for line in patch.decode().splitlines()[2:]:
        if line.startswith("+"):
            need(pos is not None, "missing hunk")
            added.append(line[1:])
            continue
        insert()
        if line.startswith(" "):
            need(pos is not None and pos < len(old), "invalid context")
            pos += 1
        else:
            hunk = re.fullmatch(r"@@ -([1-9][0-9]*)(?:,\d+)? \+\d+(?:,\d+)? @@", line)
            need(hunk and (pos is None or int(hunk[1]) > pos), "invalid hunk")
            pos = int(hunk[1]) - 1
            need(pos < len(old), "invalid offset")
    insert()
    need(0 < shift <= 128 and len("".join(new).encode()) <= 524288, "invalid test size")
    expected = "".join(difflib.unified_diff(old, new, "a/" + str(target), "b/" + str(target)))
    need(same_diff(expected, patch), "unexpected diff")
    return "".join(new).encode()


def measured_unit(old, reference, new, required=None):
    # Attribute a generic test to the same improving unit in both comparisons.
    units = sorted(k[5:-6] for k in old if k.startswith("file_") and k.endswith("_total"))
    need(units and (required is None or required in units), "missing production unit")
    choices = [required] if required else units
    for baseline in (old, reference):
        gained(baseline, new, choices[0])  # validates the entire inventory

    def gain(unit):
        key = "file_" + unit + "_covered"
        return int(new[key]) - max(int(reference[key]), int(old[key]))

    unit = max(choices, key=gain)
    return unit, gain(unit) > 0 and int(new["covered"]) > max(int(old["covered"]), int(reference["covered"]))


def report(data):
    rows = [s.split("=", 1) for s in data.decode("ascii").splitlines() if s]
    info = dict(rows)
    need(len(info) == len(rows) and info["complete"] == "true"
         and info["inventory"] == "gcov-production-lines-v3", "invalid coverage header")
    for key in ("source_fingerprint", "toolchain_fingerprint"):
        need(re.fullmatch("[0-9a-f]{16}", info[key]), "invalid identity")
    units = {k[:-6] for k in info if k.endswith("_total") and k.startswith("file_")}
    keys = {"complete", "inventory", "covered", "total", "source_fingerprint", "toolchain_fingerprint"}
    for unit in units:
        need(re.fullmatch(r"file_[a-zA-Z0-9_-]+", unit), "invalid unit name")
        keys.update((unit + "_covered", unit + "_total"))
    keys.update(k for k in info if k.startswith("excluded_") and info[k] == "coverage-driver")
    need(units and info.keys() == keys, "invalid inventory")
    for unit in units:
        need(0 <= int(info[unit + "_covered"]) <= int(info[unit + "_total"]), "invalid counts")
    for count in ("covered", "total"):
        need(sum(int(info[u + "_" + count]) for u in units) == int(info[count]), "inconsistent totals")
    return info


def gained(old, new, unit):
    """Compare project and production unit counts across matching gcov inventories."""
    key = "file_" + unit + "_covered"
    need(key in old, "missing target evidence")
    need(old.keys() == new.keys() and old["toolchain_fingerprint"] == new["toolchain_fingerprint"]
         and old["source_fingerprint"] != new["source_fingerprint"]
         and all(old[k] == new[k] for k in old if k.endswith("_total")), "incomparable measurement")
    need(all(old[k] == new[k] for k in old if k.startswith("excluded_")), "changed exclusions")
    return int(new["covered"]) > int(old["covered"]) and int(new[key]) > int(old[key])


def improved(old, new, unit="tools"):
    need(unit == "tools" or unit in TARGETS, "unsupported coverage target")
    return gained(old, new, "model_runner-" + unit)


def publish(path, data, mode=0o600):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        temp = Path(out.name)
        try:
            out.write(data)
            out.flush()
            os.fchmod(out.fileno(), mode)
            os.fsync(out.fileno())
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def verify(project, flags):
    _, profile, pin, runner, runner_sha, stage, stage_sha = sys.argv
    profile, runner, stage = map(Path, (profile, runner, stage))
    raw = read(profile)
    need(sha(raw) == pin, "unexpected profile")
    settings = json.loads(raw)
    root = Path(settings["root" + project])
    report_path = root / REPORT
    need(Path.cwd() == Path(settings["root4"]) and root.is_absolute() and root.resolve() == root,
         "wrong enrollment")
    pins = {profile: pin, runner: runner_sha, stage: stage_sha,
            Path(LAUNCH): settings["launcher_sha"],
            Path("tools/phase12-coverage-refresh"): settings["coverage_refresh_sha"],
            Path("tools/automatic_integration/coverage_report.gpr"): settings["coverage_project_sha"],
            Path("tools/automatic_integration/qm_coverage_report.adb"): settings["coverage_report_sha"]}

    catalog_path = Path(settings["root3"]) / "tools/model_coverage_cases.json"
    if project == "5":
        pins[Path(settings["quality"])] = settings["quality_sha"]
    if project == "4" and "coverage_cases_sha" in settings:
        pins[catalog_path] = settings["coverage_cases_sha"]

    def current():
        read(CONFIG.parent / "isolated-assessment.enabled")
        for flag in flags:
            read(CONFIG / flag)
        for path, digest in pins.items():
            need(sha(read(path, 256 << 20)) == digest, f"changed {path}")
        return subprocess.check_output([LAUNCH, runner, "--pending", profile, pin, project]).decode().strip()

    pending = current()
    if not pending:
        print("Coverage selection changed before verification for project", project)
        return
    job, source, *extra = pending.split()
    need(not extra or (len(extra) == 1 and extra[0] in TARGETS and catalog_path in pins), "invalid case")
    unit = extra[0] if extra else None
    need(re.fullmatch("[0-9a-f]{64}", job), "invalid reservation")
    folder = SPOOL / job
    receipt = folder / "verification.json"
    if receipt.exists():
        return
    path = folder / "unverified.patch"
    patch = read(path)
    try:
        relative = test_path(patch)
    except ValueError as exc:
        print("Retained for review:", exc)
        return
    target = root / relative
    if not target.is_file():
        print("Only existing test bodies are eligible", relative)
        return
    before, baseline = read(target, 524288), read(report_path)
    old = report(baseline)
    if project == "4":
        need("file_model_runner-tools_total" in old and not any(k.startswith("excluded_") for k in old),
             "unexpected Model Runner inventory")
    need(old["source_fingerprint"] == source, "report and assessment disagree")
    need(old["toolchain_fingerprint"] == settings["toolchain"], "wrong toolchain")
    try:
        if extra:
            need(relative == TARGETS[unit], "wrong case target")
            raw_cases = read(catalog_path)
            need(sha(raw_cases) == pins[catalog_path], "changed test definitions")
            after = reviewed_case(unit, json.loads(raw_cases), before, patch)
        else:
            try:
                try:
                    after = assertion_blocks(relative, before, patch)
                    if project == "4":
                        unit = next((name for name, path in TARGETS.items() if relative == path), None)
                except ValueError:
                    need(project != "4" or relative not in TARGETS.values(), "use the specific test grammar")
                    after = literal_rows(relative, before, patch)
            except ValueError:
                need(project == "4", "outside literal test grammar")
                if relative == TARGET and b"+   Tools.Read (" in patch:
                    after = proposal(before, patch)
                    unit = "tools"
                else:
                    unit = next((name for name, path in TARGETS.items() if relative == path), None)
                    need(unit and catalog_path in pins, "unsupported test helper")
                    raw_cases = read(catalog_path)
                    need(sha(raw_cases) == pins[catalog_path], "changed test definitions")
                    after = literal_case(unit, json.loads(raw_cases), before, patch)
    except ValueError as exc:
        print("Outside automatic test scope, retained for review:", exc)
        return
    print("Independently testing", job, flush=True)
    def measure(content, mode):
        output = subprocess.check_output(
            [LAUNCH, "/bin/bash", stage, source, settings["toolchain"],
             settings["coverage_refresh_sha"], relative, mode, project, runner, settings["quality"]], input=content,
            env={"HOME": settings["home"], "PATH": settings["path"], "LANG": "C.UTF-8",
                 **({"PHASE12_RENDER_DEVICE": "/dev/dri/renderD128"} if project == "4" else {})})
        digest, data = output.split(b"\n", 1)
        need(digest.decode() == sha(content) and len(data) <= 262144, "unexpected tested content")
        return report(data), data

    # A portable report may lack device counters. Compare like with like.
    reference, reference_data = measure(before, "reference")
    need(reference["source_fingerprint"] == source, "reference source changed")
    new, data = measure(after, "candidate")
    unit, accept = measured_unit(old, reference, new, "model_runner-" + unit if unit else None)
    need(current() == pending and read(path) == patch and read(report_path) == baseline and read(target, 524288) == before,
         "proposal or inputs changed during verification")
    result = dict(job=job, patch=sha(patch), source=old["source_fingerprint"],
                  candidate=new["source_fingerprint"], tested=sha(after), report=sha(data),
                  project=project, test=str(relative), target=unit, reference_report=sha(reference_data), previous=int(old["covered"]),
                  before=int(reference["covered"]), after=int(new["covered"]), total=int(new["total"]),
                  unit_before=int(reference["file_" + unit + "_covered"]),
                  unit_after=int(new["file_" + unit + "_covered"]),
                  suite=("sandbox+interactive+snapshots+device+confinement" if project == "4"
                         else "project coverage suite"), accepted=accept)
    if accept:
        prior = report_path.parent / ("prior-" + sha(baseline)[:12] + ".txt")
        if prior.exists():
            need(read(prior) == baseline, "prior report collision")
        else:
            publish(prior, baseline)
        need(read(target, 524288) == before, "concurrent edit")
        publish(target, after, target.stat().st_mode & 0o777)
        # Quality Manager detects a stale report and refreshes it even if
        # interrupted between the two atomic replacements.
        publish(report_path, data)
    publish(receipt, (json.dumps(result, sort_keys=True) + "\n").encode())
    print(json.dumps(result))
    return True


def backlog():
    """Index unfinished reservations without treating a directory as a patch."""
    groups = {}
    incomplete = []
    for folder in sorted(SPOOL.iterdir()):
        if not re.fullmatch("[0-9a-f]{64}", folder.name):
            continue
        need(folder.is_dir() and folder.resolve() == folder.absolute(), "unsafe reservation")
        if (folder / "verification.json").exists():
            continue
        path = folder / "unverified.patch"
        if not path.exists():
            incomplete.append(folder.name)
            continue
        groups.setdefault(sha(read(path, 1 << 20)), []).append(folder.name)
    return groups, incomplete


def reconcile(rows, groups, incomplete, restore):
    """Match only current authorized IDs. A digest groups identical bytes, never authority."""
    pending = {}
    cases = []
    reasons = {}
    for line in rows.splitlines():
        kind, project, value = line.split(" ", 2)
        need(project in ("1", "2", "3", "4", "5"), "unknown project")
        if kind == "skip":
            reasons[project] = value
        elif kind == "pending":
            need(re.fullmatch("[0-9a-f]{64}", value), "invalid pending job")
            pending.setdefault(project, []).append(value)
        else:
            job, unit = value.split()
            need(kind == "case" and project == "4" and unit in TARGETS
                 and re.fullmatch("[0-9a-f]{64}", job), "invalid case reservation")
            cases.append((job, unit))
    for job, unit in cases:
        if "4" not in pending and groups:
            key = restore(job, unit, groups)
            if key:
                groups[key].append(job)
                pending["4"] = [job]
                if job in incomplete:
                    incomplete.remove(job)
    current = {job for jobs in pending.values() for job in jobs}
    for key, jobs in groups.items():
        matches = sorted(current.intersection(jobs))
        print("Coverage patch", key[:12], "reservations", len(jobs),
              "current " + ",".join(matches) if matches else "retained, no current authorization")
    for job in incomplete:
        print("Interrupted coverage reservation", job, "eligible for regeneration when current")
    for project, reason in reasons.items():
        if project not in pending:
            print("Coverage project", project, reason)
    return pending


def inventory():
    groups, incomplete = backlog()
    if not groups and not incomplete:
        print("No unfinished coverage reservations")
        return {}
    _, profile, pin, runner, runner_sha, _, _ = sys.argv
    raw = read(Path(profile))
    need(sha(raw) == pin and sha(read(Path(runner), 256 << 20)) == runner_sha, "changed inventory inputs")
    settings = json.loads(raw)
    need(Path.cwd() == Path(settings["root4"]) and sha(read(Path(LAUNCH))) == settings["launcher_sha"],
         "wrong coverage launcher")
    rows = subprocess.check_output([LAUNCH, runner, "--pending", profile, pin, "all"]).decode()

    def restore(job, unit, groups):
        # A previous patch can only be reused if the enrolled case would produce
        # that exact diff today. Never copy a receipt or execute old patch text.
        if not all((CONFIG / flag).is_file() for flag in FLAGS):
            return
        read(CONFIG.parent / "isolated-assessment.enabled")
        raw_cases = read(Path(settings["root3"]) / "tools/model_coverage_cases.json")
        need(sha(raw_cases) == settings["coverage_cases_sha"], "changed coverage cases")
        catalog = json.loads(raw_cases)
        before = read(Path(settings["root4"]) / TARGETS[unit], 524288)
        for key, jobs in groups.items():
            previous = read(SPOOL / jobs[0] / "unverified.patch", 1 << 20)
            need(sha(previous) == key, "proposal changed")
            try:
                reviewed_case(unit, catalog, before, previous)
            except ValueError:
                continue
            folder = SPOOL / job
            folder.mkdir(mode=0o700, exist_ok=True)
            need(folder.resolve() == folder.absolute() and not (folder / "verification.json").exists()
                 and not (folder / "unverified.patch").exists(), "reservation changed")
            publish(folder / "unverified.patch", previous)
            print("Rebound exact reviewed coverage case", unit, "to", job)
            return key

    return reconcile(rows, groups, incomplete, restore)


def run():
    pending = inventory()
    # Keep one full comparison per coordinator turn. Each project has
    # its own enrollment and can be disabled independently.
    failures = []
    for project in ("1", "2", "3", "5", "4"):
        flags = FLAGS if project == "4" else (*FLAGS[:3], "coverage-project-" + project + ".enabled")
        if project not in pending or not all((CONFIG / flag).is_file() for flag in flags):
            continue
        try:
            if verify(project, flags):
                break
        except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as exc:
            print("Verification deferred for project", project, exc, file=sys.stderr)
            failures.append(project)
    need(not failures, "verification deferred for " + ", ".join(failures))


if __name__ == "__main__":
    run()
