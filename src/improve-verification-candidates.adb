with Ada.Strings.Unbounded;
with Ada_Quality.Reporting;
with Ada_Quality.Types;
with Improve.Canonical_Digests;

package body Improve.Verification.Candidates is
   use Ada.Strings.Unbounded;
   use type O.Assessment_Scope;
   use type O.Manifest_Digest;
   use type O.Request_Digest;
   use type O.Project_Id;
   use type O.Validation_Code;
   use type Ada_Quality.Types.Assessment_Status;
   use type Improve.Model.Quality_Outcome;

   procedure Require (Condition : Boolean; Message : String) is
   begin
      if not Condition then raise Data_Error with Message; end if;
   end Require;

   procedure Check_Plan (Plan : Improve.Model.Plan_Revision; Expected : Acceptance_Contract) is
   begin
      Require (Expected.Version = 1, "unsupported preliminary candidate verification contract");
      Improve.Model.Validate (Plan);
      Require
        (Length (Expected.Plan_Id) > 0 and then Expected.Plan_Id = Plan.Plan_Id
         and then Expected.Plan_Revision = Plan.Revision
         and then Length (Expected.Plan_Fingerprint) > 0 and then Expected.Plan_Fingerprint = Plan.Fingerprint,
         "candidate acceptance contract does not bind this exact plan revision");
      Require
        (Length (Expected.Task_Id) > 0 and then To_String (Expected.Task_Contract) =
           Improve.Model.Effective_Task_Contract_Fingerprint (Plan, Expected.Task_Id),
         "candidate acceptance contract does not bind this exact dependency-qualified task");
   end Check_Plan;

   procedure Check_Execution (Observed : Native_Execution; Expected : Acceptance_Contract) is
   begin
      Require
        (Length (Observed.Project_Id) > 0 and then Length (Observed.Task_Id) > 0
         and then Length (Observed.Generation) > 0 and then Length (Observed.Workspace_Id) > 0
         and then Length (Observed.Invocation_Id) > 0 and then Observed = Expected.Execution,
         "candidate acceptance contract does not bind the exact native execution");
   end Check_Execution;

   procedure Check_Request
     (Plan : Improve.Model.Plan_Revision; Subject : O.Assessment_Request; Expected : Acceptance_Contract)
   is
   begin
      Require (O.Validate (Subject).Code = O.Valid_Request, "candidate measurement request is incomplete");
      Require
        (Subject.Scope = O.Candidate_Source and then O.Is_Present (Expected.Manifest)
         and then Subject.Candidate_Manifest = Expected.Manifest
         and then Subject.Scope_Identity = Expected.Native_Identity
         and then O.Digest (Subject) = Expected.Request_Digest,
         "candidate acceptance contract does not bind the native subject, manifest and measurement request");
      Require
        (Subject.Project = O.Project_Id (Plan.Project.Id) and then Subject.Project_Path = Plan.Project.Path,
         "candidate request belongs to another registered project");
   end Check_Request;

   procedure Check_Measurements
     (Plan : Improve.Model.Plan_Revision; Current : Improve.Source.Selection;
      Subject : O.Assessment_Request; Expected : Acceptance_Contract)
   is
      Run : Ada_Quality.Reporting.Run_Record renames Current.Assessment.Run;
   begin
      Require
        (Run.Candidate_Source and then Run.State = Ada_Quality.Types.Assessment_Completed
         and then Run.Id = Expected.Assessment_Run and then Current.Baseline.Run_Id = Run.Id,
         "preliminary verification requires the exact completed candidate assessment");
      Require
        (Current.Project.Id = Plan.Project.Id and then Current.Project.Path = Plan.Project.Path
         and then Current.Project.Database_Id = Plan.Project.Database_Id
         and then Run.Project_Id = Plan.Project.Id and then Current.Baseline.Project_Id = Plan.Project.Id,
         "candidate measurement provenance belongs to another registered project");
      Require
        (Run.Source_Id = Subject.Source_Fingerprint and then Run.Policy_Id = Subject.Policy_Fingerprint
         and then Run.Toolchain_Id = Subject.Toolchain_Fingerprint,
         "candidate measurement rows do not match their immutable request");
      Require
        (Current.Baseline.Source_Id = Run.Source_Id and then Current.Baseline.Policy_Id = Run.Policy_Id
         and then Current.Baseline.Toolchain_Id = Run.Toolchain_Id,
         "candidate baseline projection does not match the measured evidence");
   end Check_Measurements;

   function Report_Identity
     (Plan : Improve.Model.Plan_Revision; Current : Improve.Source.Selection;
      Expected : Acceptance_Contract; Settings : Policy; Result : Task_Result; Is_Comparable : Boolean) return String
   is
      Digest : Improve.Canonical_Digests.Builder;
      procedure Add (Name, Text : String) is
      begin
         Improve.Canonical_Digests.Add (Digest, Name, Text);
      end Add;
   begin
      Improve.Canonical_Digests.Initialize
        (Digest, "improve-preliminary-candidate-verification-v1" & ASCII.NUL,
         Settings.Maximum_Normalized_Finding_Bytes);
      Add ("scope", "preliminary-candidate");
      Add ("plan", To_String (Expected.Plan_Id));
      Add ("plan_fingerprint", To_String (Expected.Plan_Fingerprint));
      Add ("revision", Expected.Plan_Revision'Image);
      Add ("plan_content", Improve.Model.Plan_Content_Fingerprint (Plan));
      Add ("task", To_String (Expected.Task_Id));
      Add ("task_contract", To_String (Expected.Task_Contract));
      Add ("native_candidate", To_String (Expected.Native_Identity));
      Add ("native_project", To_String (Expected.Execution.Project_Id));
      Add ("native_task", To_String (Expected.Execution.Task_Id));
      Add ("native_generation", To_String (Expected.Execution.Generation));
      Add ("native_workspace", To_String (Expected.Execution.Workspace_Id));
      Add ("native_invocation", To_String (Expected.Execution.Invocation_Id));
      Add ("manifest", O.Image (Expected.Manifest));
      Add ("request", O.Image (Expected.Request_Digest));
      Add ("assessment", Expected.Assessment_Run'Image);
      Add ("assessment_state", Current.Assessment.Run.State'Image);
      Add ("assessment_format", Current.Assessment.Run.Format'Image);
      Add ("assessment_started", Ada_Quality.Reporting.Image (Current.Assessment.Run.Started_At));
      Add ("assessment_finished", Ada_Quality.Reporting.Image (Current.Assessment.Run.Finished_At));
      Add ("candidate_source", Current.Assessment.Run.Candidate_Source'Image);
      Add ("evidence", Improve.Source.Assessment_Fingerprint
           (Current.Assessment, Settings.Maximum_Normalized_Finding_Bytes));
      Add ("execution_count", Natural'Image (Natural (Current.Assessment.Executions.Length)));
      for Execution of Current.Assessment.Executions loop
         Add ("execution_id", Execution.Id'Image);
         Add ("execution_run", Execution.Run_Id'Image);
         Add ("execution_tool", To_String (Execution.Tool));
         Add ("execution_command", To_String (Execution.Command));
         Add ("execution_status", Execution.Status'Image);
         Add ("execution_exit", Execution.Exit_Code'Image);
         Add ("execution_digest", To_String (Execution.Output_Digest));
         Add ("execution_bytes", Execution.Output_Bytes'Image);
         Add ("execution_truncated", Execution.Truncated'Image);
      end loop;
      Add ("maximum_findings", Settings.Maximum_Assessment_Findings'Image);
      Add ("maximum_bytes", Settings.Maximum_Normalized_Finding_Bytes'Image);
      Add ("fresh", Settings.Require_Fresh_Measurement'Image);
      Add ("same_policy", Settings.Require_Same_Policy'Image);
      Add ("same_toolchain", Settings.Require_Same_Toolchain'Image);
      Add ("no_new_critical", Settings.Require_No_New_Critical_Findings'Image);
      Add ("outcome", Improve.Model.Image (Result.Outcome));
      Add ("comparable", Is_Comparable'Image);
      Add ("matched", Result.Matched'Image);
      Add ("total", Result.Total'Image);
      Add ("explanation", To_String (Result.Explanation));
      return Improve.Canonical_Digests.Finish (Digest, "preliminary-candidate-sha256-v1:");
   end Report_Identity;

   function Evaluate
     (Plan : Improve.Model.Plan_Revision; Current : Improve.Source.Selection;
      Request : O.Assessment_Request; Observed_Execution : Native_Execution;
      Expected : Acceptance_Contract; Settings : Policy;
      Subject : Ada_Quality.Candidate_Sources.View := Ada_Quality.Candidate_Sources.No_Candidate)
      return Preliminary_Report
   is
   begin
      Check_Plan (Plan, Expected);
      Check_Execution (Observed_Execution, Expected);
      Check_Request (Plan, Request, Expected);
      Check_Measurements (Plan, Current, Request, Expected);
      if Ada_Quality.Candidate_Sources.Identity (Subject) /= "" then
         Require
           (Expected.Native_Identity = Ada_Quality.Candidate_Sources.Identity (Subject)
            and then Expected.Manifest = Ada_Quality.Candidate_Sources.Manifest (Subject)
            and then Plan.Project.Path = Ada_Quality.Candidate_Sources.Registered_Path (Subject),
            "candidate audit source differs from the assessed immutable subject");
      end if;
      declare
         Result : constant Report := Evaluate_Subject
           (Plan, Current, Settings, To_String (Expected.Task_Id), Improve.Model.UString_Vectors.Empty_Vector,
            Allow_Candidate => True, Subject => Subject);
         Decision : Task_Result;
      begin
         Require (Natural (Result.Tasks.Length) = 1, "preliminary verification did not evaluate exactly one task");
         Decision := Result.Tasks.First_Element;
         if Decision.Outcome /= Result.Outcome then
            Decision.Outcome := Result.Outcome;
            Decision.Explanation := Result.Explanation;
         end if;
         return
           (Present => True, Expected => Expected, Original_Request => Request,
            Result => Decision, Is_Comparable => Result.Comparable,
            Digest => To_Unbounded_String
              (Report_Identity (Plan, Current, Expected, Settings, Decision, Result.Comparable)));
      end;
   end Evaluate;

   function Contract (Value : Preliminary_Report) return Acceptance_Contract is
   begin
      Require (Value.Present, "preliminary candidate report is absent");
      return Value.Expected;
   end Contract;

   function Request (Value : Preliminary_Report) return O.Assessment_Request is
   begin
      Require (Value.Present, "preliminary candidate report is absent");
      return Value.Original_Request;
   end Request;

   function Conclusion (Value : Preliminary_Report) return Task_Result is
   begin
      Require (Value.Present, "preliminary candidate report is absent");
      return Value.Result;
   end Conclusion;

   function Comparable (Value : Preliminary_Report) return Boolean is
   begin
      Require (Value.Present, "preliminary candidate report is absent");
      return Value.Is_Comparable;
   end Comparable;

   function Identity (Value : Preliminary_Report) return String is
   begin
      Require (Value.Present, "preliminary candidate report is absent");
      return To_String (Value.Digest);
   end Identity;
end Improve.Verification.Candidates;
