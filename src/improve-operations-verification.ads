with Improve.Config;
with Improve.Model;
with Improve.Results;
with Improve.Verification.Candidates;
with Ada_Quality.Policy;

--  Assessment-scoped verification selection and persistence.
package Improve.Operations.Verification is
   --  Complete verification use case independent of presentation.

   type Result is record
      Plan   : Improve.Model.Plan_Revision;
      Report : Improve.Results.Verification_Report;
   end record;
   --  Exact plan and assessment comparison produced by verification.
   --  @field Plan Immutable plan revision whose contract was evaluated.
   --  @field Report Scope-aware task, plan, and project quality outcomes.

   function Run
     (State_Path       : String;
      Quality_Path     : String;
      Project_Selector : String;
      Task_Id          : String;
      Revision         : Natural;
      Run_Id           : Natural;
      Settings         : Improve.Config.Settings) return Result;
   --  Select an exact historical contract, compare completed evidence, and
   --  persist idempotent scope-qualified verification records.
   --  @param State_Path Existing Improve state database.
   --  @param Quality_Path Existing read-only Ada Quality database.
   --  @param Project_Selector Project identity or unique project name.
   --  @param Task_Id One task to evaluate, or empty for the plan and project.
   --  @param Revision Exact plan revision, or zero for the latest revision.
   --  @param Run_Id Completed assessment identity, or zero for the latest.
   --  @param Settings Verification comparability policy and limits.
   --  @return Exact plan and scope-aware verification report.

   function Run_Candidate
     (State_Path, Quality_Path, Native_Runner : String;
      Expected : Improve.Verification.Candidates.Acceptance_Contract;
      Inherited_Policy : Ada_Quality.Policy.Quality_Policy;
      Settings : Improve.Config.Settings) return Improve.Verification.Candidates.Preliminary_Report;
   --  Independently evaluate one exact candidate against its stored plan and authenticated native task contract.
   --  @param State_Path Existing Improve state, opened read-only without migration or recovery.
   --  @param Quality_Path Existing AQ database, opened through the read-only owner API.
   --  @param Native_Runner Explicit qualified native candidate producer executable.
   --  @param Expected Complete exact plan, task, native execution and measurement expectations.
   --  @param Inherited_Policy Trusted registered effective quality policy originally used for measurement.
   --  @param Settings Trusted verification policy and evidence limits.
   --  @return Preliminary candidate conclusion only; no authoritative verification or native state is written.
   --  @exception Data_Error Missing or mismatched plan, publication, policy, source or measurement bindings.
   --  @exception Dependency_Error Native or quality evidence is unavailable, incompatible or stale.
end Improve.Operations.Verification;
