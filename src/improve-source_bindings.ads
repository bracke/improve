with Ada.Strings.Unbounded;
with Improve.Config;

--  Capture each source owner's identity without converting fingerprint algorithms.
package Improve.Source_Bindings is
   --  Versioned independent source-owner identities for coordinated execution.
   Contract : constant String := "planned-source-binding-v1";
   --  Versioned cross-owner identity contract emitted with bound plans.
   subtype Text is Ada.Strings.Unbounded.Unbounded_String;
   --  An opaque owner identity.
   type Snapshot is record
      Quality_Source, Working_Source, Native_Source, Native_Project, Native_Policy : Text;
      Content_Source : Text;
   end record;
   --  Independently obtained identities for one unchanged project root.
   --  @field Quality_Source AQ portable source identity matching the selected assessment.
   --  @field Working_Source Improve working-tree identity excluding its operational state.
   --  @field Native_Source Native source identity under the project's configured repository roots.
   --  @field Content_Source Content fingerprint from the same verified native baseline.
   --  @field Native_Project Native owner's project identity.
   --  @field Native_Policy Native owner's frozen execution-configuration identity.

   function Capture
     (Root, State_Path, Expected_Quality_Source : String;
      Limits : Improve.Config.Evidence_Limits := Improve.Config.Default_Evidence_Limits;
      Expected_Native, Workspace : String := "") return Snapshot;
   --  Read the actual owners and refuse concurrent source or native identity changes.
   --  Requires an initialized native project and an external Improve state database.
   --  @param Root Canonical registered project root.
   --  @param State_Path Configured Improve state database.
   --  @param Expected_Quality_Source Exact selected AQ assessment source.
   --  @param Limits Source read limits inherited from trusted configuration.
   --  @param Expected_Native Retained admission revision for an existing candidate.
   --  @param Workspace Active workspace for checking a historical stamp-based admission.
   --  @return Complete stable independent owner identities.
end Improve.Source_Bindings;
