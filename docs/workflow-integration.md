# Native model runner publication

Selective publication retains the complete immutable plan while creating only the requested task. Dependency lookup
therefore resolves against both the full plan graph and durable publication mappings. A dependency already published
to model_runner is translated to its native task identity. An unpublished prerequisite stops publication with its
exact Improve task identity and instructs the operator to publish that prerequisite first.

`Improve.Workflow` publishes only through `Model_Runner.Framework.Tasks.Create` and one
`Model_Runner.Framework.Stores.Transaction`. Improve does not write harness record files, infer task states, accept
candidates, or introduce an execution command.

## Compatibility and mapping

The adapter opens the initialized project named by the stored project reference and reads its resolved task kinds. An
explicit `workflow.task_kind` must exist. `auto` succeeds only when exactly one task kind exists; ambiguous projects are
rejected without a commit.

Improve maps title, selected kind, numeric priority, acceptance, translated dependencies, and bounded background notes
to core harness fields. Raw Ada Quality diagnostic text remains in Improve-owned state and is not copied into agent
instructions. Indicator and finding identities are never inserted as harness requirement IDs.

Any project-required field that cannot be supplied is rejected by the harness before the transaction commits.

Priority mapping is deterministic: critical 100, high 75, normal 50, and low 25. The harness remains authoritative for
field schemas, component inference, task identifiers, auto-accept policy, lifecycle state, and readiness.

## Provenance and recovery

Every task is created with `created_by=improve` and an origin of the form:

```text
improve:<project-path-digest>:task:<improve-task-id>:contract:<task-contract-digest>
```

Before staging work, publication scans native task definitions for that exact authenticated provenance and compares the
complete title, kind, priority, acceptance, notes, and native dependency definition. A matching task is adopted, not
recreated. Notes preserve trusted execution fields, the canonical contract digest, and the Improve task that owns the
full problem and evidence records; raw diagnostic messages are deliberately omitted. This handles the non-atomic
boundary where the harness commit succeeded but recording the mapping in Improve state failed. Improve records the
contract-qualified `IMP-` to `TASK-` mapping in a separate database transaction after the harness commit; conflicting
reuse is rejected. A logical Improve task may continue across revisions, but a changed execution contract receives a
distinct native origin and replacement task. Replacement notes name every earlier native predecessor with a
`Supersedes:` relationship.

Replacement is an explicit harness lifecycle operation authorized by the approved `apply`. Candidate predecessors move
to `rejected`; accepted, blocked, and failed predecessors move to `cancelled`; cancelled and rejected predecessors stay
historical; and completed predecessors remain completed. A predecessor in `running` or `verification` blocks automatic
replacement until the operator resolves that active work through the normal harness workflow. Project transition policy
is respected, and an unavailable retirement transition blocks publication.

The publication contract is dependency-qualified: it combines the task specification with the effective contracts of
all transitive Improve prerequisites. If A changes, an already-published B that depends on A therefore receives a new
native binding even when B's authored specification is unchanged. A full-plan apply retires and replaces the safe active
graph in one transaction, and the replacement B points to the replacement A. A selective apply that would strand an
active published dependent is rejected before retiring any prerequisite and directs the operator to publish the complete
plan. Completed, cancelled, and rejected dependent definitions retain their historical native dependency edges.

Recovery first runs an existing-only provenance probe using the task kind recorded by publication preflight. A
completely committed harness transaction is adopted without replaying creation. If native work is missing, recovery
requires durable exact-revision approval, the same current source fingerprint, the same database-qualified project,
and a compatible latest source and policy baseline. Failed revalidation leaves the operation journal entry pending.
Normal publication and recovery creation call the same authorization service so these preconditions cannot diverge.

Normal publication also compares the newest completed assessment policy fingerprint with the immutable plan baseline.
A changed policy requires replanning before any harness transaction is opened, even when source identity is unchanged;
this preserves authored acceptance intent. Toolchain changes are not blanket publication failures and remain subject to
indicator-specific verification comparability.

Tasks are staged in dependency order and `depends_on` contains the assigned native task IDs. Predecessor retirement and
replacement creation use the same harness transaction, which commits only after every selected definition validates. A
dry run performs the same task-kind, lifecycle, and native-definition validation without changing harness state.

The resulting native state is normally `candidate`. If project policy auto-accepts the task kind or Improve origin, the
adapter reports the actual post-commit state and never overrides that policy.

## Reconciliation

`improve refresh` reads each current and historical stored native task through the framework, verifies both
`created_by=improve` and its exact originating revision contract, and then updates only Improve's cached copy of the
harness state. It opens harness state read-only and never performs harness recovery, index repair, or lifecycle changes.
Missing tasks, changed origins, and mismatched creators are integrity failures rather than mappings that Improve
silently adopts.

## Source identities for coordinated execution

`improve plan --bind-sources` retains a `planned-source-binding-v1` bundle with AQ's selected assessment source,
Improve's working-tree source, and the native project's source, project and execution-policy identities.
Each value retains its owner's meaning. The bundle is included in the immutable plan fingerprint and
content digest, persisted with the revision, and exposed as `data.source_binding` in plan JSON.

Planning captures native identities through the native read-only SDK using its configured repository
roots. AQ, Improve and native views must remain stable during capture. Publication rechecks every
bound identity. A native project replacement or execution-policy change requires a refreshed plan.

Standalone planning keeps its previous representation without the explicit option. Binding requires
a native project configured for qualified integration, workspace isolation and confined writes,
and an Improve database outside the project root;
in-project operational databases cannot be silently removed from the native owner's source view.
Legacy revisions keep their original hashes and are never retroactively assigned native identities.
