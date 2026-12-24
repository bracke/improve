with Ada.Strings.Unbounded;
with Ada_Quality.Checks;

--  Investigation proposals can be formed before a passing assessment exists.
--  They confer no authority to publish work or change the registered tree.
package Improve.Incident_Planning is
   type Action is (Investigate_Prerequisite, Generate_Correction, Verify_Upstream);
   --  @enum Investigate_Prerequisite Reproduce a failure without a known source location.
   --  @enum Generate_Correction Request a fresh source refactoring.
   --  @enum Verify_Upstream Test a specific upstream blob independently.

   function Improves_Complexity (Before, After : Ada_Quality.Checks.Source_Analysis) return Boolean;
   --  Require an actual violation to disappear without adding a waiver or losing a unit.
   --  @param Before Current single-file measurement.
   --  @param After Candidate single-file measurement.
   --  @return True only for a candidate worth independent evaluation.

   type Proposal is record
      Kind : Action := Investigate_Prerequisite;
      Identity, Body_Text : Ada.Strings.Unbounded.Unbounded_String;
   end record;
   --  @field Kind Next diagnostic or corrective step.
   --  @field Identity Stable task identity over the entire proposal.
   --  @field Body_Text Canonical proposal, including verification obligations.

   function Plan
     (Project, Source, Incident : String; Target, Baseline, Revision, Candidate : String := "") return Proposal;
   --  @param Project Enrolled native project identity.
   --  @param Source Working source fingerprint.
   --  @param Incident Digest of the immutable failure event.
   --  @param Target Validated project-relative source body or empty for investigation.
   --  @param Baseline Digest of the unmodified source file.
   --  @param Revision Optional upstream revision.
   --  @param Candidate Digest of the replacement blob at Revision.
   --  @return Advisory investigation plan, never an approved assessment task.
   --  @exception Argument_Error Incomplete, unsafe or ambiguous evidence.
end Improve.Incident_Planning;
