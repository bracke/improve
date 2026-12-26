with Ada.Calendar;
with Ada.Containers;
with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Containers.Indefinite_Hashed_Sets;
with Ada.Containers.Vectors;
with Ada.Strings.Hash;
with Ada.Strings.Unbounded;
with Ada_Quality.Checks;
with Ada_Quality.Release_Checkers;
with Project_Tools.Files;
with Improve.Canonical_Digests;
with Improve.Programme_Audits;
with Improve.Rules;

package body Improve.Planner is
   use Ada.Strings.Unbounded;
   use type Ada.Containers.Count_Type;
   use type Ada_Quality.Types.Indicator_Id;
   use type Ada_Quality.Types.Severity;
   use type Improve.Model.Candidate_Kind;

   function Investigation_File (Root : String; Finding : Improve.Model.Finding_Reference) return String is
      Manifest : constant String := Project_Tools.Files.Join (Root, "alire.toml");
   begin
      if Length (Finding.Relative_Path) /= 0 or else Length (Finding.Evidence) = 0 then
         return "";
      elsif Finding.Indicator = Ada_Quality.Types.DEP_02 and then Project_Tools.Files.File_Exists (Manifest) then
         return "alire.toml";
      elsif Finding.Indicator = Ada_Quality.Types.REL_01 then
         declare
            File : constant String := To_String (Ada_Quality.Release_Checkers.Discover (Root).Project_File);
            Start : constant Positive := Root'Length + 2;
         begin
            if File'Length >= Start and then File (1 .. Start - 1) = Root & "/"
              and then Improve.Model.Safe_Relative_Path (File (Start .. File'Last), False)
              and then (for all C of File (Start .. File'Last) => C in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9'
                                                                        | '_' | '-' | '.' | '/')
            then
               return File (Start .. File'Last);
            end if;
         end;
      end if;
      return "";
   end Investigation_File;

   type Group is record
      Key      : Unbounded_String;
      Findings : Improve.Model.Finding_Vectors.Vector;
   end record;

   package Group_Vectors is new Ada.Containers.Vectors (Positive, Group);

   package Group_Index_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (Key_Type        => String,
      Element_Type    => Positive,
      Hash            => Ada.Strings.Hash,
      Equivalent_Keys => "=");

   package String_Sets is new Ada.Containers.Indefinite_Hashed_Sets
     (Element_Type        => String,
      Hash                => Ada.Strings.Hash,
      Equivalent_Elements => "=");

   function Boolean_Image (Value : Boolean) return String is (if Value then "true" else "false");

   function Semantic_Configuration_Fingerprint (Settings : Policy) return String is
     (Stable_Digest
        (Ada_Quality.Types.Severity'Image (Settings.Minimum_Severity) & "|" &
         Positive'Image (Settings.Maximum_Findings_Per_Task) & "|" &
         Boolean_Image (Settings.Allow_Investigation) & "|" &
         Boolean_Image (Settings.Require_Review)));

   function Group_Key (Item : Improve.Model.Finding_Reference) return String is
     (Improve.Model.Canonical_Key
        ([To_Unbounded_String (Ada_Quality.Types.Image (Item.Indicator)),
          To_Unbounded_String (Improve.Model.Image (Item.Kind)), Item.Rule, Item.Semantic_Subject]));

   function Priority_Of (Item : Improve.Model.Finding_Reference) return Improve.Model.Priority is
   begin
      if Item.Level = Ada_Quality.Types.Critical or else
        (Item.Indicator in Ada_Quality.Types.SEC_01 .. Ada_Quality.Types.SEC_03 and then
         Item.Level >= Ada_Quality.Types.High)
      then
         return Improve.Model.Critical_Priority;
      elsif Item.Level >= Ada_Quality.Types.High or else
        Item.Indicator in Ada_Quality.Types.BLD_01 .. Ada_Quality.Types.BLD_04 |
          Ada_Quality.Types.DEP_01 .. Ada_Quality.Types.DEP_03 |
          Ada_Quality.Types.REL_01 .. Ada_Quality.Types.REL_04
      then
         return Improve.Model.High_Priority;
      elsif Item.Kind /= Improve.Model.Remediation_Candidate or else Item.Level <= Ada_Quality.Types.Low then
         return Improve.Model.Low_Priority;
      else
         return Improve.Model.Normal_Priority;
      end if;
   end Priority_Of;

   function Stronger
     (Left, Right : Improve.Model.Priority) return Improve.Model.Priority is
     (if Improve.Model.Priority'Pos (Left) < Improve.Model.Priority'Pos (Right) then Left else Right);

   procedure Coverage_Contract
     (Spec : in out Improve.Model.Task_Specification;
      Coverage : Ada_Quality.Types.Indicator_Result) is
      use Ada_Quality.Types;
   begin
      --  An absent or blocked measurement cannot justify changing the test suite.
      if Coverage.Indicator /= TST_03 or else Coverage.Execution /= Succeeded
        or else Coverage.Compliance /= Violation or else Coverage.Measurement.Kind /= Decimal_Value
        or else Coverage.Measurement.Basis_Points not in 0 .. 9_999
      then
         Spec.Kind := Improve.Model.Diagnostic_Candidate;
         Spec.Category := To_Unbounded_String ("investigation");
         Spec.Title := To_Unbounded_String ("Refresh production coverage evidence");
         Spec.Goal := To_Unbounded_String ("Obtain a complete measurement for the current source and toolchain.");
         Spec.Scope := To_Unbounded_String ("Run the existing coverage driver without changing project sources.");
         Spec.Acceptance := To_Unbounded_String ("A fresh complete TST-03 measurement is available for replanning.");
         Spec.Verification := To_Unbounded_String ("Reassess with Ada Quality and replan from its published run.");
         Spec.Confidence := 50;
      elsif Spec.Kind = Improve.Model.Remediation_Candidate then
         Spec.Goal := To_Unbounded_String
           ("Raise production coverage from" & Coverage.Measurement.Basis_Points'Image &
            " basis points to the configured TST-03 threshold with focused AUnit tests.");
         Spec.Scope := To_Unbounded_String
           ("Only add tests and their registrations under tests/src/. Use production files as read-only context.");
         Spec.Requirements := To_Unbounded_String
           ("Read coverage/gcov-summary.txt. Rank units by total minus covered lines. Choose a gap with an " &
            "observable result, inspect its source and existing tests, and add focused assertions. " &
            "In tests/src/ prefer new Assert or Expect checks next to an existing predicate or conversion " &
            "on literal inputs. Reuse its signature. For multiple steps use a local declare block with scalar " &
            "constants and assert each result. A local Test_ procedure must be called inside the block. " &
            "You can also add literal rows beside a matching rejection or check helper. " &
            "Stop if unit evidence is unavailable. Leave execution and measurement to verification.");
         Spec.Out_Of_Scope := To_Unbounded_String
           ("Preserve production code, existing assertions, test selection, policy, build flags and exclusions. " &
            "Never edit generated coverage reports.");
         Spec.Acceptance := To_Unbounded_String
           ("All tests pass and complete production coverage meets the unchanged project threshold.");
         Spec.Verification := To_Unbounded_String
           ("Run the full suite and regenerate coverage. Require a newer comparable Ada Quality run " &
            "passing TST-01 and TST-03.");
      end if;
   end Coverage_Contract;

   --  Only the scanner's single Ada identifier may cross the boundary
   --  from diagnostic text into the reviewed, fingerprinted task goal.
   function Complexity_Target (Finding : Improve.Model.Finding_Reference) return String is
      Prefix : constant String := "source complexity exceeds configured limit in ";
   begin
      if Finding.Indicator /= Ada_Quality.Types.SRC_03 or else Finding.Rule /= "complexity"
        or else Finding.Indicator_Level or else Length (Finding.Relative_Path) = 0
        or else Length (Finding.Message) not in Prefix'Length + 1 .. Prefix'Length + 255
        or else Slice (Finding.Message, 1, Prefix'Length) /= Prefix
      then
         return "";
      end if;
      declare
         Name : constant String := Slice (Finding.Message, Prefix'Length + 1, Length (Finding.Message));
      begin
         if Name (Name'First) not in 'A' .. 'Z' | 'a' .. 'z' or else Name (Name'Last) = '_'
           or else (for some C of Name => C not in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '_')
           or else Index (Finding.Message, "__") /= 0
         then
            return "";
         end if;
         return Name;
      end;
   end Complexity_Target;

   function Make_Task
     (Item     : Group;
      Sequence : Positive;
      Settings : Policy) return Improve.Model.Task_Specification is
      First    : constant Improve.Model.Finding_Reference := Item.Findings.First_Element;
      Strategy : constant Improve.Rules.Remediation_Strategy := Improve.Rules.Strategy_For (First.Indicator);
      Aggregate_Coverage : constant Boolean :=
        First.Indicator = Ada_Quality.Types.TST_03 and then First.Indicator_Level;
      Kind : constant Improve.Model.Candidate_Kind :=
        (if Aggregate_Coverage then Improve.Model.Investigation_Candidate else First.Kind);
      Identity : constant String := "IMP-DRAFT-" & Stable_Digest (To_String (Item.Key) & Positive'Image (Sequence));
      Result   : Improve.Model.Task_Specification;
      Priority : Improve.Model.Priority := Priority_Of (First);
      Files    : String_Sets.Set;
   begin
      Result.Id := To_Unbounded_String (Identity);
      Result.Title :=
        (if Aggregate_Coverage then To_Unbounded_String ("Investigate missing coverage evidence") else Strategy.Title);
      Result.Category := To_Unbounded_String
        ((if Kind = Improve.Model.Remediation_Candidate then Improve.Rules.Image (Strategy.Kind) else "investigation"));
      Result.Goal :=
        (if Aggregate_Coverage
         then To_Unbounded_String ("Locate source-level coverage evidence before proposing focused test changes.")
         else Strategy.Goal);
      if Item.Findings.Length = 1 and then Kind = Improve.Model.Remediation_Candidate then
         declare
            Target : constant String := Complexity_Target (First);
         begin
            if Target /= "" then
               Append (Result.Goal, " Target subprogram: " & Target & ". Locate its body in the relevant file"
                       & " and focus the refactoring there.");
            end if;
         end;
      end if;
      Result.Problem := To_Unbounded_String
        ("Ada Quality reported an " & Ada_Quality.Types.Image (First.Indicator) &
         " deficiency. Full diagnostic text remains untrusted evidence in Improve state.");
      Result.Scope :=
        (if Length (First.Relative_Path) > 0
         then To_Unbounded_String
           ("Limit changes to " & To_String (First.Relative_Path) & " and directly related tests.")
         else To_Unbounded_String ("Limit work to the evidenced " & Ada_Quality.Types.Image (First.Indicator) &
              " requirement; do not invent source-level defects."));
      Result.Out_Of_Scope := To_Unbounded_String
        ("Do not disable quality checks, broaden permissions, or change unrelated project behavior.");
      Result.Requirements := To_Unbounded_String
        ("Preserve the assessment evidence and address every linked finding without treating hypotheses as facts.");
      Result.Acceptance :=
        (if Aggregate_Coverage
         then To_Unbounded_String
           ("Identify reproducible file- or unit-level coverage evidence and document any justified follow-up tasks.")
         else Strategy.Acceptance);
      Result.Verification := Strategy.Verification;
      Result.Confidence := (if Kind = Improve.Model.Remediation_Candidate then 85 else 50);
      Result.Requires_Review := Settings.Require_Review;
      Result.Kind := Kind;
      for Finding of Item.Findings loop
         Result.Finding_Keys.Append (To_Unbounded_String (Improve.Model.Finding_Key (Finding)));
         if Length (Finding.Relative_Path) > 0 and then
           not Files.Contains (To_String (Finding.Relative_Path))
         then
            Files.Insert (To_String (Finding.Relative_Path));
            Result.Relevant_Files.Append (Finding.Relative_Path);
         end if;
         Priority := Stronger (Priority, Priority_Of (Finding));
      end loop;
      Result.Evidence := To_Unbounded_String
        (Natural'Image (Natural (Item.Findings.Length)) &
         " linked finding reference(s) are retained in the Improve-owned plan; diagnostic text is not executable.");
      Result.Task_Priority := Priority;
      return Result;
   end Make_Task;

   function Generate
     (Selected : Improve.Source.Selection;
      Findings : Improve.Model.Finding_Vectors.Vector;
      Settings : Policy;
      Working_Source_Id : String := "";
      Native_Source_Id : String := "";
      Native_Project_Id : String := "";
      Native_Policy_Id : String := "") return Improve.Model.Plan_Revision is
      Groups : Group_Vectors.Vector;
      Group_Indexes : Group_Index_Maps.Map;
      Result : Improve.Model.Plan_Revision;
      Config_Id : constant String := Semantic_Configuration_Fingerprint (Settings);
      Current_Measured_Source : constant String :=
        Ada_Quality.Checks.Source_Fingerprint (To_String (Selected.Project.Path));
   begin
      if Current_Measured_Source /= To_String (Selected.Baseline.Source_Id) then
         raise Data_Error with
           "current project source does not match the selected assessment; remeasure before planning";
      end if;
      for Finding of Findings loop
         if not Finding.Indicator_Level and then Finding.Level < Settings.Minimum_Severity then
            raise Data_Error with "planner input contains a finding below the configured severity threshold";
         elsif not Settings.Allow_Investigation and then
           Finding.Kind /= Improve.Model.Remediation_Candidate
         then
            raise Data_Error with "planner input contains investigation work disabled by policy";
         end if;
         declare
            Key : constant String := Group_Key (Finding);
         begin
            if Group_Indexes.Contains (Key) and then
              Groups (Group_Indexes.Element (Key)).Findings.Length <
                Ada.Containers.Count_Type (Settings.Maximum_Findings_Per_Task)
            then
               Groups (Group_Indexes.Element (Key)).Findings.Append (Finding);
            else
               if Groups.Length >= Ada.Containers.Count_Type (Settings.Maximum_Tasks) then
                  raise Data_Error with "planned task count exceeds planning.maximum_tasks_per_plan";
               end if;
               declare New_Group : Group; begin
                  New_Group.Key := To_Unbounded_String (Key);
                  New_Group.Findings.Append (Finding);
                  Groups.Append (New_Group);
                  Group_Indexes.Include (Key, Groups.Last_Index);
               end;
            end if;
         end;
      end loop;
      Result.Project := Selected.Project;
      Result.Baseline := Selected.Baseline;
      Result.Working_Source_Id := To_Unbounded_String
        (if Working_Source_Id = "" then
           Improve.Source.Working_Fingerprint
             (To_String (Selected.Project.Path),
              Maximum_File_Bytes  => Settings.Maximum_Source_File_Bytes,
              Maximum_Total_Bytes => Settings.Maximum_Source_Total_Bytes)
         else Working_Source_Id);
      Result.Native_Source_Id := To_Unbounded_String (Native_Source_Id);
      Result.Native_Project_Id := To_Unbounded_String (Native_Project_Id);
      Result.Native_Policy_Id := To_Unbounded_String (Native_Policy_Id);
      Result.Planner_Id := To_Unbounded_String (Planner_Version & ":" & Config_Id);
      Result.Created_At := Ada.Calendar.Time_Of (1970, 1, 1);
      Result.Findings := Findings;
      Result.Review_Status := To_Unbounded_String (if Settings.Require_Review then "pending" else "not-required");
      for Index in 1 .. Natural (Groups.Length) loop
         declare
            Spec : Improve.Model.Task_Specification := Make_Task (Groups (Index), Index, Settings);
            Context : constant String :=
              Investigation_File (To_String (Selected.Project.Path), Groups (Index).Findings.First_Element);
         begin
            if Context /= "" and then Spec.Relevant_Files.Is_Empty then
               Append (Spec.Scope, " Inspect " & Context & " as read-only context. ");
               Append (Spec.Scope,
                       (if Context = "alire.toml" then "Compare local pins with release dependencies."
                        else "Reproduce the checker failure and isolate the failing gate before proposing edits."));
            end if;
            if Groups (Index).Findings.First_Element.Indicator = Ada_Quality.Types.TST_03 then
               Coverage_Contract
                 (Spec, Selected.Assessment.Results
                    (Selected.Assessment.Results.First_Index +
                     Ada_Quality.Types.Indicator_Id'Pos (Ada_Quality.Types.TST_03)));
               if not Settings.Allow_Investigation and then Spec.Kind /= Improve.Model.Remediation_Candidate then
                  raise Data_Error with "coverage investigation disabled by policy";
               end if;
            end if;
            Result.Tasks.Append (Spec);
         end;
      end loop;
      if Native_Project_Id /= "" and then Native_Source_Id /= "" and then Native_Policy_Id /= ""
        and then Settings.Require_Review and then Settings.Allow_Investigation
        and then To_String (Selected.Project.Name) = "quality_manager"
        and then Improve.Programme_Audits.Pending (To_String (Selected.Project.Path))
      then
         if Natural (Result.Tasks.Length) >= Settings.Maximum_Tasks then
            raise Data_Error with "programme audit exceeds the planning task limit";
         end if;
         Result.Tasks.Append (Improve.Programme_Audits.Specification);
      end if;
      declare
         Digest : Improve.Canonical_Digests.Builder;

         procedure Add (Name, Value : String) is
         begin
            Improve.Canonical_Digests.Add (Digest, Name, Value);
         end Add;
         procedure Add_Native_Binding is
         begin
            if Length (Result.Native_Source_Id) > 0 then
               Add ("source_binding_contract", "planned-source-binding-v1");
               Add ("native_source", To_String (Result.Native_Source_Id));
               Add ("native_project", To_String (Result.Native_Project_Id));
               Add ("native_policy", To_String (Result.Native_Policy_Id));
            end if;
         end Add_Native_Binding;
      begin
         Improve.Canonical_Digests.Initialize (Digest);
         Add ("planner", Planner_Version);
         Add ("configuration", Config_Id);
         Add ("quality_database", To_String (Selected.Project.Database_Id));
         Add ("project_id", Positive'Image (Selected.Project.Id));
         Add ("project_path", To_String (Selected.Project.Path));
         Add ("assessment_run", Positive'Image (Selected.Assessment.Run.Id));
         Add ("source", To_String (Selected.Baseline.Source_Id));
         Add ("working_source", To_String (Result.Working_Source_Id));
         Add_Native_Binding;
         Add ("policy", To_String (Selected.Baseline.Policy_Id));
         Add ("toolchain", To_String (Selected.Baseline.Toolchain_Id));
         Add ("assessment", To_String (Selected.Baseline.Evidence_Id));
         Add ("finding_count", Natural'Image (Natural (Result.Findings.Length)));
         for Finding of Result.Findings loop
            Add ("finding.project", Positive'Image (Finding.Project_Id));
            Add ("finding.run", Positive'Image (Finding.Run_Id));
            Add ("finding.indicator", Ada_Quality.Types.Image (Finding.Indicator));
            Add ("finding.rule", To_String (Finding.Rule));
            Add ("finding.severity", Ada_Quality.Types.Severity'Image (Finding.Level));
            Add ("finding.path", To_String (Finding.Relative_Path));
            Add ("finding.line", Natural'Image (Finding.Line));
            Add ("finding.fingerprint", To_String (Finding.Fingerprint));
            Add ("finding.subject", To_String (Finding.Semantic_Subject));
            Add ("finding.message", To_String (Finding.Message));
            Add ("finding.evidence", To_String (Finding.Evidence));
            Add ("finding.kind", Improve.Model.Image (Finding.Kind));
            Add ("finding.indicator_level", Boolean'Image (Finding.Indicator_Level));
         end loop;
         Add ("task_count", Natural'Image (Natural (Result.Tasks.Length)));
         for Spec of Result.Tasks loop
            Add ("task.id", To_String (Spec.Id));
            Add ("task.contract", Improve.Model.Task_Contract_Fingerprint (Spec));
         end loop;
         Result.Fingerprint := To_Unbounded_String (Improve.Canonical_Digests.Finish (Digest));
         Result.Plan_Id := To_Unbounded_String ("PLAN-DRAFT-" & To_String (Result.Fingerprint));
      end;
      Improve.Model.Validate (Result);
      return Result;
   end Generate;
end Improve.Planner;
