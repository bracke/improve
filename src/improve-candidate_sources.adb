with Ada.Strings.Unbounded;
with Ada_Quality.Execution;
with Jsonlib.Documents;
with Jsonlib.Errors;
with Jsonlib.Parsers;
with Project_Tools.Processes;

package body Improve.Candidate_Sources is
   package D renames Jsonlib.Documents;
   package P renames Project_Tools.Processes;
   package A renames Ada_Quality.Candidate_Sources;
   package O renames Ada_Quality.Assessment_Operations;
   use Ada.Strings.Unbounded;
   use type Ada_Quality.Execution.Run_Status;
   use type D.Value_Kind;
   use type O.Manifest_Digest;
   Maximum_Response : constant := 8 * 1_024 * 1_024;

   procedure Require (Condition : Boolean; Message : String) is
   begin
      if not Condition then raise Dependency_Error with Message; end if;
   end Require;

   function Field (Doc : D.Document; Object : D.Node; Name : String; Kind : D.Value_Kind) return D.Node is
      Value : constant D.Node := Doc.Member (Object, Name);
   begin
      Require (D.Is_Present (Value) and then Doc.Kind (Value) = Kind,
               "native candidate response has a missing or mistyped field: " & Name);
      return Value;
   end Field;

   function Text (Doc : D.Document; Object : D.Node; Name : String) return String is
     (Doc.As_String (Field (Doc, Object, Name, D.String_Value)));

   function Decode_Execution
     (Text, Native_Identity, Source_Root : String) return Improve.Verification.Candidates.Native_Execution
   is
      Doc : D.Document;
      Error : Jsonlib.Errors.Error_Info;
      Metadata : D.Node;
      type Name_Array is array (Positive range <>) of Unbounded_String;
      Names : constant Name_Array :=
        [To_Unbounded_String ("agent"), To_Unbounded_String ("answer_sha256"), To_Unbounded_String ("base"),
         To_Unbounded_String ("binding_sha256"), To_Unbounded_String ("configuration_fingerprint"),
         To_Unbounded_String ("context"), To_Unbounded_String ("context_sha256"), To_Unbounded_String ("file_count"),
         To_Unbounded_String ("generation"), To_Unbounded_String ("id"), To_Unbounded_String ("invocation"),
         To_Unbounded_String ("invocation_sha256"), To_Unbounded_String ("project"), To_Unbounded_String ("selection"),
         To_Unbounded_String ("source_fingerprint"), To_Unbounded_String ("task"), To_Unbounded_String ("workspace")];

      procedure Check_Metadata is
      begin
         Require (Doc.Length (Metadata) = Names'Length, "unsupported native candidate metadata fields");
         for Name of Names loop
            declare
               Value : constant String := Candidate_Sources.Text (Doc, Metadata, To_String (Name));
            begin
               Require (Value'Length in 1 .. 512
                        and then (for all Byte of Value => Byte >= ' ' and then Byte /= ASCII.DEL),
                        "native candidate metadata is absent or invalid: " & To_String (Name));
            end;
         end loop;
      end Check_Metadata;
   begin
      Require (Text'Length in 1 .. Maximum_Response, "native candidate response is empty or oversized");
      Jsonlib.Parsers.Parse
        (Text, Doc, Error, (Max_Depth => 8, Max_Length => Maximum_Response,
                           Duplicates => Jsonlib.Parsers.Refuse_Duplicates));
      Require (not Jsonlib.Errors.Failed (Error), "native candidate response is malformed or has duplicate keys");
      Require
        (Doc.Kind (Doc.Root) = D.Object_Value and then Doc.Length (Doc.Root) = 6
         and then Doc.As_Integer (Field (Doc, Doc.Root, "schema_version", D.Integer_Value)) = 1,
         "unsupported native candidate response schema");
      Require
        (Candidate_Sources.Text (Doc, Doc.Root, "kind") = "candidate-export"
         and then Candidate_Sources.Text (Doc, Doc.Root, "contract") = "native-candidate-v1"
         and then Candidate_Sources.Text (Doc, Doc.Root, "source_root") = Source_Root,
         "native candidate response has an incompatible contract or source root");
      Metadata := Field (Doc, Doc.Root, "metadata", D.Object_Value);
      Check_Metadata;
      Require (Candidate_Sources.Text (Doc, Metadata, "id") = Native_Identity,
               "native candidate response identifies another immutable subject");
      declare
         Files : constant D.Node := Field (Doc, Doc.Root, "files", D.Array_Value);
      begin
         Require (Doc.Length (Files) in 1 .. 10_000, "native candidate file inventory is empty or unbounded");
      end;
      return
        (Project_Id => To_Unbounded_String (Candidate_Sources.Text (Doc, Metadata, "project")),
         Task_Id => To_Unbounded_String (Candidate_Sources.Text (Doc, Metadata, "task")),
         Generation => To_Unbounded_String (Candidate_Sources.Text (Doc, Metadata, "generation")),
         Workspace_Id => To_Unbounded_String (Candidate_Sources.Text (Doc, Metadata, "workspace")),
         Invocation_Id => To_Unbounded_String (Candidate_Sources.Text (Doc, Metadata, "invocation")));
   end Decode_Execution;

   function Resolve
     (Registered_Root, Native_Identity, Runner : String; Manifest : O.Manifest_Digest) return Resolution
   is
      Value : Resolution;
   begin
      Value.Subject := A.Resolve (Registered_Root, Native_Identity, Runner);
      Require (O.Is_Present (Manifest) and then A.Manifest (Value.Subject) = Manifest,
               "native source does not match the assessed candidate manifest");
      declare
         Query : constant Ada_Quality.Execution.Run_Result := Ada_Quality.Execution.Run
           (Registered_Root, Runner,
            P.Arguments
              ([P.Argument ("work"), P.Argument ("candidate-status"), P.Argument ("--project"),
                P.Argument (Registered_Root), P.Argument ("--candidate-id"), P.Argument (Native_Identity),
                P.Argument ("--format"), P.Argument ("json")]),
            Timeout_Seconds => 30, Maximum_Bytes => Maximum_Response);
      begin
         Require (Query.Status = Ada_Quality.Execution.Completed and then Query.Exit_Code = 0
                  and then not Query.Truncated, "native candidate lookup did not return complete successful evidence");
         Value.Execution := Decode_Execution (To_String (Query.Output), Native_Identity, A.Source_Path (Value.Subject));
      end;
      Require (A.Is_Current (Value.Subject), "native candidate changed while reading its execution ownership");
      return Value;
   exception
      when A.Incompatible_Candidate =>
         raise Dependency_Error with "native candidate source is unavailable, incompatible or stale";
   end Resolve;
end Improve.Candidate_Sources;
