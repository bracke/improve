with Ada_Quality.Assessment_Operations;
with Ada_Quality.Candidate_Sources;

--  Preliminary candidate conclusions; these values cannot be recorded as authoritative verification reports.
package Improve.Verification.Candidates is
   --  Exact acceptance-contract evaluation using the existing independent verification engine.
   package O renames Ada_Quality.Assessment_Operations;
   --  Immutable assessment identities.
   type Native_Execution is record
      Project_Id, Task_Id, Generation, Workspace_Id, Invocation_Id : Improve.Model.UString;
   end record;
   --  Normalized identity tuple read from the declared native-candidate-v1 owner contract.
   --  @field Project_Id Native project identity.
   --  @field Task_Id Native task identity.
   --  @field Generation Exact native execution generation.
   --  @field Workspace_Id Exact owned workspace identity.
   --  @field Invocation_Id Exact ended invocation identity.

   type Acceptance_Contract is record
      Version : Natural := 1;
      Plan_Id, Plan_Fingerprint, Task_Id, Task_Contract : Improve.Model.UString;
      Plan_Revision : Natural := 0;
      Native_Identity : Improve.Model.UString;
      Execution : Native_Execution;
      Manifest : O.Manifest_Digest;
      Assessment_Run : Natural := 0;
      Request_Digest : O.Request_Digest;
   end record;
   --  Required exact expectations; no latest revision, task, generation, candidate or assessment is inferred.
   --  @field Version Supported preliminary-verification contract version, exactly one.
   --  @field Plan_Id Expected immutable plan identity.
   --  @field Plan_Fingerprint Expected immutable revision fingerprint.
   --  @field Task_Id Expected logical Improve task identity.
   --  @field Task_Contract Expected dependency-qualified task contract.
   --  @field Plan_Revision Expected positive revision ordinal.
   --  @field Native_Identity Expected native candidate SHA-256.
   --  @field Execution Expected complete native execution ownership.
   --  @field Manifest Expected present AQ manifest digest.
   --  @field Assessment_Run Expected positive completed candidate run.
   --  @field Request_Digest Expected complete immutable assessment request digest.

   type Preliminary_Report is private;
   --  A candidate-only conclusion, distinct from authoritative task, plan and project verification records.

   function Evaluate
     (Plan : Improve.Model.Plan_Revision; Current : Improve.Source.Selection;
      Request : O.Assessment_Request; Observed_Execution : Native_Execution;
      Expected : Acceptance_Contract; Settings : Policy;
      Subject : Ada_Quality.Candidate_Sources.View := Ada_Quality.Candidate_Sources.No_Candidate)
      return Preliminary_Report;
   --  Compare exact candidate evidence against one exact task using the ordinary verification engine.
   --  @param Plan Validated originating immutable plan revision.
   --  @param Current Candidate selection loaded by the owner from a validated read-only AQ snapshot.
   --  @param Request Original immutable request from that same validated snapshot.
   --  @param Observed_Execution Ownership read through the native candidate owner's validated descriptor API.
   --  @param Expected Complete caller expectations, including plan, task, native execution and measurement.
   --  @param Settings Trusted verification policy; candidate files cannot select it.
   --  @return Preliminary conclusion only; this function writes no state and grants no completion authority.
   --  @exception Data_Error Unsupported, absent or mismatched acceptance bindings or measurement provenance.

   function Contract (Value : Preliminary_Report) return Acceptance_Contract;
   --  Return all retained exact expectations; an empty report raises Data_Error.
   --  @param Value Present preliminary report.
   --  @return Original acceptance contract.
   function Request (Value : Preliminary_Report) return O.Assessment_Request;
   --  Return the full retained measurement request; an empty report raises Data_Error.
   --  @param Value Present preliminary report.
   --  @return Original immutable measurement request.
   function Conclusion (Value : Preliminary_Report) return Task_Result;
   --  Return the preliminary task decision, retaining the existing engine's overall policy vetoes.
   --  @param Value Present preliminary report.
   --  @return Independent task result.
   function Comparable (Value : Preliminary_Report) return Boolean;
   --  Return whether the engine found comparable baseline and candidate evidence.
   --  @param Value Present preliminary report.
   --  @return Engine comparability conclusion.
   function Identity (Value : Preliminary_Report) return String;
   --  Return a length-framed SHA-256 binding of the contract, policy, complete typed evidence and conclusion.
   --  @param Value Present preliminary report.
   --  @return Versioned preliminary report identity; an empty report raises Data_Error.

private
   type Preliminary_Report is record
      Present : Boolean := False;
      Expected : Acceptance_Contract;
      Original_Request : O.Assessment_Request;
      Result : Task_Result;
      Is_Comparable : Boolean := False;
      Digest : Improve.Model.UString;
   end record;
end Improve.Verification.Candidates;
