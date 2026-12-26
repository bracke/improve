with Ada.Finalization;
with Ada.Strings.Unbounded;
with Ada_Quality.Reporting;
with Improve.Config;
with Improve.Model;

--  Read-only Ada Quality project and completed-assessment selection.
package Improve.Source is
   --  Snapshot-consistent, read-only access to Ada Quality evidence.

   type Repository is new Ada.Finalization.Limited_Controlled with private;
   --  One immutable Ada Quality reporting snapshot.

   type Selection is record
      Project    : Improve.Model.Project_Reference;
      Assessment : Ada_Quality.Reporting.Assessment_Record;
      Baseline   : Improve.Model.Assessment_Baseline;
   end record;
   --  A validated completed assessment and its immutable provenance.
   --  @field Project Selected registered project.
   --  @field Assessment Complete typed assessment.
   --  @field Baseline Immutable baseline provenance.

   Snapshot_Busy : exception;
   --  Temporary snapshot contention reported only to callers opting into deferral.

   procedure Open
     (Item   : in out Repository;
      Path   : String;
      Limits : Ada_Quality.Reporting.Load_Limits := (others => <>);
      Maximum_Database_Bytes : Positive := Improve.Config.Default_Maximum_Quality_Database_Bytes;
      Report_Busy : Boolean := False);
   --  Open an existing assessment database through the read-only reporting API.
   --  @param Item Repository handle.
   --  @param Report_Busy Raise Snapshot_Busy on contention. By default raise Dependency_Error.
   --  @param Path Existing Ada Quality database path.
   --  @param Limits Bounded reporting load limits.
   --  @param Maximum_Database_Bytes Maximum database file bytes accepted before snapshot loading.

   procedure Close (Item : in out Repository);
   --  Release the in-memory snapshot.
   --  @param Item Repository handle.

   function Projects (Item : Repository) return Ada_Quality.Reporting.Project_Vectors.Vector;
   --  Return active registry projects in ascending identity order.
   --  @param Item Open repository.
   --  @return Active registered projects.

   function Identity (Item : Repository) return String;
   --  Return the immutable reporting snapshot identity.
   --  @param Item Open repository.
   --  @return Snapshot identity.

   function Durable_Identity (Item : Repository) return String;
   --  Read the Ada Quality database UUID from this same reporting snapshot.
   --  @param Item Open quality repository.
   --  @return Durable database identity independent of its path.

   function Database_Identity (Item : Repository) return String;
   --  Return the canonical identity of the open Ada Quality database.
   --  @param Item Open repository.
   --  @return Canonical database path used as persistent repository identity.

   function Assessment_Fingerprint
     (Value         : Ada_Quality.Reporting.Assessment_Record;
      Maximum_Bytes : Positive := Positive'Last) return String;
   --  Fingerprint one assessment's complete typed evidence independently of unrelated database rows.
   --  @param Value Completed typed assessment.
   --  @param Maximum_Bytes Maximum aggregate typed evidence bytes hashed.
   --  @return Stable assessment-specific content identity.

   function Resolve_Project (Item : Repository; Selector : String) return Improve.Model.Project_Reference;
   --  Resolve a positive identity, exact canonical path, or unique path basename.
   --  @param Item Open repository.
   --  @param Selector Project identity, path, or unique name.
   --  @return Resolved project reference.

   function Select_Assessment
     (Item       : Repository;
      Project    : Improve.Model.Project_Reference;
      Run_Id     : Natural := 0;
      Maximum_Bytes : Positive := Positive'Last) return Selection;
   --  Select an explicit completed run or the greatest completed run identity.
   --  @param Item Open repository.
   --  @param Project Resolved project.
   --  @param Run_Id Explicit run identity or zero for latest completed.
   --  @param Maximum_Bytes Maximum aggregate typed evidence bytes accepted.
   --  @return Validated assessment selection.

   function Latest_Completed_Run
     (Item    : Repository;
      Project : Improve.Model.Project_Reference) return Natural;
   --  Return the greatest completed run identity, or zero when none exists.
   --  Reporting failures remain visible to callers and are never treated as
   --  an empty project.
   --  @param Item Open repository.
   --  @param Project Resolved project.
   --  @return Greatest completed run identity or zero.

   function Working_Fingerprint
     (Root       : String;
      State_Path : String := "";
      Maximum_File_Bytes  : Positive := Improve.Config.Default_Maximum_Source_File_Bytes;
      Maximum_Total_Bytes : Positive := Improve.Config.Default_Maximum_Source_Total_Bytes) return String;
   --  Fingerprint the current project source without following links. Only
   --  exact generated build paths and the configured Improve state file are
   --  excluded; authored directories with similar basenames and database
   --  fixtures remain part of the identity.
   --  Version five binds each file's exact executable mask as well as its path and bytes. Earlier identities
   --  remain historical evidence; a plan bound to an earlier identity requires remeasurement and replanning.
   --  @param Root Canonical project root.
   --  @param State_Path Configured Improve state database, or empty.
   --  @param Maximum_File_Bytes Maximum bytes read from one authored file.
   --  @param Maximum_Total_Bytes Maximum authored bytes read across the project.
   --  @return Stable source fingerprint used for publication staleness checks.

private
   type Repository is new Ada.Finalization.Limited_Controlled with record
      Session     : Ada_Quality.Reporting.Session;
      Opened      : Boolean := False;
      Database_Id : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   overriding procedure Finalize (Item : in out Repository);
   --  Release the reporting snapshot when a repository leaves scope.
   --  @param Item Repository handle being finalized.
end Improve.Source;

