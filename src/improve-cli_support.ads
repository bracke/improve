with Ada.Containers;
with Improve.CLI;
with Improve.Config;

--  Shared path, limit, and presentation support for CLI command output handlers.
private package Improve.CLI_Support is
   --  Shared path resolution, bounded input and presentation support for command handlers.
   type Read_Observer is access procedure (Completed_Pass : Positive);
   --  Internal observation seam used to exercise between-pass mutation handling.
   --  @param Completed_Pass Number of the file-read pass that just finished.

   --  Return a Natural without the leading space used by Natural'Image.
   function Number (Value : Natural) return String;
   --  Format a nonnegative integer for output.
   --  @param Value Nonnegative integer to format.
   --  @return Decimal digits without leading whitespace.

   --  Reject a result whose item count exceeds the configured output limit.
   procedure Require_Output_Items
     (Count : Ada.Containers.Count_Type;
      Limit : Positive;
      Name  : String);
   --  Reject output that exceeds the operation's configured item limit.
   --  @param Count Actual query result size.
   --  @param Limit Maximum permitted item count.
   --  @param Name Operation label included when the limit is exceeded.

   function Page_Limit
     (Item     : Improve.CLI.Invocation;
      Settings : Improve.Config.Settings) return Positive;
   --  Resolve and validate the requested page size against the output contract.
   --  @param Item Validated query invocation with an optional explicit limit.
   --  @param Settings Effective output limits.
   --  @return Requested or default page size after enforcing configured limits.

   function Query_Maximum
     (Item           : Improve.CLI.Invocation;
      Settings       : Improve.Config.Settings;
      Paged_Maximum  : Positive) return Positive;
   --  Select the output cap for an ordinary query or the independent domain cap for pagination.
   --  @param Item Validated query invocation and pagination operands.
   --  @param Settings Effective output limits.
   --  @param Paged_Maximum Domain cap used when pagination is requested.
   --  @return Maximum item count to request from the underlying query.

   --  Resolve the quality database selected by an invocation and its settings.
   function Quality_Path
     (Item     : Improve.CLI.Invocation;
      Settings : Improve.Config.Settings) return String;
   --  Resolve the authoritative quality database path.
   --  @param Item Validated invocation with an optional database override.
   --  @param Settings Effective configuration used when no override is present.
   --  @return Selected authoritative quality database path.

   --  Resolve the Improve state database selected by an invocation.
   function State_Path (Item : Improve.CLI.Invocation) return String;
   --  Resolve the Improve state database path.
   --  @param Item Validated invocation containing the selected state path.
   --  @return Improve state database path.

   function Read_Bounded_File
     (Path          : String;
      Description   : String;
      Maximum_Bytes : Positive;
      Observer      : Read_Observer := null) return String;
   --  Read one regular input file twice from one handle, rejecting content or metadata changes between passes.
   --  Expected file-system failures are reported as Dependency_Error.
   --  @param Path Input path; symbolic links are resolved when the regular file handle is opened.
   --  @param Description Input description included in diagnostics.
   --  @param Maximum_Bytes Maximum permitted file length.
   --  @param Observer Optional callback invoked after the first read, before the confirming reread.
   --  @return Exact file bytes after both passes and metadata checks agree.

   function Read_Hex_Key
     (Path        : String;
      Description : String) return String;
   --  Read a small hexadecimal key file and remove one trailing LF or CRLF.
   --  @param Path Key file to read through the bounded input contract.
   --  @param Description Key description included in diagnostics.
   --  @return Key text with one optional line terminator removed.

   --  Apply terminal styling and the optional Markdown command wrapper.
   function Render_Terminal
     (Item     : Improve.CLI.Invocation;
      Renderer : not null access function return String) return String;
   --  Render command output under the invocation's terminal presentation policy.
   --  @param Item Invocation selecting terminal and Markdown presentation options.
   --  @param Renderer Callback producing unwrapped command output.
   --  @return Rendered output with the selected terminal presentation applied.
end Improve.CLI_Support;
