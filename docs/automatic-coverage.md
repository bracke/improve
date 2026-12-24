# Automatic coverage candidates

The candidate timer polls every 15 minutes. A poll reads the latest revision
of each Improve plan for the five registered projects in the pinned profile.
It requires an exact approval, the registered database, native project,
toolchain and policy, a measured TST-03 finding and the test-only task scope.
Investigations and tasks with dependencies are excluded. The worker checks
publication authorization and the latest completed run before execution and
again before exporting the patch. For all five projects, remediation
tasks use the supplied coverage/gcov-summary.txt to rank gaps by uncovered
lines. Execution and measurement belong to the verification step.

## Enrolling a project

Private test proposals and automatic verification are available for the five
projects registered in the pinned profile. In the automatic configuration
directory, create `coverage-project-N.enabled` for each additional project
the operator enrolls. IDs 1, 2, 3 and 5 correspond to Ada Quality, Ada Quality
Summary, Improve and Quality Manager. Project 4 keeps its separate switches
described below. Remove an enrollment file to stop new private work and
prevent installation. Approved plans still support proposal-only review.

The worker checks the registered database, project root, native project,
toolchain, evidence and policy. A private draft requires exactly one current
measured TST-03 remediation finding. The draft stays in the disposable
workspace. For an approved task, the worker requires the latest approved
revision and revalidates its publication authority. The verifier obtains
the job and assessed source through `--pending PROFILE SHA256 N` before
and after testing. Each poll runs at most one full comparison.

### Common test contract

In any enrolled project the verifier reconstructs insertions in one
existing Ada test body under tests/src/. It accepts two forms.

* A group of up to 16 literal rows can vary the string arguments of
  an adjacent rejection or check helper listed in `ROW`.
* Several new assertion blocks may appear at separate locations. Each
  must sit next to a complete Assert or Expect on a supported predicate
  or conversion. The adjacent call supplies the function name and literal
  argument types. See `QUERY` in tools/accept_model_coverage.py for the
  supported operations. A block can use local scalar constants, compare
  results, negate predicates and combine checks with short-circuit logic.
  A declare block may contain a named Test_ procedure followed by its
  invocation. Every computed result must be checked. Each block may add
  up to 64 lines, with at most 128 added lines in the file.

For example, beside an assertion on Is_Valid ("ok"), the verifier can
accept this additional test when the function matches that signature.

```ada
   declare
      procedure Test_Empty is
         Input : constant String := "";
         Accepted : constant Boolean := Is_Valid (Input);
      begin
         Assert (not Accepted, "empty input should be rejected");
      end Test_Empty;
   begin
      Test_Empty;
   end;
```

The reconstructed diff must match, allowing for the final newline consumed
by command capture. Unrecognized calls, changes to existing assertions,
exception handlers, new files and registration edits stay in review.
The measured coverage requirement applies to both forms.

The verifier uses the pinned collector for that project. It checks the
staged source fingerprint before injecting the test, then measures the
unchanged and candidate trees separately. The candidate must beat both
the published report and the fresh reference in total covered lines and
in at least one common production unit. An explicitly targeted case must
improve its named unit. Each decision records the project, test path,
measured unit, source identities and report digests. The service installs
only the tested bytes and report for the enrolled project.

## Model Runner test proposals

A separate opt-in permits private test proposals for project 4. In a pinned
coverage profile set `model_runner_proposals` to `tests-only-v1` and create
`model-runner-proposals.enabled` beside the profile in the automatic
configuration directory. Removing the marker stops new proposals.

This path reads the latest completed Model Runner assessment directly.
It requires a matching database path and UUID, registered native project,
toolchain, policy, source binding and exactly one measured TST-03 remediation
finding. Improve generates a single test-only task in a disposable store.
Its deterministic planner fingerprint identifies the reservation across
private stores. This grants no approval in the live Improve database.
The exported patch still requires independent verification and integration.
The existing approved-plan workflow remains available to all five projects.

Set `coverage_cases_sha` to the SHA-256 of `tools/model_coverage_cases.json`
to enable reviewed insertions for templates, image decoding and conversation
text. The producer selects the largest remaining gap in covered lines
among applicable cases. It skips existing insertions and finished decisions.
Each reservation includes the task fingerprint, component and catalogue digest.
A pending patch takes precedence. Run `--case-test PROFILE SHA256` through
the private launcher to preview the selected diff without reserving a job.

When these insertions are exhausted, the original project 4 proposal runs.
If that attempt left no patch or partial patch, the timer
can reserve one separate retry for a measured gap in Model_Runner.Tools.
The retry asks the pinned local model for up to 512 tokens of test statements
for the Tools.Read storage boundary and reuse after failure. It has no agent tools. The worker
inserts the proposed statements at a fixed point in the existing test body
inside the sandbox and checks the resulting diff. It never executes model
output. Both attempts retain their own reservations.

The worker uses the pinned Model Runner executable and configured model.
The private project contains source, test source and per-unit coverage data.
The agent reads the existing report. It cannot run a build, start a process,
request integration or use the network through its task permissions. Only
Ada test files directly under tests/src/ can appear in the resulting diff.
The registered project and its normal task settings stay unchanged.

## Operating the timer

Build with `alr exec -- gprbuild -P tools/improve_tools.gpr improve_coverage_candidate.adb`.
Run the executable with `--self-test`. From the Model Runner root use
`tools/phase12-run ABSOLUTE_EXECUTABLE --prepare-test PROFILE SHA256` for
a disposable publication, readiness and patch boundary test. It never calls a model.

Install the binary as `~/.local/lib/quality-manager/automatic/coverage-BUILD_ID`
using the first twelve SHA-256 digits. Render the templates in tools/systemd
with the absolute Model Runner root and build ID. Both services read
`ASSESSMENT_PROFILE` and `ASSESSMENT_DIGEST` from the shared
`~/.config/quality-manager/automatic/assessment-profile.env`. Replace
this file atomically when changing the profile or its catalogue pin.
A busy coordinator skips a poll and the next timer checks again. Create a private directory at
`~/.local/share/quality-manager/coverage-candidates`. Enable the user timer
and create `coverage-enabled` alongside the profile only with the operator's
authorization. Removing that marker stops new polls.

## Reviewing output

A directory named by the plan content, revision and task digest reserves a
single attempt. A failed job keeps its reservation. After the optional Model
Runner retry, unresolved work needs review. Check the user journal for improve-coverage-candidate.service.
The private launcher discards all scratch files on exit.

A successful attempt leaves only `unverified.patch` in the reservation.
Treat it as untrusted input. Independent verification must run the full suite
and measure coverage for that candidate before accepting it. The timer never
marks a task verified, applies a patch, approves a plan or activates a release.

## Additional Model Runner checks

The candidate service also queues `improve-coverage-verify.service`. For Model Runner the
worker requires the proposal opt-in, `integration-enabled` and
`model-runner-tests.enabled`. Remove the last marker to return to proposals
only. The verifier takes the same coordinator lock as automatic assessments.
It uses the producer's read-only `--pending PROFILE SHA256 4` lookup in
a fresh private launcher before and after the tests. The lookup returns
the deterministic reservation and assessed source identity only for the
current registered Model Runner finding. Reviewed cases also identify the
component in a third field.

The verifier reconstructs one insertion in an existing test routine.
For reviewed cases it requires the exact pinned block and target. Model
proposals may use literal template checks, conversation unescape assertions,
image refusal checks or Tools.Read with bounded padding and status or count
assertions. Each family has a fixed insertion point and grammar. The entire
diff must match the reconstruction. Long parser concatenations are wrapped
before testing. Other proposals remain available for review.

The verifier measures unchanged and candidate sources in separate disposable
runs with the same pinned collector, PATH and render node /dev/dri/renderD128.
Each run exercises the instrumented suite, interactive case and snapshots.
Device refusal, initialization and confinement checks run separately and
their counters stay out of both measurements. Both project and target unit
must gain lines against the matching reference and the published report.
The verifier checks source identities, tested bytes, toolchain and inventory.
A passing run without a gain records a negative decision. Failed builds or
interrupted verification leave the checkout untouched and can be retried.

Successful verification installs the exact tested file and the matching
coverage report by atomic replacement, preserving the previous report.
Quality Manager refreshes stale reports if interrupted between replacements.
The reservation keeps a small verification.json receipt. The worker does
not commit changes, push branches, sign native approvals or activate releases.

Install the rebuilt candidate executable, accept_model_coverage.py and
verify-model-coverage in the private automatic binary directory under
coverage-BUILD_ID, accept-ACCEPT_ID.py and verify-STAGE_ID. Use the first
12 hex digits of each SHA-256 for IDs. Render both service templates using
those IDs, the full build and stage SHA-256 values
and the absolute Model Runner root. Verify both units with systemd-analyze
--user verify and reload the user manager. The candidate timer schedules
both services. Run tools/test_accept_model_coverage.py with python3 -IB
inside the private launcher for negative patch and evidence tests.

## When coverage cannot run

`Improve.Incident_Planning` accepts a project identity, source fingerprint
and incident digest before a successful assessment exists. With no scoped
target it requests investigation. A scoped target and baseline digest allow
a request to generate a correction. A matching local upstream revision and
candidate digest allow a verification proposal. The caller must compare
the exact parent bytes and static metrics in isolation. The proposal is
evidence for planning only. Execution, publication and qualification still
require their own authority.
