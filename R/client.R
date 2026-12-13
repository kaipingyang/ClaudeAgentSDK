#' @title ClaudeSDKClient — Bidirectional Interactive Client
#' @description R6 class for interactive, stateful conversations with Claude
#'   Code.  Mirrors `client.py` from the Python SDK.
#'
#'   For simple one-shot queries use [claude_run()] or [claude_query()].
#' @name client
#' @keywords internal
NULL

#' ClaudeSDKClient R6 Class
#'
#' Provides a stateful, bidirectional connection to the Claude Code CLI.
#' Supports sending multiple prompts, receiving streamed responses, runtime
#' permission-mode changes, interrupts, and MCP server management.
#'
#' @section Lifecycle:
#' ```r
#' client <- ClaudeSDKClient$new(ClaudeAgentOptions(model = "claude-opus-4-6"))
#' client$connect()
#' client$send("Hello, Claude!")
#' coro::loop(for (msg in client$receive_response()) {
#'   if (inherits(msg, "AssistantMessage")) cat(msg$content[[1]]$text)
#' })
#' client$disconnect()
#' ```
#'
#' @examples
#' \dontrun{
#' # Not run: needs an installed, logged-in Claude Code CLI and calls the model.
#' # Multi-turn conversation
#' client <- ClaudeSDKClient$new(ClaudeAgentOptions(max_turns = 3L))
#' client$connect()
#'
#' client$send("What is the capital of France?")
#' coro::loop(for (msg in client$receive_response()) {
#'   if (inherits(msg, "AssistantMessage")) {
#'     for (blk in msg$content)
#'       if (inherits(blk, "TextBlock")) cat(blk$text, "\n")
#'   }
#' })
#'
#' client$disconnect()
#' }
#' @export
ClaudeSDKClient <- R6::R6Class(
  "ClaudeSDKClient",

  public = list(

    #' @field options The `ClaudeAgentOptions` used by this client.
    options = NULL,

    #' @description Create a new ClaudeSDKClient.
    #' @param options A `ClaudeAgentOptions` from [ClaudeAgentOptions()].
    #' @param transport Optional `SubprocessCLITransport`. When supplied the
    #'   client uses it directly instead of creating one.
    initialize = function(options   = ClaudeAgentOptions(),
                          transport = NULL) {
      self$options          <- options
      private$custom_transport <- transport
      private$transport     <- NULL
      private$.session_id   <- ""
      private$req_counter   <- 0L
      invisible(self)
    },

    # ------------------------------------------------------------------
    # Connection management
    # ------------------------------------------------------------------

    #' @description Connect to Claude Code.
    #' @param prompt Character(1) or NULL. Optional initial prompt to send
    #'   immediately after connecting.
    connect = function(prompt = NULL) {
      if (private$connecting) {
        claude_cli_connection_error("An asynchronous connection is already pending")
      }
      if (!is.null(private$transport) && private$is_connected()) {
        return(invisible(self))
      }
      private$transport <- private$new_transport()
      private$transport$connect()
      private$init_result <- private$transport$get_init_result()

      # Send initial prompt if provided
      if (!is.null(prompt) && is.character(prompt)) {
        private$transport$send(
          build_user_message_json(prompt, session_id = "default",
                                  verbatim_prompts = isTRUE(self$options$verbatim_prompts))
        )
      }

      invisible(self)
    },

    #' @description Connect without blocking the R event loop. Do not poll or send
    #'   until on_fulfilled is called. Cancellation never sends a user prompt.
    #' @param on_fulfilled Function called with this client after initialization.
    #' @param on_rejected Function called on connection failure or cancellation.
    #' @param timeout_ms Positive deadline in milliseconds. NULL preserves the
    #'   transport's environment-controlled initialization timeout.
    #' @return A cancellation function, returning FALSE after settlement.
    connect_async = function(on_fulfilled, on_rejected, timeout_ms = NULL) {
      stopifnot(is.function(on_fulfilled), is.function(on_rejected))
      if (private$connecting) {
        claude_cli_connection_error("An asynchronous connection is already pending")
      }
      if (private$is_connected()) {
        on_fulfilled(self)
        return(invisible(function() FALSE))
      }
      transport <- private$new_transport()
      if (!is.function(transport$connect_async)) {
        stop("The supplied transport must support connect_async().", call. = FALSE)
      }
      private$transport <- transport
      private$connecting <- TRUE
      tryCatch(transport$connect_async(
        on_fulfilled = function(value) {
          if (!identical(private$transport, transport)) {
            transport$disconnect()
            error <- simpleError("Claude connection initialization was superseded")
            class(error) <- c("claude_connection_cancelled", class(error))
            on_rejected(error)
            return(invisible(NULL))
          }
          private$connecting <- FALSE
          private$init_result <- transport$get_init_result()
          on_fulfilled(self)
        },
        on_rejected = function(error) {
          if (identical(private$transport, transport)) private$connecting <- FALSE
          on_rejected(error)
        },
        timeout_ms = timeout_ms
      ), error = function(error) {
        if (identical(private$transport, transport)) private$connecting <- FALSE
        stop(error)
      })
    },

    #' @description Disconnect from Claude Code and clean up.
    disconnect = function() {
      transport <- private$transport
      private$transport <- NULL
      private$connecting <- FALSE
      if (!is.null(transport)) {
        tryCatch(transport$disconnect(), error = function(e) NULL)
      }
      invisible(self)
    },

    #' @description Return whether the connected Claude Code subprocess is alive.
    #'   This does not read messages, send a request, or create a connection.
    #' @return A single logical value.
    is_alive = function() {
      !is.null(private$transport) && isTRUE(private$transport$is_alive())
    },

    # ------------------------------------------------------------------
    # Message sending
    # ------------------------------------------------------------------

    #' @description Send a new prompt to Claude.
    #' @param prompt Character(1) or list. Prompt text or list of content blocks.
    #' @param session_id Character(1). Session identifier (default `"default"`).
    send = function(prompt, session_id = "default") {
      private$assert_connected()
      private$transport$send(
        build_user_message_json(prompt, session_id = session_id,
                                verbatim_prompts = isTRUE(self$options$verbatim_prompts))
      )
      invisible(self)
    },

    #' @description Send a new request in streaming mode.
    #'   Alias for `send()` that matches the Python SDK's `client.query()` API.
    #' @param prompt Character(1) or list. Prompt text or list of content blocks.
    #' @param session_id Character(1). Session identifier (default `"default"`).
    query = function(prompt, session_id = "default") {
      self$send(prompt, session_id = session_id)
    },

    # ------------------------------------------------------------------
    # Message receiving
    # ------------------------------------------------------------------

    #' @description Non-blocking single-cycle poll.  Returns a list of
    #'   messages available right now (may be empty).  Designed for
    #'   Shiny `observe()` + `invalidateLater()` polling patterns where
    #'   `later::later()`-based approaches starve input processing.
    #'
    #'   Buffered final messages are returned before a terminated connection
    #'   raises a `claude_error_cli_connection` on an empty poll.
    #' @return List of typed message objects (may be empty while connected).
    poll_messages = function() {
      private$assert_connected()
      messages <- private$transport$read_available_messages()
      if (!length(messages) && !self$is_alive()) {
        claude_cli_connection_error("Claude Code process exited while waiting for messages.")
      }
      for (message in messages) {
        if (inherits(message, "ResultMessage") &&
            !is.null(message$session_id) && nzchar(message$session_id)) {
          private$.session_id <- message$session_id
        }
      }
      messages
    },

    #' @description Return a `coro` generator that yields ALL messages
    #'   (no automatic stop).  Use `receive_response()` for a single
    #'   request/response cycle.
    receive_messages = function() {
      private$assert_connected()
      private$transport$receive_messages()
    },

    #' @description Return a `coro` generator that yields messages until
    #'   and including the next `ResultMessage`, then stops.
    #'   The `session_id` from the `ResultMessage` is automatically captured;
    #'   read it back with `client$session_id` after the loop completes.
    receive_response = function() {
      private$assert_connected()
      gen_inner   <- private$transport$receive_messages()
      private_ref <- private  # explicit capture for generator closure
      coro::generator(function() {
        for (msg in gen_inner) {
          coro::yield(msg)
          if (inherits(msg, "ResultMessage")) {
            sid <- msg$session_id
            if (!is.null(sid) && nzchar(sid %||% ""))
              private_ref$.session_id <- sid
            return(invisible(NULL))
          }
        }
      })()
    },

    #' @description Return a `promises::promise` that resolves to the next
    #'   `ResultMessage`.  Each intermediate message is passed to `on_message`
    #'   as it arrives.  Requires the **promises** package (listed in Suggests).
    #'
    #'   Designed for Shiny `ExtendedTask` integration: the promise keeps the
    #'   Shiny session unblocked while `on_message` streams intermediate
    #'   results (e.g., into a `reactiveVal`) for real-time UI updates.
    #'
    #'   The `session_id` from the `ResultMessage` is automatically captured;
    #'   read it back with `client$session_id` after the promise resolves.
    #'
    #' @param on_message Function(msg) or NULL.
    #'   Called for every message (AssistantMessage, SystemMessage,
    #'   StreamEvent, PermissionRequestMessage, etc.) except the final
    #'   ResultMessage.  Handle `PermissionRequestMessage` here and call
    #'   `client$approve_tool()` / `client$deny_tool()` to continue.
    #' @param poll_interval Numeric.
    #'   Seconds between non-blocking polls (default 0.01 = 10 ms).
    #' @return A `promises::promise` that resolves to the `ResultMessage`.
    receive_response_async = function(on_message    = NULL,
                                      poll_interval = 0.01) {
      if (!requireNamespace("promises", quietly = TRUE)) {
        stop(
          "The 'promises' package is required for receive_response_async(). ",
          "Install with: install.packages('promises')",
          call. = FALSE
        )
      }
      private$assert_connected()

      transport   <- private$transport
      private_ref <- private  # capture for promise closure

      p <- promises::promise(function(resolve, reject) {
        poll_step <- function() {
          msgs <- tryCatch(
            transport$read_available_messages(),
            error = function(e) {
              reject(e)
              NULL
            }
          )
          if (is.null(msgs)) return()

          for (msg in msgs) {
            if (is.function(on_message)) {
              tryCatch(on_message(msg), error = function(e) {
                warning("on_message callback error: ", conditionMessage(e),
                        call. = FALSE)
              })
            }
            if (inherits(msg, "ResultMessage")) {
              sid <- msg$session_id
              if (!is.null(sid) && nzchar(sid %||% ""))
                private_ref$.session_id <- sid
              resolve(msg)
              return()
            }
          }

          if (!transport$is_alive()) {
            reject(simpleError("Claude Code process exited during async receive"))
            return()
          }

          # Re-arm: schedule next non-blocking poll
          later::later(poll_step, poll_interval)
        }
        poll_step()
      })

      p
    },

    # ------------------------------------------------------------------
    # Tool approval (message-driven API)
    # ------------------------------------------------------------------

    #' @description Approve a pending tool request.
    #'   Call this after receiving a `PermissionRequestMessage` from the
    #'   message stream to allow the tool to execute.
    #' @param request_id Character. The `request_id` from the
    #'   `PermissionRequestMessage`.
    #' @param updated_input List or NULL. Modified tool input (default:
    #'   use original input).
    #' @param updated_permissions List of `PermissionUpdate` or NULL.
    #'   Permission rule changes to persist into project/user settings.
    #'   Each entry is serialized to camelCase wire format before sending.
    #'   The CLI writes these rules to settings after processing the response,
    #'   making them permanent for future tool calls.
    #' @examples
    #' \dontrun{
#' # Not run: needs an installed, logged-in Claude Code CLI and calls the model.
    #' # Allow once (no rule written)
    #' client$approve_tool(rid)
    #'
    #' # Allow and persist rule to project settings
    #' client$approve_tool(rid, updated_permissions = list(
    #'   PermissionUpdate("addRules",
    #'     rules    = list(PermissionRuleValue("Bash", "allow")),
    #'     behavior = "allow",
    #'     destination = "projectSettings"
    #'   )
    #' ))
    #' }
    approve_tool = function(request_id, updated_input = NULL,
                             updated_permissions = NULL) {
      private$assert_connected()
      pending <- private$transport$get_pending_permission(request_id)
      if (is.null(pending)) {
        stop("No pending permission request with id: ", request_id, call. = FALSE)
      }
      response <- list(
        behavior     = "allow",
        updatedInput = updated_input %||% pending[["input"]]
      )
      if (!is.null(updated_permissions)) {
        response[["updatedPermissions"]] <- lapply(
          updated_permissions, .permission_update_to_dict
        )
      }
      private$transport$resolve_pending_permission(request_id, response)
      invisible(self)
    },

    #' @description Deny a pending tool request.
    #' @param request_id Character. The `request_id` from the
    #'   `PermissionRequestMessage`.
    #' @param message Character. Reason for denial (default `"Denied by user"`).
    #'   A blank message is replaced by a sentence naming the tool.
    #' @param interrupt Logical. If `TRUE`, ask the CLI to interrupt the
    #'   running task entirely after denying (default `FALSE`).
    deny_tool = function(request_id, message = "Denied by user",
                          interrupt = FALSE) {
      private$assert_connected()
      pending <- private$transport$get_pending_permission(request_id)
      if (is.null(pending)) {
        stop("No pending permission request with id: ", request_id, call. = FALSE)
      }
      resp <- list(behavior = "deny",
                   message = .deny_message(message, pending[["tool_name"]]))
      if (isTRUE(interrupt)) resp[["interrupt"]] <- TRUE
      private$transport$resolve_pending_permission(request_id, resp)
      invisible(self)
    },

    # ------------------------------------------------------------------
    # Runtime control
    # ------------------------------------------------------------------

    #' @description Send an interrupt control request.
    interrupt = function() {
      private$assert_connected()
      private$send_control_request(list(subtype = "interrupt"))
      invisible(self)
    },

    #' @description Change the permission mode at runtime.
    #' @param mode Character. One of `"default"`, `"acceptEdits"`,
    #'   `"bypassPermissions"`, `"plan"`, `"dontAsk"`, `"auto"`.
    set_permission_mode = function(mode) {
      private$assert_connected()
      private$send_control_request(list(
        subtype = "set_permission_mode",
        mode    = mode
      ))
      invisible(self)
    },

    #' @description Change the AI model at runtime.
    #' @param model Character or NULL. Model ID, or NULL for default.
    set_model = function(model = NULL) {
      private$assert_connected()
      private$send_control_request(list(subtype = "set_model", model = model))
      invisible(self)
    },

    #' @description Change the AI model and wait asynchronously for the
    #'   correlated Claude Code acknowledgement. The transport's normal stdout
    #'   reader settles the result; this method never reads stdout itself.
    #' @param model Character or NULL. Model ID, or NULL for default.
    #' @param timeout_ms Numeric. Milliseconds before asynchronous rejection.
    #' @param on_fulfilled Optional callback for no-Promise mode.
    #' @param on_rejected Optional callback for no-Promise mode.
    #' @return A `promises::promise`, or the request id invisibly in callback mode.
    set_model_async = function(model = NULL, timeout_ms = 5000L,
                               on_fulfilled = NULL, on_rejected = NULL) {
      private$assert_connected()
      request <- list(subtype = "set_model", model = model)
      if (is.function(on_fulfilled) && is.function(on_rejected)) {
        return(private$transport$send_async_callback(
          request = request,
          on_fulfilled = on_fulfilled,
          on_rejected = on_rejected,
          timeout_ms = timeout_ms
        ))
      }
      private$transport$send_async(request, timeout_ms = timeout_ms)
    },

    #' @description Rewind tracked files to their state at a specific
    #'   user message.  Requires `enable_file_checkpointing = TRUE`.
    #' @param user_message_id Character. UUID of the target user message.
    rewind_files = function(user_message_id) {
      private$assert_connected()
      private$send_control_request(list(
        subtype         = "rewind_files",
        user_message_id = user_message_id
      ))
      invisible(self)
    },

    #' @description Stop a running task by ID.
    #' @param task_id Character. Task ID from a `TaskNotificationMessage`.
    stop_task = function(task_id) {
      private$assert_connected()
      private$send_control_request(list(subtype = "stop_task", task_id = task_id))
      invisible(self)
    },

    #' @description Request a task stop and await its correlated acknowledgement
    #'   without a second stdout reader. Acknowledgement is not task completion;
    #'   keep consuming task events until a terminal status arrives.
    #' @param task_id Character. Task identifier.
    #' @param timeout_ms Numeric. Milliseconds before acknowledgement rejection.
    #' @param on_fulfilled Optional callback for no-Promise mode.
    #' @param on_rejected Optional callback for no-Promise mode.
    #' @return A `promises::promise`, or the request id in callback mode.
    stop_task_async = function(task_id, timeout_ms = 5000L,
                                on_fulfilled = NULL, on_rejected = NULL) {
      private$assert_connected()
      request <- list(subtype = "stop_task", task_id = task_id)
      if (is.function(on_fulfilled) && is.function(on_rejected)) {
        return(private$transport$send_async_callback(
          request = request,
          on_fulfilled = on_fulfilled,
          on_rejected = on_rejected,
          timeout_ms = timeout_ms
        ))
      }
      private$transport$send_async(request, timeout_ms = timeout_ms)
    },

    # ------------------------------------------------------------------
    # Status queries
    # ------------------------------------------------------------------

    #' @description Get MCP server connection status.
    #' @param timeout_ms Integer. Milliseconds to wait for response (default 30 000).
    #' @return Named list with `mcpServers` key, or `NULL` on timeout.
    get_mcp_status = function(timeout_ms = 30000L) {
      private$assert_connected()
      private$transport$send_and_wait(list(subtype = "mcp_status"), timeout_ms)
    },

    #' @description Get context window usage breakdown.
    #' @param timeout_ms Integer. Milliseconds to wait for response (default 30 000).
    #' @return Named list with token counts by category, or `NULL` on timeout.
    get_context_usage = function(timeout_ms = 30000L) {
      private$assert_connected()
      private$transport$send_and_wait(list(subtype = "get_context_usage"), timeout_ms)
    },

    #' @description Get context window usage without blocking the R event loop.
    #'   The returned promise is settled by the transport's normal stdout
    #'   dispatcher, so this method never starts another reader.
    #' @param timeout_ms Numeric. Milliseconds before asynchronous rejection.
    #'   In callback mode, use `Inf` to disable the callback timer.
    #' @param on_fulfilled Optional callback receiving the context usage payload.
    #' @param on_rejected Optional callback receiving an error condition.
    #' @return With no callbacks, a `promises::promise`; otherwise the request id invisibly.
    get_context_usage_async = function(timeout_ms = 5000L,
                                       on_fulfilled = NULL,
                                       on_rejected = NULL) {
      private$assert_connected()
      if (is.function(on_fulfilled) && is.function(on_rejected)) {
        return(private$transport$send_async_callback(
          list(subtype = "get_context_usage"),
          on_fulfilled = on_fulfilled,
          on_rejected = on_rejected,
          timeout_ms = timeout_ms
        ))
      }
      private$transport$send_async(
        list(subtype = "get_context_usage"),
        timeout_ms = timeout_ms
      )
    },

    #' @description Get server initialization info.
    #' @return List with server capabilities, or NULL.
    get_server_info = function() {
      private$init_result
    },

    #' @description Reconnect a failed MCP server.
    #' @param server_name Character. Server name.
    reconnect_mcp_server = function(server_name) {
      private$assert_connected()
      private$send_control_request(list(
        subtype    = "mcp_reconnect",
        serverName = server_name
      ))
      invisible(self)
    },

    #' @description Enable or disable an MCP server.
    #' @param server_name Character. Server name.
    #' @param enabled Logical. `TRUE` to enable, `FALSE` to disable.
    toggle_mcp_server = function(server_name, enabled) {
      private$assert_connected()
      private$send_control_request(list(
        subtype    = "mcp_toggle",
        serverName = server_name,
        enabled    = enabled
      ))
      invisible(self)
    },

    # ------------------------------------------------------------------
    # Session resume
    # ------------------------------------------------------------------

    #' @description Prepare client to resume the last captured session.
    #'   Sets `options$resume` to the `session_id` captured from the most
    #'   recent `ResultMessage`.  The next `$connect()` call will pass
    #'   `--resume <session_id>` to the CLI.
    #' @return `self` invisibly (for chaining).
    resume = function() {
      sid <- private$.session_id
      if (!nzchar(sid)) {
        stop(
          "No session_id captured yet. Run at least one turn first, ",
          "then call $resume() before $connect().",
          call. = FALSE
        )
      }
      opts_list         <- unclass(self$options)
      opts_list[["resume"]] <- sid
      self$options      <- do.call(ClaudeAgentOptions, opts_list)
      invisible(self)
    }
  ),

  active = list(
    #' @field session_id The `session_id` captured from the most recent
    #'   `ResultMessage`.  Empty string `""` if no turn has completed yet.
    #'   Use with `ClaudeAgentOptions(resume = client$session_id)` or call
    #'   `client$resume()` to set up the client for the next turn.
    session_id = function(value) {
      if (missing(value)) private$.session_id
      else stop("session_id is read-only", call. = FALSE)
    }
  ),

  private = list(
    custom_transport = NULL,
    transport        = NULL,
    .session_id      = "",
    req_counter      = 0L,
    init_result      = NULL,
    connecting       = FALSE,

    new_transport = function() {
      opts <- self$options
      if (!is.null(opts$can_use_tool)) {
        if (!is.null(opts$permission_prompt_tool_name)) {
          stop("can_use_tool cannot be combined with permission_prompt_tool_name.", call. = FALSE)
        }
        opts_list <- unclass(opts)
        opts_list[["permission_prompt_tool_name"]] <- "stdio"
        opts <- do.call(ClaudeAgentOptions, opts_list)
      }
      if (!is.null(private$custom_transport)) private$custom_transport else
        SubprocessCLITransport$new(opts)
    },

    is_connected = function() {
      !is.null(private$transport) && private$transport$is_alive()
    },

    assert_connected = function() {
      if (private$connecting) {
        claude_cli_connection_error("Claude initialize handshake is still pending")
      }
      if (is.null(private$transport)) {
        claude_cli_connection_error("Not connected. Call $connect() first.")
      }
    },

    # Send a control_request to the CLI via stdin and return immediately.
    # (Non-blocking — used for fire-and-forget control messages.)
    send_control_request = function(request) {
      private$req_counter <- private$req_counter + 1L
      request_id <- paste0("req_", private$req_counter, "_",
                           paste0(as.hexmode(sample.int(256, 4) - 1), collapse = ""))
      json <- jsonlite::toJSON(
        list(type = "control_request", request_id = request_id, request = request),
        auto_unbox = TRUE, null = "null"
      )
      private$transport$send(json)
      invisible(request_id)
    }
  )
)
