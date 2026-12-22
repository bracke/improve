# Programme audit planning

The first supported documentary task is Quality Manager TASK-12E-07.
A source-bound plan for quality_manager includes it when review and
investigations are enabled, the frozen proof matches, and the audit contains
exactly `PENDING` and a line feed. Other plans retain their normal AQ findings.
The audit consumes one task slot and carries no AQ finding keys.

The `programme-audit-v1` category identifies the contract. Its evidence field
binds the programme task, proof digest and required audit digest. The task
contract also covers the instructions, file scope and review requirement.
Publication requires explicit selection of this single Improve task and an
available `phase12_supervised_audit` native kind. The native project owns the
permissions and independent verification profile.

For candidate verification the owner resolves the native export against the
AQ manifest, project and candidate identity. The pending baseline cannot
satisfy the target. An exact document and proof match is a target check only.
The normal assessment comparison, new critical finding checks, native review,
scope, protection, regression, downstream checks and approvals still apply.
No approval transfers from an earlier native generation.
