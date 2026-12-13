# Create ClaudeAgentOptions

Constructs an options object controlling every aspect of a Claude Code
session. Mirrors the Python SDK's `ClaudeAgentOptions` dataclass
field-for-field.

## Usage

``` r
ClaudeAgentOptions(
  tools = NULL,
  allowed_tools = character(),
  system_prompt = NULL,
  mcp_servers = list(),
  permission_mode = NULL,
  continue_conversation = FALSE,
  resume = NULL,
  session_id = NULL,
  max_turns = NULL,
  max_budget_usd = NULL,
  disallowed_tools = character(),
  model = NULL,
  fallback_model = NULL,
  betas = character(),
  permission_prompt_tool_name = NULL,
  cwd = NULL,
  cli_path = NULL,
  settings = NULL,
  add_dirs = list(),
  env = list(),
  extra_args = list(),
  max_buffer_size = NULL,
  stderr = NULL,
  can_use_tool = NULL,
  hooks = NULL,
  user = NULL,
  include_partial_messages = FALSE,
  fork_session = FALSE,
  agents = NULL,
  setting_sources = NULL,
  sandbox = NULL,
  plugins = list(),
  max_thinking_tokens = NULL,
  thinking = NULL,
  effort = NULL,
  output_format = NULL,
  enable_file_checkpointing = FALSE,
  task_budget = NULL,
  strict_mcp_config = FALSE,
  skills = NULL,
  include_hook_events = FALSE,
  verbatim_prompts = FALSE,
  forward_subagent_text = FALSE,
  resume_session_at = NULL,
  resume_drops_turn = NULL,
  ask_when_auto_mode_cannot_check = FALSE
)
```

## Arguments

- tools:

  Character vector, named list (`type="preset"`), or NULL. Base set of
  tools available to Claude. Passing
  `list(type="preset", preset="claude_code")` maps to `--tools default`.

- allowed_tools:

  Character vector. Additional tools to allow beyond the base set
  (`--allowedTools`).

- system_prompt:

  Character, named list (`type="preset"` / `type="file"`), or NULL.
  System prompt text or configuration.

- mcp_servers:

  Named list of MCP server configs, or character path to an MCP config
  file.

- permission_mode:

  Character or NULL. One of `"default"`, `"acceptEdits"`,
  `"bypassPermissions"`, `"plan"`, `"dontAsk"`, `"auto"`.

- continue_conversation:

  Logical. Continue the most recent session (`--continue`).

- resume:

  Character or NULL. Resume a specific session ID (`--resume`).

- session_id:

  Character or NULL. Explicit session ID to use (`--session-id`).

- max_turns:

  Integer or NULL. Maximum conversation turns (`--max-turns`).

- max_budget_usd:

  Numeric or NULL. Budget cap in USD (`--max-budget-usd`).

- disallowed_tools:

  Character vector. Tools to block (`--disallowedTools`).

- model:

  Character or NULL. Model ID (`--model`).

- fallback_model:

  Character or NULL. Fallback model ID (`--fallback-model`).

- betas:

  Character vector. SDK beta feature flags (`--betas`).

- permission_prompt_tool_name:

  Character or NULL. Tool name used for the permission prompt control
  protocol (`--permission-prompt-tool`).

- cwd:

  Character or NULL. Working directory for the Claude process.

- cli_path:

  Character or NULL. Explicit path to the `claude` binary.

- settings:

  Character or NULL. Path to a settings JSON file, or a raw JSON string
  (`--settings`).

- add_dirs:

  List of character paths. Additional directories to add (`--add-dir`).

- env:

  Named list of character strings. Extra environment variables for the
  subprocess.

- extra_args:

  Named list. Arbitrary extra CLI flags. Each name becomes `--<name>`;
  the value is the flag value (`NULL` for boolean flags).

- max_buffer_size:

  Integer or NULL. Maximum bytes to buffer from CLI stdout before
  raising an error (default 1 MB).

- stderr:

  Function(line) or NULL. Callback receiving each stderr line.

- can_use_tool:

  Function or NULL. Permission callback with signature
  `function(tool_name, tool_input, context)` returning a
  `PermissionResultAllow` or `PermissionResultDeny`.

- hooks:

  Named list of HookMatcher lists keyed by hook event name.

- user:

  Character or NULL. OS user to run the subprocess as.

- include_partial_messages:

  Logical. Emit partial streaming messages
  (`--include-partial-messages`).

- fork_session:

  Logical. Fork resumed session to a new session ID (`--fork-session`).

- agents:

  Named list of agent definitions.

- setting_sources:

  Character vector or NULL. Setting sources to load
  (`--setting-sources`).

- sandbox:

  List or NULL. Sandbox settings dict.

- plugins:

  List of plugin configs (`type="local"`, `path=...`).

- max_thinking_tokens:

  Integer or NULL. **Deprecated**; use `thinking`.

- thinking:

  Named list or NULL. Thinking config (`list(type="adaptive")`,
  `list(type="enabled", budget_tokens=N)`, `list(type="disabled")`).

- effort:

  Character or NULL. Thinking depth: `"low"`, `"medium"`, `"high"`,
  `"max"`.

- output_format:

  Named list or NULL. Structured output format, e.g.
  `list(type="json_schema", schema=list(...))`.

- enable_file_checkpointing:

  Logical. Track file changes for rewind support.

- task_budget:

  Named list or NULL. API-side task budget, e.g. `list(total = 10000L)`.

- strict_mcp_config:

  Logical. When `TRUE`, only use MCP servers passed via `mcp_servers`,
  ignoring other MCP config the CLI would otherwise load (project
  `.mcp.json`, user/global settings, plugin-provided servers). Maps to
  the CLI's `--strict-mcp-config` flag.

- skills:

  Character vector or `"all"` or NULL. Skill allowlist to send via the
  initialize request; configures everything needed (including allowing
  the `Skill` tool).

- include_hook_events:

  Logical. When `TRUE`, the CLI emits hook lifecycle events
  (`hook_started`/`hook_response`) into the message stream as
  `HookEventMessage` objects. Maps to `--include-hook-events`.

- verbatim_prompts:

  Logical. When `TRUE`, user messages are delivered exactly as written:
  no `@path` expansion and no slash-command dispatch. Requires Claude
  Code \>= 2.1.248; older CLIs ignore it (a warning is issued at
  connect), so do not rely on it for untrusted text with an older CLI.

- forward_subagent_text:

  Logical. When `TRUE`, the CLI forwards subagent text and thinking
  blocks as messages in the stream.

- resume_session_at:

  Character or NULL. With `resume`, fork the session at this earlier
  transcript entry (`--resume-session-at`).

- resume_drops_turn:

  Character or NULL. With `resume_session_at`, validate that only
  entries of this turn are dropped (`--resume-drops-turn`).

- ask_when_auto_mode_cannot_check:

  Logical. Where auto mode's safety check is not available (for example
  behind a gateway that drops it), the CLI refuses the calls that need
  it. When `TRUE`, it asks the permission callback (`can_use_tool`, or a
  `PermissionRequestMessage` when there is no callback) instead, with
  `auto_mode_unchecked = TRUE` in the context. Turn this on only if a
  person answers: a callback that allows everything would run those
  calls with no check. Calls stay refused when the check fails or times
  out, and under auto mode deny rules. Requires Claude Code \>= 2.1.339;
  older versions ignore it and keep refusing the calls.

## Value

Object of class `ClaudeAgentOptions`.

## Examples

``` r
# Basic options — no CLI required
opts <- ClaudeAgentOptions(
  max_turns       = 3L,
  permission_mode = "bypassPermissions"
)
opts$max_turns  # 3
#> [1] 3

# With synchronous permission callback
opts2 <- ClaudeAgentOptions(
  permission_mode = "default",
  can_use_tool    = function(name, input, ctx) PermissionResultAllow()
)

# With thinking enabled
opts3 <- ClaudeAgentOptions(
  thinking = list(type = "adaptive")
)
```
