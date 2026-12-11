separate (Improve_Verification_Test_Suite)
procedure Check_Candidate_Contracts is
   package C renames Improve.Verification.Candidates;
   package O renames Ada_Quality.Assessment_Operations;
   package S renames Ada_Quality.Storage.Operations;
   use type O.Assessment_Request;
   use type O.Request_Digest;
   Data : constant Fixture := Build_Fixture ("candidate_exact_acceptance");
   State_Path : constant String := To_String (Data.Directory) & "/improve.db";
   Plan : Improve.Model.Plan_Revision := Draft_For (Data);
   Current : Improve.Source.Selection;
   Request : O.Assessment_Request;
   Expected : C.Acceptance_Contract;
   Execution : constant C.Native_Execution :=
     (Project_Id => To_Unbounded_String ("PROJECT-FIXTURE"), Task_Id => To_Unbounded_String ("TASK-001"),
      Generation => To_Unbounded_String ("1"), Workspace_Id => To_Unbounded_String ("WS-1"),
      Invocation_Id => To_Unbounded_String ("INV-1"));

   procedure Arrange is
      State : Improve.Storage.Store;
      Saved : Improve.Storage.Save_Result;
      Quality : Improve.Source.Repository;
      Store : Ada_Quality.Storage.Store;
      Worker : O.Worker_Id;
      Snapshot : S.Snapshot;
      Value : Ada_Quality.Types.Assessment;
      Run : constant Positive := Publish_Followup (Data);
   begin
      Improve.Storage.Open (State, State_Path, Writable => True);
      Saved := Improve.Storage.Save (State, Plan);
      Plan := Saved.Plan;
      Improve.Storage.Close (State);
      Improve.Source.Open (Quality, To_String (Data.Database));
      Current := Improve.Source.Select_Assessment
        (Quality, Improve.Source.Resolve_Project (Quality, Id_Image (Data.Project)), Run);
      Improve.Source.Close (Quality);
      Ada_Quality.Storage.Open (Store, To_String (Data.Database), Create_If_Missing => False);
      Assert (O.Parse_Operation_Id ("improve:candidate-contract", Request.Operation), "fixture caller identity");
      Assert (O.Parse_Worker_Id ("candidate-contract-worker", Worker), "fixture worker identity");
      Assert (O.Parse_Manifest_Digest ([1 .. 64 => 'b'], Request.Candidate_Manifest), "fixture manifest");
      Request.Database_Identity := To_Unbounded_String (S.Database_Identity (Store));
      Request.Project := O.Project_Id (Data.Project);
      Request.Project_Path := Plan.Project.Path;
      Request.Scope := O.Candidate_Source;
      Request.Scope_Identity := To_Unbounded_String ([1 .. 64 => 'a']);
      Request.Source_Fingerprint := To_Unbounded_String ("candidate-source");
      Request.Policy_Fingerprint := Current.Assessment.Run.Policy_Id;
      Request.Toolchain_Fingerprint := Current.Assessment.Run.Toolchain_Id;
      Request.Dependency_Fingerprint := To_Unbounded_String ("fixture-dependencies");
      Request.Profile_Fingerprint := To_Unbounded_String ("fixture-profile");
      Request.Attempt_Identity := To_Unbounded_String ("attempt-1");
      Snapshot := S.Prepare_Candidate (Store, Request);
      Snapshot := S.Claim (Store, Request.Operation, Worker);
      Value.Id := Snapshot.Run_Id;
      Value.Project_Id := Data.Project;
      Value.Project_Path := Request.Project_Path;
      Value.Scope := Request.Scope;
      Value.Scope_Identity := Request.Scope_Identity;
      Value.Candidate_Manifest := Request.Candidate_Manifest;
      Value.Source_Fingerprint := Request.Source_Fingerprint;
      Value.Policy_Fingerprint := Request.Policy_Fingerprint;
      Value.Toolchain_Fingerprint := Request.Toolchain_Fingerprint;
      Value.Status := Ada_Quality.Types.Assessment_Completed;
      Value.Results := Current.Assessment.Results;
      Value.Executions.Append
        (Ada_Quality.Types.Tool_Execution'
           (Tool => To_Unbounded_String ("fixture-check"), Command => To_Unbounded_String ("fixture-check"),
            Status => Ada_Quality.Types.Tool_Completed, Exit_Code => 0,
            Output_Digest => To_Unbounded_String ("cbf29ce484222325"),
            Output_Bytes => 0, Truncated => False));
      Snapshot := S.Publish (Store, Request.Operation, Worker, Snapshot.Fence, Value);
      Ada_Quality.Storage.Close (Store);
      Improve.Source.Open (Quality, To_String (Data.Database));
      declare
         Candidate : constant Improve.Source.Candidates.Candidate_Selection := Improve.Source.Candidates.Read
           (Quality, Current.Project, Positive (Snapshot.Run_Id), To_String (Request.Scope_Identity),
            Request.Candidate_Manifest);
      begin
         Current := Candidate.Current;
         Assert (Candidate.Request = Request and then Candidate.Digest = O.Digest (Request),
                 "read-only candidate selection substituted the original measurement request");
      end;
      Improve.Source.Close (Quality);
      Expected :=
        (Version => 1, Plan_Id => Plan.Plan_Id, Plan_Fingerprint => Plan.Fingerprint,
         Task_Id => Plan.Tasks.First_Element.Id,
         Task_Contract => To_Unbounded_String
           (Improve.Model.Effective_Task_Contract_Fingerprint (Plan, Plan.Tasks.First_Element.Id)),
         Plan_Revision => Plan.Revision, Native_Identity => Request.Scope_Identity, Execution => Execution,
         Manifest => Request.Candidate_Manifest, Assessment_Run => Snapshot.Run_Id,
         Request_Digest => O.Digest (Request));
   end Arrange;

   procedure Expect_Refusal
     (Contract : C.Acceptance_Contract; Observed : C.Native_Execution := Execution)
   is
      Refused : Boolean := False;
   begin
      begin
         declare
            Report : constant C.Preliminary_Report :=
              C.Evaluate (Plan, Current, Request, Observed, Contract, (others => <>));
            pragma Unreferenced (Report);
         begin
            null;
         end;
      exception
         when Improve.Data_Error => Refused := True;
      end;
      Assert (Refused, "preliminary verifier accepted a missing, unsupported or substituted acceptance binding");
   end Expect_Refusal;

   procedure Check_Substitutions is
      Changed : C.Acceptance_Contract := Expected;
      Other_Execution : C.Native_Execution := Execution;
   begin
      Changed.Version := 2;
      Expect_Refusal (Changed);
      Changed := Expected;
      Changed.Plan_Revision := Changed.Plan_Revision + 1;
      Expect_Refusal (Changed);
      Changed := Expected;
      Changed.Plan_Fingerprint := To_Unbounded_String ("different-plan");
      Expect_Refusal (Changed);
      Changed := Expected;
      Changed.Task_Contract := To_Unbounded_String ("different-contract");
      Expect_Refusal (Changed);
      Changed := Expected;
      Changed.Task_Id := To_Unbounded_String ("absent-task");
      Expect_Refusal (Changed);
      Changed := Expected;
      Changed.Assessment_Run := Changed.Assessment_Run + 1;
      Expect_Refusal (Changed);
      Changed := Expected;
      Changed.Native_Identity := To_Unbounded_String ([1 .. 64 => 'c']);
      Expect_Refusal (Changed);
      Changed := Expected;
      Assert (O.Parse_Manifest_Digest ([1 .. 64 => 'c'], Changed.Manifest), "other manifest");
      Expect_Refusal (Changed);
      Changed := Expected;
      Assert (O.Parse_Request_Digest ([1 .. 64 => 'c'], Changed.Request_Digest), "other request");
      Expect_Refusal (Changed);
      Other_Execution.Generation := To_Unbounded_String ("2");
      Expect_Refusal (Expected, Other_Execution);
      Other_Execution := Execution;
      Other_Execution.Invocation_Id := Null_Unbounded_String;
      Expect_Refusal (Expected, Other_Execution);
   end Check_Substitutions;

   procedure Check_Selection_Boundaries is
      type Fault is (Closed, Registered, Native_Substitution, Manifest_Substitution, Database_Substitution,
                     Path_Substitution, Bounded);
      Quality : Improve.Source.Repository;
      Other_Manifest : O.Manifest_Digest;
   begin
      Assert (O.Parse_Manifest_Digest ([1 .. 64 => 'c'], Other_Manifest), "other source manifest");
      for Kind in Fault loop
         declare
            Project : Improve.Model.Project_Reference := Plan.Project;
            Refused : Boolean := False;
         begin
            if Kind /= Closed then Improve.Source.Open (Quality, To_String (Data.Database)); end if;
            if Kind = Database_Substitution then Project.Database_Id := To_Unbounded_String ("another-db"); end if;
            if Kind = Path_Substitution then Append (Project.Path, "/another-project"); end if;
            begin
               declare
                  Selected : constant Improve.Source.Candidates.Candidate_Selection := Improve.Source.Candidates.Read
                    (Quality, Project,
                     (if Kind = Registered then Data.Run else Positive (Expected.Assessment_Run)),
                     (if Kind = Native_Substitution then [1 .. 64 => 'c'] else To_String (Expected.Native_Identity)),
                     (if Kind = Manifest_Substitution then Other_Manifest else Expected.Manifest),
                     (if Kind = Bounded then 1 else Improve.Config.Default_Maximum_Assessment_Bytes));
                  pragma Unreferenced (Selected);
               begin
                  null;
               end;
            exception
               when Improve.Data_Error | Improve.Dependency_Error => Refused := True;
            end;
            Improve.Source.Close (Quality);
            Assert (Refused, "candidate source selection accepted " & Kind'Image);
         end;
      end loop;
   end Check_Selection_Boundaries;

   procedure Check_Measurement_Substitutions is
      type Fault is (Registered, Incomplete, Project_Substitution, Source_Substitution, Policy_Substitution,
                     Projection_Substitution, Request_Substitution);
   begin
      for Kind in Fault loop
         declare
            Changed : Improve.Source.Selection := Current;
            Subject : O.Assessment_Request := Request;
            Refused : Boolean := False;
         begin
            case Kind is
               when Registered => Changed.Assessment.Run.Candidate_Source := False;
               when Incomplete => Changed.Assessment.Run.State := Ada_Quality.Types.Assessment_Interrupted;
               when Project_Substitution => Changed.Project.Database_Id := To_Unbounded_String ("other-db");
               when Source_Substitution => Changed.Assessment.Run.Source_Id := To_Unbounded_String ("other-source");
               when Policy_Substitution => Changed.Assessment.Run.Policy_Id := To_Unbounded_String ("other-policy");
               when Projection_Substitution => Changed.Baseline.Toolchain_Id := To_Unbounded_String ("other-tools");
               when Request_Substitution => Subject.Dependency_Fingerprint := To_Unbounded_String ("other-deps");
            end case;
            begin
               declare
                  Result : constant C.Preliminary_Report := C.Evaluate
                    (Plan, Changed, Subject, Execution, Expected, (others => <>));
                  pragma Unreferenced (Result);
               begin
                  null;
               end;
            exception
               when Improve.Data_Error => Refused := True;
            end;
            Assert (Refused, "candidate verification accepted " & Kind'Image);
         end;
      end loop;
   end Check_Measurement_Substitutions;

   procedure Check_Operation_Preflight is
      type Fault is (Version, Revision, Run, Plan_Content, Task_Content);
      Settings : constant Improve.Config.Settings := Improve.Config.Defaults;
   begin
      for Kind in Fault loop
         declare
            Changed : C.Acceptance_Contract := Expected;
            Refused : Boolean := False;
         begin
            case Kind is
               when Version => Changed.Version := 2;
               when Revision => Changed.Plan_Revision := 0;
               when Run => Changed.Assessment_Run := 0;
               when Plan_Content => Changed.Plan_Fingerprint := To_Unbounded_String ("different-plan");
               when Task_Content => Changed.Task_Contract := To_Unbounded_String ("different-task");
            end case;
            begin
               declare
                  Result : constant C.Preliminary_Report := Improve.Operations.Verification.Run_Candidate
                    (State_Path, To_String (Data.Database), "/not-an-authorized-native-runner", Changed,
                     Ada_Quality.Policy.Default, Settings);
                  pragma Unreferenced (Result);
               begin
                  null;
               end;
            exception
               when Improve.Data_Error => Refused := True;
            end;
            Assert (Refused, "candidate operation did not refuse " & Kind'Image & " before external lookup");
         end;
      end loop;
   end Check_Operation_Preflight;

   procedure Check_Preliminary is
      Report : constant C.Preliminary_Report :=
        C.Evaluate (Plan, Current, Request, Execution, Expected, (others => <>));
      Replay : constant C.Preliminary_Report :=
        C.Evaluate (Plan, Current, Request, Execution, Expected, (others => <>));
      State : Improve.Storage.Store;
   begin
      Assert (C.Conclusion (Report).Outcome = Improve.Model.Verified and then C.Comparable (Report),
              "passing candidate did not satisfy its exact preliminary task contract");
      Assert (C.Request (Report) = Request and then C.Contract (Report).Plan_Revision = Plan.Revision
              and then C.Identity (Report) = C.Identity (Replay),
              "preliminary verification lost its original request/revision or exact replay identity");
      Improve.Storage.Open (State, State_Path, Writable => False);
      Assert (Improve.Storage.Verifications (State, To_String (Plan.Plan_Id)).Is_Empty,
              "successful preliminary verification wrote authoritative task, plan or project verification");
      Improve.Storage.Close (State);
   end Check_Preliminary;

   procedure Check_Critical_Regression is
      Quality : Improve.Source.Repository;
      Run : constant Positive := Publish_Followup (Data, New_Critical => True);
      Changed : Improve.Source.Selection := Current;
      Passing : constant C.Preliminary_Report :=
        C.Evaluate (Plan, Current, Request, Execution, Expected, (others => <>));
   begin
      Improve.Source.Open (Quality, To_String (Data.Database));
      declare
         Critical : constant Improve.Source.Selection :=
           Improve.Source.Select_Assessment (Quality, Current.Project, Run);
      begin
         Changed.Assessment.Results := Critical.Assessment.Results;
      end;
      Improve.Source.Close (Quality);
      declare
         Regressed : constant C.Preliminary_Report :=
           C.Evaluate (Plan, Changed, Request, Execution, Expected, (others => <>));
      begin
         Assert (C.Conclusion (Regressed).Outcome = Improve.Model.Regressed and then C.Comparable (Regressed),
                 "preliminary candidate verification discarded the engine's new-critical policy veto");
         Assert (C.Identity (Regressed) /= C.Identity (Passing), "critical regression did not change report identity");
      end;
   end Check_Critical_Regression;
begin
   Arrange;
   Check_Preliminary;
   Check_Substitutions;
   Check_Selection_Boundaries;
   Check_Measurement_Substitutions;
   Check_Operation_Preflight;
   Check_Critical_Regression;
   Remove (Data);
end Check_Candidate_Contracts;
