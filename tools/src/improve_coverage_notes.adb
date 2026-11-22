with Ada.IO_Exceptions;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Strings.Unbounded.Text_IO;
with Ada.Text_IO;
with GNAT.OS_Lib;
with Project_Tools.Files;

package body Improve_Coverage_Notes is
   use Ada.Strings.Unbounded;

   function Read
     (Alr, Scratch, Object_Path, Object_Name : String) return Project_Tools.Processes.Captured_Process
   is
      Output_Path : constant String := Project_Tools.Files.Join (Scratch, "gcov-dump-" & Object_Name & ".txt");
      Arguments : GNAT.OS_Lib.Argument_List :=
        [new String'("exec"), new String'("--"), new String'("gcov-dump"), new String'(Object_Path)];
      File       : Ada.Text_IO.File_Type;
      Output     : Unbounded_String;
      Status     : Integer := -1;
      Spawned    : Boolean := False;
      First_Line : Boolean := True;

      procedure Cleanup is
      begin
         if Ada.Text_IO.Is_Open (File) then Ada.Text_IO.Close (File); end if;
         Project_Tools.Files.Delete_File_If_Present (Output_Path);
         for Index in Arguments'Range loop
            GNAT.OS_Lib.Free (Arguments (Index));
         end loop;
      end Cleanup;
   begin
      Project_Tools.Files.Delete_File_If_Present (Output_Path);
      GNAT.OS_Lib.Spawn
        (Program_Name => Alr, Args => Arguments, Output_File => Output_Path,
         Success => Spawned, Return_Code => Status, Err_To_Out => True);
      if Spawned and then Project_Tools.Files.File_Exists (Output_Path) then
         Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Output_Path);
         while not Ada.Text_IO.End_Of_File (File) loop
            declare
               Line : constant String := To_String (Ada.Strings.Unbounded.Text_IO.Get_Line (File));
            begin
               if First_Line or else Ada.Strings.Fixed.Index (Line, "FUNCTION") > 0 then
                  Append (Output, Line & ASCII.LF);
               end if;
               First_Line := False;
            end;
         end loop;
      end if;
      Cleanup;
      return (Status => (if Spawned then Status else -1), Output => Output);
   exception
      when Ada.IO_Exceptions.Status_Error | Ada.IO_Exceptions.Mode_Error |
        Ada.IO_Exceptions.Name_Error | Ada.IO_Exceptions.Use_Error |
        Ada.IO_Exceptions.Device_Error | Ada.IO_Exceptions.End_Error |
        Ada.IO_Exceptions.Data_Error | Ada.IO_Exceptions.Layout_Error |
        Constraint_Error | Program_Error | Storage_Error =>
         Cleanup;
         raise;
   end Read;
end Improve_Coverage_Notes;
