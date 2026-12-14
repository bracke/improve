separate (Improve_Storage_Test_Suite)
procedure Run_Normalized_Association_Limits is
   Root : constant String := Hostkit.Fs.Create_Temporary_Directory ("improve-normalized-limits");
   Path : constant String := Root & "/state.db";
   Store : Improve.Storage.Store;
   Plan : Improve.Model.Plan_Revision := Fixture (Root);
   Saved : Improve.Storage.Save_Result;
   Loaded : Improve.Model.Plan_Revision;
   Limits : Improve.Storage.Persistence_Limits := Improve.Storage.Default_Persistence_Limits;
   Rejected : Boolean := False;
   use type Improve.Model.UString_Vectors.Vector;
begin
   Plan.Tasks.Clear;
   for Index in 1 .. 24 loop
      declare
         Spec : Improve.Model.Task_Specification := Fixture (Root).Tasks (1);
         Finding : constant Improve.Model.Finding_Reference :=
           (Project_Id => Plan.Project.Id, Run_Id => Plan.Baseline.Run_Id,
            Indicator => Ada_Quality.Types.TST_01,
            Rule => To_Unbounded_String ("tests.failure"),
            Fingerprint => To_Unbounded_String (Improve.Stable_Digest ("finding " & Image (Index))),
            others => <>);
      begin
         Spec.Id := To_Unbounded_String ("DRAFT-" & [1 .. 48 => 'd'] & Image (Index));
         Spec.Title := To_Unbounded_String ("Repair failure " & Image (Index));
         Plan.Tasks.Append (Spec);
         Plan.Findings.Append (Finding);
         Plan.Tasks (1).Finding_Keys.Append (To_Unbounded_String (Improve.Model.Finding_Key (Finding)));
         if Index > 1 then
            Plan.Tasks (Index).Dependencies.Append (Plan.Tasks (Index - 1).Id);
         end if;
      end;
   end loop;
   for Index in 1 .. 22 loop
      Plan.Tasks (24).Dependencies.Append (Plan.Tasks (Index).Id);
   end loop;
   Assert
     (Improve.Storage_Codec.Pack (Plan.Tasks (1).Finding_Keys)'Length > Limits.Maximum_Text_Bytes and then
      Improve.Storage_Codec.Pack (Plan.Tasks (24).Dependencies)'Length > Limits.Maximum_Text_Bytes,
      "fixture must exceed one row only after normalized associations are combined");
   Plan.Fingerprint := To_Unbounded_String (Improve.Stable_Digest ("normalized association roundtrip"));
   Improve.Storage.Open (Store, Path, Writable => True);
   Saved := Improve.Storage.Save (Store, Plan);
   Improve.Storage.Close (Store);
   Improve.Storage.Open (Store, Path, Writable => False);
   Loaded := Improve.Storage.Load (Store, To_String (Saved.Plan.Plan_Id), Saved.Plan.Revision);
   Assert
     (Improve.Model.Plan_Content_Fingerprint (Loaded) = Improve.Model.Plan_Content_Fingerprint (Saved.Plan) and then
      Loaded.Tasks (1).Finding_Keys = Saved.Plan.Tasks (1).Finding_Keys and then
      Loaded.Tasks (24).Dependencies = Saved.Plan.Tasks (24).Dependencies,
      "normalized associations did not survive a fresh read with default limits");
   Improve.Storage.Close (Store);
   Improve.Storage.Open (Store, Path, Writable => True);
   Improve.Storage.Approve (Store, To_String (Saved.Plan.Plan_Id), Saved.Plan.Revision);
   Assert
     (Improve.Storage.Is_Approved (Store, To_String (Saved.Plan.Plan_Id), Saved.Plan.Revision),
      "approval did not preserve the complete normalized contract");
   Limits.Maximum_Task_Associations := 68;
   begin
      Loaded := Improve.Storage.Load (Store, To_String (Saved.Plan.Plan_Id), Saved.Plan.Revision, Limits);
   exception
      when Improve.Data_Error => Rejected := True;
   end;
   Assert (Rejected, "normalized association count limit was ignored");
   Limits := Improve.Storage.Default_Persistence_Limits;
   Limits.Maximum_Total_Bytes := 1_024;
   Rejected := False;
   begin
      Loaded := Improve.Storage.Load (Store, To_String (Saved.Plan.Plan_Id), Saved.Plan.Revision, Limits);
   exception
      when Improve.Data_Error => Rejected := True;
   end;
   Assert (Rejected, "normalized associations ignored the aggregate byte limit");
   Improve.Storage.Close (Store);
   Project_Tools.Files.Delete_Tree (Root);
exception
   when others =>
      Improve.Storage.Close (Store);
      Project_Tools.Files.Delete_Tree (Root);
      raise;
end Run_Normalized_Association_Limits;
