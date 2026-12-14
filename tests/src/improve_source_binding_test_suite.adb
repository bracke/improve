with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit;
with AUnit.Assertions; use AUnit.Assertions;
with AUnit.Simple_Test_Cases;
with Improve.CLI;
with Improve.Config;
with Improve.Findings;
with Improve.JSON;
with Improve.Model;
with Improve.Operations;
with Improve.Planner;
with Improve.Source;
with Improve.Storage;
with Improve.Source_Bindings;
with Hostkit.Metadata;
with Ada_Quality.Checks;
with Improve_Test_Support; use Improve_Test_Support;

package body Improve_Source_Binding_Test_Suite is
   type Binding_Case is new AUnit.Simple_Test_Cases.Test_Case with null record;
   type Case_Access is access all Binding_Case;
   overriding function Name (Item : Binding_Case) return AUnit.Message_String is
     (AUnit.Format ("IMP_SOURCE_BINDING_CONTRACT"));
   overriding procedure Run_Test (Item : in out Binding_Case);
   overriding procedure Run_Test (Item : in out Binding_Case) is
      pragma Unreferenced (Item);
      Data : constant Fixture := Build_Fixture ("owner_source_binding");
      Quality : Improve.Source.Repository;
      State : Improve.Storage.Store;
      Parsed : constant Improve.CLI.Invocation := Improve.CLI.Parse
        (Args ("plan|--project|1|--bind-sources|--dry-run"));
      procedure Check_Native_Capture is
      begin
         declare
            Root : constant String := To_String (Data.Target);
            State_Path : constant String := To_String (Data.Directory) & "/capture.db";
            Expected : constant String := Ada_Quality.Checks.Source_Fingerprint (Root);
            Snapshot : Improve.Source_Bindings.Snapshot;
            pragma Unreferenced (Snapshot);
            Count : Natural := 0;
         begin
            begin
               Snapshot := Improve.Source_Bindings.Capture (Root, State_Path, "wrong-assessment");
            exception
               when Improve.Data_Error => Count := Count + 1;
            end;
            begin
               Snapshot := Improve.Source_Bindings.Capture (Root, Root & "/internal.db", Expected);
            exception
               when Improve.Data_Error => Count := Count + 1;
            end;
            begin
               Snapshot := Improve.Source_Bindings.Capture (Root, State_Path, Expected);
            exception
               when Improve.Dependency_Error => Count := Count + 1;
            end;
            Initialize_Harness (Root);
            begin
               Snapshot := Improve.Source_Bindings.Capture (Root, State_Path, Expected);
            exception
               when Improve.Data_Error => Count := Count + 1;
            end;
            Assert (Count = 4,
                    "bound planning refuses wrong AQ, in-project state, missing native, and unsafe native mode");
         end;
         declare
            Native_Data : constant Fixture := Build_Fixture ("qualified_capture");
            Root : constant String := To_String (Native_Data.Target);
            State_Path : constant String := To_String (Native_Data.Directory) & "/capture.db";
            Expected : constant String := Ada_Quality.Checks.Source_Fingerprint (Root);
            Snapshot, Repeated : Improve.Source_Bindings.Snapshot;
            procedure Check_Mode_Binding is
               Known : Boolean;
               Path : constant String := Root & "/alire.toml";
               Original : constant Natural := Hostkit.Metadata.File_Permission_Bits (Path, Known);
               Changed : Improve.Source_Bindings.Snapshot;
            begin
               Assert (Known and then Hostkit.Metadata.Set_Permissions (Path, 8#751#), "mode fixture unavailable");
               Changed := Improve.Source_Bindings.Capture (Root, State_Path, Expected);
               Assert (Hostkit.Metadata.Set_Permissions (Path, Original), "mode fixture could not be restored");
               Assert (Changed.Quality_Source = Snapshot.Quality_Source
                       and then Changed.Working_Source /= Snapshot.Working_Source,
                       "opaque AQ identity incorrectly replaced executable-aware working source");
               Assert (Improve.Source_Bindings.Capture (Root, State_Path, Expected).Working_Source =
                       Snapshot.Working_Source, "restored exact executable mask changed source identity");
            end Check_Mode_Binding;
         begin
            Initialize_Harness (Root, Qualified => True);
            Snapshot := Improve.Source_Bindings.Capture (Root, State_Path, Expected);
            Repeated := Improve.Source_Bindings.Capture (Root, State_Path, Expected);
            Assert (Snapshot.Quality_Source = To_Unbounded_String (Expected) and then
                    Snapshot.Working_Source = Repeated.Working_Source and then
                    Snapshot.Native_Source = Repeated.Native_Source and then
                    Length (Snapshot.Native_Project) > 0 and then Length (Snapshot.Native_Policy) > 0,
                    "qualified native capture preserves independent stable owner identities");
            Check_Mode_Binding;
            Remove (Native_Data);
         end;
      end Check_Native_Capture;
   begin
      Assert (Parsed.Bind_Sources and then Parsed.Dry_Run, "source binding flag did not parse");
      Must_Reject ("plan|--project|1|--bind-sources|--bind-sources", "more than once");
      Must_Reject ("plan|--project|1|--bind-sources=true", "value");
      Must_Reject ("status|--bind-sources", "--bind-sources");
      Must_Reject ("plan|show|PLAN-000001|--bind-sources", "--bind-sources");
      Check_Native_Capture;
      Improve.Source.Open (Quality, To_String (Data.Database));
      declare
         Project : constant Improve.Model.Project_Reference :=
           Improve.Source.Resolve_Project (Quality, Id_Image (Data.Project));
         Selected : constant Improve.Source.Selection := Improve.Source.Select_Assessment (Quality, Project);
         Findings : constant Improve.Model.Finding_Vectors.Vector := Improve.Findings.Normalize (Selected);
         Policy : constant Improve.Planner.Policy := Improve.Operations.Planning_Policy (Improve.Config.Defaults);
         Legacy : constant Improve.Model.Plan_Revision := Improve.Planner.Generate (Selected, Findings, Policy);
         Explicit_Legacy : constant Improve.Model.Plan_Revision := Improve.Planner.Generate
           (Selected, Findings, Policy, To_String (Legacy.Working_Source_Id), "", "", "");
         Bound : constant Improve.Model.Plan_Revision := Improve.Planner.Generate
           (Selected, Findings, Policy, To_String (Legacy.Working_Source_Id),
            "native-source", "native-project", "native-policy");
         Changed : Improve.Model.Plan_Revision := Bound;
         Saved, Repeated : Improve.Storage.Save_Result;
         Loaded : Improve.Model.Plan_Revision;
         Rejected : Boolean := False;
         procedure Reject_Partial (Source, Project_Id, Native_Policy : String) is
         begin
            declare
               Invalid : constant Improve.Model.Plan_Revision := Improve.Planner.Generate
                 (Selected, Findings, Policy, To_String (Legacy.Working_Source_Id), Source, Project_Id, Native_Policy);
               pragma Unreferenced (Invalid);
            begin
               null;
            end;
            Assert (False, "planner accepted incomplete native owner identities");
         exception
            when Improve.Data_Error => null;
         end Reject_Partial;
      begin
         Reject_Partial ("", "native-project", "native-policy");
         Reject_Partial ("native-source", "", "native-policy");
         Reject_Partial ("native-source", "native-project", "");
         Assert (Legacy.Fingerprint = Explicit_Legacy.Fingerprint and then
                 Improve.Model.Plan_Content_Fingerprint (Legacy) =
                 Improve.Model.Plan_Content_Fingerprint (Explicit_Legacy), "legacy plan identity changed");
         Assert (Bound.Fingerprint /= Legacy.Fingerprint and then
                 Improve.Model.Plan_Content_Fingerprint (Bound) /=
                 Improve.Model.Plan_Content_Fingerprint (Legacy), "native binding was not included in both digests");
         Assert (Ada.Strings.Fixed.Index (Improve.JSON.Plan (Legacy, True), "source_binding") = 0 and then
                 Ada.Strings.Fixed.Index (Improve.JSON.Plan (Bound, True),
                  """contract"":""planned-source-binding-v1""") > 0, "conditional JSON binding contract");
         for Field in 1 .. 3 loop
            Changed := Bound;
            case Field is
               when 1 => Changed.Native_Source_Id := To_Unbounded_String ("changed-native-source");
               when 2 => Changed.Native_Project_Id := To_Unbounded_String ("changed-native-project");
               when 3 => Changed.Native_Policy_Id := To_Unbounded_String ("changed-native-policy");
            end case;
            Assert (Improve.Model.Plan_Content_Fingerprint (Changed) /=
                    Improve.Model.Plan_Content_Fingerprint (Bound), "owner identity absent from content digest");
         end loop;
         Changed := Bound;
         Changed.Native_Project_Id := Null_Unbounded_String;
         begin
            Improve.Model.Validate (Changed);
         exception
            when Improve.Data_Error => Rejected := True;
         end;
         Assert (Rejected, "partial native identity accepted");
         Improve.Storage.Open (State, To_String (Data.Directory) & "/bound.db", Writable => True);
         Saved := Improve.Storage.Save (State, Bound);
         Repeated := Improve.Storage.Save (State, Bound);
         Assert (Repeated.Existing and then Repeated.Plan.Revision = Saved.Plan.Revision,
                 "identical bound plan created a second revision");
         Improve.Storage.Close (State);
         Improve.Storage.Open (State, To_String (Data.Directory) & "/bound.db", Writable => False);
         Loaded := Improve.Storage.Load (State, To_String (Saved.Plan.Plan_Id));
         Assert (Loaded.Native_Source_Id = Bound.Native_Source_Id and then
                 Loaded.Native_Project_Id = Bound.Native_Project_Id and then
                 Loaded.Native_Policy_Id = Bound.Native_Policy_Id and then
                 Improve.Model.Plan_Content_Fingerprint (Loaded) =
                 Improve.Model.Plan_Content_Fingerprint (Saved.Plan), "bound plan did not survive reopen");
         Improve.Storage.Close (State);
      end;
      Improve.Source.Close (Quality);
      Remove (Data);
   end Run_Test;
   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite := AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test (Case_Access'(new Binding_Case));
      return Result;
   end Suite;
end Improve_Source_Binding_Test_Suite;
