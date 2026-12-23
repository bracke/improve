#!/usr/bin/python3
"""Independent, opt-in installation of measured Model Runner tests."""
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


def run():
    _, profile, pin, runner, runner_sha, stage, stage_sha = sys.argv
    profile, runner, stage = map(Path, (profile, runner, stage))
    raw = read(profile)
    need(sha(raw) == pin, "unexpected profile")
    settings = json.loads(raw)
    root = Path.cwd()
    need(root == Path(settings["root4"]) and settings["model_runner_proposals"] == "tests-only-v1",
         "wrong enrollment")
    pins = {profile: pin, runner: runner_sha, stage: stage_sha,
            Path(LAUNCH): settings["launcher_sha"],
            Path("tools/phase12-coverage-refresh"): settings["coverage_refresh_sha"],
            Path("tools/automatic_integration/coverage_report.gpr"): settings["coverage_project_sha"],
            Path("tools/automatic_integration/qm_coverage_report.adb"): settings["coverage_report_sha"]}

    catalog_path = Path(settings["root3"]) / "tools/model_coverage_cases.json"
    if "coverage_cases_sha" in settings:
        pins[catalog_path] = settings["coverage_cases_sha"]

    def current():
        read(CONFIG.parent / "isolated-assessment.enabled")
        for flag in FLAGS:
            read(CONFIG / flag)
        for path, digest in pins.items():
            need(sha(read(path, 256 << 20)) == digest, f"changed {path}")
        return subprocess.check_output([LAUNCH, runner, "--pending", profile, pin, ""]).decode().strip()

    pending = current()
    if not pending:
        print("No current Model Runner proposal")
        return
    job, source, *extra = pending.split()
    need(not extra or (len(extra) == 1 and extra[0] in TARGETS and catalog_path in pins), "invalid case")
    unit = extra[0] if extra else "tools"
    target = TARGETS[unit] if extra else TARGET
    need(re.fullmatch("[0-9a-f]{64}", job), "invalid reservation")
    folder = SPOOL / job
    receipt = folder / "verification.json"
    if receipt.exists():
        return
    path = folder / "unverified.patch"
    patch = read(path)
    literal = False
    if not extra and catalog_path in pins:
        for family, candidate_target in TARGETS.items():
            if patch.startswith(("--- a/" + str(candidate_target) + "\n").encode()) and (
                    family != "conversation" or b"+   Assert (Cv.Unescaped (" in patch):
                unit, target, literal = family, candidate_target, True
                break
    before, baseline = read(target, 524288), read(REPORT)
    old = report(baseline)
    need("file_model_runner-tools_total" in old and not any(k.startswith("excluded_") for k in old),
         "unexpected Model Runner inventory")
    need(old["source_fingerprint"] == source, "report and assessment disagree")
    need(old["toolchain_fingerprint"] == settings["toolchain"], "wrong toolchain")
    try:
        if extra or literal:
            raw_cases = read(catalog_path)
            need(sha(raw_cases) == pins[catalog_path], "changed test definitions")
            check = literal_case if literal else reviewed_case
            after = check(unit, json.loads(raw_cases), before, patch)
        else:
            after = proposal(before, patch)
    except ValueError as exc:
        print("Outside automatic test scope, retained for review:", exc)
        return
    print("Independently testing", job, flush=True)
    def measure(content, mode):
        output = subprocess.check_output(
            [LAUNCH, "/bin/bash", stage, source, settings["toolchain"],
             settings["coverage_refresh_sha"], target, mode], input=content,
            env={"HOME": settings["home"], "PATH": settings["path"], "LANG": "C.UTF-8",
                 "PHASE12_RENDER_DEVICE": "/dev/dri/renderD128"})
        digest, data = output.split(b"\n", 1)
        need(digest.decode() == sha(content) and len(data) <= 262144, "unexpected tested content")
        return report(data), data

    # A portable report may lack device counters. Compare like with like.
    reference, reference_data = measure(before, "reference")
    need(reference["source_fingerprint"] == source, "reference source changed")
    new, data = measure(after, "candidate")
    accept = improved(reference, new, unit) and improved(old, new, unit)
    need(current() == pending and read(path) == patch and read(REPORT) == baseline and read(target, 524288) == before,
         "proposal or inputs changed during verification")
    result = dict(job=job, patch=sha(patch), source=old["source_fingerprint"],
                  candidate=new["source_fingerprint"], tested=sha(after), report=sha(data),
                  target=unit, reference_report=sha(reference_data), previous=int(old["covered"]),
                  before=int(reference["covered"]), after=int(new["covered"]), total=int(new["total"]),
                  unit_before=int(reference["file_model_runner-" + unit + "_covered"]),
                  unit_after=int(new["file_model_runner-" + unit + "_covered"]),
                  suite="sandbox+interactive+snapshots+device+confinement", accepted=accept)
    if accept:
        prior = REPORT.parent / ("prior-" + sha(baseline)[:12] + ".txt")
        if prior.exists():
            need(read(prior) == baseline, "prior report collision")
        else:
            publish(prior, baseline)
        need(read(target, 524288) == before, "concurrent edit")
        publish(target, after, target.stat().st_mode & 0o777)
        # Quality Manager detects a stale report and refreshes it even if
        # interrupted between the two atomic replacements.
        publish(REPORT, data)
    publish(receipt, (json.dumps(result, sort_keys=True) + "\n").encode())
    print(json.dumps(result))


if __name__ == "__main__":
    run()
