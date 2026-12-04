with Improve.CLI;
with Improve.Config;
with Improve.Refinement;

--  Command-specific output orchestration behind the CLI process boundary.
private package Improve.CLI_Outputs is
   --  Execute command-specific queries and serialize their results at the CLI boundary.
   --  Execute a plan subcommand and serialize its result in the selected format.
   function Plan_Output
     (Item     : Improve.CLI.Invocation;
      Settings : Improve.Config.Settings;
      Provider : access Improve.Refinement.Adapter'Class) return String;
   --  Execute the selected plan operation and serialize its result.
   --  @param Item Validated plan command and operation operands.
   --  @param Settings Effective planning, database and output configuration.
   --  @param Provider Optional model-assisted refinement adapter; null disables refinement.
   --  @return Selected plan operation result in the requested output format.

   --  Load task views and serialize them in the selected format.
   function Tasks_Output
     (Item                        : Improve.CLI.Invocation;
      Settings                    : Improve.Config.Settings;
      Quality_Database_Configured : Boolean) return String;
   --  Query task views and serialize the selected result page.
   --  @param Item Validated task query, filters and pagination operands.
   --  @param Settings Effective query and output configuration.
   --  @param Quality_Database_Configured Whether an authoritative quality database was explicitly selected.
   --  @return Task query result in the requested output format.

   --  Reconcile task state and serialize the resulting status view.
   function Status_Output
     (Item : Improve.CLI.Invocation; Settings : Improve.Config.Settings) return String;
   --  Reconcile task state and render the resulting status view.
   --  @param Item Validated status command and selection operands.
   --  @param Settings Effective query and output configuration.
   --  @return Reconciled status in the requested output format.
end Improve.CLI_Outputs;
