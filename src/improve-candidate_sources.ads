with Ada_Quality.Assessment_Operations;
with Ada_Quality.Candidate_Sources;
with Improve.Verification.Candidates;

--  Read-only adapter for the declared native-candidate-v1 producer contract and AQ's immutable source resolver.
package Improve.Candidate_Sources is
   --  Native provenance is read through the supported contract; source hashing and staging remain AQ-owned.
   type Resolution is record
      Subject : Ada_Quality.Candidate_Sources.View;
      Execution : Improve.Verification.Candidates.Native_Execution;
   end record;
   --  Independently validated immutable subject and its exact native execution ownership.
   --  @field Subject AQ-owned validated source view, including its manifest and producer binding.
   --  @field Execution Native project, task, generation, workspace and invocation identities.

   function Resolve
     (Registered_Root, Native_Identity, Runner : String; Manifest : Ada_Quality.Assessment_Operations.Manifest_Digest)
      return Resolution;
   --  Resolve through AQ and read the native execution tuple through the supported bounded read-only CLI.
   --  @param Registered_Root Exact canonical registered project root.
   --  @param Native_Identity Exact immutable native candidate SHA-256.
   --  @param Runner Explicit qualified producer executable; no model is invoked.
   --  @param Manifest Expected present manifest from the completed candidate measurement.
   --  @return Current immutable source and native ownership, with no native or quality database writes.
   --  @exception Dependency_Error Missing, stale, unsupported or mismatched native evidence.

private
   function Decode_Execution
     (Text, Native_Identity, Source_Root : String) return Improve.Verification.Candidates.Native_Execution;
   --  Decode only execution provenance; the native owner and AQ retain full manifest validation.
   --  @param Text Bounded complete native-candidate-v1 response.
   --  @param Native_Identity Expected native candidate identity.
   --  @param Source_Root Expected owner-resolved immutable source root.
   --  @return Exact execution tuple, or Dependency_Error for an incompatible document.
end Improve.Candidate_Sources;
