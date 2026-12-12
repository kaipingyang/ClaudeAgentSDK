#' Create ClaudeAgentOptions
#'
#' Constructs an options object controlling every aspect of a Claude Code
#' session.  Mirrors the Python SDK's `ClaudeAgentOptions` dataclass
#' field-for-field.
#'
#' @param tools Character vector, named list (`type="preset"`), or NULL.
#'   Base set of tools available to Claude.  Passing `list(type="preset",
#'   preset="claude_code")` maps to `--tools default`.
#' @param allowed_tools Character vector. Additional tools to allow beyond
#'   the base set (`--allowedTools`).
#' @param system_prompt Character, named list (`type="preset"` /
#'   `type="file"`), or NULL.  System prompt text or configuration.
#' @param mcp_servers Named list of MCP server configs, or character path to
#'   an MCP config file.
#' @param permission_mode Character or NULL.  One of `"default"`,
#'   `"acceptEdits"`, `"bypassPermissions"`, `"plan"`, `"dontAsk"`, `"auto"`.
#' @param continue_conversation Logical. Continue the most recent session
#'   (`--continue`).
#' @param resume Character or NULL. Resume a specific session ID
#'   (`--resume`).
#' @param session_id Character or NULL. Explicit session ID to use
#'   (`--session-id`).
#' @param max_turns Integer or NULL. Maximum conversation turns
#'   (`--max-turns`).
#' @param max_budget_usd Numeric or NULL. Budget cap in USD
#'   (`--max-budget-usd`).
#' @param disallowed_tools Character vector. Tools to block
#'   (`--disallowedTools`).
#' @param model Character or NULL. Model ID (`--model`).
#' @param fallback_model Character or NULL. Fallback model ID
#'   (`--fallback-model`).
#' @param betas Character vector. SDK beta feature flags (`--betas`).
#' @param permission_prompt_tool_name Character or NULL. Tool name used for
#'   the permission prompt control protocol (`--permission-prompt-tool`).
#' @param cwd Character or NULL. Working directory for the Claude process.
#' @param cli_path Character or NULL. Explicit path to the `claude` binary.
#' @param settings Character or NULL. Path to a settings JSON file, or a
#'   raw JSON string (`--settings`).
#' @param add_dirs List of character paths. Additional directories to add
#'   (`--add-dir`).
#' @param env Named list of character strings. Extra environment variables
#'   for the subprocess.
#' @param extra_args Named list. Arbitrary extra CLI flags.  Each name
#'   becomes `--<name>`; the value is the flag value (`NULL` for boolean
#'   flags).
#' @param max_buffer_size Integer or NULL. Maximum bytes to buffer from CLI
#'   stdout before raising an error (default 1 MB).
#' @param stderr Function(line) or NULL. Callback receiving each stderr line.
#' @param can_use_tool Function or NULL. Permission callback with signature
#'   `function(tool_name, tool_input, context)` returning a
#'   `PermissionResultAllow` or `PermissionResultDeny`.
#' @param hooks Named list of HookMatcher lists keyed by hook event name.
#' @param user Character or NULL. OS user to run the subprocess as.
#' @param include_partial_messages Logical. Emit partial streaming messages
#'   (`--include-partial-messages`).
#' @param fork_session Logical. Fork resumed session to a new session ID
#'   (`--fork-session`).
#' @param agents Named list of agent definitions.
#' @param setting_sources Character vector or NULL. Setting sources to load
#'   (`--setting-sources`).
#' @param sandbox List or NULL. Sandbox settings dict.
#' @param plugins List of plugin configs (`type="local"`, `path=...`).
#' @param max_thinking_tokens Integer or NULL. **Deprecated**; use `thinking`.
#' @param thinking Named list or NULL. Thinking config
#'   (`list(type="adaptive")`, `list(type="enabled", budget_tokens=N)`,
#'   `list(type="disabled")`).
#' @param effort Character or NULL. Thinking depth: `"low"`, `"medium"`,
#'   `"high"`, `"max"`.
#' @param output_format Named list or NULL. Structured output format, e.g.
#'   `list(type="json_schema", schema=list(...))`.
#' @param enable_file_checkpointing Logical. Track file changes for rewind
#'   support.
#' @param task_budget Named list or NULL. API-side task budget, e.g.
#'   `list(total = 10000L)`.
#' @param strict_mcp_config Logical. When `TRUE`, only use MCP servers passed via
#'   `mcp_servers`, ignoring other MCP config the CLI would otherwise load
#'   (project `.mcp.json`, user/global settings, plugin-provided servers). Maps
#'   to the CLI's `--strict-mcp-config` flag.
#' @param skills Character vector or `"all"` or NULL. Skill allowlist to send via
#'   the initialize request; configures everything needed (including allowing the
#'   `Skill` tool).
#' @param include_hook_events Logical. When `TRUE`, the CLI emits hook lifecycle
#'   events (`hook_started`/`hook_response`) into the message stream as
#'   `HookEventMessage` objects. Maps to `--include-hook-events`.
#' @param verbatim_prompts Logical. When `TRUE`, user messages are delivered
#'   exactly as written: no `@path` expansion and no slash-command dispatch.
#'   Requires Claude Code >= 2.1.248; older CLIs ignore it (a warning is issued
#'   at connect), so do not rely on it for untrusted text with an older CLI.
#' @param forward_subagent_text Logical. When `TRUE`, the CLI forwards subagent
#'   text and thinking blocks as messages in the stream.
#' @param resume_session_at Character or NULL. With `resume`, fork the session at
#'   this earlier transcript entry (`--resume-session-at`).
#' @param resume_drops_turn Character or NULL. With `resume_session_at`, validate
#'   that only entries of this turn are dropped (`--resume-drops-turn`).
#' @param ask_when_auto_mode_cannot_check Logical. Where auto mode's safety
#'   check is not available (for example behind a gateway that drops it), the
#'   CLI refuses the calls that need it. When `TRUE`, it asks the permission
#'   callback (`can_use_tool`, or a `PermissionRequestMessage` when there is no
#'   callback) instead, with `auto_mode_unchecked = TRUE` in the context. Turn
#'   this on only if a person answers: a callback that allows everything would
#'   run those calls with no check. Calls stay refused when the check fails or
#'   times out, and under auto mode deny rules. Requires Claude Code >= 2.1.339;
#'   older versions ignore it and keep refusing the calls.
#'
#' @return Object of class `ClaudeAgentOptions`.
#' @examples
#' # Basic options — no CLI required
#' opts <- ClaudeAgentOptions(
#'   max_turns       = 3L,
#'   permission_mode = "bypassPermissions"
#' )
#' opts$max_turns  # 3
#'
#' # With synchronous permission callback
#' opts2 <- ClaudeAgentOptions(
#'   permission_mode = "default",
#'   can_use_tool    = function(name, input, ctx) PermissionResultAllow()
#' )
#'
#' # With thinking enabled
#' opts3 <- ClaudeAgentOptions(
#'   thinking = list(type = "adaptive")
#' )
#' @export
ClaudeAgentOptions <- function(
    tools                     = NULL,
    allowed_tools             = character(),
    system_prompt             = NULL,
    mcp_servers               = list(),
    permission_mode           = NULL,
    continue_conversation     = FALSE,
    resume                    = NULL,
    session_id                = NULL,
    max_turns                 = NULL,
    max_budget_usd            = NULL,
    disallowed_tools          = character(),
    model                     = NULL,
    fallback_model            = NULL,
    betas                     = character(),
    permission_prompt_tool_name = NULL,
    cwd                       = NULL,
    cli_path                  = NULL,
    settings                  = NULL,
    add_dirs                  = list(),
    env                       = list(),
    extra_args                = list(),
    max_buffer_size           = NULL,
    stderr                    = NULL,
    can_use_tool              = NULL,
    hooks                     = NULL,
    user                      = NULL,
    include_partial_messages  = FALSE,
    fork_session              = FALSE,
    agents                    = NULL,
    setting_sources           = NULL,
    sandbox                   = NULL,
    plugins                   = list(),
    max_thinking_tokens       = NULL,
    thinking                  = NULL,
    effort                    = NULL,
    output_format             = NULL,
    enable_file_checkpointing = FALSE,
    task_budget               = NULL,
    strict_mcp_config         = FALSE,
    skills                    = NULL,
    include_hook_events       = FALSE,
    verbatim_prompts          = FALSE,
    forward_subagent_text     = FALSE,
    resume_session_at         = NULL,
    resume_drops_turn         = NULL,
    ask_when_auto_mode_cannot_check = FALSE
) {
  structure(
    list(
      tools                     = tools,
      allowed_tools             = allowed_tools,
      system_prompt             = system_prompt,
      mcp_servers               = mcp_servers,
      permission_mode           = permission_mode,
      continue_conversation     = continue_conversation,
      resume                    = resume,
      session_id                = session_id,
      max_turns                 = max_turns,
      max_budget_usd            = max_budget_usd,
      disallowed_tools          = disallowed_tools,
      model                     = model,
      fallback_model            = fallback_model,
      betas                     = betas,
      permission_prompt_tool_name = permission_prompt_tool_name,
      cwd                       = cwd,
      cli_path                  = cli_path,
      settings                  = settings,
      add_dirs                  = add_dirs,
      env                       = env,
      extra_args                = extra_args,
      max_buffer_size           = max_buffer_size,
      stderr                    = stderr,
      can_use_tool              = can_use_tool,
      hooks                     = hooks,
      user                      = user,
      include_partial_messages  = include_partial_messages,
      fork_session              = fork_session,
      agents                    = agents,
      setting_sources           = setting_sources,
      sandbox                   = sandbox,
      plugins                   = plugins,
      max_thinking_tokens       = max_thinking_tokens,
      thinking                  = thinking,
      effort                    = effort,
      output_format             = output_format,
      enable_file_checkpointing = enable_file_checkpointing,
      task_budget               = task_budget,
      strict_mcp_config         = strict_mcp_config,
      skills                    = skills,
      include_hook_events       = include_hook_events,
      verbatim_prompts          = isTRUE(verbatim_prompts),
      forward_subagent_text     = isTRUE(forward_subagent_text),
      resume_session_at         = resume_session_at,
      resume_drops_turn         = resume_drops_turn,
      ask_when_auto_mode_cannot_check = isTRUE(ask_when_auto_mode_cannot_check)
    ),
    class = "ClaudeAgentOptions"
  )
}

#' @export
print.ClaudeAgentOptions <- function(x, ...) {
  cat("<ClaudeAgentOptions>\n")
  non_default <- Filter(function(v) !is.null(v) && !identical(v, character()) &&
                          !identical(v, list()) && !identical(v, FALSE),
                        unclass(x))
  for (nm in names(non_default)) {
    cat("  ", nm, ": ", deparse(non_default[[nm]], width.cutoff = 60L)[[1]], "\n",
        sep = "")
  }
  invisible(x)
}

