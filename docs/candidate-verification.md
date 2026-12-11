# Preliminary candidate verification

`Improve.Operations.Verification.Run_Candidate` evaluates an immutable native candidate against an exact stored
Improve plan and dependency-qualified task contract. Its result has the distinct private type
`Improve.Verification.Candidates.Preliminary_Report`. It cannot be passed to authoritative verification persistence.
Ordinary `Improve.Verification.Evaluate` rejects candidate evidence.

The caller supplies contract version 1, exact plan ID, positive revision and fingerprint, task ID and effective
dependency-qualified contract, native candidate identity, native project/task/generation/workspace/invocation tuple,
candidate manifest digest, positive assessment run and canonical original request digest. There are no latest-run,
latest-revision or latest-execution fallbacks. Absent and unsupported bindings fail closed.

The operation reads the exact plan and existing publication mappings without initializing or migrating state. It
reuses publication authorization to authenticate the registered source and exact baseline, then reuses native
publication validation in existing-only dry-run mode to authenticate task origin, definition and dependencies.

`Improve.Candidate_Sources` delegates source hashing, selection, capabilities and freshness to
`Ada_Quality.Candidate_Sources`. It reads execution ownership from the declared schema-1 `native-candidate-v1`
candidate-status command using bounded argv execution. The shipped Model Runner framework project does not export
its Candidates or Work units, so this adapter uses that declared CLI contract. Unknown schemas, extra or duplicate
JSON members, absent execution ownership, stale source and manifest substitutions are errors.

`Improve.Source.Candidates.Read` uses the supported `Ada_Quality.Reporting.Candidates.Read` API. It retains the full
immutable assessment request, its digest, all typed evidence and the candidate marker from one validated read-only
snapshot. Database-qualified project identity and complete evidence byte limits remain mandatory. Registered
assessment selection, planning and current-quality status do not enumerate candidate runs.

The existing independent comparison engine evaluates the selected task. Missing or failing linked evidence remains
inconclusive or failing under the existing policy; a candidate need not have every unrelated indicator passing for
one task to be resolved. Existing policy vetoes, including a new critical regression elsewhere, override preliminary
acceptance. The inherited effective AQ policy, source, dependencies, toolchain and producer profile are
rechecked against the original request before returning.

The report identity is a domain-separated, length-framed SHA-256 over the exact acceptance contract, complete plan
content, original request digest, complete typed measurement and execution evidence, verification policy and
conclusion. Repeating an unchanged read produces the same identity.

This operation writes no authoritative verification record, changes no native task state, integrates no workspace
and publishes no registered-source quality result. Final registered-source verification remains required after
separately authorized integration. Improve storage schema 8 and existing CLI/JSON output schemas are unchanged.

Required producer revisions are recorded in `.github/dependency-lock.txt`: AQ's explicit candidate reporting API and
Model Runner's immutable candidate export contract must be available before this API can be used.
