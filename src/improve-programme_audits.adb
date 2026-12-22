with Ada.IO_Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada_Quality.Bounded_Files;
with GNAT.OS_Lib;
with GNAT.SHA256;

package body Improve.Programme_Audits is
   function U (Value : String) return Unbounded_String renames To_Unbounded_String;

   function Specification return Improve.Model.Task_Specification is
      Item : Improve.Model.Task_Specification;
      LF : constant Character := ASCII.LF;
   begin
      Item.Id := U ("IMP-DRAFT-TASK-12E-07");
      Item.Title := U ("Record the supervised remediation evidence for TASK-065");
      Item.Category := U (Category);
      Item.Kind := Improve.Model.Investigation_Candidate;
      Item.Goal := U ("Write the supervised audit from the frozen proof.");
      Item.Problem := U ("The registered operational evidence document is pending.");
      Item.Evidence := U (Reference);
      Item.Relevant_Files.Append (U (Target));
      Item.Scope := U ("Read " & Proof & ". Edit only " & Target & ".");
      Item.Out_Of_Scope := U ("No commands, other edits, integration, approval or activation.");
      Item.Requirements := U
        ("Read both files once. Use edit_file to replace PENDING with the following text. " &
         "Fill each bracketed field from the proof. Leave the existing final newline in place." & LF &
         "# TASK-065 supervised remediation audit" & LF & LF &
         "- Plan <PLAN-id> revision <number> <IMP-id>" & LF &
         "- Original project <PROJECT-id>" & LF &
         "- Rejected <INV-id>" & LF & "- Candidate <INV-id>" & LF &
         "- SRC-03 <old> to <new>" & LF & "- AUnit <passed>/<total>" & LF &
         "- Snapshots <passed>/<total>" & LF & "- Coverage <covered>/<total> (<percent>%)" & LF &
         "- Original <VER-id> failed before build" & LF &
         "- Replay <PROJECT-id> <VER-id> passed confined alr build" & LF &
         "- Replay SHA-256 <digest>" & LF & "- Original workspace attested by replay false" & LF &
         "- integration_authorized=false activation_authorized=false production_credit=false");
      Item.Acceptance := U ("The independent supervised evidence check passes. Only " & Target & " changed.");
      Item.Verification := U ("Run the registered phase12_supervised_audit profile against the isolated candidate.");
      Item.Requires_Review := True;
      return Item;
   end Specification;

   function Matches (Spec : Improve.Model.Task_Specification) return Boolean is
     (Spec.Category = Category and then Spec.Requires_Review and then Spec.Finding_Keys.Is_Empty
      and then Improve.Model.Task_Contract_Fingerprint (Spec) =
        Improve.Model.Task_Contract_Fingerprint (Specification));

   function Check (Root, Expected : String) return Boolean is
      function Regular (Path : String) return Boolean is
        (not GNAT.OS_Lib.Is_Symbolic_Link (Path) and then GNAT.OS_Lib.Is_Regular_File (Path));
   begin
      return Root'Length > 1 and then Root (Root'First) = '/'
        and then not GNAT.OS_Lib.Is_Symbolic_Link (Root)
        and then not GNAT.OS_Lib.Is_Symbolic_Link (Root & "/docs")
        and then not GNAT.OS_Lib.Is_Symbolic_Link (Root & "/docs/phase12")
        and then Regular (Root & "/" & Proof) and then Regular (Root & "/" & Target)
        and then GNAT.SHA256.Digest (Ada_Quality.Bounded_Files.Read (Root & "/" & Proof, 868)) = Proof_SHA
        and then GNAT.SHA256.Digest (Ada_Quality.Bounded_Files.Read (Root & "/" & Target, 571)) = Expected;
   exception
      when Constraint_Error | Ada.IO_Exceptions.Name_Error | Ada.IO_Exceptions.Use_Error => return False;
   end Check;

   function Pending (Root : String) return Boolean is
     (Check (Root, GNAT.SHA256.Digest (String'("PENDING" & ASCII.LF))));
   function Satisfied (Root : String) return Boolean is (Check (Root, Audit_SHA));
end Improve.Programme_Audits;
