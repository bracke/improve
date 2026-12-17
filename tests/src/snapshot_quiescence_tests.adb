with Ada.Command_Line;
with Ada.Directories;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit;
with AUnit.Assertions; use AUnit.Assertions;
with AUnit.Reporter.Text;
with AUnit.Run;
with AUnit.Test_Caller;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;
with Ada_Quality.Temporary_Directories;
with GNAT.SHA256;
with Hostkit;
with Hostkit.Process;
with Improve;
with Improve.Model;
with Improve.Storage;
with Improve.Storage.Schema_Testing;
with Improve.Storage.Snapshots;
with Improve_Test_Support;
with Project_Tools.Files;

--  Disposable owner fixtures; no production, remediation, or activation credit.
procedure Snapshot_Quiescence_Tests is
   package Q renames Improve.Storage.Snapshots;
   package S renames Improve.Storage;
   package T renames Ada_Quality.Temporary_Directories;
   use type AUnit.Status;
   type Fixture is new AUnit.Test_Fixtures.Test_Fixture with null record;
   package Caller is new AUnit.Test_Caller (Fixture);

   function Digest (Path : String) return String is
     (GNAT.SHA256.Digest (Project_Tools.Files.Read_Raw_File (Path)));

   function Probe (Path : String; Identity : String := "") return Integer is
      Outcome : Hostkit.Process.Process_Outcome;
      Args : Hostkit.String_Vectors.Vector;
   begin
      Args.Append (To_Unbounded_String (if Identity = "" then "--try-writer" else "--try-snapshot"));
      Args.Append (To_Unbounded_String (Path));
      if Identity /= "" then Args.Append (To_Unbounded_String (Identity)); end if;
      Outcome := Hostkit.Process.Run_Captured
        (Ada.Directories.Full_Name (Ada.Command_Line.Command_Name), Args, Timeout_Ms => 10_000);
      Assert (Outcome.Started and then not Outcome.Timed_Out, "separate owner probe must actually finish");
      return Outcome.Exit_Status;
   end Probe;

   procedure Create
     (Temp : in out T.Temporary_Directory; Label : String; Path, Identity : out Unbounded_String) is
      Store : S.Store;
   begin
      T.Create (Temp, Label);
      Path := To_Unbounded_String (T.Child (Temp, "state.db"));
      S.Open (Store, To_String (Path), Writable => True);
      Identity := To_Unbounded_String (S.Identity (Store));
      S.Close (Store);
   end Create;

   procedure Refuse (Path, Identity : String) is
      Rejected : Boolean := False;
   begin
      begin
         declare
            Guard : constant Q.Guard := Q.Hold (Path, Identity);
         begin
            Assert (Q.Ready (Guard), "returned snapshot guard cannot represent missing evidence");
         end;
      exception
         when Q.Refused | Improve.Dependency_Error | Improve.Data_Error => Rejected := True;
      end;
      Assert (Rejected, "unproven owner snapshot was accepted");
   end Refuse;

   procedure Check_Exclusion (Item : in out Fixture) is
      pragma Unreferenced (Item);
      Temp : T.Temporary_Directory;
      Path, Identity, Before : Unbounded_String;
      Store, Reader : S.Store;
   begin
      Create (Temp, "improve-snapshot-writers", Path, Identity);
      S.Open (Store, To_String (Path), Writable => True);
      Assert (Probe (To_String (Path), To_String (Identity)) = 23,
              "existing writer excludes a real separate snapshot acquirer");
      S.Close (Store);
      Before := To_Unbounded_String (Digest (To_String (Path)));
      declare
         Guard : Q.Guard := Q.Hold (To_String (Path), To_String (Identity));
      begin
         Assert (Q.Ready (Guard) and then Q.Identity (Guard) = To_String (Identity)
                 and then Q.Schema_Version (Guard) = 8 and then Q.Generation (Guard) > 0
                 and then Q.Snapshot_Identity (Guard) /= ""
                 and then Q.Location (Guard) = Ada.Directories.Full_Name (To_String (Path)),
                 "producer guard binds its authoritative UUID, schema, generation and carrier");
         Assert (Probe (To_String (Path)) = 23, "held snapshot excludes a real separate writer");
         S.Open (Reader, To_String (Path), Writable => False);
         Assert (S.Identity (Reader) = To_String (Identity), "independent readers retain the same owner identity");
         S.Close (Reader);
         Assert (Digest (To_String (Path)) = To_String (Before), "quiescence preserves state bytes");
         Q.Release (Guard);
         Q.Release (Guard);
         Assert (not Q.Ready (Guard) and then Q.Identity (Guard) = "" and then Q.Schema_Version (Guard) = 0
                 and then Q.Generation (Guard) = 0 and then Q.Snapshot_Identity (Guard) = ""
                 and then Q.Location (Guard) = "", "released guard exposes no usable descriptor");
         Assert (Probe (To_String (Path)) = 0, "explicit release permits a new writer");
      end;
      T.Cleanup (Temp);
   end Check_Exclusion;

   procedure Check_Refusals (Item : in out Fixture) is
      pragma Unreferenced (Item);
      Temp : T.Temporary_Directory;
      Path, Identity, Before : Unbounded_String;
   begin
      Create (Temp, "improve-snapshot-refusals", Path, Identity);
      Before := To_Unbounded_String (Digest (To_String (Path)));
      Refuse (T.Child (Temp, "missing.db"), To_String (Identity));
      Assert (not Ada.Directories.Exists (T.Child (Temp, "missing.db")), "missing state is never created");
      Refuse (To_String (Path), "");
      Refuse (To_String (Path), "different-owner-identity");
      Assert (Digest (To_String (Path)) = To_String (Before), "identity refusal preserves state bytes");
      Assert (Probe (To_String (Path)) = 0, "failed acquisition releases its process hold");
      Project_Tools.Files.Write_Raw_File (To_String (Path) & ".wal", "explicit corrupt disposable WAL fixture");
      Refuse (To_String (Path), To_String (Identity));
      Assert (Digest (To_String (Path)) = To_String (Before)
              and then Project_Tools.Files.Read_Raw_File (To_String (Path) & ".wal")
                = "explicit corrupt disposable WAL fixture", "snapshot refusal never performs recovery");
      Ada.Directories.Delete_File (To_String (Path) & ".wal");
      S.Schema_Testing.Downgrade_To_Version_7 (To_String (Path));
      Before := To_Unbounded_String (Digest (To_String (Path)));
      Refuse (To_String (Path), To_String (Identity));
      Assert (Digest (To_String (Path)) = To_String (Before), "snapshot refusal never migrates legacy state");
      T.Cleanup (Temp);
   end Check_Refusals;

   procedure Check_Publication (Item : in out Fixture) is
      pragma Unreferenced (Item);
      Data : constant Improve_Test_Support.Fixture := Improve_Test_Support.Build_Fixture ("snapshot-publication");
      Path : constant String := To_String (Data.Directory) & "/snapshot-state.db";
      Draft : constant Improve.Model.Plan_Revision := Improve_Test_Support.Draft_For (Data);
      Store : S.Store;
      Identity, Before : Unbounded_String;
      Task_Ids : Improve.Model.UString_Vectors.Vector;
      Operation : Positive;
   begin
      S.Open (Store, Path, Writable => True);
      Identity := To_Unbounded_String (S.Identity (Store));
      declare
         Saved : constant S.Save_Result := S.Save (Store, Draft);
      begin
         Task_Ids.Append (Saved.Plan.Tasks.First_Element.Id);
         Operation := S.Begin_Publication (Store, Saved.Plan, "remediation", Task_Ids);
      end;
      S.Close (Store);
      Before := To_Unbounded_String (Digest (Path));
      Refuse (Path, To_String (Identity));
      Assert (Digest (Path) = To_String (Before), "pending-publication refusal preserves exact durable intent");
      S.Open (Store, Path, Writable => True);
      S.Complete_Publication (Store, Operation);
      S.Close (Store);
      declare
         Guard : constant Q.Guard := Q.Hold (Path, To_String (Identity));
      begin
         Assert (Q.Ready (Guard), "reconciled terminal publication permits stable state capture");
      end;
      Assert (Probe (Path) = 0, "scope finalization releases the owner process hold");
      Improve_Test_Support.Remove (Data);
   end Check_Publication;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite := new AUnit.Test_Suites.Test_Suite;
   begin
      Result.Add_Test (Caller.Create ("Improve snapshot excludes actual external writers", Check_Exclusion'Access));
      Result.Add_Test (Caller.Create ("Improve snapshot refuses unproven evidence", Check_Refusals'Access));
      Result.Add_Test
        (Caller.Create ("Improve snapshot rejects unresolved publication intent", Check_Publication'Access));
      return Result;
   end Suite;
   function Execute is new AUnit.Run.Test_Runner_With_Status (Suite);
   Reporter : AUnit.Reporter.Text.Text_Reporter;
begin
   if Ada.Command_Line.Argument_Count = 2 and then Ada.Command_Line.Argument (1) = "--try-writer" then
      declare
         Store : S.Store;
      begin
         S.Open (Store, Ada.Command_Line.Argument (2), Writable => True);
         S.Close (Store);
      exception
         when Improve.Dependency_Error | Improve.Data_Error => Ada.Command_Line.Set_Exit_Status (23);
      end;
      return;
   end if;
   if Ada.Command_Line.Argument_Count = 3 and then Ada.Command_Line.Argument (1) = "--try-snapshot" then
      begin
         declare
            Guard : constant Q.Guard := Q.Hold (Ada.Command_Line.Argument (2), Ada.Command_Line.Argument (3));
         begin
            if not Q.Ready (Guard) then Ada.Command_Line.Set_Exit_Status (24); end if;
         end;
      exception
         when Q.Refused | Improve.Dependency_Error | Improve.Data_Error => Ada.Command_Line.Set_Exit_Status (23);
      end;
      return;
   end if;
   if Execute (Reporter) = AUnit.Failure then Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure); end if;
end Snapshot_Quiescence_Tests;
