with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with AUnit.Assertions;

package body Improve.Candidate_Sources.Testing is
   use Ada.Strings.Unbounded;
   use AUnit.Assertions;

   procedure Check is
      Native_Id : constant String := [1 .. 64 => 'a'];
      Hash : constant String := [1 .. 64 => 'b'];
      Root : constant String := "/fixture/tree";
      Document : constant String :=
        "{""schema_version"":1,""kind"":""candidate-export"",""contract"":""native-candidate-v1"","
        & """source_root"":""" & Root & """,""metadata"":{""agent"":""AGENT-1"","
        & """answer_sha256"":""" & Hash & """,""base"":""fixture-base"","
        & """binding_sha256"":""" & Hash & """,""configuration_fingerprint"":""fixture-config"","
        & """context"":""CONTEXT-1"",""context_sha256"":""" & Hash & """,""file_count"":""1"","
        & """generation"":""1"",""id"":""" & Native_Id & """,""invocation"":""INV-1"","
        & """invocation_sha256"":""" & Hash & """,""project"":""PROJECT-FIXTURE"","
        & """selection"":""native-repository-default-v1"",""source_fingerprint"":""0123456789abcdef"","
        & """task"":""TASK-1"",""workspace"":""WS-1""},"
        & """files"":[{""path"":""src/fixture.ads"",""size"":0,""executable"":0,""sha256"":""" & Hash & """}]}";

      function Replace (Original, Changed : String) return String is
         Position : constant Natural := Ada.Strings.Fixed.Index (Document, Original);
      begin
         Assert (Position > 0, "protocol fixture replacement target is absent");
         return Document (Document'First .. Position - 1) & Changed &
           Document (Position + Original'Length .. Document'Last);
      end Replace;

      procedure Rejected (Text : String; Identity : String := Native_Id; Source : String := Root) is
         Refused : Boolean := False;
      begin
         begin
            declare
               Value : constant Improve.Verification.Candidates.Native_Execution :=
                 Decode_Execution (Text, Identity, Source);
               pragma Unreferenced (Value);
            begin
               null;
            end;
         exception
            when Improve.Dependency_Error => Refused := True;
         end;
         Assert (Refused, "native metadata decoder accepted incompatible or substituted evidence");
      end Rejected;
   begin
      declare
         Value : constant Improve.Verification.Candidates.Native_Execution :=
           Decode_Execution (Document, Native_Id, Root);
      begin
         Assert (To_String (Value.Project_Id) = "PROJECT-FIXTURE" and then To_String (Value.Task_Id) = "TASK-1"
                 and then To_String (Value.Generation) = "1" and then To_String (Value.Workspace_Id) = "WS-1"
                 and then To_String (Value.Invocation_Id) = "INV-1", "native execution tuple was not preserved");
      end;
      Rejected ("not-json");
      Rejected (Replace ("""schema_version"":1", """schema_version"":2"));
      Rejected (Replace ("""schema_version"":1", """schema_version"":1,""schema_version"":1"));
      Rejected (Replace ("native-candidate-v1", "native-candidate-v2"));
      Rejected (Replace ("candidate-export", "another-kind"));
      Rejected (Replace ("""metadata"":{", """unknown"":true,""metadata"":{"));
      Rejected (Replace ("""metadata"":{", """metadata"":{""unknown"":""extra"","));
      Rejected (Replace ("""generation"":""1""", """generation"":1"));
      Rejected (Replace ("""task"":""TASK-1""", """unknown_task"":""TASK-1"""));
      Rejected (Replace ("""invocation"":""INV-1""", """invocation"":"""""));
      Rejected (Replace ("TASK-1", "TASK\u0001"));
      Rejected (Replace ("TASK-1", [1 .. 513 => 'x']));
      Rejected (Document, Identity => [1 .. 64 => 'c']);
      Rejected (Document, Source => "/another/tree");
      Rejected (Replace
        ("[{""path"":""src/fixture.ads"",""size"":0,""executable"":0,""sha256"":""" & Hash & """}]", "[]"));
   end Check;
end Improve.Candidate_Sources.Testing;
