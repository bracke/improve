with Improve.CLI;
with Improve.Config;

--  Audit export and verification orchestration behind the CLI boundary.
private package Improve.CLI_Audit_Output is
   --  Audit export and verification orchestration behind the CLI boundary.
   function Render
     (Item     : Improve.CLI.Invocation;
      Settings : Improve.Config.Settings) return String;
   --  Export an audit artifact or verify one with an optional independent trust anchor.
   --  @param Item Validated audit invocation, including the selected export or verify operation.
   --  @param Settings Effective database, output and trust configuration.
   --  @return Audit operation result serialized in the requested output format.
end Improve.CLI_Audit_Output;
