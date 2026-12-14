# Integration contracts

The [candidate verification contract](candidate-verification.md) specifies explicit immutable candidate reads and
preliminary acceptance evaluation. It requires the qualified owner revisions in `.github/dependency-lock.txt`.

## Quality input

Improve uses `Ada_Quality.Reporting.Open`, `Projects`, `Runs`, `Read_Assessment`, `Snapshot_Identity`, and `Close`.
Selection chooses the greatest persisted identity whose state is `Assessment_Completed`. Every loaded assessment must
contain each of the 33 registered indicators exactly once and in registry order.

Improve computes an assessment-specific identity from the complete typed run metadata, indicator results,
measurements, and findings. Planning persists that identity and publication authenticates the exact run against it.
The reporting snapshot identity is retained only as audit provenance because unrelated projects can change the shared
database snapshot without changing the selected assessment.

Improve rejects a quality database larger than `quality.maximum_database_bytes` before opening the reporting session.
It also enforces `quality.maximum_assessment_bytes` while streaming the versioned assessment fingerprint, so identity
calculation cannot bypass the configured evidence bound.
`quality.maximum_normalized_finding_bytes` independently bounds the remediation finding projection. Configurable
per-file and total source limits apply identically when planning, publishing, or recovering work.

A persisted project identity includes the canonical Ada Quality database path, numeric registry identity, and
canonical project root. Improve rejects application, refresh, reconciliation, and verification when the selected
database resolves an equal numeric identity to another project. Plans from independent databases remain separate even
when both registries assign the same number.

## Harness output

Improve discovers task kinds and their required/allowed fields from the open project store. It creates tasks with
`Model_Runner.Framework.Tasks.Create` and commits them with `Model_Runner.Framework.Stores.Commit`. Quality indicator
IDs are evidence labels, never fabricated harness requirement IDs.

Before publication, Improve compares the current project source with the planning-time source fingerprint. Generated
build trees, runtime databases, and `.model_runner` state are excluded because task publication changes them itself.
Changes to project source, manifests, documentation, or other authored inputs invalidate publication until the project
is remeasured and replanned.
The version-five working-source identity also binds each file's exact `0111` executable mask. A `0751` to `0750`
change invalidates planning-time freshness even though both modes are executable; read/write-only changes do not.
Older working-source identities remain historical and must be replaced through a new plan, never relabelled.

Before generating a plan, Improve also recomputes `Ada_Quality.Checks.Source_Fingerprint` and requires it to equal the
selected assessment's persisted source identity. This is separate from publication staleness: measurement evidence
cannot be combined with source that changed before planning. Mutable quality and state databases should live outside
the registered project root so their own transactions do not invalidate authoritative source comparison.

## Optional refinement

`Improve.Refinement.Adapter` is the only agent-planning boundary. It receives bounded `Planning_Context` with typed
evidence and task collections, and returns typed proposals under a cooperative deadline. Diagnostic and source text
remain untrusted data. The validator, not the adapter, controls evidence identity, quality policy, paths, dependencies,
task limits, and persistence. The interactive model_runner `/work` workflow is not an automation API and is never
invoked for planning.

Accepted model-backed plans persist the provider identity and exact lower-case model SHA-256 in dedicated provenance
fields. Legacy deterministic plans leave both fields empty and retain their existing content fingerprints.
A configured expected SHA-256 is checked against the opened provider before refinement. Runtime progress is emitted
only through semantic observer events, and terminal interruption requests cooperative cancellation rather than
asynchronously aborting model or schema ownership. Cancellation propagates as an interrupted operation and is checked
again before persistence; it is never converted into an ordinary deterministic fallback.

