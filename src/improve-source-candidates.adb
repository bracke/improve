with Ada.Exceptions;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada_Quality.Reporting.Candidates;

package body Improve.Source.Candidates is
   use Ada.Strings.Unbounded;
   use type Ada_Quality.Assessment_Operations.Project_Id;

   function Evidence_Id (Value : Ada_Quality.Reporting.Assessment_Record; Maximum_Bytes : Positive) return String is
      Used : Natural := 0;
      procedure Include (Size : Natural) is
      begin
         if Size >= Maximum_Bytes - Used then
            raise Data_Error with "candidate assessment exceeds the complete evidence byte limit";
         end if;
         Used := Used + Size;
      end Include;
   begin
      for Execution of Value.Executions loop
         Include (128);
         Include (Length (Execution.Tool));
         Include (Length (Execution.Command));
         Include (Length (Execution.Output_Digest));
      end loop;
      return Assessment_Fingerprint (Value, Maximum_Bytes - Used);
   end Evidence_Id;

   function Read
     (Item : Repository; Project : Improve.Model.Project_Reference; Run_Id : Positive;
      Native_Identity : String; Manifest : Ada_Quality.Assessment_Operations.Manifest_Digest;
      Maximum_Bytes : Positive := Improve.Config.Default_Maximum_Assessment_Bytes) return Candidate_Selection
   is
   begin
      if not Item.Opened then raise Dependency_Error with "quality repository is not open"; end if;
      declare
         Actual : constant Improve.Model.Project_Reference := Resolve_Project
           (Item, Ada.Strings.Fixed.Trim (Project.Id'Image, Ada.Strings.Both));
         Subject : constant Ada_Quality.Reporting.Candidates.Assessment_Record :=
           Ada_Quality.Reporting.Candidates.Read (Item.Session, Run_Id, Native_Identity, Manifest);
      begin
         if Actual.Id /= Project.Id or else Actual.Path /= Project.Path
           or else Actual.Database_Id /= Project.Database_Id
           or else Subject.Evidence.Run.Project_Id /= Project.Id
           or else Subject.Request.Project /= Ada_Quality.Assessment_Operations.Project_Id (Project.Id)
           or else Subject.Request.Project_Path /= Project.Path
         then
            raise Data_Error with "candidate assessment belongs to another database-qualified registered project";
         end if;
         return
           (Current =>
              (Project => Actual, Assessment => Subject.Evidence,
               Baseline =>
                 (Project_Id => Actual.Id, Run_Id => Run_Id,
                  Source_Id => Subject.Evidence.Run.Source_Id, Policy_Id => Subject.Evidence.Run.Policy_Id,
                  Toolchain_Id => Subject.Evidence.Run.Toolchain_Id,
                  Evidence_Id => To_Unbounded_String (Evidence_Id (Subject.Evidence, Maximum_Bytes)),
                  Snapshot_Id => To_Unbounded_String (Identity (Item)))),
            Request => Subject.Request, Digest => Subject.Digest);
      end;
   exception
      when Error : Ada_Quality.Reporting.Reporting_Error =>
         raise Dependency_Error with Ada.Exceptions.Exception_Message (Error);
      when Error : Ada_Quality.Reporting.Integrity_Error =>
         raise Data_Error with Ada.Exceptions.Exception_Message (Error);
   end Read;
end Improve.Source.Candidates;
