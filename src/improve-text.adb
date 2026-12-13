with Ada.Strings.Fixed;
with Messages.Arguments;
with Messages.Result;
with Messages.Runtime;

package body Improve.Text is
   use Ada.Strings.Unbounded;
   use type Messages.Result.Render_Status;
   use type Messages.Runtime.Load_Status;

   LF : constant Character := Character'Val (10);
   Catalog : constant String :=
     "default_locale=en" & LF &
     "en.error.prefix = improve: {message}" & LF &
     "en.error.argument = invalid command or configuration: {detail}" & LF &
     "en.error.dependency = required dependency or evidence unavailable: {detail}" & LF &
     "en.error.data = storage, integrity, or processing failure: {detail}" & LF &
     "en.error.cancelled = operation interrupted: {detail}" & LF &
     "en.error.hint = run improve help for usage" & LF &
     "en.error.internal = internal error: {detail}" & LF &
     "en.error.output = cannot write output: {message}" & LF &
     "en.verbose.context = command {command}; quality database {database}; state {state}" & LF &
     "en.progress.cancelled = improve: operation interrupted" & LF &
     "en.progress.load.opening_model = opening model" & LF &
     "en.progress.load.reading_header = reading header" & LF &
     "en.progress.load.reading_metadata = reading metadata" & LF &
     "en.progress.load.reading_tensors = reading tensor descriptors" & LF &
     "en.progress.load.validating_model = validating model" & LF &
     "en.progress.load.loading_tokenizer = loading tokenizer" & LF &
     "en.progress.load.compiling_template = compiling template" & LF &
     "en.progress.load.selecting_architecture = selecting architecture" & LF &
     "en.progress.load.selecting_backend = selecting backend" & LF &
     "en.progress.load.planning_memory = planning memory" & LF &
     "en.progress.load.preparing_tensors = preparing tensors" & LF &
     "en.progress.load.repacking_weights = repacking weights" & LF &
     "en.progress.load.finalizing_model = finalizing model" & LF &
     "en.progress.load.hashing_model = hashing model" & LF &
     "en.progress.load.model_ready = model ready" & LF &
     "en.progress.generation.prompt_rendered = prompt rendered" & LF &
     "en.progress.generation.prompt_tokenized = prompt tokenized" & LF &
     "en.progress.generation.prefill_started = prefill started" & LF &
     "en.progress.generation.prefill_progress = prefill progress" & LF &
     "en.progress.generation.started = generation started" & LF &
     "en.progress.generation.token_produced = token produced" & LF &
     "en.progress.generation.completed = generation completed" & LF &
     "en.help.usage = Usage: improve <command> [options]" & LF &
     "en.help.commands = Commands:" & LF &
     "en.help.cmd.projects = List available projects" & LF &
     "en.help.cmd.findings = List findings eligible for remediation" & LF &
     "en.help.cmd.plan = Generate or inspect remediation plans" & LF &
     "en.help.cmd.audit = Export immutable plan audit evidence" & LF &
     "en.help.cmd.apply = Publish a plan to the harness" & LF &
     "en.help.cmd.tasks = List and inspect remediation tasks" & LF &
     "en.help.cmd.status = Show remediation progress" & LF &
     "en.help.cmd.refresh = Reconcile against current measurements" & LF &
     "en.help.cmd.verify = Verify remediation results" & LF &
     "en.help.cmd.recover = Recover interrupted operations" & LF &
     "en.help.cmd.doctor = Diagnose local configuration and state" & LF &
     "en.help.cmd.config = Show and validate configuration" & LF &
     "en.help.cmd.completion = Generate shell completion source" & LF &
     "en.help.cmd.manpage = Generate the manual page" & LF &
     "en.help.cmd.help = Display help" & LF &
     "en.help.cmd.version = Display version" & LF &
     "en.help.options = Global options:" & LF &
     "en.help.opt.config = Improve configuration file" & LF &
     "en.help.opt.database = Ada Quality database" & LF &
     "en.help.opt.state = Improve state database" & LF &
     "en.help.opt.project = Project identity or unique name" & LF &
     "en.help.opt.format = Output format: terminal, json, markdown, or dot" & LF &
     "en.help.opt.color = Color policy: auto, always, or never" & LF &
     "en.help.opt.progress = Runtime progress: auto, always, or never" & LF &
     "en.help.opt.run = Completed assessment identity" & LF &
     "en.help.opt.revision = Immutable plan revision" & LF &
     "en.help.opt.content_sha256 = Exact complete plan-content fingerprint" & LF &
     "en.help.opt.against_revision = Earlier revision for plan diff" & LF &
     "en.help.opt.task = Improve task identity" & LF &
     "en.help.opt.status = Task status filter" & LF &
     "en.help.opt.indicator = Finding indicator filter" & LF &
     "en.help.opt.severity = Finding severity filter" & LF &
     "en.help.opt.path = Finding path filter" & LF &
     "en.help.opt.pagination = Pagination limit and cursor" & LF &
     "en.help.opt.signing_key = Signing key file" & LF &
     "en.help.opt.verification_key = Trusted audit public key file" & LF &
     "en.help.opt.agent_model = Local refinement model identity" & LF &
     "en.help.opt.agent_model_path = Local GGUF model file" & LF &
     "en.help.opt.agent_model_sha256 = Expected lower-case model SHA-256" & LF &
     "en.help.opt.no_agent = Disable local refinement for this invocation" & LF &
     "en.help.opt.dry_run = Preview without persistent modification" & LF &
     "en.help.opt.bind_sources = Bind independent native execution identities" & LF &
     "en.help.opt.release = Validate the pin-free release candidate" & LF &
     "en.help.opt.all = Select every registered project" & LF &
     "en.help.opt.verbose = Include operational detail" & LF &
     "en.help.opt.quiet = Suppress nonessential terminal output" & LF &
     "en.help.opt.help = Display help" & LF &
     "en.help.exit = Exit codes: 0 success, 1 unresolved verification, 2 invalid input, 3 unavailable," &
       " 4 failure, 130 interrupted." & LF &
     "en.help.version = improve {version}" & LF &
     "en.config.valid = Configuration is valid." & LF &
     "en.config.title = Effective Improve configuration" & LF &
     "en.projects.title = Registered Ada Quality projects" & LF &
     "en.projects.none = No active projects are registered." & LF &
     "en.findings.title = Remediation findings for {project}, assessment {run}" & LF &
     "en.findings.none = No eligible findings or unavailable evidence." & LF &
     "en.plan.title = Remediation plan for {project}, assessment {run}" & LF &
     "en.plan.dry_run = Preview only; this plan has not been stored." & LF &
     "en.plan.stored = Plan revision stored." & LF &
     "en.plan.existing = An identical immutable plan revision already exists." & LF &
     "en.plan.identity = Deterministic draft identity: {id}" & LF &
     "en.plan.persisted.identity = Plan identity: {id}" & LF &
     "en.plan.revision = Revision: {revision}" & LF &
     "en.plan.approved = Plan {id} revision {revision} approved for publication." & LF &
     "en.plan.none = No remediation tasks are required." & LF &
     "en.plan.list.title = Stored remediation plans" & LF &
     "en.plan.list.none = No stored remediation plans." & LF &
     "en.plan.list.item = {id}  r{revision}  {tasks} tasks  run {run}" & LF &
     "en.apply.title = Harness publication for {plan}" & LF &
     "en.apply.preview = Preview only; harness and Improve state were not modified." & LF &
     "en.apply.complete = Native harness transaction committed and publication mappings recorded." & LF &
     "en.verify.title = Quality verification for {plan}" & LF &
     "en.refresh.title = Reconciliation for {plan}" & LF &
     "en.tasks.title = Remediation tasks" & LF &
     "en.tasks.none = No remediation tasks match the selection." & LF &
     "en.status.title = Improve — {project}" & LF &
     "en.status.baseline = Baseline assessment: {run}" & LF &
     "en.status.latest = Latest assessment: {run}" & LF &
     "en.status.plans = Remediation plans: {count}" & LF &
     "en.status.tasks = Generated tasks: {count}" & LF &
     "en.status.plan_quality = Plan quality: {outcome}" & LF &
     "en.status.project_quality = Project quality: {outcome}" & LF &
     "en.status.last_plan_verification = Last plan verification assessment: {run}" & LF &
     "en.status.previous_plan_result = Previous plan result: {outcome}" & LF &
     "en.status.last_project_verification = Last project verification assessment: {run}" & LF &
     "en.status.previous_project_result = Previous project result: {outcome}" & LF &
     "en.status.count =   {status} {count}" & LF &
     "en.status.findings = Quality findings:" & LF &
     "en.verify.outcome = Outcome: {outcome}" & LF &
     "en.recover.title = Publication recovery" & LF &
     "en.recover.complete = Recovered {operations} operations and {tasks} tasks." & LF &
     "en.label.id = ID" & LF &
     "en.label.project = Project" & LF &
     "en.label.enabled = Enabled" & LF &
     "en.label.path = Path" & LF &
     "en.label.indicator = Indicator" & LF &
     "en.label.severity = Severity" & LF &
     "en.label.location = Location" & LF &
     "en.label.message = Message" & LF &
     "en.label.harness = Harness" & LF &
     "en.label.status = Status" & LF &
     "en.label.title = Title" & LF &
     "en.phase.pending = command {command} is not available before its implementation phase" & LF;

   Runtime : Messages.Runtime.Instance;
   Loaded  : Boolean := False;
   Valid   : Boolean := False;

   procedure Ensure_Loaded is
      Result : Messages.Runtime.Load_Result;
   begin
      if not Loaded then
         Messages.Runtime.Load_Text (Runtime, "improve", Catalog, Result);
         Valid := Result.Status = Messages.Runtime.Loaded;
         Loaded := True;
      end if;
   end Ensure_Loaded;

   protected Catalog_Access is
      procedure Render
        (Key     : String;
         Values  : Messages.Arguments.Arguments;
         Output  : out Unbounded_String;
         Success : out Boolean);
      procedure Validate (Success : out Boolean);
   end Catalog_Access;

   protected body Catalog_Access is
      procedure Render
        (Key     : String;
         Values  : Messages.Arguments.Arguments;
         Output  : out Unbounded_String;
         Success : out Boolean) is
      begin
         Ensure_Loaded;
         if not Valid then
            Output := Null_Unbounded_String;
            Success := False;
            return;
         end if;
         declare
            Rendered : constant Messages.Result.Render_Result :=
              Messages.Runtime.Render (Runtime, "en", Key, Values);
         begin
            Success := Rendered.Status = Messages.Result.Success;
            Output :=
              (if Success then To_Unbounded_String (Messages.Result.Output_Text (Rendered.Text))
               else Null_Unbounded_String);
         end;
      end Render;

      procedure Validate (Success : out Boolean) is
      begin
         Ensure_Loaded;
         Success := Valid;
      end Validate;
   end Catalog_Access;

   function Arg (Name, Value : String) return Argument is
     ((To_Unbounded_String (Name), To_Unbounded_String (Value)));

   function Message (Key : String; Args : Argument_List := No_Arguments) return String is
      Values : Messages.Arguments.Arguments;
      Output  : Unbounded_String;
      Success : Boolean;
   begin
      if Ada.Strings.Fixed.Index (Catalog, LF & "en." & Key & " = ") = 0 then
         raise Data_Error with "missing message " & Key;
      end if;
      for Item of Args loop
         Messages.Arguments.Set (Values, To_String (Item.Name), To_String (Item.Value));
      end loop;
      Catalog_Access.Render (Key, Values, Output, Success);
      if not Success then raise Data_Error with "cannot render message " & Key; end if;
      return To_String (Output);
   end Message;

   function Catalog_Is_Valid return Boolean is
      Result : Boolean;
   begin
      Catalog_Access.Validate (Result);
      return Result;
   end Catalog_Is_Valid;
end Improve.Text;
