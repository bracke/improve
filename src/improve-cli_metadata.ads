with Improve.CLI;

--  Single source of stable command-line command and option metadata.
private package Improve.CLI_Metadata is
   --  Stable command and option spellings shared by parsing, help and completion generation.

   type Option_Kind is
     (Config_Option, Database_Option, State_Option, Project_Option, Format_Option, Color_Option,
      Progress_Option, Run_Option, Revision_Option, Content_SHA256_Option, Against_Revision_Option,
      Task_Option, Status_Option,
      Indicator_Option, Severity_Option, Path_Option, Limit_Option, Cursor_Option, Signing_Key_Option,
      Verification_Key_Option, Agent_Model_Option, Agent_Model_Path_Option, Agent_Model_SHA256_Option,
      No_Agent_Option, Dry_Run_Option, Bind_Sources_Option, Release_Option, All_Option, Verbose_Option, Quiet_Option,
      Help_Option, Version_Option);
   --  The supported option identities, shared by parsing and generated help.
   --  @enum Config_Option Configuration file selection.
   --  @enum Database_Option Authoritative quality database selection.
   --  @enum State_Option Improve state database selection.
   --  @enum Project_Option Qualified project selection.
   --  @enum Format_Option Output serialization format.
   --  @enum Color_Option Terminal color policy.
   --  @enum Progress_Option Progress display policy.
   --  @enum Run_Option Exact assessment run selection.
   --  @enum Revision_Option Exact remediation plan revision.
   --  @enum Content_SHA256_Option Exact plan content digest.
   --  @enum Against_Revision_Option Revision used as a comparison baseline.
   --  @enum Task_Option Exact remediation task selection.
   --  @enum Status_Option Task or plan status filter.
   --  @enum Indicator_Option Quality indicator filter.
   --  @enum Severity_Option Finding severity filter.
   --  @enum Path_Option Project-relative source path filter.
   --  @enum Limit_Option Maximum items in the requested output page.
   --  @enum Cursor_Option Continuation position for a paginated query.
   --  @enum Signing_Key_Option Private key used to sign an audit artifact.
   --  @enum Verification_Key_Option Independent key used to verify an audit artifact.
   --  @enum Agent_Model_Option Configured agent model identity.
   --  @enum Agent_Model_Path_Option Agent model file location.
   --  @enum Agent_Model_SHA256_Option Expected agent model file digest.
   --  @enum No_Agent_Option Disable model-assisted plan refinement.
   --  @enum Dry_Run_Option Inspect the requested operation without publishing it.
   --  @enum Bind_Sources_Option Retain complete owner source identities for coordinated execution.
   --  @enum Release_Option Select release planning policy.
   --  @enum All_Option Select the complete eligible population.
   --  @enum Verbose_Option Request additional operational detail.
   --  @enum Quiet_Option Request reduced operational output.
   --  @enum Help_Option Request usage information.
   --  @enum Version_Option Request the executable version.

   type Operation_Context is
     (No_Operation, Plan_Create_Operation, Plan_List_Operation, Plan_Show_Operation,
      Plan_Approve_Operation, Plan_Diff_Operation, Plan_Explain_Operation, Plan_Graph_Operation,
      Audit_Export_Operation, Audit_Verify_Operation);
   --  Subcommands whose accepted options differ from their enclosing command.
   --  @enum No_Operation No specialized subcommand context.
   --  @enum Plan_Create_Operation Create a remediation plan.
   --  @enum Plan_List_Operation List remediation plans.
   --  @enum Plan_Show_Operation Read one remediation plan revision.
   --  @enum Plan_Approve_Operation Approve an exact remediation plan revision.
   --  @enum Plan_Diff_Operation Compare remediation plan revisions.
   --  @enum Plan_Explain_Operation Explain a remediation plan.
   --  @enum Plan_Graph_Operation Render remediation task dependencies.
   --  @enum Audit_Export_Operation Export an audit artifact.
   --  @enum Audit_Verify_Operation Verify an existing audit artifact.

   function Command_Name (Command : Improve.CLI.Command_Kind) return String;
   --  Return the canonical command spelling.
   --  @param Command Command identity.
   --  @return Lowercase command word accepted by the parser.
   function Parse_Command (Text : String; Command : out Improve.CLI.Command_Kind) return Boolean;
   --  Resolve a canonical command word without executing it.
   --  @param Text Case-sensitive input word.
   --  @param Command Matched command, or Help_Command when no word matches.
   --  @return True only when the word identifies a supported command.
   function Command_Words return String;
   --  Enumerate commands in declaration order for shell completion.
   --  @return All canonical command words separated by single spaces.
   function Command_List return String;
   --  Format the command inventory for human-readable diagnostics.
   --  @return Human-readable command list with commas and a final conjunction.
   function Command_Help_Key (Command : Improve.CLI.Command_Kind) return String;
   --  Select the localized help entry for a command.
   --  @param Command Command identity.
   --  @return Localization key for that command's help description.
   function Positional_Values (Command : Improve.CLI.Command_Kind) return String;
   --  Enumerate the finite positional choices offered by completion.
   --  @param Command Command whose subcommands or operands are requested.
   --  @return Space-separated finite choices, or empty when no finite choices apply.
   function Positional_Value_Allowed (Command : Improve.CLI.Command_Kind; Text : String) return Boolean;
   --  Check one complete positional choice without accepting partial words.
   --  @param Command Command receiving the positional operand.
   --  @param Text Exact operand to check; empty input is rejected.
   --  @return Whether Text is one complete choice from Positional_Values.

   function Word (Option : Option_Kind) return String;
   --  Read the canonical parser spelling of an option.
   --  @param Option Option identity.
   --  @return Canonical long option spelling, including its leading dashes.
   function Parse_Option (Text : String; Option : out Option_Kind) return Boolean;
   --  Resolve an exact long option spelling to its typed identity.
   --  @param Text Exact canonical option spelling.
   --  @param Option Resolved option, or Help_Option when no spelling matches.
   --  @return Whether a supported spelling was found.
   function Takes_Value (Option : Option_Kind) return Boolean;
   --  Read the option's declared value arity.
   --  @param Option Option identity.
   --  @return Whether the parser must consume a following value.
   function File_Value (Option : Option_Kind) return Boolean;
   --  Select filesystem completion for path-valued options.
   --  @param Option Option identity.
   --  @return Whether completion should offer filesystem paths for its value.
   function Completion_Values (Option : Option_Kind) return String;
   --  Read finite value choices from the option specification.
   --  @param Option Option identity.
   --  @return Space-separated finite value choices, or empty when values are not enumerated.
   function Completion_Description (Option : Option_Kind) return String;
   --  Read the plain-text completion description.
   --  @param Option Option identity.
   --  @return Plain English description used in generated shell completion.
   function Help_Display (Option : Option_Kind) return String;
   --  Format the option and its value choices for a help column.
   --  @param Option Option identity.
   --  @return Help-column spelling with a value placeholder where applicable.
   function Help_Key (Option : Option_Kind) return String;
   --  Select the localized help entry for an option.
   --  @param Option Option identity.
   --  @return Localization key for the option's help text.
   function Document_In_Help (Option : Option_Kind) return Boolean;
   --  Test the visibility declared by the ordinary help contract.
   --  @param Option Option identity.
   --  @return Whether the option belongs in ordinary command help.
   function Accepted_By_Command
     (Option  : Option_Kind;
      Command : Improve.CLI.Command_Kind) return Boolean;
   --  Apply the option's enclosing-command allowlist.
   --  @param Option Option whose applicability is being checked.
   --  @param Command Enclosing command identity.
   --  @return Whether the command permits that option before subcommand restrictions.
   function Accepted_In_Context
     (Option  : Option_Kind;
      Command : Improve.CLI.Command_Kind;
      Context : Operation_Context) return Boolean;
   --  Apply command applicability and the selected subcommand restrictions.
   --  @param Option Option whose applicability is being checked.
   --  @param Command Enclosing command identity.
   --  @param Context Specialized subcommand context, or No_Operation.
   --  @return Whether the complete command and subcommand contract permits the option.
   function Context_For
     (Command      : Improve.CLI.Command_Kind;
      Plan_Action  : Improve.CLI.Plan_Operation;
      Audit_Verify : Boolean) return Operation_Context;
   --  Derive the option-validation context from parsed command operands.
   --  @param Command Parsed enclosing command.
   --  @param Plan_Action Parsed plan subcommand, used only for the plan command.
   --  @param Audit_Verify Whether the audit command selects verification rather than export.
   --  @return Specialized option-validation context, or No_Operation for other commands.
   function Context_Command (Context : Operation_Context) return Improve.CLI.Command_Kind;
   --  Map a specialized context back to its enclosing command.
   --  @param Context Specialized subcommand context.
   --  @return Owning command; Help_Command when the context is No_Operation.
   function Context_Name (Context : Operation_Context) return String;
   --  Read the specialized subcommand's diagnostic label.
   --  @param Context Specialized subcommand context.
   --  @return Subcommand label for diagnostics; empty for No_Operation.
   function Parse_Progress_Mode (Text : String; Value : out Improve.CLI.Progress_Mode) return Boolean;
   --  Resolve the supported progress display policy spellings.
   --  @param Text Exact progress mode spelling.
   --  @param Value Resolved mode, or Progress_Auto when the spelling is unknown.
   --  @return Whether Text is auto, always or never.
   function Plan_Operation_Name (Value : Improve.CLI.Plan_Operation) return String;
   --  Read an explicit plan subcommand's parser spelling.
   --  @param Value Plan operation identity.
   --  @return Canonical subcommand word; empty for the default create operation.
   function Parse_Plan_Operation (Text : String; Value : out Improve.CLI.Plan_Operation) return Boolean;
   --  Resolve an explicit plan subcommand without selecting implicit creation.
   --  @param Text Exact explicit plan subcommand word.
   --  @param Value Resolved operation, or Create_Plan when the spelling is unknown.
   --  @return Whether Text names an explicit plan subcommand.
   function Value_Expectation (Option : Option_Kind) return String;
   --  Describe the finite values expected when an option value is rejected.
   --  @param Option Option identity.
   --  @return Diagnostic description of the value required by that option.

   function Plan_Operation_Words return String;
   --  Enumerate explicit plan subcommands for completion generation.
   --  @return Space-separated explicit plan subcommand words, excluding the default create operation.
end Improve.CLI_Metadata;
