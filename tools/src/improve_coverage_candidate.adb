with Ada.Strings.Maps;
with Ada.Command_Line;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Ada_Quality.Checks;
with Ada_Quality.Types;
with GNAT.SHA256;
with Hostkit.Fs;
with Improve.Model;
with Improve.Config;
with Improve.Findings;
with Improve.Planner;
with Improve.Source_Bindings;
with Improve.Publication_Authorization;
with Improve.Source;
with Improve.Storage;
with Improve.Workflow;
with Jsonlib.Documents;
with Jsonlib.Errors;
with Jsonlib.Parsers;
with Model_Runner.Errors;
with Model_Runner.Framework.Configuration_Records;
with Model_Runner.Framework.Records;
with Model_Runner.Framework.Stores;
with Model_Runner.Framework.Tasks;
with Model_Runner.Framework.Transitions;
with Project_Tools.Files;
with Project_Tools.Processes;

--  Produce unverified test-only patches from approved revisions or enrolled private test proposals.
procedure Improve_Coverage_Candidate is
   package C renames Ada.Command_Line;
   package D renames Ada.Directories;
   package J renames Jsonlib.Documents;
   package F renames Model_Runner.Framework;
   package S renames F.Stores;
   package R renames F.Records;
   package M renames Improve.Model;
   package P renames Project_Tools.Processes;
   package Files renames Project_Tools.Files;
   package DB renames Improve.Storage;
   use type P.Argument_Items;
   use type Ada_Quality.Types.Indicator_Id, M.Candidate_Kind, D.File_Size;
   subtype U is Unbounded_String;
   function T (V : U) return String renames To_String;
   function B (V : String) return U renames To_Unbounded_String;
   function Hash (V : String) return String is (GNAT.SHA256.Digest (V));
   procedure Require (Ok : Boolean; Why : String) is
   begin
      if not Ok then raise Program_Error with Why; end if;
   end Require;

   function Parse (Text : String) return J.Document is
      Error : Jsonlib.Errors.Error_Info;
   begin
      return Doc : J.Document do
         Jsonlib.Parsers.Parse
           (Text, Doc, Error, (Max_Depth => 16, Max_Length => 1_048_576,
                             Duplicates => Jsonlib.Parsers.Refuse_Duplicates));
         Require (not Jsonlib.Errors.Failed (Error), "invalid JSON");
      end return;
   end Parse;
   function Get (Doc : J.Document; Key : String) return String is
     (Doc.As_String (Doc.Member (Doc.Root, Key)));
   Profile : J.Document;
   function Setting (Name : String) return String is (Get (Profile, Name));
   function State return String is (Setting ("home") & "/.local/share/quality-manager/state/");
   function Spool return String is (Setting ("home") & "/.local/share/quality-manager/coverage-candidates/");
   function Runner return String is (Setting ("root4") & "/bin/model_runner");
   Root : constant String := "/tmp/subject";
   function Allowed (Path : String) return Boolean is
     (Path'Length > 14 and then Ada.Strings.Fixed.Index (Path, "tests/src/") = Path'First
      and then Path (Path'Last - 3 .. Path'Last) in ".adb" | ".ads"
      and then (for all Ch of Path (Path'First + 10 .. Path'Last - 4) =>
                  Ch in 'a' .. 'z' | '0' .. '9' | '_' | '-'));
   function Coverage (Plan : M.Plan_Revision; Spec : M.Task_Specification) return Boolean is
     (Spec.Category = "coverage-improvement" and then Spec.Kind = M.Remediation_Candidate
      and then Spec.Requires_Review and then Spec.Dependencies.Is_Empty
      and then Ada.Strings.Fixed.Index (T (Plan.Planner_Id), "deterministic-v3:") = 1
      and then Ada.Strings.Fixed.Index (T (Spec.Scope), "Only add tests and their registrations under tests/src/") = 1
      and then not Spec.Finding_Keys.Is_Empty
      and then (for all Key of Spec.Finding_Keys =>
                  (for some Finding of Plan.Findings =>
                     Finding.Indicator = Ada_Quality.Types.TST_03 and then not Finding.Indicator_Level
                     and then M.Finding_Key (Finding) = T (Key))));

   function Run (Exe : String; Args : P.Argument_Items; Dir : String := "/tmp"; Code : Integer := 0)
     return String is
      Answer : constant P.Captured_Process :=
        (if C.Argument (1) = "--poll" then P.Capture_Command (Exe, P.Arguments (Args))
         else P.Capture ("coverage candidate", Dir, Exe, P.Arguments (Args)));
   begin
      Require (Answer.Status = Code, "command failed " & Exe & Answer.Status'Image);
      return T (Answer.Output);
   end Run;

   procedure Prepare (Source : String) is
      Native : S.Store;
      Change : S.Transaction;
      Config : R.Item;
      Status : Model_Runner.Errors.Error_Info;
      Prefix : constant String := "map.permission.kind.coverage_test.";
      procedure Set (Field, Value : String) is
      begin
         R.Set (Config, Field, Value);
      end Set;
   begin
      Require (D.Current_Directory = "/tmp" and then Ada.Environment_Variables.Value ("PHASE12_SOURCE") =
                 Setting ("root4") and then not D.Exists (Root), "private launcher required");
      D.Create_Directory (Root);
      for Path of F.Name_Lists.Vector'(["src", "tests/src", "coverage/gcov-summary.txt"]) loop
         Require (Run ("/usr/bin/cp", [B ("-R"), B ("--parents"), B (Path), B (Root)], Source) = "", "copy failed");
      end loop;
      Require (Run ("/usr/bin/find", [B (Root), B ("!"), B ("-type"), B ("f"), B ("!"), B ("-type"),
                                      B ("d"), B ("-print"), B ("-quit")]) = "", "non-regular input");
      S.Open_To_Read (Native, Source, Status);
      Require (Model_Runner.Errors.Is_Ok (Status), "native state unavailable");
      S.Read (Native, F.Config_Area, "resolved", Config, Status);
      S.Close (Native);
      Require (Model_Runner.Errors.Is_Ok (Status), "native configuration unavailable");
      R.Set_Revision (Config, 1);
      Set ("task_kind.coverage_test", "acceptance, notes?");
      Set ("scalar.work.model", Setting ("model"));
      Set ("scalar.work.profile", "coverage_test");
      Set ("map.model.coverage_test", "context=16384,reserve=4096,overhead=2048,tools=true");
      Set ("scalar.work.isolation", "workspace");
      Set ("scalar.task.isolation.coverage_test", "workspace");
      Set ("scalar.work.integrate", "qualified");
      Set ("scalar.execution.confine_writes", "true");
      Set (Prefix & "write_source", "roots=tests/src/");
      Set (Prefix & "read_source", "roots=src/|tests/src/|coverage/gcov-summary.txt");
      for Cap of F.Name_Lists.Vector'
        (["write_specs", "run_build", "run_tests", "run_static_analysis",
          "execute_external_process", "request_integration", "create_children",
          "propose_tasks", "use_network"])
      loop
         Set (Prefix & Cap, "off");
      end loop;
      Set ("configuration_fingerprint", F.Configuration_Records.Fingerprint (Config));
      S.Put (Change, F.Config_Area, "resolved", Config);
      S.Create (Native, Root, "Improve coverage candidate", Status, Change);
      Require (Model_Runner.Errors.Is_Ok (Status), "private workflow initialization failed");
      S.Close (Native);
   end Prepare;

   procedure Accept_Task (Id : String; Reason : String := "exact Improve revision approved") is
      Native : S.Store;
      Report : S.Recovery_Report;
      Status : Model_Runner.Errors.Error_Info;
      Change : S.Transaction;
   begin
      S.Open (Native, Root, Report, Status);
      Require (Model_Runner.Errors.Is_Ok (Status), "private workflow unavailable");
      F.Tasks.Move (Native, Change, Id, "accepted", Reason,
                    Status => Status, Actor => F.Transitions.User);
      Require (Model_Runner.Errors.Is_Ok (Status), "candidate not accepted");
      S.Commit (Native, Change, Status);
      Require (Model_Runner.Errors.Is_Ok (Status), "acceptance commit failed");
      S.Close (Native);
   end Accept_Task;

   function Execute (Id, Job : String) return String is
      Base : constant P.Argument_Items := [B ("--project"), B (Root), B ("--task"), B (Id)];
      Info : constant J.Document := Parse
        (Run (Runner, [B ("work"), B ("inspect")] & Base & [B ("--format"), B ("json")]));
      function Field (Name : String) return U is (B (Get (Info, Name)));
      Args : constant P.Argument_Items :=
        [B ("work"), B ("execute")] & Base &
        [B ("--operation-id"), B ("coverage-" & Job), B ("--expected-task-revision"), Field ("task_revision"),
         B ("--expected-project-identity"), Field ("project_identity"),
         B ("--expected-source-fingerprint"), Field ("source_fingerprint"),
         B ("--execution-policy"), Field ("execution_policy"), B ("--timeout-seconds"), B ("3600"),
         B ("--noninteractive"), B ("--format"), B ("json")];
   begin
      Require (Get (Info, "task_id") = Id and then Info.As_Boolean (Info.Member (Info.Root, "ready")),
               "native task not ready");
      declare
         Result : constant J.Document := Parse (Run (Runner, Args));
      begin
         Require (Get (Result, "result") = "success" and then Get (Result, "task_id") = Id
                  and then Get (Result, "operation_id") = "coverage-" & Job, "no completed workspace");
         return Get (Result, "workspace_id");
      end;
   end Execute;

   function Patch_For (Tree : String) return String is
      Patch : U;
   begin
      declare
         procedure Compare (Name : String) is
            Old : constant String := Root & "/" & Name;
            New_Path : constant String := Tree & "/" & Name;
         begin
            Require (Files.File_Exists (New_Path), "deletion");
            if D.Exists (Old) and then Files.Read_Raw_File (Old) = Files.Read_Raw_File (New_Path) then
               return;
            end if;
            Require (Allowed (Name) and then D.Size (New_Path) <= 524_288, "invalid test file");
            Append (Patch, Run ("/usr/bin/diff",
              [B ("-u"), B ("--label"), B (if D.Exists (Old) then "a/" & Name else "/dev/null"),
               B ("--label"), B ("b/" & Name), B (if D.Exists (Old) then Old else "/dev/null"),
               B (New_Path)], Code => 1));
            Require (Length (Patch) <= 1_048_576, "patch too large");
         end Compare;
         procedure Walk (Dir : String; Before : Boolean) is
            procedure Visit (Entry_Info : D.Directory_Entry_Type) is
               File : constant String := D.Simple_Name (Entry_Info);
               Path : constant String := (if Dir = "" then File else Dir & "/" & File);
               use type D.File_Kind;
            begin
               if File in "." | ".." or else (Before and Dir = "" and File = ".model_runner") then return; end if;
               Require (not Hostkit.Fs.Is_Link (D.Full_Name (Entry_Info)), "link in candidate");
               if D.Kind (Entry_Info) = D.Directory then
                  Walk (Path, Before);
               elsif Before then
                  Require (Files.File_Exists (Tree & "/" & Path), "deletion");
               else
                  Require (D.Kind (Entry_Info) = D.Ordinary_File, "special file");
                  Compare (Path);
               end if;
            end Visit;
         begin
            D.Search ((if Before then Root else Tree) & "/" & Dir, "*", Process => Visit'Access);
         end Walk;
      begin
         Walk ("", False);
         Walk ("", True);
      end;
      Require (Length (Patch) > 0, "empty candidate");
      return T (Patch);
   end Patch_For;

   --  Text_IO adds a line terminator on close after Put, even for an
   --  embedded trailing LF. Emit the diff's last terminator exactly once.
   procedure Emit_Patch (Patch : String) is
   begin
      Require (Patch'Length > 0 and then Patch (Patch'Last) = ASCII.LF, "unterminated patch");
      Ada.Text_IO.Put_Line (Patch (Patch'First .. Patch'Last - 1));
   end Emit_Patch;

   procedure Export (Id, Workspace : String) is
      Native : S.Store;
      Status : Model_Runner.Errors.Error_Info;
      Work : R.Item;
   begin
      Require (Workspace /= "" and then
                 (for all Ch of Workspace => Ch in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '-' | '_'),
               "unsafe workspace");
      S.Open_To_Read (Native, Root, Status);
      Require (Model_Runner.Errors.Is_Ok (Status), "workspace unavailable");
      S.Read (Native, F.Workspaces_Area, Workspace, Work, Status);
      Require (Model_Runner.Errors.Is_Ok (Status) and then R.Get (Work, "task") = Id, "wrong task");
      declare
         Tree : constant String := S.Root (Native) & "/workspaces/" & Workspace & "/tree";
      begin
         S.Close (Native);
         Emit_Patch (Patch_For (Tree));
      end;
   end Export;

   --  Reviewed, pinned test insertions use the same source, finding and
   --  publication checks as the original parser proposal.
   function Cases return J.Document is
      Path : constant String := Setting ("root3") & "/tools/model_coverage_cases.json";
      Data : constant String := Files.Read_Raw_File (Path);
   begin
      Require (not Hostkit.Fs.Is_Link (Path) and then Hash (Data) = Setting ("coverage_cases_sha"),
               "coverage cases changed");
      return Parse (Data);
   end Cases;

   function Gap (Report, Unit_Name : String) return Natural is
      function Read_Count (Suffix : String) return Natural is
         Tag : constant String := ASCII.LF & "file_model_runner-" & Unit_Name & "_" & Suffix & "=";
         Start : constant Natural := Ada.Strings.Fixed.Index (Report, Tag);
         First : constant Positive := Start + Tag'Length;
      begin
         Require (Start > 0 and then Ada.Strings.Fixed.Count (Report, Tag) = 1, "missing unit evidence");
         return Natural'Value (Report (First .. Ada.Strings.Fixed.Index (Report, "" & ASCII.LF, First) - 1));
      end Read_Count;
   begin
      return Read_Count ("total") - Read_Count ("covered");
   end Gap;

   function Inventory return Boolean is
     (C.Argument (1) = "--pending" and then C.Argument (4) = "all");

   --  An interrupted generation does not consume a reservation. Only a
   --  published patch or a completed decision can suppress generation.
   function Reserved (Folder : String) return Boolean is
     (D.Exists (Folder & "/unverified.patch") or else D.Exists (Folder & "/verification.json"));

   function Choose_Case (First, Source : String) return String is
      Catalog : constant J.Document := Cases;
      Report : constant String := Files.Read_Raw_File (Source & "/coverage/gcov-summary.txt");
      Best : U;
      Largest : Natural := 0;
   begin
      for Name of F.Name_Lists.Vector'(["images", "conversation", "templates"]) loop
         declare
            Unit_Name : constant String := Name;
            Id : constant String := Hash ("case:" & Setting ("coverage_cases_sha") & ":" & Unit_Name & ":" & First);
            Folder : constant String := Spool & Id;
            Target : constant String := Get (Catalog, Unit_Name & "_target");
            Missing : constant Natural := Gap (Report, Unit_Name);
         begin
            Require (Allowed (Target), "unexpected test target");
            if Missing > 0 and then not D.Exists (Folder & "/verification.json") then
               declare
                  Text : constant String := Files.Read_Raw_File (Source & "/" & Target);
               begin
                  if Ada.Strings.Fixed.Count (Text, Get (Catalog, Unit_Name & "_marker")) = 1
                    and then Ada.Strings.Fixed.Index (Text, Get (Catalog, Unit_Name & "_insert")) = 0
                  then
                     if D.Exists (Folder & "/unverified.patch") then return Unit_Name; end if;
                     if Missing > Largest and then (not Reserved (Folder) or else
                       (C.Argument (1) = "--run" and then C.Argument (4) = Id))
                     then
                        Best := B (Name);
                        Largest := Missing;
                     end if;
                  end if;
               end;
            end if;
         end;
      end loop;
      return T (Best);
   end Choose_Case;

   function Case_Patch (Unit_Name : String) return String is
      Catalog : constant J.Document := Cases;
      Name : constant String := Get (Catalog, Unit_Name & "_target");
      Marker : constant String := Get (Catalog, Unit_Name & "_marker");
      Text : constant String := Get (Catalog, Unit_Name & "_insert");
      Before : constant String := Files.Read_Raw_File (Root & "/" & Name);
      Where : constant Natural := Ada.Strings.Fixed.Index (Before, Marker);
      Tree : constant String := "/tmp/focused";
   begin
      Require (Allowed (Name) and then Where > 0 and then Ada.Strings.Fixed.Count (Before, Marker) = 1
               and then Text'Length in 1 .. 4_096 and then Ada.Strings.Fixed.Index (Before, Text) = 0,
               "inapplicable coverage case");
      D.Create_Directory (Tree);
      Require (Run ("/usr/bin/cp", [B ("-R"), B ("tests"), B ("src"), B ("coverage"), B (Tree)],
                    Root) = "", "candidate copy failed");
      Files.Write_Raw_File (Tree & "/" & Name, Before (Before'First .. Where - 1) & Text & ASCII.LF
                            & Before (Where .. Before'Last));
      return Patch_For (Tree);
   end Case_Patch;

   --  One bounded, tool-free retry for an interrupted private proposal.
   --  The model supplies only a block of statements. It has no workspace
   --  actions, and the worker only exports a diff for independent review.
   function Focused_Patch (Report : String) return String is
      Name : constant String := "tests/src/tests-coverage_cases-memory_and_tool_contracts.adb";
      Before : constant String := Files.Read_Raw_File (Root & "/" & Name);
      Marker : constant String := "   Tp.Close (Template);" & ASCII.LF & "   Tools.Close (Offered);";
      Where : constant Natural := Ada.Strings.Fixed.Index (Before, Marker);
      Tree : constant String := "/tmp/focused";
      LF : constant Character := ASCII.LF;
      function Count (Suffix : String) return Natural is
         Tag : constant String := LF & "file_model_runner-tools_" & Suffix & "=";
         Start : constant Natural := Ada.Strings.Fixed.Index (Report, Tag);
         First : constant Positive := Start + Tag'Length;
      begin
         Require (Start > 0 and then Ada.Strings.Fixed.Count (Report, Tag) = 1, "missing unit evidence");
         return Natural'Value (Report (First .. Ada.Strings.Fixed.Index (Report, "" & LF, First) - 1));
      end Count;
      Hits : constant Natural := Count ("covered");
      Total : constant Natural := Count ("total");
      API : constant String := Files.Read_Raw_File (Root & "/src/library/model_runner-tools.ads");
      Last : constant Natural := Ada.Strings.Fixed.Index (API, "function Tool_Name");
   begin
      Require (Hits < Total and then Where > 0 and then Last > 1, "no applicable tool parser gap");
      Files.Write_Text_File
        ("/tmp/request.txt",
         "Write only executable Ada 2022 statements to insert into an existing AUnit test. No markdown or prose."
         & LF & "Model_Runner.Tools has" & Natural'Image (Total - Hits) & " uncovered production lines."
         & LF & "Exercise Tools.Read failing after a valid first definition in a JSON array, then succeeding on reuse."
         & LF & "Use exactly this JSON skeleton: [{""name"":""a""},{""name"":""b"",""d"":""PADDING""}]"
         & LF & "Replace PADDING by concatenating String'(1 .. Tools.Max_Definition_Bytes - 36 => 'x')."
         & LF & "With canonical spaces and the first stored name this leaves no room for the second name."
         & LF & "Assert Status.Code = E.Tools_Too_Large and Tools.Count (Offered) = 0 after failure."
         & LF & "Then read one small valid object and assert E.Is_Ok (Status) and Tools.Count (Offered) = 1."
         & LF & "Always use Tools.Read (Offered, ..., Status), never bare Read. Use Assert (condition, message)."
         & LF & "Indent statements three spaces."
         & LF & "Offered : Tools.Definitions and Status : E.Error_Info already exist. E renames Model_Runner.Errors."
         & LF & "Use doubled quotes inside Ada string literals. No declarations, I/O, tool calls or exception handlers."
         & LF & "Package contract:" & LF & API (API'First .. Last - 1));
      declare
         Raw : constant String := Run
           (Runner, [B ("run"), B (Setting ("model")), B ("--no-think"), B ("--hide-reasoning"), B ("--quiet"),
                     B ("--prompt-file"), B ("/tmp/request.txt"), B ("--temperature"), B ("0"),
                     B ("--context-size"), B ("4096"), B ("--max-tokens"), B ("512")]);
         Space : constant Ada.Strings.Maps.Character_Set := Ada.Strings.Maps.To_Set (" " & LF);
         function Statements return String is
            Result : U;
            Input : constant String := Raw & LF;
            First : Positive := Input'First;
         begin
            for I in Input'Range loop
               if Input (I) = LF then
                  declare
                     Line : constant String := Ada.Strings.Fixed.Trim (Input (First .. I - 1), Space, Space);
                  begin
                     --  Offered is limited and already initialized by the test.
                     if Line not in "" | "```ada" | "```" | "Offered := (others => <>);" then
                        Require ((Ada.Strings.Fixed.Index (Line, "Tools.Read (") = 1
                                  or else Ada.Strings.Fixed.Index (Line, "Assert (") = 1)
                                 and then Line (Line'Last) = ';'
                                 and then Ada.Strings.Fixed.Count (Line, ";") = 1, "unexpected statement");
                        if Length (Result) > 0 then Append (Result, LF); end if;
                        Append (Result, "   " & Line);
                     end if;
                  end;
                  First := I + 1;
               end if;
            end loop;
            return T (Result);
         end Statements;
         Text : constant String := Statements;
      begin
         Require (Text'Length in 1 .. 4_096 and then Ada.Strings.Fixed.Count (Text, "Tools.Read") = 2
                  and then Ada.Strings.Fixed.Count (Text, "Assert") >= 2
                  and then Ada.Strings.Fixed.Index (Text, "E.Tools_Too_Large") > 0
                  and then Ada.Strings.Fixed.Index (Text, "Tools.Max_Definition_Bytes") > 0
                  and then Ada.Strings.Fixed.Count (Text, "Tools.Count") >= 2
                  and then Ada.Strings.Fixed.Index (Text, "```") = 0
                  and then (for all Ch of Text => Ch = LF or else Ch in ' ' .. '~'), "invalid test proposal");
         D.Create_Directory (Tree);
         Require (Run ("/usr/bin/cp", [B ("-R"), B ("tests"), B ("src"), B ("coverage"), B (Tree)],
                       Root) = "", "candidate copy failed");
         Files.Write_Raw_File (Tree & "/" & Name, Before (Before'First .. Where - 1) & Text & LF
                                & Before (Where .. Before'Last));
         return Patch_For (Tree);
      end;
   end Focused_Patch;

   --  Match the installed planning profile for the large Model Runner fixtures.
   Model_Limits : constant Improve.Config.Evidence_Limits :=
     (Source_File_Bytes => 268_435_456, Source_Total_Bytes => 1_073_741_824, others => <>);

   procedure Process
     (Plan : M.Plan_Revision; Spec : M.Task_Specification; Job : String;
      Proposal : Boolean := False; Focused : Boolean := False; Unit_Name : String := "") is
      Quality : Improve.Source.Repository;
      Source : constant String := T (Plan.Project.Path);
      procedure Verify is
      begin
         Improve.Publication_Authorization.Validate
           (Plan, State & "improve.db", State & "quality.db",
            Evidence_Limits => (if Plan.Project.Id = 4 then Model_Limits else Improve.Config.Default_Evidence_Limits));
         Improve.Source.Open (Quality, State & "quality.db");
         Require (Improve.Source.Durable_Identity (Quality) = Setting ("quality_id"), "quality database changed");
         Require (Improve.Source.Latest_Completed_Run (Quality, Plan.Project) = Plan.Baseline.Run_Id,
                  "assessment superseded");
         Improve.Source.Close (Quality);
      end Verify;
   begin
      Verify;
      declare
         Report : constant String := Files.Read_Raw_File (Source & "/coverage/gcov-summary.txt");
      begin
         Require (Ada.Strings.Fixed.Index (Report, ASCII.LF & "complete=true" & ASCII.LF) > 0
                  and then Ada.Strings.Fixed.Index
                    (Report, ASCII.LF & "source_fingerprint=" & T (Plan.Baseline.Source_Id) & ASCII.LF) > 0
                  and then Ada.Strings.Fixed.Index (Report, ASCII.LF & "file_") > 0,
                  "missing unit coverage evidence");
      end;
      Prepare (Source);
      Verify;
      if Focused or else Unit_Name /= "" then
         Require (Proposal and then Plan.Project.Id = 4, "wrong retry scope");
         declare
            Patch : constant String :=
              (if Unit_Name /= "" then Case_Patch (Unit_Name)
               else Focused_Patch (Files.Read_Raw_File (Root & "/coverage/gcov-summary.txt")));
         begin
            Verify;
            Emit_Patch (Patch);
         end;
         return;
      end if;
      declare
         Published : constant Improve.Workflow.Publication_Result := Improve.Workflow.Publish
           (Root, Job, Plan, "coverage_test", Selected_Task_Ids => [Spec.Id]);
         Task_Id : constant String := T (Published.Tasks.First_Element.Harness_Id);
      begin
         Require (Natural (Published.Tasks.Length) = 1 and then Published.Tasks.First_Element.Improve_Id = Spec.Id,
                  "wrong publication");
         Accept_Task (Task_Id, (if Proposal then "operator enrolled private test proposal"
                                else "exact Improve revision approved"));
         declare
            Workspace : constant String := Execute (Task_Id, Job);
         begin
            Verify;
            Export (Task_Id, Workspace);
         end;
      end;
   end Process;

   --  Enrollment authorizes one test-only proposal per measured run. Never
   --  approve the portfolio plan or write to the installed Improve store.
   function Enrolled (N : String) return Boolean is
     (if N = "4" then Profile.Has_Member (Profile.Root, "model_runner_proposals")
      and then Setting ("model_runner_proposals") = "tests-only-v1"
      and then D.Exists (Setting ("home") & "/.config/quality-manager/automatic/model-runner-proposals.enabled")
      else N in "1" | "2" | "3" | "5"
        and then D.Exists (Setting ("home") & "/.config/quality-manager/automatic/coverage-project-" & N & ".enabled"));

   function Private_Proposal (N : String) return Boolean is
      Limits : constant Improve.Config.Evidence_Limits :=
        (if N = "4" then Model_Limits else Improve.Config.Default_Evidence_Limits);
      Quality : Improve.Source.Repository;
      Project : M.Project_Reference;
      Selected : Improve.Source.Selection;
      One : M.Finding_Vectors.Vector;
      Local : DB.Store;
      function Skip (Reason : String) return Boolean is
      begin
         if Inventory then Ada.Text_IO.Put_Line ("skip " & N & " " & Reason); end if;
         return False;
      end Skip;
   begin
      Require (D.Current_Directory = "/tmp" and then Ada.Environment_Variables.Value ("PHASE12_SOURCE") =
                 Setting ("root4"), "private launcher required");
      Improve.Source.Open (Quality, State & "quality.db");
      Project := Improve.Source.Resolve_Project (Quality, Setting ("root" & N));
      Require (Project.Id = Positive'Value (N) and then Project.Path = Setting ("root" & N)
               and then Project.Database_Id = State & "quality.db"
               and then Improve.Source.Durable_Identity (Quality) = Setting ("quality_id"),
               "wrong coverage project registration");
      Selected := Improve.Source.Select_Assessment
        (Quality, Project, 0, Improve.Config.Default_Maximum_Assessment_Bytes);
      Improve.Source.Close (Quality);
      if Selected.Baseline.Toolchain_Id /= Setting ("toolchain")
        or else Selected.Baseline.Policy_Id /= Setting ("quality_policy")
      then return Skip ("policy or toolchain changed"); end if;
      --  An accepted test and its measured report arrive together, before
      --  the coordinator completes the next assessment. Polls should wait
      --  for that assessment. Execution still requires a matching binding.
      if not Files.File_Exists (T (Project.Path) & "/coverage/gcov-summary.txt")
        or else Ada.Strings.Fixed.Index
          (Files.Read_Raw_File (T (Project.Path) & "/coverage/gcov-summary.txt"),
           ASCII.LF & "source_fingerprint=" & T (Selected.Baseline.Source_Id) & ASCII.LF) = 0
        or else Ada_Quality.Checks.Source_Fingerprint (T (Project.Path)) /= T (Selected.Baseline.Source_Id)
      then
         return Skip ("coverage, assessment and source are not synchronized");
      end if;
      for Finding of Improve.Findings.Normalize (Selected, Allow_Investigation => False) loop
         if Finding.Indicator = Ada_Quality.Types.TST_03 and then not Finding.Indicator_Level
           and then Finding.Kind = M.Remediation_Candidate and then Finding.Rule = "TST-03"
           and then Finding.Project_Id = Project.Id and then Finding.Run_Id = Selected.Baseline.Run_Id
         then
            One.Append (Finding);
         end if;
      end loop;
      if Natural (One.Length) /= 1 then
         return Skip ("eligible TST-03 findings" & One.Length'Image);
      end if;
      declare
         Binding : constant Improve.Source_Bindings.Snapshot := Improve.Source_Bindings.Capture
           (T (Project.Path), State & "improve.db", T (Selected.Baseline.Source_Id), Limits);
         Draft : constant M.Plan_Revision := Improve.Planner.Generate
           (Selected, One, (Allow_Investigation => False, Require_Review => True, others => <>),
            T (Binding.Working_Source), T (Binding.Native_Source), T (Binding.Native_Project),
            T (Binding.Native_Policy));
         Saved : DB.Save_Result;
      begin
         Require (Binding.Native_Project = Setting ("native" & N) and then Natural (Draft.Tasks.Length) = 1
                  and then Coverage (Draft, Draft.Tasks.First_Element), "unexpected proposal scope");
         DB.Open (Local, "/tmp/proposal-" & N & ".db", Writable => True);
         Saved := DB.Save (Local, Draft);
         DB.Close (Local);
         declare
            Plan : M.Plan_Revision renames Saved.Plan;
            Spec : M.Task_Specification renames Plan.Tasks.First_Element;
            --  Fresh private stores assign different publication IDs. Bind
            --  the reservation to the deterministic finding, source and task
            --  contract, independent of the private storage instance.
            First : constant String := Hash ("tests-only-v1:" & Setting ("quality_id") & ":" & T (Draft.Fingerprint));
            Retry : constant String := Hash ("tools-read-v1:" & First);
            Use_Retry : constant Boolean :=
              N = "4" and then D.Exists (Spool & First) and then not D.Exists (Spool & First & "/unverified.patch")
              and then not D.Exists (Spool & First & "/unverified.patch.tmp")
              and then (C.Argument (1) in "--scan" | "--pending" or else C.Argument (4) = Retry);
            Unit_Name : constant String :=
              (if N = "4" and then Profile.Has_Member (Profile.Root, "coverage_cases_sha")
               then Choose_Case (First, T (Project.Path)) else "");
            Job : constant String :=
              (if Unit_Name /= "" then Hash ("case:" & Setting ("coverage_cases_sha") & ":" & Unit_Name & ":" & First)
               elsif Use_Retry then Retry else First);
         begin
            Require (Plan.Fingerprint = Draft.Fingerprint and then Coverage (Plan, Spec) and then Enrolled (N),
                     "proposal authorization changed");
            if C.Argument (1) in "--scan" | "--pending" then
               if Inventory then
                  if D.Exists (Spool & Job & "/verification.json") then
                     return Skip ("already verified " & Job);
                  elsif D.Exists (Spool & Job & "/unverified.patch") then
                     Ada.Text_IO.Put_Line ("pending " & N & " " & Job);
                     return True;
                  elsif Unit_Name /= "" then
                     --  Only an exact, pinned case may be reconstructed.
                     --  Recheck authority before publishing a new reservation.
                     Improve.Publication_Authorization.Validate
                       (Plan, State & "improve.db", State & "quality.db", Evidence_Limits => Limits);
                     Ada.Text_IO.Put_Line ("case " & N & " " & Job & " " & Unit_Name);
                     return False;
                  else
                     return Skip ("awaiting generation " & Job);
                  end if;
               elsif C.Argument (1) = "--pending" then
                  if not D.Exists (Spool & Job & "/unverified.patch")
                    or else D.Exists (Spool & Job & "/verification.json")
                  then return False; end if;
               elsif Reserved (Spool & Job) then
                  return False;
               end if;
               Improve.Publication_Authorization.Validate
                 (Plan, State & "improve.db", State & "quality.db", Evidence_Limits => Limits);
               if C.Argument (1) = "--pending" then
                  Ada.Text_IO.Put_Line (Job & " " & T (Plan.Baseline.Source_Id)
                                        & (if Unit_Name = "" then "" else " " & Unit_Name));
               else
                  Ada.Text_IO.Put_Line (Job);
               end if;
            elsif C.Argument (4) = Job then
               Process (Plan, Spec, Job, Proposal => True, Focused => Use_Retry, Unit_Name => Unit_Name);
            else
               return False;
            end if;
            return True;
         end;
      end;
   end Private_Proposal;

   procedure Scan is
      Store : DB.Store;
   begin
      for N of F.Name_Lists.Vector'(["4", "1", "2", "3", "5"]) loop
         if (C.Argument (1) /= "--pending" or else Inventory or else C.Argument (4) = N)
           and then Enrolled (N) and then Private_Proposal (N) and then not Inventory
         then return; end if;
      end loop;
      DB.Open (Store, State & "improve.db", Writable => False);
      for Summary of DB.List_All (Store) loop
         if Summary.Project_Id in 1 .. 5 and then DB.Is_Approved (Store, T (Summary.Plan_Id), Summary.Revision) then
            declare
               Plan : constant M.Plan_Revision := DB.Load (Store, T (Summary.Plan_Id));
               N : constant String := Ada.Strings.Fixed.Trim (Summary.Project_Id'Image, Ada.Strings.Both);
            begin
               if Plan.Revision = Summary.Revision and then Plan.Project.Database_Id = State & "quality.db"
                 and then Plan.Project.Path = Setting ("root" & N)
                 and then Plan.Native_Project_Id = Setting ("native" & N)
                 and then Plan.Baseline.Toolchain_Id = Setting ("toolchain")
                 and then Plan.Baseline.Policy_Id = Setting ("quality_policy")
               then
                  for Spec of Plan.Tasks loop
                     if Coverage (Plan, Spec) then
                        declare
                           Job : constant String :=
                             Hash (M.Plan_Content_Fingerprint (Plan) & ":" & Plan.Revision'Image & ":" & T (Spec.Id));
                        begin
                           if Inventory and then Enrolled (N) and then D.Exists (Spool & Job & "/unverified.patch")
                             and then not D.Exists (Spool & Job & "/verification.json")
                           then
                              Ada.Text_IO.Put_Line ("pending " & N & " " & Job);
                           elsif C.Argument (1) = "--scan" and then not Reserved (Spool & Job) then
                              Ada.Text_IO.Put_Line (Job);
                              DB.Close (Store);
                              return;
                           elsif C.Argument (1) = "--pending" and then C.Argument (4) = N and then Enrolled (N)
                             and then D.Exists (Spool & Job & "/unverified.patch")
                             and then not D.Exists (Spool & Job & "/verification.json")
                           then
                              DB.Close (Store);
                              Improve.Publication_Authorization.Validate
                                (Plan, State & "improve.db", State & "quality.db",
                                 Evidence_Limits =>
                                   (if N = "4" then Model_Limits else Improve.Config.Default_Evidence_Limits));
                              Ada.Text_IO.Put_Line (Job & " " & T (Plan.Baseline.Source_Id));
                              return;
                           elsif C.Argument (1) = "--run" and then C.Argument (4) = Job then
                              DB.Close (Store);
                              Process (Plan, Spec, Job);
                              return;
                           end if;
                        end;
                     end if;
                  end loop;
               end if;
            end;
         end if;
      end loop;
      DB.Close (Store);
      Require (C.Argument (1) in "--scan" | "--pending", "no eligible approved task");
   end Scan;

   procedure Poll is
      function Launch (Mode : String; Id : String := "") return String is
        (Run (Setting ("root4") & "/tools/phase12-run",
              [B (C.Command_Name), B (Mode), B (C.Argument (2)), B (C.Argument (3)), B (Id)], Setting ("root4")));
      Job : constant String := Ada.Strings.Fixed.Trim
        (Launch ("--scan"), Ada.Strings.Maps.To_Set (ASCII.LF), Ada.Strings.Maps.To_Set (ASCII.LF));
   begin
      if Job = "" then Ada.Text_IO.Put_Line ("no new coverage proposal selected"); return; end if;
      Require (Job'Length = 64 and then (for all Ch of Job => Ch in '0' .. '9' | 'a' .. 'f'), "invalid job");
      if not D.Exists (Spool & Job) then D.Create_Directory (Spool & Job); end if;
      Require (not Hostkit.Fs.Is_Link (Spool & Job) and then not Reserved (Spool & Job),
               "unsafe or published coverage job");
      declare
         Patch : constant String := Launch ("--run", Job);
         Path : constant String := Spool & Job & "/unverified.patch";
      begin
         Require (Patch'Length in 1 .. 1_048_576 and then Ada.Strings.Fixed.Index (Patch, "--- ") = 1,
                  "invalid candidate patch");
         Require (not Hostkit.Fs.Is_Link (Spool & Job) and then not Hostkit.Fs.Is_Link (Path & ".tmp")
                  and then not Reserved (Spool & Job), "coverage job changed");
         if D.Exists (Path & ".tmp") then D.Delete_File (Path & ".tmp"); end if;
         Files.Write_Raw_File (Path & ".tmp", Patch);
         D.Rename (Path & ".tmp", Path);
         Ada.Text_IO.Put_Line ("independent verification pending " & Job);
      end;
   end Poll;

begin
   if C.Argument_Count = 2 and then C.Argument (1) = "--identity" then
      Ada.Text_IO.Put_Line (Ada_Quality.Checks.Source_Fingerprint (C.Argument (2)));
      return;
   end if;
   if C.Argument_Count = 1 and then C.Argument (1) = "--self-test" then
      Require (Allowed ("tests/src/example.adb") and then Allowed ("tests/src/test_case.ads")
               and then not Allowed ("tests/src/../src/a.adb") and then not Allowed ("src/example.adb")
               and then not Allowed ("tests/src/config.gpr") and then not Allowed ("tests/src/link/evil.adb"),
               "test path boundary");
      Require (Gap ("complete=true" & ASCII.LF & "file_model_runner-templates_covered=17" & ASCII.LF
                    & "file_model_runner-templates_total=29" & ASCII.LF, "templates") = 12, "wrong gap");
      if Ada.Environment_Variables.Value ("PHASE12_SOURCE", "") /= "" and then D.Current_Directory = "/tmp" then
         declare
            Dir : constant String := "/tmp/reservation-fixture";
         begin
            D.Create_Directory (Dir);
            Require (not Reserved (Dir), "empty reservation prevented recovery");
            Files.Write_Raw_File (Dir & "/unverified.patch.tmp", "partial");
            Require (not Reserved (Dir), "partial output prevented recovery");
            Files.Write_Raw_File (Dir & "/unverified.patch", "ready");
            Require (Reserved (Dir), "pending proposal overwritten");
            D.Delete_File (Dir & "/unverified.patch");
            Files.Write_Raw_File (Dir & "/verification.json", "{}");
            Require (Reserved (Dir), "completed proposal retried");
            D.Delete_Tree (Dir);
         end;
      end if;
      Ada.Text_IO.Put_Line ("candidate scope passed");
      return;
   end if;
   Require (C.Argument_Count in 3 .. 4, "expected mode, profile and pin");
   declare
      Data : constant String := Files.Read_Raw_File (C.Argument (2));
   begin
      Require (Hash (Data) = C.Argument (3), "profile changed");
      declare
         Error : Jsonlib.Errors.Error_Info;
      begin
         Jsonlib.Parsers.Parse (Data, Profile, Error);
         Require (not Jsonlib.Errors.Failed (Error), "invalid profile");
      end;
   end;
   Require (Run ("/usr/bin/sha256sum", [B (Runner)]) (1 .. 64) = Setting ("runner_sha")
            and then Hash (Files.Read_Raw_File (Setting ("root4") & "/tools/phase12-run")) = Setting ("launcher_sha"),
            "executable changed");
   if C.Argument (1) = "--poll" then
      Require (D.Current_Directory = Setting ("root4"), "poll from model_runner root");
      Poll;
   elsif C.Argument (1) = "--pending" then
      Require (C.Argument_Count = 4, "expected project selector");
      if C.Argument (4) = "" then
         if Enrolled ("4") and then Private_Proposal ("4") then return; end if;
      else
         Require (C.Argument (4) in "1" | "2" | "3" | "4" | "5" | "all", "invalid coverage project");
         Scan;
      end if;
   elsif C.Argument (1) = "--case-test" then
      Prepare (Setting ("root4"));
      declare
         Selected : constant String := Choose_Case ("fixture", Root);
      begin
         Require (Selected /= "", "no applicable fixture");
         Emit_Patch (Case_Patch (Selected));
      end;
   elsif C.Argument (1) = "--prepare-test" then
      Prepare (Setting ("root3"));
      declare
         Plan : M.Plan_Revision;
         Spec : M.Task_Specification;
      begin
         Plan.Plan_Id := B ("PLAN-001");
         Plan.Project := (3, B ("test"), B (Root), B ("test"));
         Plan.Baseline.Project_Id := 3;
         Plan.Baseline.Run_Id := 1;
         Plan.Planner_Id := B ("deterministic-v3:test");
         Spec.Id := B ("IMP-001");
         Spec.Title := B ("Exercise an uncovered test branch");
         Spec.Category := B ("coverage-improvement");
         Spec.Acceptance := B ("Tests and coverage pass");
         Spec.Scope := B ("Only add tests and their registrations under tests/src/.");
         Require (not Coverage (Plan, Spec), "missing evidence accepted");
         Plan.Tasks.Append (Spec);
         declare
            Published : constant Improve.Workflow.Publication_Result :=
              Improve.Workflow.Publish (Root, "self-test", Plan, "coverage_test");
            Id : constant String := T (Published.Tasks.First_Element.Harness_Id);
         begin
            Accept_Task (Id);
            declare
               Info : constant J.Document := Parse (Run
                 (Runner, [B ("work"), B ("inspect"), B ("--project"), B (Root),
                           B ("--task"), B (Id), B ("--format"), B ("json")]));
               Tree : constant String := "/tmp/fixture";
               Blocked : Boolean := False;
            begin
               Require (Info.As_Boolean (Info.Member (Info.Root, "ready")), "fixture not ready");
               D.Create_Directory (Tree);
               Require (Run ("/usr/bin/cp", [B ("-R"), B ("tests"), B ("src"), B ("coverage"), B (Tree)],
                             Root) = "", "fixture copy failed");
               Files.Write_Text_File (Tree & "/tests/src/fixture_test.adb", "-- example" & ASCII.LF);
               Require (Ada.Strings.Fixed.Index (Patch_For (Tree), "+++ b/tests/src/fixture_test.adb") > 0,
                        "test patch not exported");
               Files.Write_Text_File (Tree & "/src/production.ads", "-- forbidden" & ASCII.LF);
               begin
                  Ada.Text_IO.Put_Line (Patch_For (Tree));
               exception
                  when E : Program_Error => Blocked := Ada.Exceptions.Exception_Message (E) = "invalid test file";
               end;
               Require (Blocked, "production edit not rejected");
               Ada.Text_IO.Put_Line ("private publication, readiness and patch boundaries passed");
            end;
         end;
      end;
   else
      Require (C.Argument (1) in "--scan" | "--run", "unknown mode");
      Scan;
   end if;
exception
   when E : others =>
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, Ada.Exceptions.Exception_Message (E));
      C.Set_Exit_Status (C.Failure);
end Improve_Coverage_Candidate;
