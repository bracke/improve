with Ada_Quality.Assessment_Operations;

--  Explicit candidate reads retain producer request provenance and never enter registered assessment selection.
package Improve.Source.Candidates is
   --  Read-only candidate projection from the measurement owner's validated snapshot.
   type Candidate_Selection is record
      Current : Improve.Source.Selection;
      Request : Ada_Quality.Assessment_Operations.Assessment_Request;
      Digest : Ada_Quality.Assessment_Operations.Request_Digest;
   end record;
   --  Exact candidate measurements and their complete immutable request from one source snapshot.
   --  @field Current Source-scoped measurement projection, retaining its candidate marker.
   --  @field Request Original request validated by AQ against allocation, journal and terminal evidence.
   --  @field Digest Canonical original request SHA-256.

   function Read
     (Item : Repository; Project : Improve.Model.Project_Reference; Run_Id : Positive;
      Native_Identity : String; Manifest : Ada_Quality.Assessment_Operations.Manifest_Digest;
      Maximum_Bytes : Positive := Improve.Config.Default_Maximum_Assessment_Bytes) return Candidate_Selection;
   --  Read one exact completed candidate without a latest-run fallback or any database writes.
   --  @param Item Open read-only quality repository.
   --  @param Project Exact expected registered project reference.
   --  @param Run_Id Exact positive candidate assessment identity.
   --  @param Native_Identity Exact expected native candidate identity.
   --  @param Manifest Exact expected present AQ manifest digest.
   --  @param Maximum_Bytes Aggregate bound on typed measurement and execution evidence.
   --  @return Fully bound candidate selection; registered selection remains unchanged.
   --  @exception Dependency_Error Missing, unfinished, registered or mismatched candidate evidence.
   --  @exception Data_Error Corrupt evidence, project substitution or exceeded evidence limit.
end Improve.Source.Candidates;
