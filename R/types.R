#' @title Message Type Constructors
#' @description Lightweight S3 constructors mirroring every dataclass defined
#'   in the Python SDK's `types.py`.  All objects are named lists with a
#'   `class` attribute.  Fields match Python field names exactly (snake_case).
#' @name types
#' @keywords internal
NULL

# ---------------------------------------------------------------------------
# Helper
# ---------------------------------------------------------------------------

.new_obj <- function(fields, class) {
  structure(fields, class = c(class, "list"))
}

# ---------------------------------------------------------------------------
# Content block types
# ---------------------------------------------------------------------------

#' Create a TextBlock
#' @param text Character. The text content.
#' @return Object of class `TextBlock`.
#' @examples
#' blk <- TextBlock("Hello, world!")
#' blk$text
#' @export
TextBlock <- function(text) {
  .new_obj(list(text = text), "TextBlock")
}

#' Create a ThinkingBlock
#' @param thinking Character. The thinking content.
#' @param signature Character. Signature for extended thinking.
#' @return Object of class `ThinkingBlock`.
#' @examples
#' blk <- ThinkingBlock("Let me reason step by step...", signature = "sig123")
#' blk$thinking
#' @export
ThinkingBlock <- function(thinking, signature) {
  .new_obj(list(thinking = thinking, signature = signature), "ThinkingBlock")
}

#' Create a ToolUseBlock
#' @param id Character. Tool use ID.
#' @param name Character. Tool name.
#' @param input List. Tool input parameters.
#' @return Object of class `ToolUseBlock`.
#' @examples
#' blk <- ToolUseBlock("tool1", "Bash", list(command = "ls -la"))
#' blk$name
#' @export
ToolUseBlock <- function(id, name, input) {
  .new_obj(list(id = id, name = name, input = input), "ToolUseBlock")
}

#' Create a ToolResultBlock
#' @param tool_use_id Character. ID of the corresponding tool use.
#' @param content Character, list, or NULL. Tool result content.
#' @param is_error Logical or NULL. Whether this is an error result.
#' @return Object of class `ToolResultBlock`.
#' @examples
#' blk <- ToolResultBlock("tool1", content = "file contents", is_error = FALSE)
#' blk$tool_use_id
#' @export
ToolResultBlock <- function(tool_use_id, content = NULL, is_error = NULL) {
  .new_obj(
    list(tool_use_id = tool_use_id, content = content, is_error = is_error),
    "ToolResultBlock"
  )
}

#' Valid server-side tool names (`ServerToolName`)
#'
#' The set of tools the API executes server-side on the model's behalf. Branch
#' on `ServerToolUseBlock$name` to know which server tool was invoked.
#' @export
SERVER_TOOL_NAMES <- c(
  "advisor",
  "web_search",
  "web_fetch",
  "code_execution",
  "bash_code_execution",
  "text_editor_code_execution",
  "tool_search_tool_regex",
  "tool_search_tool_bm25"
)

#' Create a ServerToolUseBlock
#'
#' Server-side tool use block (e.g. advisor, web_search, web_fetch). These are
#' tools the API executes server-side on the model's behalf, so they appear in
#' the message stream alongside regular `tool_use` blocks but the caller never
#' needs to return a result. `name` is a discriminator — branch on it to know
#' which server tool was invoked.
#' @param id Character. Tool use ID.
#' @param name Character. Server tool name (one of `SERVER_TOOL_NAMES`).
#' @param input List. Tool input parameters.
#' @return Object of class `ServerToolUseBlock`.
#' @examples
#' blk <- ServerToolUseBlock("srv1", "web_search", list(query = "R language"))
#' blk$name
#' @export
ServerToolUseBlock <- function(id, name, input) {
  .new_obj(list(id = id, name = name, input = input), "ServerToolUseBlock")
}

#' Create a ServerToolResultBlock
#'
#' Result block returned for a server-side tool call. Mirrors `ToolResultBlock`'s
#' shape. `content` is the raw list from the API, opaque to this layer — callers
#' that care about a specific server tool's result schema can inspect
#' `content$type`.
#' @param tool_use_id Character. ID of the corresponding server tool use.
#' @param content List. Raw result content from the API.
#' @return Object of class `ServerToolResultBlock`.
#' @examples
#' blk <- ServerToolResultBlock("srv1", list(type = "web_search_result"))
#' blk$tool_use_id
#' @export
ServerToolResultBlock <- function(tool_use_id, content) {
  .new_obj(
    list(tool_use_id = tool_use_id, content = content),
    "ServerToolResultBlock"
  )
}

# ---------------------------------------------------------------------------
# Message types
# ---------------------------------------------------------------------------

#' Create a UserMessage
#' @param content Character or list of content blocks.
#' @param uuid Character or NULL. Unique message ID.
#' @param parent_tool_use_id Character or NULL.
#' @param tool_use_result List or NULL.
#' @param is_replay Logical or NULL. Whether the CLI marked this as a replayed message.
#' @param origin List or NULL. Why the turn started (`kind` = `"human"`,
#'   `"task-notification"`, ...); unknown kinds mean "not human".
#' @return Object of class `UserMessage`.
#' @examples
#' msg <- UserMessage("Hello, Claude!")
#' msg$content
#' @export
UserMessage <- function(content,
                        uuid               = NULL,
                        parent_tool_use_id = NULL,
                        tool_use_result    = NULL,
                        is_replay          = NULL,
                        origin             = NULL) {
  .new_obj(
    list(
      content            = content,
      uuid               = uuid,
      parent_tool_use_id = parent_tool_use_id,
      tool_use_result    = tool_use_result,
      is_replay          = is_replay,
      origin             = origin
    ),
    "UserMessage"
  )
}

#' Create an AssistantMessage
#' @param content List of content blocks.
#' @param model Character. Model ID.
#' @param parent_tool_use_id Character or NULL.
#' @param error Character or NULL. Error type if present.
#' @param usage List or NULL. Token usage dict.
#' @param message_id Character or NULL.
#' @param stop_reason Character or NULL.
#' @param session_id Character or NULL.
#' @param uuid Character or NULL.
#' @return Object of class `AssistantMessage`.
#' @examples
#' msg <- AssistantMessage(
#'   content = list(TextBlock("The answer is 42.")),
#'   model   = "claude-sonnet-4-6"
#' )
#' inherits(msg, "AssistantMessage")
#' @export
AssistantMessage <- function(content,
                             model,
                             parent_tool_use_id = NULL,
                             error              = NULL,
                             usage              = NULL,
                             message_id         = NULL,
                             stop_reason        = NULL,
                             session_id         = NULL,
                             uuid               = NULL) {
  .new_obj(
    list(
      content            = content,
      model              = model,
      parent_tool_use_id = parent_tool_use_id,
      error              = error,
      usage              = usage,
      message_id         = message_id,
      stop_reason        = stop_reason,
      session_id         = session_id,
      uuid               = uuid
    ),
    "AssistantMessage"
  )
}

#' Create a SystemMessage
#' @param subtype Character. Subtype string.
#' @param data List. Raw data dict.
#' @return Object of class `SystemMessage`.
#' @examples
#' msg <- SystemMessage("init", list(session_id = "abc"))
#' msg$subtype
#' @export
SystemMessage <- function(subtype, data) {
  .new_obj(list(subtype = subtype, data = data), "SystemMessage")
}

#' Create a TaskStartedMessage
#' @param subtype Character.
#' @param data List. Raw data.
#' @param task_id Character.
#' @param description Character.
#' @param uuid Character.
#' @param session_id Character.
#' @param tool_use_id Character or NULL.
#' @param task_type Character or NULL.
#' @return Object of class `c("TaskStartedMessage","SystemMessage")`.
#' @examples
#' msg <- TaskStartedMessage(
#'   subtype = "task_started", data = list(),
#'   task_id = "t1", description = "Run tests",
#'   uuid = "u1", session_id = "s1"
#' )
#' msg$task_id
#' @export
TaskStartedMessage <- function(subtype, data, task_id, description,
                               uuid, session_id,
                               tool_use_id = NULL, task_type = NULL) {
  .new_obj(
    list(
      subtype     = subtype,
      data        = data,
      task_id     = task_id,
      description = description,
      uuid        = uuid,
      session_id  = session_id,
      tool_use_id = tool_use_id,
      task_type   = task_type
    ),
    c("TaskStartedMessage", "SystemMessage")
  )
}

#' Create a TaskProgressMessage
#' @param subtype Character.
#' @param data List.
#' @param task_id Character.
#' @param description Character.
#' @param usage List. Usage stats.
#' @param uuid Character.
#' @param session_id Character.
#' @param tool_use_id Character or NULL.
#' @param last_tool_name Character or NULL.
#' @return Object of class `c("TaskProgressMessage","SystemMessage")`.
#' @examples
#' msg <- TaskProgressMessage(
#'   subtype = "task_progress", data = list(),
#'   task_id = "t1", description = "50% done",
#'   usage = list(tokens = 100L),
#'   uuid = "u1", session_id = "s1"
#' )
#' msg$description
#' @export
TaskProgressMessage <- function(subtype, data, task_id, description,
                                usage, uuid, session_id,
                                tool_use_id    = NULL,
                                last_tool_name = NULL) {
  .new_obj(
    list(
      subtype        = subtype,
      data           = data,
      task_id        = task_id,
      description    = description,
      usage          = usage,
      uuid           = uuid,
      session_id     = session_id,
      tool_use_id    = tool_use_id,
      last_tool_name = last_tool_name
    ),
    c("TaskProgressMessage", "SystemMessage")
  )
}

#' Create a TaskNotificationMessage
#' @param subtype Character.
#' @param data List.
#' @param task_id Character.
#' @param status Character. `"completed"`, `"failed"`, or `"stopped"`.
#' @param output_file Character.
#' @param summary Character.
#' @param uuid Character.
#' @param session_id Character.
#' @param tool_use_id Character or NULL.
#' @param usage List or NULL.
#' @return Object of class `c("TaskNotificationMessage","SystemMessage")`.
#' @examples
#' msg <- TaskNotificationMessage(
#'   subtype = "task_notification", data = list(),
#'   task_id = "t1", status = "completed",
#'   output_file = "/tmp/out.txt", summary = "Done.",
#'   uuid = "u1", session_id = "s1"
#' )
#' msg$status
#' @export
TaskNotificationMessage <- function(subtype, data, task_id, status,
                                    output_file, summary, uuid, session_id,
                                    tool_use_id = NULL, usage = NULL) {
  .new_obj(
    list(
      subtype     = subtype,
      data        = data,
      task_id     = task_id,
      status      = status,
      output_file = output_file,
      summary     = summary,
      uuid        = uuid,
      session_id  = session_id,
      tool_use_id = tool_use_id,
      usage       = usage
    ),
    c("TaskNotificationMessage", "SystemMessage")
  )
}

#' Possible status values reported inside a `task_updated` patch
#'
#' A task moves through these states; `completed` and `failed`/`killed` are
#' terminal. Note `task_updated` reports the raw `killed` status.
#' @export
TASK_UPDATED_STATUSES <- c(
  "pending", "running", "paused", "completed", "failed", "killed"
)

#' Terminal task statuses (a task in one of these will not transition further)
#' @export
TERMINAL_TASK_STATUSES <- c("completed", "failed", "killed")

#' Create a TaskUpdatedMessage
#'
#' System message emitted as `system`/`task_updated` while a task moves through
#' its lifecycle. Terminal completion sometimes arrives *only* as a
#' `task_updated` patch (with no accompanying `TaskNotificationMessage`), so this
#' is surfaced as a typed lifecycle message. Parsed defensively: the patch may
#' omit `uuid`/`session_id`/`status`.
#' @param subtype Character. Always `"task_updated"`.
#' @param data List. The raw message payload.
#' @param task_id Character. Task ID (may be empty string if absent).
#' @param patch List. The full patch dict from the CLI.
#' @param status Character or NULL. Task status, taken from `patch$status`.
#' @param session_id Character or NULL.
#' @param uuid Character or NULL.
#' @return Object of class `TaskUpdatedMessage` (subclass of `SystemMessage`).
#' @examples
#' msg <- TaskUpdatedMessage(
#'   subtype = "task_updated", data = list(),
#'   task_id = "t1", patch = list(status = "completed"),
#'   status = "completed", session_id = "s1", uuid = "u1"
#' )
#' msg$status
#' @export
TaskUpdatedMessage <- function(subtype, data, task_id, patch,
                               status = NULL, session_id = NULL, uuid = NULL) {
  .new_obj(
    list(
      subtype    = subtype,
      data       = data,
      task_id    = task_id,
      patch      = patch,
      status     = status,
      session_id = session_id,
      uuid       = uuid
    ),
    c("TaskUpdatedMessage", "SystemMessage")
  )
}

#' Create a HookEventMessage
#'
#' Hook event emitted by the CLI when `include_hook_events` is enabled. The CLI
#' emits hook lifecycle events (PreToolUse, PostToolUse, Stop, etc.) into the
#' message stream as `{"type":"system","subtype":"hook_started"|"hook_response",
#' "hook_event":"PreToolUse", ...}`.
#' @param subtype Character. `"hook_started"` or `"hook_response"`.
#' @param hook_event_name Character. The hook event name (e.g. `"PreToolUse"`).
#' @param data List. The raw message payload.
#' @param session_id Character or NULL.
#' @param uuid Character or NULL.
#' @return Object of class `HookEventMessage` (subclass of `SystemMessage`).
#' @examples
#' msg <- HookEventMessage(
#'   subtype = "hook_started", hook_event_name = "PreToolUse",
#'   data = list(), session_id = "s1", uuid = "u1"
#' )
#' msg$hook_event_name
#' @export
HookEventMessage <- function(subtype, hook_event_name, data,
                             session_id = NULL, uuid = NULL) {
  .new_obj(
    list(
      subtype         = subtype,
      hook_event_name = hook_event_name,
      data            = data,
      session_id      = session_id,
      uuid            = uuid
    ),
    c("HookEventMessage", "SystemMessage")
  )
}

#' Create a DeferredToolUse
#'
#' Tool use that was deferred by a PreToolUse hook returning `"defer"`. When a
#' PreToolUse hook returns `permissionDecision: "defer"`, the run stops and the
#' result message carries the deferred tool call here so the caller can inspect
#' it and decide whether to resume.
#' @param id Character. Tool use ID.
#' @param name Character. Tool name.
#' @param input List. Tool input parameters.
#' @return Object of class `DeferredToolUse`.
#' @examples
#' d <- DeferredToolUse("tool1", "Bash", list(command = "ls"))
#' d$name
#' @export
DeferredToolUse <- function(id, name, input) {
  .new_obj(list(id = id, name = name, input = input), "DeferredToolUse")
}

#' Create a ResultMessage
#' @param subtype Character.
#' @param duration_ms Integer.
#' @param duration_api_ms Integer.
#' @param is_error Logical.
#' @param num_turns Integer.
#' @param session_id Character.
#' @param stop_reason Character or NULL.
#' @param total_cost_usd Numeric or NULL.
#' @param usage List or NULL.
#' @param result Character or NULL.
#' @param structured_output Any or NULL.
#' @param model_usage List or NULL.
#' @param permission_denials List or NULL.
#' @param deferred_tool_use `DeferredToolUse` or NULL. Present when a PreToolUse
#'   hook deferred a tool call.
#' @param errors List or NULL.
#' @param terminal_reason Character or NULL. Why the query loop ended
#'   (`"completed"`, `"max_turns"`, `"aborted_streaming"`, `"aborted_tools"`, ...).
#' @param origin List or NULL. Why the turn started (see [UserMessage()]).
#' @param api_error_status Integer or NULL. HTTP status code (e.g. 429, 500, 529)
#'   of the failing API call when `is_error` is `TRUE` and `subtype` is
#'   `"success"`; `NULL` otherwise.
#' @param uuid Character or NULL.
#' @return Object of class `ResultMessage`.
#' @examples
#' msg <- ResultMessage(
#'   subtype         = "result",
#'   duration_ms     = 1200L,
#'   duration_api_ms = 900L,
#'   is_error        = FALSE,
#'   num_turns       = 1L,
#'   session_id      = "s1"
#' )
#' msg$is_error
#' @export
ResultMessage <- function(subtype, duration_ms, duration_api_ms,
                          is_error, num_turns, session_id,
                          stop_reason         = NULL,
                          total_cost_usd      = NULL,
                          usage               = NULL,
                          result              = NULL,
                          structured_output   = NULL,
                          model_usage         = NULL,
                          permission_denials  = NULL,
                          deferred_tool_use   = NULL,
                          errors              = NULL,
                          api_error_status    = NULL,
                          uuid                = NULL,
                          terminal_reason     = NULL,
                          origin              = NULL) {
  .new_obj(
    list(
      subtype            = subtype,
      duration_ms        = duration_ms,
      duration_api_ms    = duration_api_ms,
      is_error           = is_error,
      num_turns          = num_turns,
      session_id         = session_id,
      stop_reason        = stop_reason,
      total_cost_usd     = total_cost_usd,
      usage              = usage,
      result             = result,
      structured_output  = structured_output,
      model_usage        = model_usage,
      permission_denials = permission_denials,
      deferred_tool_use  = deferred_tool_use,
      errors             = errors,
      api_error_status   = api_error_status,
      terminal_reason    = terminal_reason,
      origin             = origin,
      uuid               = uuid
    ),
    "ResultMessage"
  )
}

#' Create a StreamEvent
#' @param uuid Character.
#' @param session_id Character.
#' @param event List. Raw Anthropic API stream event.
#' @param parent_tool_use_id Character or NULL.
#' @return Object of class `StreamEvent`.
#' @examples
#' evt <- StreamEvent("u1", "s1", list(type = "ping"))
#' evt$event$type
#' @export
StreamEvent <- function(uuid, session_id, event, parent_tool_use_id = NULL) {
  .new_obj(
    list(
      uuid               = uuid,
      session_id         = session_id,
      event              = event,
      parent_tool_use_id = parent_tool_use_id
    ),
    "StreamEvent"
  )
}

#' Valid rate-limit status values (`RateLimitStatus`)
#'
#' `"allowed_warning"` means approaching the limit; `"rejected"` means hit.
#' @export
RATE_LIMIT_STATUSES <- c("allowed", "allowed_warning", "rejected")

#' Valid rate-limit type values (`RateLimitType`)
#'
#' Which rate-limit window applies.
#' @export
RATE_LIMIT_TYPES <- c(
  "five_hour", "seven_day", "seven_day_opus", "seven_day_sonnet", "overage"
)

#' Create a RateLimitInfo
#' @param status Character. `"allowed"`, `"allowed_warning"`, or `"rejected"`.
#' @param resets_at Integer or NULL. Unix timestamp (ms) when limit resets.
#' @param rate_limit_type Character or NULL.
#' @param utilization Numeric or NULL. Fraction consumed (0-1).
#' @param overage_status Character or NULL.
#' @param overage_resets_at Integer or NULL.
#' @param overage_disabled_reason Character or NULL.
#' @param raw List. Full raw dict from CLI.
#' @return Object of class `RateLimitInfo`.
#' @examples
#' info <- RateLimitInfo("allowed", utilization = 0.4)
#' info$status
#' @export
RateLimitInfo <- function(status,
                          resets_at               = NULL,
                          rate_limit_type         = NULL,
                          utilization             = NULL,
                          overage_status          = NULL,
                          overage_resets_at       = NULL,
                          overage_disabled_reason = NULL,
                          raw                     = list()) {
  .new_obj(
    list(
      status                  = status,
      resets_at               = resets_at,
      rate_limit_type         = rate_limit_type,
      utilization             = utilization,
      overage_status          = overage_status,
      overage_resets_at       = overage_resets_at,
      overage_disabled_reason = overage_disabled_reason,
      raw                     = raw
    ),
    "RateLimitInfo"
  )
}

#' Create a RateLimitEvent
#' @param rate_limit_info A `RateLimitInfo` object.
#' @param uuid Character.
#' @param session_id Character.
#' @return Object of class `RateLimitEvent`.
#' @examples
#' info <- RateLimitInfo("allowed_warning", utilization = 0.85)
#' evt  <- RateLimitEvent(info, uuid = "u1", session_id = "s1")
#' evt$rate_limit_info$status
#' @export
RateLimitEvent <- function(rate_limit_info, uuid, session_id) {
  .new_obj(
    list(
      rate_limit_info = rate_limit_info,
      uuid            = uuid,
      session_id      = session_id
    ),
    "RateLimitEvent"
  )
}

# ---------------------------------------------------------------------------
# Permission result types
# ---------------------------------------------------------------------------

#' Allow permission result
#' @param updated_input List or NULL. Modified tool input.
#' @param updated_permissions List or NULL. Permission updates.
#' @return Object of class `PermissionResultAllow`.
#' @examples
#' # Allow with default input
#' result <- PermissionResultAllow()
#' result$behavior  # "allow"
#'
#' # Use in a can_use_tool callback
#' opts <- ClaudeAgentOptions(
#'   can_use_tool = function(name, input, ctx) PermissionResultAllow()
#' )
#' @export
PermissionResultAllow <- function(updated_input = NULL,
                                  updated_permissions = NULL) {
  .new_obj(
    list(
      behavior            = "allow",
      updated_input       = updated_input,
      updated_permissions = updated_permissions
    ),
    "PermissionResultAllow"
  )
}

#' Deny permission result
#' @param message Character. Reason for denial.
#' @param interrupt Logical. Whether to interrupt the current operation.
#' @return Object of class `PermissionResultDeny`.
#' @examples
#' result <- PermissionResultDeny("Not allowed in this context.")
#' result$behavior  # "deny"
#' result$message
#' @export
PermissionResultDeny <- function(message = "", interrupt = FALSE) {
  .new_obj(
    list(behavior = "deny", message = message, interrupt = interrupt),
    "PermissionResultDeny"
  )
}

#' Create a PermissionRequestMessage
#'
#' Yielded by the message stream when a `can_use_tool` control request
#' arrives and no handler (`can_use_tool` / `on_tool_request`) is configured.
#' The caller must eventually call [ClaudeSDKClient]`$approve_tool()` or
#' `$deny_tool()` with the `request_id` to unblock the CLI.
#'
#' @param request_id Character. Unique ID for this control request.
#' @param tool_name Character. Name of the tool Claude wants to use.
#' @param tool_input List. Input arguments for the tool.
#' @param tool_use_id Character or NULL.
#' @param agent_id Character or NULL.
#' @param suggestions List or NULL. Permission suggestions from the CLI.
#' @param blocked_path Character or NULL. File path that triggered the request.
#' @param decision_reason Character or NULL. Why the request was triggered.
#' @param title Character or NULL. Full permission prompt sentence.
#' @param display_name Character or NULL. Short noun phrase for the action.
#' @param description Character or NULL. Subtitle for the permission UI.
#' @param auto_mode_unchecked Logical. `TRUE` when auto mode's safety check
#'   did not run for this call (see [ToolPermissionContext()]).
#' @return Object of class `PermissionRequestMessage`.
#' @examples
#' msg <- PermissionRequestMessage(
#'   request_id = "req1",
#'   tool_name  = "Bash",
#'   tool_input = list(command = "ls /tmp")
#' )
#' msg$tool_name
#' @export
PermissionRequestMessage <- function(request_id,
                                     tool_name,
                                     tool_input,
                                     tool_use_id     = NULL,
                                     agent_id        = NULL,
                                     suggestions     = NULL,
                                     blocked_path    = NULL,
                                     decision_reason = NULL,
                                     title           = NULL,
                                     display_name    = NULL,
                                     description     = NULL,
                                     auto_mode_unchecked = FALSE) {
  .new_obj(
    list(
      request_id      = request_id,
      tool_name       = tool_name,
      tool_input      = tool_input,
      tool_use_id     = tool_use_id,
      agent_id        = agent_id,
      suggestions     = suggestions,
      blocked_path    = blocked_path,
      decision_reason = decision_reason,
      title           = title,
      display_name    = display_name,
      description     = description,
      auto_mode_unchecked = isTRUE(auto_mode_unchecked)
    ),
    "PermissionRequestMessage"
  )
}

# ---------------------------------------------------------------------------
# Session types  (mirrors SDKSessionInfo + SessionMessage)
# ---------------------------------------------------------------------------

#' @keywords internal
sdk_session_info <- function(session_id, summary, last_modified,
                              file_size = NULL, custom_title = NULL,
                              first_prompt = NULL, git_branch = NULL,
                              cwd = NULL, tag = NULL, created_at = NULL) {
  .new_obj(
    list(
      session_id    = session_id,
      summary       = summary,
      last_modified = last_modified,
      file_size     = file_size,
      custom_title  = custom_title,
      first_prompt  = first_prompt,
      git_branch    = git_branch,
      cwd           = cwd,
      tag           = tag,
      created_at    = created_at
    ),
    "SDKSessionInfo"
  )
}

#' @keywords internal
session_message_obj <- function(type, uuid, session_id, message,
                                parent_tool_use_id = NULL,
                                is_compact_summary = NULL,
                                is_visible_in_transcript_only = NULL) {
  .new_obj(
    list(
      type                          = type,
      uuid                          = uuid,
      session_id                    = session_id,
      message                       = message,
      parent_tool_use_id            = parent_tool_use_id,
      is_compact_summary            = is_compact_summary,
      is_visible_in_transcript_only = is_visible_in_transcript_only
    ),
    "SessionMessage"
  )
}

# ---------------------------------------------------------------------------
# Agent and Hook configuration types  (mirrors Python AgentDefinition / HookMatcher)
# ---------------------------------------------------------------------------

#' Create an AgentDefinition
#'
#' Defines a custom sub-agent that Claude Code can delegate tasks to.
#' Mirrors Python's `AgentDefinition` dataclass in `types.py`.
#'
#' @param description Character. Short description of what this agent does.
#' @param prompt Character or NULL. System prompt for the agent.
#' @param tools Character vector or NULL. Tools the agent can use.
#' @param disallowed_tools Character vector or NULL. Tools the agent cannot use.
#' @param model Character or NULL. Model ID for the agent.
#' @param skills Character vector or NULL. Additional skills for the agent.
#' @param memory Character or NULL. Memory scope: `"user"`, `"project"`, or
#'   `"local"`.
#' @param mcp_servers List or NULL. MCP server configurations.
#' @param initial_prompt Character or NULL. Initial prompt for the agent.
#' @param max_turns Integer or NULL. Maximum turns for the agent.
#' @param background Logical or NULL. Whether agent runs in background.
#' @param effort Character or integer or NULL. Effort level: `"low"`,
#'   `"medium"`, `"high"`, `"max"`, or an integer.
#' @param permission_mode Character or NULL. Permission mode for the agent.
#' @return Object of class `AgentDefinition`.
#' @examples
#' agent <- AgentDefinition(
#'   description = "A code review assistant",
#'   prompt      = "Review code for correctness and style.",
#'   tools       = c("Read", "Bash"),
#'   max_turns   = 10L
#' )
#' agent$description
#' @export
AgentDefinition <- function(description,
                             prompt           = NULL,
                             tools            = NULL,
                             disallowed_tools = NULL,
                             model            = NULL,
                             skills           = NULL,
                             memory           = NULL,
                             mcp_servers      = NULL,
                             initial_prompt   = NULL,
                             max_turns        = NULL,
                             background       = NULL,
                             effort           = NULL,
                             permission_mode  = NULL) {
  .new_obj(
    list(
      description      = description,
      prompt           = prompt,
      tools            = tools,
      disallowed_tools = disallowed_tools,
      model            = model,
      skills           = skills,
      memory           = memory,
      mcp_servers      = mcp_servers,
      initial_prompt   = initial_prompt,
      max_turns        = max_turns,
      background       = background,
      effort           = effort,
      permission_mode  = permission_mode
    ),
    "AgentDefinition"
  )
}

#' Create a HookMatcher
#'
#' Pairs a tool/event matcher with a list of hook callback functions.
#' Mirrors Python's `HookMatcher` dataclass in `types.py`.
#'
#' @param matcher Character or NULL. Tool name or pattern to match
#'   (e.g., `"Bash"`, `"Write"`). Pass `NULL` to match all events.
#' @param hooks List of functions. Each function has signature
#'   `function(input_data, tool_use_id, context)` and returns a named list.
#' @param timeout Integer or NULL. Timeout in milliseconds for each hook call.
#' @param on_failure `"block"`, `"continue"` or NULL. With `"block"` the action is
#'   blocked when a callback errors or returns NULL; the CLI must support it
#'   (checked at connect). NULL/`"continue"` treats failure as no decision.
#' @return Object of class `HookMatcher`.
#' @examples
#' hm <- HookMatcher(
#'   matcher = "Bash",
#'   hooks   = list(function(input, id, ctx) list(continue_ = TRUE))
#' )
#' hm$matcher
#' @export
HookMatcher <- function(matcher = NULL, hooks = list(), timeout = NULL,
                        on_failure = NULL) {
  # Python SDK v0.2.177: "block" blocks the action when a callback fails;
  # "continue" (CLI default) treats failure as no decision.
  if (!is.null(on_failure) &&
      !(is.character(on_failure) && length(on_failure) == 1L &&
        on_failure %in% c("block", "continue"))) {
    stop("`on_failure` must be \"block\", \"continue\" or NULL.", call. = FALSE)
  }
  .new_obj(
    list(matcher = matcher, hooks = hooks, timeout = timeout, on_failure = on_failure),
    "HookMatcher"
  )
}

# ---------------------------------------------------------------------------
# MCP status types (returned by get_mcp_status)
# ---------------------------------------------------------------------------

#' Create a McpToolInfo
#' @param name Character.
#' @param description Character or NULL.
#' @param annotations List or NULL.
#' @return Object of class `McpToolInfo`.
#' @examples
#' tool <- McpToolInfo("add", description = "Add two numbers")
#' tool$name
#' @export
McpToolInfo <- function(name, description = NULL, annotations = NULL) {
  .new_obj(list(name = name, description = description,
                annotations = annotations), "McpToolInfo")
}

#' Create a McpServerInfo
#' @param name Character.
#' @param version Character.
#' @return Object of class `McpServerInfo`.
#' @examples
#' info <- McpServerInfo("my_server", "1.0.0")
#' info$version
#' @export
McpServerInfo <- function(name, version) {
  .new_obj(list(name = name, version = version), "McpServerInfo")
}

#' Create a McpServerStatus
#' @param name Character. Server name.
#' @param status Character. One of `"connected"`, `"failed"`, `"needs-auth"`,
#'   `"pending"`, `"disabled"`.
#' @param server_info `McpServerInfo` or NULL.
#' @param error Character or NULL.
#' @param config List or NULL.
#' @param scope Character or NULL.
#' @param tools List of `McpToolInfo` or NULL.
#' @return Object of class `McpServerStatus`.
#' @examples
#' s <- McpServerStatus("calculator", "connected")
#' s$status
#' @export
McpServerStatus <- function(name, status, server_info = NULL, error = NULL,
                             config = NULL, scope = NULL, tools = NULL) {
  .new_obj(list(
    name       = name,
    status     = status,
    serverInfo = server_info,
    error      = error,
    config     = config,
    scope      = scope,
    tools      = tools
  ), "McpServerStatus")
}

#' Create a McpStatusResponse
#' @param mcp_servers List of `McpServerStatus`.
#' @return Object of class `McpStatusResponse`.
#' @examples
#' resp <- McpStatusResponse(list(McpServerStatus("calc", "connected")))
#' length(resp$mcpServers)
#' @export
McpStatusResponse <- function(mcp_servers) {
  .new_obj(list(mcpServers = mcp_servers), "McpStatusResponse")
}

# ---------------------------------------------------------------------------
# Thinking configuration types
# ---------------------------------------------------------------------------

#' Create a ThinkingConfigAdaptive
#' @param display Character or NULL. `"summarized"` or `"omitted"`. Controls
#'   whether thinking text is returned summarized or omitted (signature-only).
#'   Opus 4.7+ defaults to `"omitted"`; pass `"summarized"` to receive text.
#' @return Object of class `ThinkingConfigAdaptive`.
#' @examples
#' cfg <- ThinkingConfigAdaptive()
#' cfg$type  # "adaptive"
#' @export
ThinkingConfigAdaptive <- function(display = NULL) {
  .new_obj(
    Filter(Negate(is.null), list(type = "adaptive", display = display)),
    "ThinkingConfigAdaptive"
  )
}

#' Create a ThinkingConfigEnabled
#' @param budget_tokens Integer. Token budget for thinking.
#' @param display Character or NULL. `"summarized"` or `"omitted"`. See
#'   [ThinkingConfigAdaptive()].
#' @return Object of class `ThinkingConfigEnabled`.
#' @examples
#' cfg <- ThinkingConfigEnabled(budget_tokens = 5000L)
#' cfg$budget_tokens
#' @export
ThinkingConfigEnabled <- function(budget_tokens, display = NULL) {
  .new_obj(
    Filter(Negate(is.null),
           list(type = "enabled", budget_tokens = budget_tokens, display = display)),
    "ThinkingConfigEnabled"
  )
}

#' Create a ThinkingConfigDisabled
#' @return Object of class `ThinkingConfigDisabled`.
#' @examples
#' cfg <- ThinkingConfigDisabled()
#' cfg$type  # "disabled"
#' @export
ThinkingConfigDisabled <- function() {
  .new_obj(list(type = "disabled"), "ThinkingConfigDisabled")
}

# ---------------------------------------------------------------------------
# Task budget / usage types
# ---------------------------------------------------------------------------

#' Create a TaskBudget
#'
#' API-side task budget in tokens. When set, the model is made aware of its
#' remaining token budget so it can pace tool use and wrap up before the limit.
#'
#' @param total Integer. Maximum token budget for the task.
#' @return Object of class `TaskBudget`.
#' @examples
#' budget <- TaskBudget(total = 10000L)
#' budget$total
#' @export
TaskBudget <- function(total) {
  .new_obj(list(total = total), "TaskBudget")
}

#' Create a TaskUsage
#' @param total_tokens Integer.
#' @param tool_uses Integer.
#' @param duration_ms Integer. Wall-clock milliseconds for the task.
#' @return Object of class `TaskUsage`.
#' @examples
#' usage <- TaskUsage(total_tokens = 500L, tool_uses = 3L, duration_ms = 1200L)
#' usage$total_tokens
#' @export
TaskUsage <- function(total_tokens, tool_uses, duration_ms = NULL) {
  .new_obj(list(total_tokens = total_tokens, tool_uses = tool_uses,
                duration_ms  = duration_ms),
           "TaskUsage")
}

# ---------------------------------------------------------------------------
# Context usage types
# ---------------------------------------------------------------------------

#' Create a ContextUsageCategory
#' @param name Character.
#' @param tokens Integer.
#' @param color Character.
#' @param is_deferred Logical or NULL.
#' @return Object of class `ContextUsageCategory`.
#' @examples
#' cat <- ContextUsageCategory("user", 1024L, "#4e79a7")
#' cat$name
#' @export
ContextUsageCategory <- function(name, tokens, color, is_deferred = NULL) {
  .new_obj(list(
    name       = name,
    tokens     = tokens,
    color      = color,
    isDeferred = is_deferred
  ), "ContextUsageCategory")
}

#' Create a ContextUsageResponse
#' @param categories List of `ContextUsageCategory`.
#' @param total_tokens Integer. Total tokens currently in the context window.
#' @param max_tokens Integer or NULL. Effective maximum tokens (may be reduced by
#'   the autocompact buffer).
#' @param raw_max_tokens Integer or NULL. Raw model context window size.
#' @param percentage Numeric or NULL. Percentage of context window used (0-100).
#' @param model Character or NULL. Model the usage is calculated for.
#' @param is_auto_compact_enabled Logical or NULL. Whether autocompact is enabled.
#' @param memory_files List or NULL. Loaded CLAUDE.md/memory files with token counts.
#' @param mcp_tools List or NULL. MCP tools with name/serverName/tokens/isLoaded.
#' @param agents List or NULL. Agent definitions with agentType/source/token counts.
#' @param grid_rows List or NULL. Visual grid representation used by the CLI.
#' @param auto_compact_threshold Integer or NULL. Token threshold that triggers
#'   autocompact.
#' @param deferred_builtin_tools List or NULL. Built-in tools deferred from the
#'   initial tool list.
#' @param system_tools List or NULL. System (built-in) tools with token counts.
#' @param system_prompt_sections List or NULL. System-prompt sections with token
#'   counts.
#' @param slash_commands List or NULL. Slash commands with token counts.
#' @param skills List or NULL. Skills with token counts.
#' @param message_breakdown List or NULL. Per-message token breakdown.
#' @param api_usage List or NULL. Raw API usage figures.
#' @return Object of class `ContextUsageResponse`.
#' @examples
#' cats <- list(ContextUsageCategory("user", 1024L, "#4e79a7"))
#' resp <- ContextUsageResponse(cats, total_tokens = 1024L)
#' resp$totalTokens
#' @export
ContextUsageResponse <- function(categories,
                                  total_tokens,
                                  max_tokens               = NULL,
                                  raw_max_tokens           = NULL,
                                  percentage               = NULL,
                                  model                    = NULL,
                                  is_auto_compact_enabled  = NULL,
                                  memory_files             = NULL,
                                  mcp_tools                = NULL,
                                  agents                   = NULL,
                                  grid_rows                = NULL,
                                  auto_compact_threshold   = NULL,
                                  deferred_builtin_tools   = NULL,
                                  system_tools             = NULL,
                                  system_prompt_sections   = NULL,
                                  slash_commands           = NULL,
                                  skills                   = NULL,
                                  message_breakdown        = NULL,
                                  api_usage                = NULL) {
  .new_obj(list(
    categories             = categories,
    totalTokens            = total_tokens,
    maxTokens              = max_tokens,
    rawMaxTokens           = raw_max_tokens,
    percentage             = percentage,
    model                  = model,
    isAutoCompactEnabled   = is_auto_compact_enabled,
    memoryFiles            = memory_files,
    mcpTools               = mcp_tools,
    agents                 = agents,
    gridRows               = grid_rows,
    autoCompactThreshold   = auto_compact_threshold,
    deferredBuiltinTools   = deferred_builtin_tools,
    systemTools            = system_tools,
    systemPromptSections   = system_prompt_sections,
    slashCommands          = slash_commands,
    skills                 = skills,
    messageBreakdown       = message_breakdown,
    apiUsage               = api_usage
  ), "ContextUsageResponse")
}

# ---------------------------------------------------------------------------
# Hook input types (mirrors Python TypedDicts in types.py)
# ---------------------------------------------------------------------------

#' Create a PreToolUseHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param tool_name Character.
#' @param tool_input List.
#' @param tool_use_id Character.
#' @param permission_mode Character or NULL.
#' @param agent_id Character or NULL.
#' @param agent_type Character or NULL.
#' @return Object of class `PreToolUseHookInput`.
#' @examples
#' h <- PreToolUseHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl", cwd = "/tmp",
#'   tool_name = "Bash", tool_input = list(command = "ls"), tool_use_id = "t1"
#' )
#' h$tool_name
#' @export
PreToolUseHookInput <- function(session_id, transcript_path, cwd,
                                tool_name, tool_input, tool_use_id,
                                permission_mode = NULL,
                                agent_id = NULL, agent_type = NULL) {
  .new_obj(list(
    hook_event_name = "PreToolUse",
    session_id      = session_id,
    transcript_path = transcript_path,
    cwd             = cwd,
    tool_name       = tool_name,
    tool_input      = tool_input,
    tool_use_id     = tool_use_id,
    permission_mode = permission_mode,
    agent_id        = agent_id,
    agent_type      = agent_type
  ), "PreToolUseHookInput")
}

#' Create a PostToolUseHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param tool_name Character.
#' @param tool_input List.
#' @param tool_response Any.
#' @param tool_use_id Character.
#' @param permission_mode Character or NULL.
#' @param agent_id Character or NULL.
#' @param agent_type Character or NULL.
#' @return Object of class `PostToolUseHookInput`.
#' @examples
#' h <- PostToolUseHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl", cwd = "/tmp",
#'   tool_name = "Bash", tool_input = list(command = "ls"),
#'   tool_response = "file.txt\n", tool_use_id = "t1"
#' )
#' h$tool_name
#' @export
PostToolUseHookInput <- function(session_id, transcript_path, cwd,
                                 tool_name, tool_input, tool_response,
                                 tool_use_id,
                                 permission_mode = NULL,
                                 agent_id = NULL, agent_type = NULL) {
  .new_obj(list(
    hook_event_name = "PostToolUse",
    session_id      = session_id,
    transcript_path = transcript_path,
    cwd             = cwd,
    tool_name       = tool_name,
    tool_input      = tool_input,
    tool_response   = tool_response,
    tool_use_id     = tool_use_id,
    permission_mode = permission_mode,
    agent_id        = agent_id,
    agent_type      = agent_type
  ), "PostToolUseHookInput")
}

#' Create a PostToolUseFailureHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param tool_name Character.
#' @param tool_input List.
#' @param tool_use_id Character.
#' @param error Character.
#' @param is_interrupt Logical or NULL.
#' @param permission_mode Character or NULL.
#' @param agent_id Character or NULL.
#' @param agent_type Character or NULL.
#' @return Object of class `PostToolUseFailureHookInput`.
#' @examples
#' h <- PostToolUseFailureHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl", cwd = "/tmp",
#'   tool_name = "Write", tool_input = list(path = "/x"), tool_use_id = "t1",
#'   error = "Permission denied"
#' )
#' h$error
#' @export
PostToolUseFailureHookInput <- function(session_id, transcript_path, cwd,
                                        tool_name, tool_input, tool_use_id,
                                        error,
                                        is_interrupt = NULL,
                                        permission_mode = NULL,
                                        agent_id = NULL, agent_type = NULL) {
  .new_obj(list(
    hook_event_name = "PostToolUseFailure",
    session_id      = session_id,
    transcript_path = transcript_path,
    cwd             = cwd,
    tool_name       = tool_name,
    tool_input      = tool_input,
    tool_use_id     = tool_use_id,
    error           = error,
    is_interrupt    = is_interrupt,
    permission_mode = permission_mode,
    agent_id        = agent_id,
    agent_type      = agent_type
  ), "PostToolUseFailureHookInput")
}

#' Create a UserPromptSubmitHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param prompt Character.
#' @param permission_mode Character or NULL.
#' @return Object of class `UserPromptSubmitHookInput`.
#' @examples
#' h <- UserPromptSubmitHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl",
#'   cwd = "/tmp", prompt = "Hello!"
#' )
#' h$prompt
#' @export
UserPromptSubmitHookInput <- function(session_id, transcript_path, cwd,
                                      prompt,
                                      permission_mode = NULL) {
  .new_obj(list(
    hook_event_name = "UserPromptSubmit",
    session_id      = session_id,
    transcript_path = transcript_path,
    cwd             = cwd,
    prompt          = prompt,
    permission_mode = permission_mode
  ), "UserPromptSubmitHookInput")
}

#' Create a StopHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param stop_hook_active Logical.
#' @param permission_mode Character or NULL.
#' @return Object of class `StopHookInput`.
#' @examples
#' h <- StopHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl",
#'   cwd = "/tmp", stop_hook_active = FALSE
#' )
#' h$stop_hook_active
#' @export
StopHookInput <- function(session_id, transcript_path, cwd,
                           stop_hook_active,
                           permission_mode = NULL) {
  .new_obj(list(
    hook_event_name  = "Stop",
    session_id       = session_id,
    transcript_path  = transcript_path,
    cwd              = cwd,
    stop_hook_active = stop_hook_active,
    permission_mode  = permission_mode
  ), "StopHookInput")
}

#' Create a SubagentStopHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param stop_hook_active Logical.
#' @param agent_id Character.
#' @param agent_transcript_path Character.
#' @param agent_type Character.
#' @param permission_mode Character or NULL.
#' @return Object of class `SubagentStopHookInput`.
#' @examples
#' h <- SubagentStopHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl", cwd = "/tmp",
#'   stop_hook_active = FALSE, agent_id = "a1",
#'   agent_transcript_path = "/tmp/a.jsonl", agent_type = "subagent"
#' )
#' h$agent_type
#' @export
SubagentStopHookInput <- function(session_id, transcript_path, cwd,
                                   stop_hook_active,
                                   agent_id, agent_transcript_path,
                                   agent_type,
                                   permission_mode = NULL) {
  .new_obj(list(
    hook_event_name      = "SubagentStop",
    session_id           = session_id,
    transcript_path      = transcript_path,
    cwd                  = cwd,
    stop_hook_active     = stop_hook_active,
    agent_id             = agent_id,
    agent_transcript_path = agent_transcript_path,
    agent_type           = agent_type,
    permission_mode      = permission_mode
  ), "SubagentStopHookInput")
}

#' Create a PreCompactHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param trigger Character. `"manual"` or `"auto"`.
#' @param custom_instructions Character or NULL.
#' @param permission_mode Character or NULL.
#' @return Object of class `PreCompactHookInput`.
#' @examples
#' h <- PreCompactHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl",
#'   cwd = "/tmp", trigger = "auto"
#' )
#' h$trigger
#' @export
PreCompactHookInput <- function(session_id, transcript_path, cwd,
                                 trigger, custom_instructions = NULL,
                                 permission_mode = NULL) {
  .new_obj(list(
    hook_event_name     = "PreCompact",
    session_id          = session_id,
    transcript_path     = transcript_path,
    cwd                 = cwd,
    trigger             = trigger,
    custom_instructions = custom_instructions,
    permission_mode     = permission_mode
  ), "PreCompactHookInput")
}

#' Create a NotificationHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param message Character.
#' @param notification_type Character.
#' @param title Character or NULL.
#' @param permission_mode Character or NULL.
#' @return Object of class `NotificationHookInput`.
#' @examples
#' h <- NotificationHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl", cwd = "/tmp",
#'   message = "Build finished.", notification_type = "info"
#' )
#' h$message
#' @export
NotificationHookInput <- function(session_id, transcript_path, cwd,
                                   message, notification_type,
                                   title = NULL,
                                   permission_mode = NULL) {
  .new_obj(list(
    hook_event_name   = "Notification",
    session_id        = session_id,
    transcript_path   = transcript_path,
    cwd               = cwd,
    message           = message,
    notification_type = notification_type,
    title             = title,
    permission_mode   = permission_mode
  ), "NotificationHookInput")
}

#' Create a SubagentStartHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param agent_id Character.
#' @param agent_type Character.
#' @param permission_mode Character or NULL.
#' @return Object of class `SubagentStartHookInput`.
#' @examples
#' h <- SubagentStartHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl", cwd = "/tmp",
#'   agent_id = "a1", agent_type = "subagent"
#' )
#' h$agent_id
#' @export
SubagentStartHookInput <- function(session_id, transcript_path, cwd,
                                    agent_id, agent_type,
                                    permission_mode = NULL) {
  .new_obj(list(
    hook_event_name = "SubagentStart",
    session_id      = session_id,
    transcript_path = transcript_path,
    cwd             = cwd,
    agent_id        = agent_id,
    agent_type      = agent_type,
    permission_mode = permission_mode
  ), "SubagentStartHookInput")
}

#' Create a PermissionRequestHookInput
#' @param session_id Character.
#' @param transcript_path Character.
#' @param cwd Character.
#' @param tool_name Character.
#' @param tool_input List.
#' @param permission_suggestions List or NULL.
#' @param permission_mode Character or NULL.
#' @param agent_id Character or NULL.
#' @param agent_type Character or NULL.
#' @return Object of class `PermissionRequestHookInput`.
#' @examples
#' h <- PermissionRequestHookInput(
#'   session_id = "s1", transcript_path = "/tmp/t.jsonl", cwd = "/tmp",
#'   tool_name = "Bash", tool_input = list(command = "rm -rf /tmp/test")
#' )
#' h$tool_name
#' @export
PermissionRequestHookInput <- function(session_id, transcript_path, cwd,
                                        tool_name, tool_input,
                                        permission_suggestions = NULL,
                                        permission_mode = NULL,
                                        agent_id = NULL, agent_type = NULL) {
  .new_obj(list(
    hook_event_name        = "PermissionRequest",
    session_id             = session_id,
    transcript_path        = transcript_path,
    cwd                    = cwd,
    tool_name              = tool_name,
    tool_input             = tool_input,
    permission_suggestions = permission_suggestions,
    permission_mode        = permission_mode,
    agent_id               = agent_id,
    agent_type             = agent_type
  ), "PermissionRequestHookInput")
}

# ---------------------------------------------------------------------------
# Hook output types
# ---------------------------------------------------------------------------

#' Create a SyncHookOutput
#'
#' Synchronous hook output returned by hook callbacks.
#'
#' @param continue_ Logical or NULL. Whether to continue execution.
#'   Note: The trailing underscore avoids R's `continue` reserved word.
#'   Serialized as `"continue"` for the CLI.
#' @param suppress_output Logical or NULL. Suppress output.
#' @param stop_reason Character or NULL.
#' @param decision Character or NULL. `"block"` to block execution.
#' @param system_message Character or NULL.
#' @param reason Character or NULL.
#' @param hook_specific_output List or NULL.
#' @return Object of class `SyncHookOutput`.
#' @examples
#' out <- SyncHookOutput(continue_ = TRUE)
#' out$continue_
#'
#' # Block execution from a hook
#' out2 <- SyncHookOutput(decision = "block", reason = "Command is destructive.")
#' @export
SyncHookOutput <- function(continue_            = NULL,
                            suppress_output      = NULL,
                            stop_reason          = NULL,
                            decision             = NULL,
                            system_message       = NULL,
                            reason               = NULL,
                            hook_specific_output = NULL) {
  .new_obj(list(
    continue_            = continue_,
    suppressOutput       = suppress_output,
    stopReason           = stop_reason,
    decision             = decision,
    systemMessage        = system_message,
    reason               = reason,
    hookSpecificOutput   = hook_specific_output
  ), "SyncHookOutput")
}

#' Create an AsyncHookOutput
#'
#' Signals that the hook will complete asynchronously.
#'
#' @param async_timeout Integer or NULL. Timeout in milliseconds.
#' @return Object of class `AsyncHookOutput`.
#' @examples
#' out <- AsyncHookOutput(async_timeout = 5000L)
#' out$asyncTimeout
#' @export
AsyncHookOutput <- function(async_timeout = NULL) {
  .new_obj(list(
    async_       = TRUE,
    asyncTimeout = async_timeout
  ), "AsyncHookOutput")
}

# ---------------------------------------------------------------------------
# Permission update types
# ---------------------------------------------------------------------------

#' Create a PermissionRuleValue
#' @param tool_name Character. Tool name pattern.
#' @param rule_content Character or NULL.
#' @return Object of class `PermissionRuleValue`.
#' @examples
#' rv <- PermissionRuleValue("Bash", rule_content = "allow")
#' rv$tool_name
#' @export
PermissionRuleValue <- function(tool_name, rule_content = NULL) {
  .new_obj(
    list(tool_name = tool_name, rule_content = rule_content),
    "PermissionRuleValue"
  )
}

#' Create a PermissionUpdate
#'
#' Specifies a permission rule change to apply.
#'
#' @param type Character. One of `"addRules"`, `"replaceRules"`,
#'   `"removeRules"`, `"setMode"`, `"addDirectories"`, `"removeDirectories"`.
#' @param rules List of `PermissionRuleValue` or NULL.
#' @param behavior Character or NULL. `"allow"`, `"deny"`, or `"ask"`.
#' @param mode Character or NULL. Permission mode.
#' @param directories Character vector or NULL.
#' @param destination Character or NULL. `"userSettings"`, `"projectSettings"`,
#'   `"localSettings"`, or `"session"`.
#' @return Object of class `PermissionUpdate`.
#' @examples
#' pu <- PermissionUpdate("setMode", mode = "acceptEdits", destination = "session")
#' pu$type
#' @export
PermissionUpdate <- function(type, rules = NULL, behavior = NULL,
                              mode = NULL, directories = NULL,
                              destination = NULL) {
  .new_obj(list(
    type        = type,
    rules       = rules,
    behavior    = behavior,
    mode        = mode,
    directories = directories,
    destination = destination
  ), "PermissionUpdate")
}

# Serialize PermissionUpdate to camelCase wire format (mirrors Python's to_dict()).
.permission_update_to_dict <- function(pu) {
  result <- list(type = pu$type)
  if (!is.null(pu$destination)) result[["destination"]] <- pu$destination
  if (pu$type %in% c("addRules", "replaceRules", "removeRules")) {
    if (!is.null(pu$rules)) {
      result[["rules"]] <- lapply(pu$rules, function(r) {
        list(toolName = r$tool_name, ruleContent = r$rule_content)
      })
    }
    if (!is.null(pu$behavior)) result[["behavior"]] <- pu$behavior
  } else if (identical(pu$type, "setMode")) {
    if (!is.null(pu$mode)) result[["mode"]] <- pu$mode
  } else if (pu$type %in% c("addDirectories", "removeDirectories")) {
    if (!is.null(pu$directories)) result[["directories"]] <- pu$directories
  }
  result
}

# ---------------------------------------------------------------------------
# System prompt types
# ---------------------------------------------------------------------------

#' Create a SystemPromptPreset
#' @param exclude_dynamic_sections Logical or NULL.
#' @param append Character or NULL. Additional instructions to append.
#' @param snapshot Logical or NULL. When `TRUE`, the session keeps the system
#'   prompt recorded on its first request (better prompt caching).
#' @return Object of class `SystemPromptPreset`.
#' @examples
#' sp <- SystemPromptPreset(exclude_dynamic_sections = TRUE)
#' sp$type  # "preset"
#' @export
SystemPromptPreset <- function(exclude_dynamic_sections = NULL,
                                append = NULL, snapshot = NULL) {
  .new_obj(list(
    type                      = "preset",
    exclude_dynamic_sections = exclude_dynamic_sections,
    append                   = append,
    # Python SDK v0.2.153: keep the system prompt recorded on the first request.
    snapshot                 = snapshot
  ), "SystemPromptPreset")
}

#' Create a SystemPromptFile
#' @param path Character. Path to the system prompt file.
#' @return Object of class `SystemPromptFile`.
#' @examples
#' sp <- SystemPromptFile("/path/to/prompt.md")
#' sp$path
#' @export
SystemPromptFile <- function(path) {
  .new_obj(list(type = "file", path = path), "SystemPromptFile")
}

# ---------------------------------------------------------------------------
# Sandbox types
# ---------------------------------------------------------------------------

#' Create a SandboxNetworkConfig
#' @param allowed_domains Character vector or NULL. Domains sandboxed processes
#'   can access.
#' @param denied_domains Character vector or NULL. Domains always blocked, even
#'   if matched by `allowed_domains`.
#' @param allow_managed_domains_only Logical or NULL. When `TRUE` in managed
#'   settings, only managed-settings `allowed_domains` are respected.
#' @param allow_unix_sockets Character vector or NULL.
#' @param allow_all_unix_sockets Logical or NULL.
#' @param allow_local_binding Logical or NULL.
#' @param allow_mach_lookup Character vector or NULL. macOS only: XPC/Mach
#'   service names to allow (supports trailing wildcard).
#' @param http_proxy_port Integer or NULL.
#' @param socks_proxy_port Integer or NULL.
#' @return Object of class `SandboxNetworkConfig`.
#' @examples
#' nc <- SandboxNetworkConfig(allow_local_binding = TRUE)
#' nc$allowLocalBinding
#' @export
SandboxNetworkConfig <- function(allowed_domains            = NULL,
                                  denied_domains             = NULL,
                                  allow_managed_domains_only = NULL,
                                  allow_unix_sockets         = NULL,
                                  allow_all_unix_sockets     = NULL,
                                  allow_local_binding        = NULL,
                                  allow_mach_lookup          = NULL,
                                  http_proxy_port            = NULL,
                                  socks_proxy_port           = NULL) {
  .new_obj(list(
    allowedDomains          = allowed_domains,
    deniedDomains           = denied_domains,
    allowManagedDomainsOnly = allow_managed_domains_only,
    allowUnixSockets        = allow_unix_sockets,
    allowAllUnixSockets     = allow_all_unix_sockets,
    allowLocalBinding       = allow_local_binding,
    allowMachLookup         = allow_mach_lookup,
    httpProxyPort           = http_proxy_port,
    socksProxyPort          = socks_proxy_port
  ), "SandboxNetworkConfig")
}

#' Create a SandboxIgnoreViolations
#' @param file Character vector or NULL.
#' @param network Character vector or NULL.
#' @return Object of class `SandboxIgnoreViolations`.
#' @examples
#' ig <- SandboxIgnoreViolations(file = c("/tmp/ok.txt"))
#' ig$file
#' @export
SandboxIgnoreViolations <- function(file = NULL, network = NULL) {
  .new_obj(list(file = file, network = network), "SandboxIgnoreViolations")
}

#' Create SandboxSettings
#' @param enabled Logical or NULL.
#' @param auto_allow_bash_if_sandboxed Logical or NULL.
#' @param excluded_commands Character vector or NULL.
#' @param allow_unsandboxed_commands Logical or NULL.
#' @param network `SandboxNetworkConfig` or NULL.
#' @param ignore_violations `SandboxIgnoreViolations` or NULL.
#' @param enable_weaker_nested_sandbox Logical or NULL.
#' @return Object of class `SandboxSettings`.
#' @examples
#' sb <- SandboxSettings(enabled = TRUE, allow_unsandboxed_commands = FALSE)
#' sb$enabled
#' @export
SandboxSettings <- function(enabled                      = NULL,
                             auto_allow_bash_if_sandboxed = NULL,
                             excluded_commands            = NULL,
                             allow_unsandboxed_commands   = NULL,
                             network                      = NULL,
                             ignore_violations            = NULL,
                             enable_weaker_nested_sandbox = NULL) {
  .new_obj(list(
    enabled                    = enabled,
    autoAllowBashIfSandboxed   = auto_allow_bash_if_sandboxed,
    excludedCommands           = excluded_commands,
    allowUnsandboxedCommands   = allow_unsandboxed_commands,
    network                    = network,
    ignoreViolations           = ignore_violations,
    enableWeakerNestedSandbox  = enable_weaker_nested_sandbox
  ), "SandboxSettings")
}

# ---------------------------------------------------------------------------
# ForkSessionResult (mirrors Python _internal/session_mutations.py)
# ---------------------------------------------------------------------------

#' Result of a fork_session() operation
#'
#' @param session_id Character. UUID of the new forked session.
#' @return Object of class `ForkSessionResult`.
#' @examples
#' res <- ForkSessionResult(session_id = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")
#' res$session_id
#' @export
ForkSessionResult <- function(session_id) {
  .new_obj(list(session_id = session_id), "ForkSessionResult")
}

# ---------------------------------------------------------------------------
# ToolPermissionContext (mirrors Python types.py @dataclass)
# ---------------------------------------------------------------------------

#' Context passed to can_use_tool callbacks
#'
#' Carries per-call context for tool-permission decisions.
#'
#' @param suggestions List of `PermissionUpdate` objects from the CLI.
#' @param tool_use_id Character or NULL. Unique ID for this tool call.
#' @param agent_id Character or NULL. Sub-agent ID if running in an agent.
#' @param signal NULL (reserved for future abort-signal support).
#' @param blocked_path Character or NULL. File path that triggered the
#'   permission request, if applicable.
#' @param decision_reason Character or NULL. Explains why this permission
#'   request was triggered (e.g. a PreToolUse hook's `permissionDecisionReason`).
#' @param title Character or NULL. Full permission prompt sentence (e.g.
#'   "Claude wants to read foo.txt"). Prefer this as primary prompt text.
#' @param display_name Character or NULL. Short noun phrase for the tool action
#'   (e.g. "Read file"), suitable for button labels.
#' @param description Character or NULL. Human-readable subtitle for the
#'   permission UI.
#' @param auto_mode_unchecked Logical. `TRUE` when auto mode's safety check
#'   did not run for this call, so a person should see it; `decision_reason`
#'   has the sentence to show. An allow covers this call only: the CLI drops
#'   any `updated_permissions` returned with it. See
#'   `ask_when_auto_mode_cannot_check` in [ClaudeAgentOptions()].
#' @return Object of class `ToolPermissionContext`.
#' @export
ToolPermissionContext <- function(suggestions     = list(),
                                   tool_use_id     = NULL,
                                   agent_id        = NULL,
                                   signal          = NULL,
                                   blocked_path    = NULL,
                                   decision_reason = NULL,
                                   title           = NULL,
                                   display_name    = NULL,
                                   description     = NULL,
                                   auto_mode_unchecked = FALSE) {
  .new_obj(list(
    signal          = signal,
    suggestions     = suggestions,
    tool_use_id     = tool_use_id,
    agent_id        = agent_id,
    blocked_path    = blocked_path,
    decision_reason = decision_reason,
    title           = title,
    display_name    = display_name,
    description     = description,
    auto_mode_unchecked = isTRUE(auto_mode_unchecked)
  ), "ToolPermissionContext")
}

# ---------------------------------------------------------------------------
# Hook-specific output types (mirrors Python types.py TypedDicts)
# Exported: PostToolUseFailureHookSpecificOutput, NotificationHookSpecificOutput,
#           SubagentStartHookSpecificOutput, PermissionRequestHookSpecificOutput
# ---------------------------------------------------------------------------

#' Hook-specific output for PreToolUse hook
#' @param permission_decision Character or NULL. One of `"allow"`, `"deny"`, `"ask"`.
#' @param permission_decision_reason Character or NULL.
#' @param updated_input List or NULL. Modified tool input.
#' @param additional_context Character or NULL.
#' @return Object of class `PreToolUseHookSpecificOutput`.
#' @export
PreToolUseHookSpecificOutput <- function(permission_decision        = NULL,
                                          permission_decision_reason = NULL,
                                          updated_input              = NULL,
                                          additional_context         = NULL) {
  .new_obj(list(
    hookEventName            = "PreToolUse",
    permissionDecision       = permission_decision,
    permissionDecisionReason = permission_decision_reason,
    updatedInput             = updated_input,
    additionalContext        = additional_context
  ), "PreToolUseHookSpecificOutput")
}

#' Hook-specific output for PostToolUse hook
#' @param additional_context Character or NULL.
#' @param updated_tool_output Any or NULL. Rewritten output for a regular tool.
#' @param updated_mcp_tool_output Any or NULL. Rewritten output for an MCP tool.
#' @return Object of class `PostToolUseHookSpecificOutput`.
#' @export
PostToolUseHookSpecificOutput <- function(additional_context      = NULL,
                                           updated_tool_output     = NULL,
                                           updated_mcp_tool_output = NULL) {
  .new_obj(list(
    hookEventName         = "PostToolUse",
    additionalContext     = additional_context,
    updatedToolOutput     = updated_tool_output,
    updatedMCPToolOutput  = updated_mcp_tool_output
  ), "PostToolUseHookSpecificOutput")
}

#' Hook-specific output for PostToolUseFailure hook
#' @param additional_context Character or NULL.
#' @return Object of class `PostToolUseFailureHookSpecificOutput`.
#' @export
PostToolUseFailureHookSpecificOutput <- function(additional_context = NULL) {
  .new_obj(list(
    hookEventName     = "PostToolUseFailure",
    additionalContext = additional_context
  ), "PostToolUseFailureHookSpecificOutput")
}

#' Hook-specific output for UserPromptSubmit hook
#' @param additional_context Character or NULL.
#' @return Object of class `UserPromptSubmitHookSpecificOutput`.
#' @export
UserPromptSubmitHookSpecificOutput <- function(additional_context = NULL) {
  .new_obj(list(
    hookEventName     = "UserPromptSubmit",
    additionalContext = additional_context
  ), "UserPromptSubmitHookSpecificOutput")
}

#' Hook-specific output for SessionStart hook
#' @param additional_context Character or NULL.
#' @return Object of class `SessionStartHookSpecificOutput`.
#' @export
SessionStartHookSpecificOutput <- function(additional_context = NULL) {
  .new_obj(list(
    hookEventName     = "SessionStart",
    additionalContext = additional_context
  ), "SessionStartHookSpecificOutput")
}

#' Hook-specific output for Notification hook
#' @param additional_context Character or NULL.
#' @return Object of class `NotificationHookSpecificOutput`.
#' @export
NotificationHookSpecificOutput <- function(additional_context = NULL) {
  .new_obj(list(
    hookEventName     = "Notification",
    additionalContext = additional_context
  ), "NotificationHookSpecificOutput")
}

#' Hook-specific output for SubagentStart hook
#' @param additional_context Character or NULL.
#' @return Object of class `SubagentStartHookSpecificOutput`.
#' @export
SubagentStartHookSpecificOutput <- function(additional_context = NULL) {
  .new_obj(list(
    hookEventName     = "SubagentStart",
    additionalContext = additional_context
  ), "SubagentStartHookSpecificOutput")
}

#' Hook-specific output for PermissionRequest hook
#' @param decision List. Required. Permission decision payload.
#' @return Object of class `PermissionRequestHookSpecificOutput`.
#' @export
PermissionRequestHookSpecificOutput <- function(decision) {
  .new_obj(list(
    hookEventName = "PermissionRequest",
    decision      = decision
  ), "PermissionRequestHookSpecificOutput")
}

# ---------------------------------------------------------------------------
# print methods
# ---------------------------------------------------------------------------

#' @export
print.AssistantMessage <- function(x, ...) {
  cat("<AssistantMessage model=", x$model, ">\n", sep = "")
  for (blk in x$content) {
    if (inherits(blk, "TextBlock")) {
      cat("  [text] ", blk$text, "\n", sep = "")
    } else if (inherits(blk, "ToolUseBlock")) {
      cat("  [tool_use] ", blk$name, "(", blk$id, ")\n", sep = "")
    }
  }
  invisible(x)
}

#' @export
print.ResultMessage <- function(x, ...) {
  cat("<ResultMessage is_error=", x$is_error,
      " turns=", x$num_turns,
      " cost=", x$total_cost_usd %||% "NA",
      ">\n", sep = "")
  invisible(x)
}


#' Create a ConversationResetMessage
#'
#' Emitted when the session's conversation is replaced without ending the
#' connection (for example after `/clear`). Running totals on later
#' `ResultMessage`s restart from zero. Mirrors the Python SDK v0.2.137.
#' @param new_conversation_id Character. Identifier of the fresh conversation
#'   (not the `session_id` of later messages).
#' @param uuid Character. Message id.
#' @param session_id Character. The session that was reset.
#' @return Object of class `ConversationResetMessage`.
#' @export
ConversationResetMessage <- function(new_conversation_id, uuid, session_id) {
  .new_obj(list(new_conversation_id = new_conversation_id, uuid = uuid,
                session_id = session_id), "ConversationResetMessage")
}
