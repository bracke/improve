# CLI reference

```text
improve <command> [options]
```

Commands are `projects`, `findings`, `plan`, `audit`, `apply`, `tasks`, `status`, `refresh`, `verify`, `recover`,
`doctor`, `config`, `completion`, `manpage`, `help`, and `version`. Global options may precede or follow the command.
Unknown, repeated, missing, malformed, and
command-incompatible options are rejected deterministically with exit code 2.

`--config PATH` selects an Improve configuration explicitly. Without it, only `config/improve.toml` beneath the
current working directory is discovered; parent directories are never searched. `config validate` requires an actual
selected or discovered file rather than validating implicit defaults.
`help` and `version` never load operational configuration, so they remain available when a configuration file is
missing or malformed.

`--format json` writes exactly one versioned JSON document to standard output and disables ANSI styling regardless
of `--color`. Diagnostics are written only to standard error. Inspection commands return zero when inspection
succeeds even when quality findings exist; verification returns one when its requested criteria remain unresolved.
`--format markdown` emits a color-free fenced report suitable for issue trackers and release artifacts. The formal
version-2 JSON envelope and the structured diagnostic and plan-comparison documents are described by
`schemas/improve-output-v2.schema.json`; the frozen version-1 schema remains available for existing consumers. When
JSON is requested, failures are a single versioned `error` document on
standard error with a stable `IMP-E-*` code, category, detail, and optional corrective hint.

`--agent-model NAME`, `--agent-model-path FILE`, and `--agent-model-sha256 HEX` provide invocation-local refinement
overrides and enable the optional runtime. `--no-agent` forces deterministic planning and cannot be combined with
those overrides. `--progress auto|always|never` controls runtime progress on standard error. The default `auto` emits
progress only when standard error is a terminal; `--quiet` suppresses it.

Exit codes are 0 for success, 1 for a completed negative verification, 2 for invalid input, 3 for unavailable
evidence or project state, 4 for storage, integrity, publication, or internal failure, and 130 for user interruption.

## Planning and approval

`improve plan --project PROJECT` stores an immutable plan revision. `improve plan show PLAN-ID` inspects the latest
revision and `improve plan list --project PROJECT` lists stable plan identities. When planning policy requires review,
`improve plan approve PLAN-ID` records approval for the exact current revision, semantic fingerprint, and complete
persisted-content fingerprint. Approval is idempotent for identical content and never transfers to a newer revision or
to altered durable task or finding records.

External coordinators must use
`improve plan approve PLAN-ID --revision N --content-sha256 DIGEST`. The write transaction rejects a stale revision
or mismatched complete-content fingerprint without recording approval. The legacy form remains available for attended
approval of the latest revision.

For TST-03, a measured violation with a finding produces a coverage task limited to new tests and
registrations under `tests/src/`. The task requires unit-level evidence before editing. A result without
findings stays investigative. Missing or blocked measurements require a fresh coverage report and replanning.
Verification requires passing tests and a measured TST-03 pass even if the original finding has disappeared.
Normal plan review, publication and independent candidate verification still apply.

Historical plan and task state remains directly addressable. `plan show PLAN-ID --revision N` inspects an exact
revision; `tasks --task IMP-ID --revision N` and `verify --task IMP-ID --revision N --run RUN` resolve the task through
the persistent cross-revision index rather than substituting the plan's latest revision. Omitting `--revision` selects
the newest revision that actually contains that logical task.

`plan diff PLAN-ID --against-revision A --revision B` compares complete baseline provenance, findings, planner policy,
review state, task membership, and immutable task contracts. `plan explain PLAN-ID [--revision N]` presents the same
stable reasons relative to the preceding revision; revision one is explained from its originating assessment and
finding/task counts. Both commands are read-only and identify each changed task field rather than collapsing changes
into one contract flag.

`audit PLAN-ID [--revision N]` exports the selected immutable plan provenance and task-contract fingerprints together
with exact-revision approval, publication mappings, and verification evidence. It opens only Improve state, read-only,
and is intended for review archives and release evidence. JSON is the complete machine-readable bundle; terminal and
Markdown formats provide a concise count and identity summary. Publication JSON and audit evidence report the raw
model_runner state as `state` and its normalized core meaning as `core_state`. `--signing-key FILE` is accepted only
with `--format json`, because terminal and Markdown summaries do not carry integrity fields. `audit verify FILE`
reads one bounded file snapshot, validates the complete version-2 audit schema and canonical evidence, and checks an
unsigned artifact's digest, but reports that authenticity was not established. A signed artifact
must be verified with an independently supplied `--verification-key FILE`; the embedded public key is never trusted
by itself.

`verify --project PROJECT --revision N --run RUN` evaluates an exact historical plan revision. Task, plan, and project
evidence records retain that revision and its immutable acceptance-contract fingerprint, so valid evaluations of two
revisions against the same assessment coexist while repeated evaluation of either exact revision remains idempotent.

`improve apply PLAN-ID` rejects an unapproved revision before opening or modifying harness state. External
coordinators must add `--revision N`; publication JSON returns that exact revision and its complete content
fingerprint. `--dry-run` remains
available for publication preflight without approval because it cannot create tasks or publication journal records.
`improve apply PLAN-ID --task IMP-ID` publishes only that task. Its prerequisites are resolved from existing native
publication mappings; an unpublished prerequisite is reported explicitly and is never silently omitted.

## Operational inspection

`findings` accepts inspection-only `--indicator ID`, `--severity LEVEL`, and `--path TEXT` filters. Filtering occurs
after complete bounded evidence normalization and cannot affect planning, fingerprints, approval, or verification.

`improve tasks --project PROJECT` lists every stored Improve task for the exact database-qualified registered project;
`improve tasks --task ID` qualifies verification freshness against the selected quality database when it is available.
An unavailable database selected through `--database` or a configuration file is an error. Historical inspection
without a selected configuration or database reports freshness as unknown;
equal numeric IDs in independent quality databases never share results. `--task ID` selects one task without requiring
the Ada Quality registry, while combining `--task` and `--project` validates full ownership. `--status STATUS` filters
the result. Supported
statuses are `proposed`, `published`, `in_progress`, `awaiting_verification`, `verified`, `blocked`, `failed`,
`cancelled`, `rejected`, `partially_resolved`, `still_failing`, `inconclusive`, `regressed`, and `superseded`.
Results have stable task-ID ordering and include the mapped harness task identity when publication has occurred.
The task view retains quality outcome separately from harness runtime state. A quality-resolved task is reported as
`verified` only after the harness work reaches `verification` or `complete`; resolution evidence alone cannot imply
that authored investigation or implementation work was completed.

`verify --task IMP-ID` records task-scoped quality only. `verify --project PROJECT` evaluates every task in the selected
plan and persists separate plan and project assessment outcomes. Status displays unverified aggregate quality until a
complete evaluation exists; it never promotes one successful task to a project-wide conclusion.

`improve status --project PROJECT` summarizes stored plans, task states, and the latest plan's finding outcomes against
the newest completed assessment. `improve status --all` produces the same deterministic summary for every registered
project. A newer failed or incomplete assessment does not replace the most recent completed run.

Plan and project quality are current only when their verification assessment is that newest completed run. Otherwise
terminal output reports `unverified`, the last verification assessment, and its previous historical result. JSON adds
`plan_verification_run`, `plan_verification_current`, `previous_plan_quality`, and equivalent project fields. This
freshness decision is made independently for every project in `status --all`.

Finding summaries are assessment-scoped. `resolved`, `regressed`, `not_measurable`, and `superseded` require current
verification. Historical resolution is reported as `previously_resolved`; findings lacking an applicable current
conclusion are reported as `unverified` rather than silently counted as resolved or outstanding.

Each JSON task view likewise reports `verification_run`, tri-state `verification_freshness`, and the compatibility
Boolean `verification_current`, which is derived from the tri-state value. Its historical `quality_outcome`
is retained for audit, but the derived task status does not treat it as verified when a newer completed assessment is
current or when the current assessment is unknown. This freshness rule applies to verified, regressed, superseded,
partially resolved, still failing, and inconclusive measurement outcomes. `harness_state` retains the raw
model_runner state while `harness_core_state` exposes the normalized core state used for status classification.

Every collection output is bounded by `output.maximum_output_items`, including projects, findings, plans,
publication results, tasks, status, and verification results. For paginated commands, `--limit` cannot exceed that
output bound, while the query may scan the independent assessment or history budget before applying its stable cursor;
later pages therefore remain reachable even when the first page fills the output bound. Historical evidence reads and
appends use the independent `operations.maximum_history_items` operation-wide budget, schema upgrades use
`operations.maximum_migration_rows`,
and assessment normalization has separate finding and byte limits.
Read-only queries never initialize, migrate, or repair Improve state.

`doctor` reports the opened model's canonical path, SHA-256, architecture, metadata name, total bytes, and opened file
count when the optional runtime supplies them. Missing optional metadata is a warning; an invalid digest or pin
mismatch remains unhealthy.

## Recovery

`improve recover` resumes publication operations that committed model_runner tasks but did not finish recording their
Improve mappings. Recovery verifies each stable Improve origin through the normal native publication adapter, adopts
the existing harness tasks, records their mappings, and completes the journal entry. Repeating recovery is idempotent.
If any native task is missing, recovery uses the journaled native task kind and revalidates exact-revision approval,
current source, database-qualified project identity, and the latest quality policy before creating it. A stale operation
remains pending and creates no work; already committed tasks may still be safely adopted after source changes because
no obsolete task definition is newly published.
The command does not create a missing state database and processes at most
`operations.maximum_recovery_operations` pending entries per invocation.

## Diagnostics and generated assets

`improve doctor [--project PROJECT]` validates effective configuration, opens the selected Ada Quality and Improve
databases read-only, optionally resolves a project, reports pending publication recovery, and checks the pin-free
release manifest, crate identity, and required GNAT 15.2.1 pin through the typed Alire-manifest API. It never creates,
migrates, repairs, or publishes state. An unhealthy report returns exit code 1.

`improve completion bash|zsh|fish` generates context-aware shell completion source for commands, plan operations,
enumerated option values, and path options. `improve manpage` generates the maintained roff manual page; checked-in
copies live under `completions/` and `docs/improve.1` for packaging.

