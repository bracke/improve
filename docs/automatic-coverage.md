# Automatic coverage candidates

The candidate timer polls every 15 minutes. A poll reads the latest revision
of each Improve plan for the five registered projects in the pinned profile.
It requires an exact approval, the registered database, native project,
toolchain and policy, a measured TST-03 finding and the test-only task scope.
Investigations and tasks with dependencies are excluded. The worker checks
publication authorization and the latest completed run before execution and
again before exporting the patch.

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

If the private project 4 attempt left no patch or partial patch, the timer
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
with the absolute Model Runner root, build ID and pinned automatic assessment
profile SHA-256. Create a private directory at
`~/.local/share/quality-manager/coverage-candidates`. Enable the user timer
and create `coverage-enabled` alongside the profile only with the operator's
authorization. Removing that marker stops new polls. Each service pins the profile it uses. Update the digest when that profile changes.

## Reviewing output

A directory named by the plan content, revision and task digest reserves a
single attempt. A failed job keeps its reservation. After the optional Model
Runner retry, unresolved work needs review. Check the user journal for improve-coverage-candidate.service.
The private launcher discards all scratch files on exit.

A successful attempt leaves only `unverified.patch` in the reservation.
Treat it as untrusted input. Independent verification must run the full suite
and measure coverage for that candidate before accepting it. The timer never
marks a task verified, applies a patch, approves a plan or activates a release.
