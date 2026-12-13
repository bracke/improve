with Ada.Containers;
with Ada.Strings.Unbounded;
with Improve.Findings;
with Improve.Planner;
with Improve.Plan_Diffs;
with Improve.Source;
with Improve.Source_Bindings;

package body Improve.Operations.Planning is
   use Ada.Strings.Unbounded;
   use type Ada.Containers.Count_Type;

   function Generate
     (State_Path       : String;
      Quality_Path     : String;
      Project_Selector : String;
      Run_Id           : Natural;
      Settings         : Improve.Config.Settings;
      Dry_Run          : Boolean;
      Provider         : access Improve.Refinement.Adapter'Class := null;
      Include_Native_Binding : Boolean := False) return Generation_Result is
      Quality : Improve.Source.Repository;
      procedure Require_Not_Cancelled is
      begin
         if Provider /= null and then Improve.Refinement.Cancellation_Requested (Provider.all) then
            Improve.Source.Close (Quality);
            raise Cancelled_Error with "plan generation cancelled";
         end if;
      end Require_Not_Cancelled;
   begin
      Improve.Source.Open
        (Quality, Quality_Path, Improve.Operations.Quality_Load_Limits (Settings),
         Settings.Maximum_Quality_Database_Bytes);
      declare
         Project  : constant Improve.Model.Project_Reference :=
           Improve.Source.Resolve_Project (Quality, Project_Selector);
         Selected : constant Improve.Source.Selection :=
           Improve.Source.Select_Assessment (Quality, Project, Run_Id, Settings.Maximum_Assessment_Bytes);
         Findings : constant Improve.Model.Finding_Vectors.Vector :=
           Improve.Findings.Normalize
             (Selected,
              Improve.Config.Quality_Severity (Settings.Minimum_Severity),
              Settings.Allow_Investigation_Tasks,
              Settings.Maximum_Assessment_Findings,
              Settings.Maximum_Normalized_Finding_Bytes);
         Binding : constant Improve.Source_Bindings.Snapshot :=
           (if Include_Native_Binding then Improve.Source_Bindings.Capture
              (To_String (Selected.Project.Path), State_Path, To_String (Selected.Baseline.Source_Id),
               Improve.Config.Evidence_Limits_Of (Settings))
            else (Quality_Source => Selected.Baseline.Source_Id,
                  Working_Source => To_Unbounded_String (Improve.Source.Working_Fingerprint
                    (To_String (Selected.Project.Path), State_Path,
                     Settings.Maximum_Source_File_Bytes, Settings.Maximum_Source_Total_Bytes)),
                  others => Null_Unbounded_String));
         Draft : constant Improve.Model.Plan_Revision :=
           Improve.Planner.Generate
             (Selected, Findings, Improve.Operations.Planning_Policy (Settings),
              To_String (Binding.Working_Source), To_String (Binding.Native_Source),
              To_String (Binding.Native_Project), To_String (Binding.Native_Policy));
         Final : Improve.Model.Plan_Revision := Draft;
      begin
         Require_Not_Cancelled;
         if Draft.Tasks.Length > Ada.Containers.Count_Type (Settings.Maximum_Output_Items) then
            raise Data_Error with "generated plan exceeds output.maximum_output_items";
         end if;
         if Provider /= null then
            begin
               Final := Improve.Refinement.Refine
                 (Draft, Improve.Operations.Refinement_Limits (Settings), Provider).Plan;
            exception
               when Cancelled_Error =>
                  Improve.Source.Close (Quality);
                  raise;
            end;
         end if;
         Require_Not_Cancelled;
         Improve.Source.Close (Quality);
         if Dry_Run then
            return (Plan => Final, Existing => False);
         end if;
         declare
            State : Improve.Storage.Store;
            Saved : Improve.Storage.Save_Result;
         begin
            Improve.Storage.Open
              (State, State_Path, Writable => True,
               Limits => Improve.Operations.Storage_Limits (Settings));
            if Provider /= null and then Improve.Refinement.Cancellation_Requested (Provider.all) then
               Improve.Storage.Close (State);
               raise Cancelled_Error with "plan generation cancelled before persistence";
            end if;
            Saved := Improve.Storage.Save
              (State, Final, Improve.Operations.Storage_Limits (Settings));
            Improve.Storage.Close (State);
            return (Plan => Saved.Plan, Existing => Saved.Existing);
         end;
      end;
   end Generate;

   function Load
     (State_Path : String;
      Plan_Id    : String;
      Revision   : Natural := 0;
      Limits     : Improve.Storage.Persistence_Limits := Improve.Storage.Default_Persistence_Limits)
      return Improve.Model.Plan_Revision is
      State : Improve.Storage.Store;
   begin
      Improve.Storage.Open (State, State_Path, Writable => False, Limits => Limits);
      declare
         Plan : constant Improve.Model.Plan_Revision :=
           (if Revision = 0 then Improve.Storage.Load (State, Plan_Id, Limits)
            else Improve.Storage.Load (State, Plan_Id, Positive (Revision), Limits));
      begin
         Improve.Storage.Close (State);
         return Plan;
      end;
   end Load;

   function List
     (State_Path       : String;
      Quality_Path     : String;
      Project_Selector : String;
      Maximum_Items    : Positive := Improve.Storage.Default_Query_Maximum;
      Limits           : Improve.Storage.Persistence_Limits := Improve.Storage.Default_Persistence_Limits;
      Quality_Limits   : Ada_Quality.Reporting.Load_Limits := (others => <>);
      Evidence_Limits  : Improve.Config.Evidence_Limits := Improve.Config.Default_Evidence_Limits)
      return Improve.State.Summary_Vectors.Vector is
      Quality : Improve.Source.Repository;
      State   : Improve.Storage.Store;
   begin
      Improve.Source.Open (Quality, Quality_Path, Quality_Limits, Evidence_Limits.Database_Bytes);
      declare
         Project : constant Improve.Model.Project_Reference :=
           Improve.Source.Resolve_Project (Quality, Project_Selector);
      begin
         Improve.Source.Close (Quality);
         Improve.Storage.Open (State, State_Path, Writable => False, Limits => Limits);
         declare
            Values : constant Improve.State.Summary_Vectors.Vector :=
              Improve.Storage.List (State, Project, Maximum_Items, Limits);
         begin
            Improve.Storage.Close (State);
            return Values;
         end;
      end;
   end List;

   function Approve
     (State_Path : String;
      Plan_Id    : String;
      Limits     : Improve.Storage.Persistence_Limits := Improve.Storage.Default_Persistence_Limits)
      return Improve.Model.Plan_Revision is
      State : Improve.Storage.Store;
      Plan  : Improve.Model.Plan_Revision;
   begin
      Improve.Storage.Open (State, State_Path, Writable => True, Limits => Limits);
      Plan := Improve.Storage.Load (State, Plan_Id, Limits);
      Improve.Storage.Approve (State, To_String (Plan.Plan_Id), Plan.Revision, Limits);
      Improve.Storage.Close (State);
      return Plan;
   end Approve;

   function Approve
     (State_Path : String;
      Plan_Id    : String;
      Revision   : Positive;
      Content_SHA256 : String;
      Limits     : Improve.Storage.Persistence_Limits := Improve.Storage.Default_Persistence_Limits)
      return Improve.Model.Plan_Revision is
      State : Improve.Storage.Store;
      Plan  : Improve.Model.Plan_Revision;
   begin
      Improve.Storage.Open (State, State_Path, Writable => True, Limits => Limits);
      Plan := Improve.Storage.Load (State, Plan_Id, Revision, Limits);
      Improve.Storage.Approve
        (State, To_String (Plan.Plan_Id), Plan.Revision, Limits,
         Expected_Content_Fingerprint => Content_SHA256,
         Require_Latest => True);
      Improve.Storage.Close (State);
      return Plan;
   end Approve;

   function Compare
     (State_Path       : String;
      Plan_Id          : String;
      Earlier_Revision : Positive;
      Later_Revision   : Positive;
      Limits           : Improve.Storage.Persistence_Limits := Improve.Storage.Default_Persistence_Limits)
      return Improve.Results.Plan_Comparison is
      Earlier : constant Improve.Model.Plan_Revision :=
        Load (State_Path, Plan_Id, Earlier_Revision, Limits);
      Later : constant Improve.Model.Plan_Revision :=
        Load (State_Path, Plan_Id, Later_Revision, Limits);
   begin
      return Improve.Plan_Diffs.Compare (Earlier, Later);
   end Compare;

   function Explain
     (State_Path : String;
      Plan_Id    : String;
      Revision   : Natural := 0;
      Limits     : Improve.Storage.Persistence_Limits := Improve.Storage.Default_Persistence_Limits)
      return Improve.Results.Plan_Comparison is
      Current : constant Improve.Model.Plan_Revision := Load (State_Path, Plan_Id, Revision, Limits);
      Previous : constant Improve.Model.Plan_Revision :=
        (if Current.Revision = 1 then Current
         else Load (State_Path, Plan_Id, Current.Revision - 1, Limits));
   begin
      return Improve.Plan_Diffs.Explain (Current, Previous);
   end Explain;
end Improve.Operations.Planning;
