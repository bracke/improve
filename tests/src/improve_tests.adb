with Ada.Command_Line;
with AUnit;
with AUnit.Reporter.Text;
with AUnit.Run;
with AUnit.Options;
with AUnit.Test_Filters;
with Improve_Test_Suite;

--  AUnit runner for Improve acceptance tests.
procedure Improve_Tests is
   use type AUnit.Status;
   function Execute is new AUnit.Run.Test_Runner_With_Status (Improve_Test_Suite.Suite);
   Reporter : AUnit.Reporter.Text.Text_Reporter;
   Filter : aliased AUnit.Test_Filters.Name_Filter;
   Options : AUnit.Options.AUnit_Options := AUnit.Options.Default_Options;
begin
   if Ada.Command_Line.Argument_Count = 1 then
      AUnit.Test_Filters.Set_Name (Filter, Ada.Command_Line.Argument (1));
      Options.Filter := Filter'Unchecked_Access;
   end if;
   if Execute (Reporter, Options) = AUnit.Failure then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Improve_Tests;

