# Remediation state snapshot quiescence, version 1

`Improve.Storage.Snapshots.Hold` opens an existing Improve database read-only and
retains its shared process lock. It requires the exact persistent UUID discovered
through the owner API and the current supported schema. Writable opens are
excluded until the noncopyable guard is released or finalized. Independent
readers remain available.

The guard exposes owner UUID, schema, commit generation and absolute location.
Its `improve-state-v1:` snapshot identity binds the UUID and observed generation;
it is an opaque producer identity, not a file checksum or a source-derived UUID.
`Ready` is false after release, and descriptor queries return empty or zero
values. Release is idempotent and scope finalization also releases the process
hold when acquisition fails.

Missing state, mismatched identities, unsupported schemas and a pending WAL are
refused without creation, migration, recovery or changes to authoritative files.
An unresolved publication operation prevents a snapshot even after its initiating
writable session has closed. Only the owner can reconcile its publication
history; the snapshot guard neither completes nor cancels those operations.

Coordinated collection must hold all required owner guards for its whole interval.
A guard supplies no remediation result, native execution grant, production
activation, recovery approval or scheduled-day qualification credit. Snapshot
collection and atomic backup publication retain their separate contracts.

Permanent AUnit cases use disposable state and real separate probe processes.
They cover writer exclusion in both directions, concurrent readers, descriptor
lifecycle, failure cleanup, missing/wrong identities, legacy schema and corrupt
WAL refusal, byte preservation, and unresolved/reconciled publication intent.
The publication transitions are explicit synthetic fixtures and create no native
remediation or production credit.
