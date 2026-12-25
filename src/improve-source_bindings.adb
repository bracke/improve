with Ada.Directories;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada_Quality.Checks;
with Improve.Source;
with Model_Runner.Errors;
with Model_Runner.Framework.Configuration_Records;
with Model_Runner.Framework.Records;
with Model_Runner.Framework.Repository;
with Model_Runner.Framework.Stores;

package body Improve.Source_Bindings is
   package Stores renames Model_Runner.Framework.Stores;
   package Repository renames Model_Runner.Framework.Repository;

   type Native_Snapshot is record
      Source, Project, Policy, Content : Text;
   end record;

   function Read_Native (Root, Expected_Native, Workspace : String) return Native_Snapshot is
      Store : Stores.Store;
      Status : Model_Runner.Errors.Error_Info;
      Configuration : Model_Runner.Framework.Records.Item;
   begin
      Stores.Open_To_Read (Store, Root, Status);
      if Model_Runner.Errors.Is_Error (Status) then
         raise Dependency_Error with "native project is unavailable for source binding";
      end if;
      Model_Runner.Framework.Configuration_Records.Read (Store, Configuration, Status);
      if Model_Runner.Errors.Is_Error (Status) then
         raise Dependency_Error with "native execution configuration is unavailable for source binding";
      end if;
      if Model_Runner.Framework.Records.Get (Configuration, "scalar.work.integrate") /= "qualified" or else
        Model_Runner.Framework.Records.Get (Configuration, "scalar.work.isolation") /= "workspace" or else
        Model_Runner.Framework.Records.Get (Configuration, "scalar.execution.confine_writes") /= "true"
      then
         raise Data_Error with "coordinated source binding requires qualified isolated native execution";
      end if;
      declare
         Graph : constant Repository.Graph := Repository.Now (Store);
         Current : constant String := Repository.Graph_Fingerprint (Graph);
         Historical : constant Boolean := Expected_Native /= "" and then Expected_Native /= Current;
         Result : constant Native_Snapshot :=
           (To_Unbounded_String
              (if Historical then Repository.Legacy_Revision (Store, Workspace, Registered => True) else Current),
            To_Unbounded_String (Stores.Project_Id (Store)),
            To_Unbounded_String (Model_Runner.Framework.Records.Fingerprint_Of (Configuration)),
            To_Unbounded_String (Current));
      begin
         if Repository.Unread_Count (Graph) /= 0 then
            raise Data_Error with "native source binding requires a complete readable repository";
         end if;
         Stores.Close (Store);
         if Historical and then Result.Source /= Expected_Native then
            raise Data_Error with "native admission revision differs from the active workspace";
         end if;
         return Result;
      end;
   end Read_Native;

   function Capture
     (Root, State_Path, Expected_Quality_Source : String;
      Limits : Improve.Config.Evidence_Limits := Improve.Config.Default_Evidence_Limits;
      Expected_Native, Workspace : String := "") return Snapshot is
      Result : Snapshot;
      Native : Native_Snapshot;
      Canonical_Root : constant String := Ada.Directories.Full_Name (Root);
      Canonical_State : constant String := Ada.Directories.Full_Name (State_Path);
      State_Within_Project : constant Boolean := Canonical_State = Canonical_Root or else
        (Canonical_State'Length > Canonical_Root'Length and then
         Canonical_State (1 .. Canonical_Root'Length + 1) = Canonical_Root & "/");

      function Working return String is
        (Improve.Source.Working_Fingerprint
           (Root, State_Path, Limits.Source_File_Bytes, Limits.Source_Total_Bytes));
   begin
      Result.Quality_Source := To_Unbounded_String (Ada_Quality.Checks.Source_Fingerprint (Root));
      if To_String (Result.Quality_Source) /= Expected_Quality_Source then
         raise Data_Error with "source binding differs from the selected AQ assessment";
      end if;
      Result.Working_Source := To_Unbounded_String (Working);
      if State_Within_Project then
         raise Data_Error with "coordinated source binding requires Improve state outside the project root";
      elsif not Ada.Directories.Exists (Root & "/.model_runner") then
         raise Dependency_Error with "coordinated source binding requires an initialized native project";
      end if;
      Native := Read_Native (Root, Expected_Native, Workspace);
      if Working /= To_String (Result.Working_Source) or else
        Ada_Quality.Checks.Source_Fingerprint (Root) /= Expected_Quality_Source or else
        Read_Native (Root, Expected_Native, Workspace) /= Native
      then
         raise Data_Error with "project identities changed while capturing source bindings";
      end if;
      Result.Native_Source := Native.Source;
      Result.Content_Source := Native.Content;
      Result.Native_Project := Native.Project;
      Result.Native_Policy := Native.Policy;
      return Result;
   end Capture;
end Improve.Source_Bindings;
