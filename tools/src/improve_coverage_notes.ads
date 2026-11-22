with Project_Tools.Processes;

--  Reads the bounded compiler-note inventory used to verify complete production coverage.
package Improve_Coverage_Notes is
   function Read
     (Alr, Scratch, Object_Path, Object_Name : String) return Project_Tools.Processes.Captured_Process;
end Improve_Coverage_Notes;
