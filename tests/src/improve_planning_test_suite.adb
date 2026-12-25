with Ada.Strings.Unbounded;
with Ada_Quality.Checks;
with Improve.Incident_Planning;
with AUnit;
with AUnit.Assertions;
with AUnit.Simple_Test_Cases;
with Improve;
with Improve.Config;
with Improve.Model;
with Improve.Operations.Planning;
with Improve.State;
with Hostkit.Fs;
with Project_Tools.Files;

package body Improve_Planning_Test_Suite is
   use AUnit.Assertions;

   type Planning_Case is new AUnit.Simple_Test_Cases.Test_Case with null record;
   type Case_Access is access all Planning_Case;

   overriding procedure Run_Test (Item : in out Planning_Case);

   overriding function Name (Item : Planning_Case) return AUnit.Message_String is
     (AUnit.Format ("IMP_PLANNING_ERROR_BOUNDARIES"));

   overriding procedure Run_Test (Item : in out Planning_Case) is
      pragma Unreferenced (Item);
      Root    : constant String := Hostkit.Fs.Create_Temporary_Directory ("improve-planning");
      Missing : constant String := Root & "/missing.db";
      State   : constant String := Root & "/state.db";
      Rejected : Natural := 0;
   begin
      begin
         declare
            Value : constant Improve.Operations.Planning.Generation_Result :=
              Improve.Operations.Planning.Generate
                (State, Missing, "1", 0, Improve.Config.Defaults, Dry_Run => True);
            pragma Unreferenced (Value);
         begin
            null;
         end;
      exception
         when Improve.Dependency_Error => Rejected := Rejected + 1;
      end;
      begin
         declare
            Value : constant Improve.Model.Plan_Revision :=
              Improve.Operations.Planning.Load (Missing, "PLAN-000001");
            pragma Unreferenced (Value);
         begin
            null;
         end;
      exception
         when Improve.Dependency_Error => Rejected := Rejected + 1;
      end;
      begin
         declare
            Value : constant Improve.State.Summary_Vectors.Vector :=
              Improve.Operations.Planning.List (State, Missing, "1");
            pragma Unreferenced (Value);
         begin
            null;
         end;
      exception
         when Improve.Dependency_Error => Rejected := Rejected + 1;
      end;
      begin
         declare
            Value : constant Improve.Model.Plan_Revision :=
              Improve.Operations.Planning.Approve (State, "PLAN-000001");
            pragma Unreferenced (Value);
         begin
            null;
         end;
      exception
         when Improve.Argument_Error => Rejected := Rejected + 1;
      end;
      Assert (Rejected = 4, "planning operations did not preserve their typed failure boundaries");
      Project_Tools.Files.Delete_Tree (Root);
   exception
      when others =>
         Project_Tools.Files.Delete_Tree (Root);
         raise;
   end Run_Test;

   type Incident_Case is new AUnit.Simple_Test_Cases.Test_Case with null record;
   type Incident_Access is access all Incident_Case;
   overriding procedure Run_Test (Item : in out Incident_Case);
   overriding function Name (Item : Incident_Case) return AUnit.Message_String is
     (AUnit.Format ("IMP_INCIDENT_PLANNING"));

   overriding procedure Run_Test (Item : in out Incident_Case) is
      pragma Unreferenced (Item);
      package P renames Improve.Incident_Planning;
      use type P.Action;
      use Ada.Strings.Unbounded;
      Source : constant String := "0123456789abcdef";
      Event : constant String (1 .. 64) := [others => '1'];
      Path : constant String := "src/example.adb";
      Original : constant String (1 .. 64) := [others => '2'];
      Revision : constant String (1 .. 40) := [others => '3'];
      Replacement : constant String (1 .. 64) := [others => '4'];
      Before : constant Ada_Quality.Checks.Source_Analysis :=
        (Production_Files => 1, Complexity_Violations => 1, Maximum_Complexity => 59, others => <>);
      After : Ada_Quality.Checks.Source_Analysis := (Production_Files => 1, Maximum_Complexity => 22, others => <>);
      Draft : P.Proposal;
      procedure Reject (Target, Commit, Candidate : String) is
      begin
         Draft := P.Plan ("PROJECT-1", Source, Event, Target, Original, Commit, Candidate);
         Assert (False, "unsafe or incomplete investigation accepted");
      exception
         when Improve.Argument_Error => null;
      end Reject;
   begin
      Draft := P.Plan ("PROJECT-1", Source, Event);
      Assert (Draft.Kind = P.Investigate_Prerequisite, "an unknown cause requires diagnosis");
      Draft := P.Plan ("PROJECT-1", Source, Event, Path, Original);
      Assert (Draft.Kind = P.Generate_Correction, "request an original correction without a revision");
      Draft := P.Plan ("PROJECT-1", Source, Event, Path, Original, Revision, Replacement);
      Assert (Draft.Kind = P.Verify_Upstream
              and then Draft.Identity = Improve.Stable_Digest (To_String (Draft.Body_Text))
              and then Index (Draft.Body_Text, "candidate_sha256=" & Replacement & ASCII.LF) > 0,
              "verification must bind the candidate identity");
      Reject ("src/../example.adb", Revision, Replacement);
      Reject (Path, Revision, Original);
      Reject (Path, "", Replacement);
      Reject (Path, Revision, "");
      Assert (P.Improves_Complexity (Before, After), "a scoped reduction should reach verification");
      After.Review_Waivers := 1;
      Assert (not P.Improves_Complexity (Before, After), "a waiver cannot establish improvement");
      After.Review_Waivers := 0;
      After.Production_Files := 0;
      Assert (not P.Improves_Complexity (Before, After), "deleting a unit cannot establish improvement");
   end Run_Test;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite := AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test (Case_Access'(new Planning_Case));
      Result.Add_Test (Incident_Access'(new Incident_Case));
      return Result;
   end Suite;
end Improve_Planning_Test_Suite;
