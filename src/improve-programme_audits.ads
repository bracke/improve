with Improve.Model;

--  Versioned, owner-defined documentary targets. No synthetic AQ findings.
package Improve.Programme_Audits is
   Category : constant String := "programme-audit-v1";
   Native_Kind : constant String := "phase12_supervised_audit";
   Target : constant String := "docs/phase12/supervised-audit.md";
   Proof : constant String := "docs/phase12/supervised-proof.txt";
   Proof_SHA : constant String := "3a47507105e3014a398840999e1decedaa6e112a4c0faf8d6b5142ae828cedab";
   Audit_SHA : constant String := "fe365fce66e8f0df0fccfe95d179b96d51c3ccc4bb31dd1b86d45cccc869e1ac";
   Reference : constant String := Category & ":TASK-12E-07:" & Proof_SHA & ":" & Audit_SHA;

   function Specification return Improve.Model.Task_Specification;
   --  The immutable operator-reviewed scope and required audit format.
   function Matches (Spec : Improve.Model.Task_Specification) return Boolean;
   --  Compare the entire contract, excluding the storage-allocated task ID.
   function Pending (Root : String) return Boolean;
   --  Require the exact frozen proof and pristine placeholder.
   function Satisfied (Root : String) return Boolean;
   --  Check the evidence and exact owner-defined audit bytes at a resolved root.
end Improve.Programme_Audits;
