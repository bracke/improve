with Ada.Command_Line;
with Ada.Text_IO;
with Ada_Quality.Checks;

--  Bind private coverage measurements to the same input as Quality Manager.
procedure Improve_Source_Identity is
begin
   Ada.Text_IO.Put_Line (Ada_Quality.Checks.Source_Fingerprint (Ada.Command_Line.Argument (1)));
end Improve_Source_Identity;
