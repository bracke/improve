separate (Improve.Operations.Verification)
function Run_Candidate
  (State_Path, Quality_Path, Native_Runner : String;
   Expected : Improve.Verification.Candidates.Acceptance_Contract;
   Inherited_Policy : Ada_Quality.Policy.Quality_Policy;
   Settings : Improve.Config.Settings) return Improve.Verification.Candidates.Preliminary_Report
is
   package C renames Improve.Verification.Candidates;
   State : Improve.Storage.Store;
   Quality : Improve.Source.Repository;
   Plan : Improve.Model.Plan_Revision;
   Existing : Improve.State.Publication_Vectors.Vector;
   Limits : constant Improve.Storage.Persistence_Limits := Improve.Operations.Storage_Limits (Settings);

   procedure Load_Plan is
   begin
      if Expected.Version /= 1 or else Expected.Plan_Revision = 0 or else Length (Expected.Plan_Id) = 0
        or else Length (Expected.Task_Id) = 0 or else Expected.Assessment_Run = 0
      then
         raise Data_Error with "preliminary candidate verification requires a complete exact version-1 contract";
      end if;
      Improve.Storage.Open (State, State_Path, Writable => False, Limits => Limits);
      Plan := Improve.Storage.Load
        (State, To_String (Expected.Plan_Id), Positive (Expected.Plan_Revision), Limits);
      Existing := Improve.Storage.Publications
        (State, To_String (Plan.Plan_Id), Limits.Maximum_History, Limits);
      Improve.Storage.Close (State);
      if Expected.Plan_Fingerprint /= Plan.Fingerprint or else To_String (Expected.Task_Contract) /=
        Improve.Model.Effective_Task_Contract_Fingerprint (Plan, Expected.Task_Id)
      then
         raise Data_Error with "preliminary candidate acceptance contract differs from the stored plan revision";
      end if;
   end Load_Plan;

   procedure Check_Publication is
      Selected : Improve.Model.UString_Vectors.Vector;
      Found : Boolean := False;
   begin
      Selected.Append (Expected.Task_Id);
      declare
         Native : constant Improve.Workflow.Publication_Result := Improve.Workflow.Publish
           (To_String (Plan.Project.Path),
            Improve.Operations.Publication_Namespace (State_Path, Limits, Initialize => False), Plan,
            To_String (Settings.Task_Kind), Existing, Selected, Existing_Only => True, Dry_Run => True);
      begin
         for Task_Value of Native.Tasks loop
            if Task_Value.Improve_Id = Expected.Task_Id then
               if Found or else not Task_Value.Recovered or else Length (Task_Value.Harness_Id) = 0
                 or else Task_Value.Harness_Id /= Expected.Execution.Task_Id
                 or else Task_Value.Contract /= Expected.Task_Contract
               then
                  raise Data_Error with "candidate native task does not match the authenticated Improve publication";
               end if;
               Found := True;
            end if;
         end loop;
      end;
      if not Found then raise Data_Error with "candidate task has no authenticated native publication"; end if;
   end Check_Publication;
begin
   Load_Plan;
   Improve.Publication_Authorization.Validate
     (Plan, State_Path, Quality_Path, Improve.Operations.Quality_Load_Limits (Settings),
      Improve.Config.Evidence_Limits_Of (Settings),
      Candidate_Workspace => To_String (Expected.Execution.Workspace_Id));
   Check_Publication;
   declare
      Native : constant Improve.Candidate_Sources.Resolution := Improve.Candidate_Sources.Resolve
        (To_String (Plan.Project.Path), To_String (Expected.Native_Identity), Native_Runner, Expected.Manifest);
   begin
      Improve.Source.Open
        (Quality, Quality_Path, Improve.Operations.Quality_Load_Limits (Settings),
         Settings.Maximum_Quality_Database_Bytes);
      declare
         Selected : constant Improve.Source.Candidates.Candidate_Selection := Improve.Source.Candidates.Read
           (Quality, Plan.Project, Positive (Expected.Assessment_Run), To_String (Expected.Native_Identity),
            Expected.Manifest, Settings.Maximum_Assessment_Bytes);
      begin
         Improve.Source.Close (Quality);
         declare
            Result : constant C.Preliminary_Report := C.Evaluate
              (Plan, Selected.Current, Selected.Request, Native.Execution, Expected,
               Improve.Operations.Verification_Policy (Settings), Native.Subject);
         begin
            if not Ada_Quality.Operation_Inputs.Match (Selected.Request, Inherited_Policy, Native.Subject) then
               raise Data_Error with "candidate policy, source, dependencies, toolchain or producer profile changed";
            end if;
            return Result;
         end;
      end;
   end;
end Run_Candidate;
