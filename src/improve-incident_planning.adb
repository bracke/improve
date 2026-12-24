with Ada.Strings.Fixed;

package body Improve.Incident_Planning is
   use Ada.Strings.Unbounded;
   function Improves_Complexity (Before, After : Ada_Quality.Checks.Source_Analysis) return Boolean is
     (Before.Production_Files = 1 and then After.Production_Files = 1
      and then Before.Complexity_Violations > 0 and then After.Complexity_Violations = 0
      and then After.Maximum_Complexity < Before.Maximum_Complexity
      and then After.Review_Waivers <= Before.Review_Waivers
      and then After.Secret_Matches <= Before.Secret_Matches
      and then After.Unsafe_Processes <= Before.Unsafe_Processes
      and then After.Hygiene_Errors <= Before.Hygiene_Errors);

   function Hex (Value : String; Size : Positive) return Boolean is
     (Value'Length = Size and then (for some C of Value => C /= '0')
      and then (for all C of Value => C in 'a' .. 'f' | '0' .. '9'));

   function Safe (Path : String) return Boolean is
     (Path'Length in 9 .. 512 and then Path (Path'First .. Path'First + 3) = "src/"
      and then Path (Path'Last - 3 .. Path'Last) = ".adb"
      and then Ada.Strings.Fixed.Index (Path, "//") = 0
      and then (for all C of Path (Path'First .. Path'Last - 4) => C in 'a' .. 'z' | '0' .. '9' | '_' | '-' | '/'));

   function Plan
     (Project, Source, Incident : String; Target, Baseline, Revision, Candidate : String := "") return Proposal
   is
      Kind : constant Action := (if Target = "" then Investigate_Prerequisite
                                 elsif Revision = "" then Generate_Correction else Verify_Upstream);
      Data : Unbounded_String;
      procedure Add (Name, Value : String) is
      begin
         Append (Data, Name & "=" & Value & ASCII.LF);
      end Add;
   begin
      if Project'Length not in 1 .. 128 or else (for some C of Project => C not in 'A' .. 'Z' | '0' .. '9' | '-')
        or else not Hex (Source, 16) or else not Hex (Incident, 64)
        or else (if Target = "" then Baseline /= "" or else Revision /= ""
                 else not Safe (Target) or else not Hex (Baseline, 64))
        or else (if Revision = "" then Candidate /= ""
                 else not Hex (Revision, 40) or else not Hex (Candidate, 64) or else Candidate = Baseline)
      then raise Argument_Error with "invalid prerequisite evidence"; end if;
      Add ("kind", "prerequisite-investigation-v1");
      Add ("action", Kind'Image);
      Add ("project", Project);
      Add ("source", Source);
      Add ("incident", Incident);
      Add ("target", Target);
      Add ("baseline_sha256", Baseline);
      Add ("revision", Revision);
      Add ("candidate_sha256", Candidate);
      Add ("goal", (if Target = "" then "isolate the failed prerequisite"
                    else "reproduce and reduce complexity without changing behavior or waivers"));
      Add ("verify", "original failure,scope,build,regression,coverage stability,fresh assessment,parent progress");
      return (Kind, To_Unbounded_String (Stable_Digest (To_String (Data))), Data);
   end Plan;
end Improve.Incident_Planning;
