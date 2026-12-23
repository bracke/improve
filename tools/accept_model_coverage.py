#!/usr/bin/python3
"""Independent, opt-in installation of measured Model Runner parser tests."""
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
    need(expected.encode() == patch, "unexpected diff")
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


def report(data):
    rows = [s.split("=", 1) for s in data.decode("ascii").splitlines() if s]
    info = dict(rows)
    need(len(info) == len(rows) and info["complete"] == "true"
         and info["inventory"] == "gcov-production-lines-v3", "invalid coverage header")
    for key in ("source_fingerprint", "toolchain_fingerprint"):
        need(re.fullmatch("[0-9a-f]{16}", info[key]), "invalid identity")
    units = {k[:-6] for k in info if k.endswith("_total") and k.startswith("file_")}
    need("file_model_runner-tools" in units and len(info) == 6 + 2 * len(units), "invalid inventory")
    for unit in units:
        need(0 <= int(info[unit + "_covered"]) <= int(info[unit + "_total"]), "invalid counts")
    for count in ("covered", "total"):
        need(sum(int(info[u + "_" + count]) for u in units) == int(info[count]), "inconsistent totals")
    return info


def improved(old, new):
    need(old.keys() == new.keys() and old["toolchain_fingerprint"] == new["toolchain_fingerprint"]
         and old["source_fingerprint"] != new["source_fingerprint"]
         and all(old[k] == new[k] for k in old if k.endswith("_total")), "incomparable measurement")
    return all(int(new[k]) > int(old[k]) for k in ("covered", "file_model_runner-tools_covered"))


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
    job, source = pending.split()
    need(re.fullmatch("[0-9a-f]{64}", job), "invalid reservation")
    folder = SPOOL / job
    receipt = folder / "verification.json"
    if receipt.exists():
        return
    path = folder / "unverified.patch"
    patch, before, baseline = read(path), read(TARGET), read(REPORT)
    old = report(baseline)
    need(old["source_fingerprint"] == source, "report and assessment disagree")
    need(old["toolchain_fingerprint"] == settings["toolchain"], "wrong toolchain")
    try:
        after = proposal(before, patch)
    except ValueError as exc:
        print("Outside automatic parser scope, retained for review:", exc)
        return
    print("Independently testing", job, flush=True)
    output = subprocess.check_output(
        [LAUNCH, "/bin/bash", stage, old["source_fingerprint"], settings["toolchain"],
         settings["coverage_refresh_sha"]], input=after,
        env={"HOME": settings["home"], "PATH": settings["path"], "LANG": "C.UTF-8",
             "PHASE12_RENDER_DEVICE": "/dev/dri/renderD128"})
    digest, data = output.split(b"\n", 1)
    need(digest.decode() == sha(after) and len(data) <= 262144, "unexpected tested content")
    new = report(data)
    accept = improved(old, new)
    need(current() == pending and read(path) == patch and read(REPORT) == baseline and read(TARGET) == before,
         "proposal or inputs changed during verification")
    result = dict(job=job, patch=sha(patch), source=old["source_fingerprint"],
                  candidate=new["source_fingerprint"], tested=sha(after), report=sha(data),
                  before=int(old["covered"]), after=int(new["covered"]), total=int(new["total"]),
                  suite="sandbox+interactive+snapshots+device+confinement", accepted=accept)
    if accept:
        prior = REPORT.parent / ("prior-" + sha(baseline)[:12] + ".txt")
        if prior.exists():
            need(read(prior) == baseline, "prior report collision")
        else:
            publish(prior, baseline)
        need(read(TARGET) == before, "concurrent edit")
        publish(TARGET, after, TARGET.stat().st_mode & 0o777)
        # Quality Manager detects a stale report and refreshes it even if
        # interrupted between the two atomic replacements.
        publish(REPORT, data)
    publish(receipt, (json.dumps(result, sort_keys=True) + "\n").encode())
    print(json.dumps(result))


if __name__ == "__main__":
    run()
