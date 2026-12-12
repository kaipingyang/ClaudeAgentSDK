#' @title SubprocessCLITransport
#' @description R6 class that manages the Claude Code CLI subprocess and
#'   implements the full bidirectional control protocol. Mirrors
#'   `_internal/transport/subprocess_cli.py` plus the `Query` class from
#'   `_internal/query.py`.
#' @name transport
#' @keywords internal
#' @importFrom R6 R6Class
#' @importFrom later later
#' @importFrom processx process
NULL

.DEFAULT_MAX_BUFFER_SIZE <- 1024L * 1024L  # 1 MB

# Correlate outgoing control requests with responses consumed by the transport's
# single stdout reader. Returning FALSE from dispatch() means the frame is a
# regular SDK message and must continue through the normal message path.
#' @noRd
.new_control_dispatcher <- function() {
  pending <- new.env(parent = emptyenv())

  settle <- function(request_id, value = NULL, error = NULL) {
    if (!exists(request_id, envir = pending, inherits = FALSE)) return(FALSE)
    record <- get(request_id, envir = pending, inherits = FALSE)
    rm(list = request_id, envir = pending)
    if (is.function(record$on_settle)) {
      try(record$on_settle(), silent = TRUE)
    }
    try(
      if (is.null(error)) {
        record$resolve(value)
      } else {
        record$reject(error)
      },
      silent = TRUE
    )
    TRUE
  }

  list(
    register = function(request_id, subtype, resolve, reject,
                        on_settle = NULL) {
      if (exists(request_id, envir = pending, inherits = FALSE)) {
        stop("Duplicate pending control request: ", request_id, call. = FALSE)
      }
      assign(
        request_id,
        list(
          subtype = subtype,
          resolve = resolve,
          reject = reject,
          on_settle = on_settle
        ),
        envir = pending
      )
      invisible(request_id)
    },
    dispatch = function(message) {
      if (!is.list(message) || !identical(message[["type"]], "control_response")) {
        return(FALSE)
      }
      response <- message[["response"]] %||% list()
      request_id <- response[["request_id"]]
      if (is.null(request_id) ||
          !exists(request_id, envir = pending, inherits = FALSE)) {
        return(TRUE)
      }
      if (identical(response[["subtype"]], "error")) {
        settle(
          request_id,
          error = simpleError(response[["error"]] %||% "Control request error")
        )
      } else {
        settle(request_id, value = response[["response"]] %||% list())
      }
      TRUE
    },
    reject = function(request_id, error) {
      settle(request_id, error = error)
    },
    reject_all = function(error) {
      request_ids <- ls(envir = pending, all.names = TRUE)
      for (request_id in request_ids) settle(request_id, error = error)
      invisible(length(request_ids))
    },
    pending_count = function() {
      length(ls(envir = pending, all.names = TRUE))
    }
  )
}

# Write the full payload to a process's stdin, looping until it is flushed.
#
# processx `write_input()` is NON-BLOCKING: it writes only what currently fits the
# OS pipe buffer and RETURNS the unwritten remainder (a raw vector). A single call
# therefore TRUNCATES any message larger than the pipe buffer (~200 KB on Linux) —
# the CLI then never receives the line's terminating newline and hangs forever
# (e.g. large text messages or image attachments). Loop until the whole payload is
# flushed, re-feeding the returned remainder and briefly yielding so the CLI can
# drain stdin (backpressure). This mirrors the official Python SDK, whose async
# stdin write (`await TextSendStream.send(data)`) always writes the complete payload.
#' @noRd
.write_all_to_process <- function(proc, data, timeout_s = 60) {
  deadline <- Sys.time() + timeout_s
  repeat {
    remaining <- proc$write_input(data)          # raw vector of unwritten bytes
    if (length(remaining) == 0L) break
    if (!proc$is_alive())
      stop("process terminated during stdin write", call. = FALSE)
    if (Sys.time() > deadline)
      stop("timed out flushing message to process stdin", call. = FALSE)
    data <- remaining
    Sys.sleep(0.002)
  }
  invisible(NULL)
}

#' SubprocessCLITransport R6 Class
#'
#' Internal class (not exported). Spawns a `claude` subprocess with
#' `--output-format stream-json --input-format stream-json --verbose`, reads
#' newline-delimited JSON from stdout, and handles the bidirectional control
#' protocol (initialize, permission_request, hook_callback, interrupt).
#'
#' @section Usage:
#' ```r
#' t <- SubprocessCLITransport$new(options)
#' t$connect()
#' t$send(build_user_message_json("Hello"))
#' gen <- t$receive_messages()
#' coro::loop(for (msg in gen) { ... })
#' t$disconnect()
#' ```
#' @keywords internal
SubprocessCLITransport <- R6::R6Class(
  "SubprocessCLITransport",

  public = list(

    #' @description Initialize the transport with a `ClaudeAgentOptions` object.
    #' @param options A [ClaudeAgentOptions()] object.
    initialize = function(options) {
      private$options    <- options
      private$buffer     <- .new_stream_line_decoder()
      private$write_lock <- FALSE
      private$session_id <- ""
      private$req_counter <- 0L
      private$pending_permissions <- new.env(parent = emptyenv())
      private$control_dispatcher <- .new_control_dispatcher()
      invisible(self)
    },

    #' @description Start the subprocess and wait for the `initialize`
    #'   control-request handshake.
    connect = function() {
      if (!is.null(private$initialize_state)) {
        claude_cli_connection_error("An asynchronous initialize handshake is already pending")
      }
      if (!is.null(private$proc) && private$proc$is_alive()) return(invisible(self))
      cli_path <- private$start_process()
      private$wait_for_initialize()
      schedule_claude_version_check(cli_path, min_version = private$minimum_cli_version())
      invisible(self)
    },

    #' @description Initialize without blocking the R event loop. This owns stdout
    #'   only until initialization settles; normal message polling starts afterward.
    #' @param on_fulfilled Function called with this transport after initialization.
    #' @param on_rejected Function called with an error on failure or cancellation.
    #' @param timeout_ms Positive deadline in milliseconds. NULL uses
    #'   CLAUDE_CODE_STREAM_CLOSE_TIMEOUT, with the existing 60-second minimum.
    #' @return A cancellation function; FALSE after the request has settled.
    connect_async = function(on_fulfilled, on_rejected, timeout_ms = NULL) {
      stopifnot(is.function(on_fulfilled), is.function(on_rejected))
      if (!requireNamespace("later", quietly = TRUE)) {
        stop("connect_async() requires the later package.", call. = FALSE)
      }
      if (is.null(timeout_ms)) timeout_ms <- private$initialize_timeout()
      if (length(timeout_ms) != 1L || !is.numeric(timeout_ms) ||
          is.na(timeout_ms) || !is.finite(timeout_ms) || timeout_ms <= 0) {
        stop("timeout_ms must be one positive finite number.", call. = FALSE)
      }
      if (!is.null(private$initialize_state)) {
        claude_cli_connection_error("An asynchronous initialize handshake is already pending")
      }
      if (!is.null(private$proc) && private$proc$is_alive()) {
        on_fulfilled(self)
        return(invisible(function() FALSE))
      }
      cli_path <- private$start_process()
      process <- private$proc
      state <- new.env(parent = emptyenv())
      state$settled <- FALSE
      state$timer <- NULL
      state$deadline <- proc.time()[["elapsed"]] + timeout_ms / 1000
      finish <- function(reply = NULL, error = NULL) {
        if (state$settled) return(invisible(FALSE))
        state$settled <- TRUE
        timer <- state$timer
        state$timer <- NULL
        if (is.function(timer)) timer()
        if (identical(private$initialize_state, state)) private$initialize_state <- NULL
        if (!is.null(error)) {
          if (identical(private$proc, process)) {
            private$ready <- FALSE
            private$proc <- NULL
          }
          if (process$is_alive()) process$kill_tree()
          private$control_dispatcher$reject_all(error)
          on_rejected(error)
        } else {
          private$init_result <- reply
          schedule_claude_version_check(cli_path, min_version = private$minimum_cli_version())
          on_fulfilled(self)
        }
        invisible(TRUE)
      }
      state$cancel <- function() {
        error <- simpleError("Claude initialize handshake was cancelled")
        class(error) <- c("claude_connection_cancelled", class(error))
        finish(error = error)
      }
      private$initialize_state <- state
      request_error <- tryCatch({
        private$send_initialize_request()
        NULL
      }, error = identity)
      if (!is.null(request_error)) {
        finish(error = request_error)
        return(invisible(state$cancel))
      }
      tick <- function() {
        state$timer <- NULL
        if (state$settled) return(invisible(NULL))
        if (proc.time()[["elapsed"]] >= state$deadline) {
          finish(error = simpleError("Claude initialize handshake timed out"))
          return(invisible(NULL))
        }
        observed <- tryCatch(
          private$read_initialize_reply(0L),
          error = function(error) list(error = error)
        )
        if (!is.null(observed$error)) {
          finish(error = observed$error)
        } else if (isTRUE(observed$complete)) {
          finish(reply = observed$reply)
        } else {
          state$timer <- later::later(tick, 0.01)
        }
        invisible(NULL)
      }
      state$timer <- later::later(tick, 0)
      invisible(state$cancel)
    },

    #' @description Gracefully shut down the subprocess.
    disconnect = function() {
      initialization <- private$initialize_state
      process <- private$proc
      private$initialize_state <- NULL
      private$proc <- NULL
      private$ready <- FALSE
      if (!is.null(private$control_dispatcher)) {
        private$control_dispatcher$reject_all(
          simpleError("Claude Code transport disconnected")
        )
      }
      if (!is.null(initialization)) initialization$cancel()
      if (is.null(process)) return(invisible(self))
      tryCatch({
        if (process$is_alive()) {
          process$interrupt()
          process$wait(timeout = 3000)
          if (process$is_alive()) {
            # Say so: work the CLI had not saved, such as a background
            # sub-agent's, is lost (Python SDK #1620).
            pid <- tryCatch(process$get_pid(), error = function(e) NA)
            message(sprintf(
              "Claude Code (pid %s) was still running 3 seconds after it was asked to stop; stopping it.",
              pid
            ))
            process$kill()
            process$wait(timeout = 2000)
          }
        }
      }, error = function(e) NULL)
      invisible(self)
    },

    #' @description Write a JSON string to the subprocess stdin.
    #' @param message_json Character(1). Must NOT include a trailing newline;
    #'   one is appended automatically.
    send = function(message_json) {
      if (!isTRUE(private$ready) || is.null(private$proc)) {
        claude_cli_connection_error("Transport is not connected. Call connect() first.")
      }
      if (!private$proc$is_alive()) {
        claude_cli_connection_error(paste0(
          "Cannot write to terminated process (exit code: ",
          private$proc$get_exit_status(), ")"
        ))
      }
      tryCatch(
        .write_all_to_process(private$proc, paste0(message_json, "\n")),
        error = function(e) {
          private$ready <- FALSE
          claude_cli_connection_error(
            paste0("Failed to write to process stdin: ", conditionMessage(e))
          )
        }
      )
      invisible(self)
    },

    #' @description Return TRUE if the subprocess is running.
    is_alive = function() {
      !is.null(private$proc) && private$proc$is_alive()
    },

    #' @description Return the server initialization info captured during
    #'   the initialize handshake, or NULL if not yet connected.
    get_init_result = function() {
      private$init_result
    },

    #' @description Send a control request and settle callbacks from the
    #'   transport's normal stdout reader. This method creates no promise and
    #'   never reads stdout.
    #' @param request List. Control request body (must have `subtype`).
    #' @param on_fulfilled Function called with the response payload.
    #' @param on_rejected Function called with an error condition.
    #' @param timeout_ms Numeric. Milliseconds before asynchronous rejection;
    #'   use `Inf` to disable the callback timer.
    #' @return The request id invisibly.
    send_async_callback = function(request, on_fulfilled, on_rejected,
                                   timeout_ms = 5000L) {
      if (!is.function(on_fulfilled) || !is.function(on_rejected)) {
        stop("on_fulfilled and on_rejected must be functions", call. = FALSE)
      }
      timeout_ms <- as.numeric(timeout_ms)
      if (length(timeout_ms) != 1L || is.na(timeout_ms) || timeout_ms < 0) {
        stop("timeout_ms must be one non-negative number", call. = FALSE)
      }

      private$req_counter <- private$req_counter + 1L
      request_id <- paste0(
        "req_", private$req_counter, "_",
        paste0(as.hexmode(sample.int(256, 4) - 1), collapse = "")
      )
      json <- jsonlite::toJSON(
        list(type = "control_request", request_id = request_id, request = request),
        auto_unbox = TRUE,
        null = "null"
      )
      subtype <- request[["subtype"]] %||% "unknown"
      timer_handle <- NULL
      cancel_timer <- function() {
        if (!is.null(timer_handle)) {
          try(later::cancel(timer_handle), silent = TRUE)
          timer_handle <<- NULL
        }
        invisible(NULL)
      }
      private$control_dispatcher$register(
        request_id = request_id,
        subtype = subtype,
        resolve = on_fulfilled,
        reject = on_rejected,
        on_settle = cancel_timer
      )
      if (is.finite(timeout_ms)) {
        timer_handle <- later::later(function() {
          private$control_dispatcher$reject(
            request_id,
            simpleError(paste0("Control request timeout: ", subtype))
          )
        }, delay = timeout_ms / 1000)
      }
      tryCatch(
        self$send(json),
        error = function(error) {
          private$control_dispatcher$reject(request_id, error)
        }
      )
      invisible(request_id)
    },

    #' @description Send a control request and return a promise settled by the
    #'   transport's normal stdout reader. This method never reads stdout.
    #' @param request List. Control request body (must have `subtype`).
    #' @param timeout_ms Integer. Milliseconds before asynchronous rejection.
    #' @return A `promises::promise` resolving to the response payload.
    send_async = function(request, timeout_ms = 5000L) {
      if (!requireNamespace("promises", quietly = TRUE)) {
        stop(
          "The 'promises' package is required for send_async(). ",
          "Install with: install.packages('promises')",
          call. = FALSE
        )
      }
      timeout_ms <- as.numeric(timeout_ms)
      if (length(timeout_ms) != 1L || is.na(timeout_ms) ||
          !is.finite(timeout_ms) || timeout_ms < 0) {
        stop("timeout_ms must be one non-negative finite number", call. = FALSE)
      }

      private$req_counter <- private$req_counter + 1L
      request_id <- paste0(
        "req_", private$req_counter, "_",
        paste0(as.hexmode(sample.int(256, 4) - 1), collapse = "")
      )
      json <- jsonlite::toJSON(
        list(type = "control_request", request_id = request_id, request = request),
        auto_unbox = TRUE,
        null = "null"
      )
      subtype <- request[["subtype"]] %||% "unknown"

      promises::promise(function(resolve, reject) {
        timer_handle <- NULL
        cancel_timer <- function() {
          if (!is.null(timer_handle)) {
            try(later::cancel(timer_handle), silent = TRUE)
            timer_handle <<- NULL
          }
          invisible(NULL)
        }
        private$control_dispatcher$register(
          request_id = request_id,
          subtype = subtype,
          resolve = resolve,
          reject = reject,
          on_settle = cancel_timer
        )
        timer_handle <- later::later(function() {
          private$control_dispatcher$reject(
            request_id,
            simpleError(paste0("Control request timeout: ", subtype))
          )
        }, delay = timeout_ms / 1000)
        tryCatch(
          self$send(json),
          error = function(error) {
            private$control_dispatcher$reject(request_id, error)
          }
        )
      })
    },

    #' @description Send a control request and synchronously poll for its
    #'   response. Buffers any SDK messages received before the response so
    #'   they are not lost from the main receive loop.
    #'
    #'   Mirrors Python's `Query._send_control_request()` (synchronous
    #'   version). Safe to call between turns (not while `receive_messages()`
    #'   is being iterated).
    #'
    #' @param request List. Control request body (must have `subtype`).
    #' @param timeout_ms Integer. Milliseconds to wait (default 30 000).
    #' @return Named list with the response payload, or `NULL` on timeout.
    send_and_wait = function(request, timeout_ms = 30000L) {
      private$req_counter <- private$req_counter + 1L
      request_id <- paste0("req_", private$req_counter, "_",
                           paste0(as.hexmode(sample.int(256, 4) - 1), collapse = ""))
      json <- jsonlite::toJSON(
        list(type = "control_request", request_id = request_id, request = request),
        auto_unbox = TRUE, null = "null"
      )
      self$send(json)

      deadline <- proc.time()[["elapsed"]] + timeout_ms / 1000
      while (proc.time()[["elapsed"]] < deadline) {
        if (is.null(private$proc) || !private$proc$is_alive()) break
        status <- tryCatch(private$proc$poll_io(100L), error = function(e) NULL)
        if (is.null(status)) next
        stdout_ready <- !is.null(names(status)) &&
          "output" %in% names(status) &&
          identical(status[["output"]], "ready")
        if (!stdout_ready) next
        raw <- tryCatch(private$proc$read_output(65536L), error = function(e) "")
        if (!nzchar(raw)) next
        result <- split_lines_with_buffer(private$buffer, raw)
        private$buffer <- result$remaining
        for (line in result$complete_lines) {
          line <- trimws(line)
          if (!nzchar(line) || !startsWith(line, "{")) next
          obj <- tryCatch(
            jsonlite::fromJSON(line, simplifyVector = FALSE),
            error = function(e) NULL
          )
          if (is.null(obj)) next
          if (identical(obj[["type"]], "control_response") &&
              identical(obj[["response"]][["request_id"]], request_id)) {
            resp <- obj[["response"]]
            if (identical(resp[["subtype"]], "error")) {
              stop(resp[["error"]] %||% "Control request error", call. = FALSE)
            }
            return(resp[["response"]] %||% list())
          }
          # Not our response — buffer it so the main receive loop can pick it up
          private$buffer$defer(line)
        }
      }
      warning(paste0("send_and_wait timed out waiting for: ", request[["subtype"]]),
              call. = FALSE)
      NULL
    },

    #' @description Perform a single non-blocking read cycle.  Polls stdout
    #'   with a 0 ms timeout, reads any available data, parses complete JSON
    #'   lines into typed message objects, handles control requests internally,
    #'   and returns a list of SDK messages (never control messages).
    #'
    #'   Returns an empty list when no data is available — the caller can
    #'   schedule the next call via `later::later()` for event-loop-friendly
    #'   polling.
    #' @return List of typed message objects (may be empty).
    read_available_messages = function() {
      if (is.null(private$proc)) {
        if (!is.null(private$control_dispatcher)) {
          private$control_dispatcher$reject_all(
            simpleError("Claude Code process exited")
          )
        }
        return(list())
      }

      msgs <- list()
      opts <- private$options
      alive <- private$proc$is_alive()

      # Non-blocking poll (0 ms timeout)
      status <- if (alive) private$proc$poll_io(0L) else
        c(output = "ready", error = "ready")

      # Handle stderr
      stderr_ready <- !is.null(names(status)) &&
        "error" %in% names(status) &&
        identical(status[["error"]], "ready")
      if (stderr_ready && !is.null(opts$stderr)) {
        err_line <- tryCatch(private$proc$read_error(1024L), error = function(e) "")
        if (nzchar(err_line)) {
          for (ln in strsplit(err_line, "\n", fixed = TRUE)[[1]]) {
            if (nzchar(trimws(ln))) opts$stderr(ln)
          }
        }
      }

      # Handle stdout
      stdout_ready <- !is.null(names(status)) &&
        "output" %in% names(status) &&
        identical(status[["output"]], "ready")

      deferred <- private$buffer$has_deferred()
      if (stdout_ready || deferred) {
        max_buf <- opts$max_buffer_size %||% .DEFAULT_MAX_BUFFER_SIZE
        raw <- if (stdout_ready) private$proc$read_output(if (alive) max_buf else -1L) else ""
        if (nzchar(raw) || deferred) {
          result <- split_lines_with_buffer(private$buffer, raw)
          private$buffer <- result$remaining
          for (line in result$complete_lines) {
            line <- trimws(line)
            if (!nzchar(line)) next
            if (!startsWith(line, "{")) next

            msg <- tryCatch(
              parse_message(line),
              error = function(e) {
                warning(conditionMessage(e), call. = FALSE)
                NULL
              }
            )
            if (is.null(msg)) next
            if (!is.null(private$control_dispatcher) &&
                private$control_dispatcher$dispatch(msg)) next

            # Route control requests; may return a PermissionRequestMessage
            if (is.list(msg) && identical(msg[["type"]], "control_request")) {
              ctrl_msg <- private$handle_control_request(msg)
              if (!is.null(ctrl_msg)) {
                msgs[[length(msgs) + 1L]] <- ctrl_msg
              }
              next
            }
            if (is.list(msg) && identical(msg[["type"]], "control_cancel_request")) {
              next
            }

            msgs[[length(msgs) + 1L]] <- msg
          }
        }
      }

      if (!alive && !is.null(private$control_dispatcher)) {
        private$control_dispatcher$reject_all(simpleError("Claude Code process exited"))
      }
      msgs
    },

    #' @description Get a pending permission request by ID, or NULL.
    #' @param request_id Character.
    get_pending_permission = function(request_id) {
      if (exists(request_id, envir = private$pending_permissions, inherits = FALSE)) {
        get(request_id, envir = private$pending_permissions)
      } else {
        NULL
      }
    },

    #' @description Resolve a pending permission request by sending the
    #'   control response to the CLI.
    #' @param request_id Character.
    #' @param response List with `behavior`, and optionally `updatedInput`,
    #'   `message`, `interrupt`.
    resolve_pending_permission = function(request_id, response) {
      if (!exists(request_id, envir = private$pending_permissions, inherits = FALSE)) {
        warning("No pending permission request: ", request_id, call. = FALSE)
        return(invisible(NULL))
      }
      rm(list = request_id, envir = private$pending_permissions)
      self$send(build_control_response(request_id, response))
      invisible(NULL)
    },

    #' @description Return a `coro` generator that yields typed message objects
    #'   until a `ResultMessage` is received or the process exits. Control
    #'   requests are handled internally and never yielded.
    receive_messages = function() {
      self_ref <- self
      coro::generator(function() {
        while (TRUE) {
          if (is.null(private$proc) || !private$proc$is_alive()) {
            if (!is.null(private$control_dispatcher)) {
              private$control_dispatcher$reject_all(
                simpleError("Claude Code process exited")
              )
            }
            break
          }

          # Poll stdout with 50 ms timeout
          status <- tryCatch(
            private$proc$poll_io(50L),
            error = function(e) c(output = "timeout", input = "timeout", error = "timeout")
          )

          stderr_ready <- !is.null(names(status)) &&
            "error" %in% names(status) &&
            identical(status[["error"]], "ready")
          if (stderr_ready && !is.null(private$options$stderr)) {
            err_line <- tryCatch(private$proc$read_error(1024L), error = function(e) "")
            if (nzchar(err_line)) {
              for (ln in strsplit(err_line, "\n", fixed = TRUE)[[1]]) {
                if (nzchar(trimws(ln))) private$options$stderr(ln)
              }
            }
          }

          stdout_ready <- !is.null(names(status)) &&
            "output" %in% names(status) &&
            identical(status[["output"]], "ready")

          deferred <- private$buffer$has_deferred()
          if (stdout_ready || deferred) {
            max_buf <- private$options$max_buffer_size %||% .DEFAULT_MAX_BUFFER_SIZE
            raw <- ""
            if (stdout_ready) raw <- private$proc$read_output(max_buf)
            if (nzchar(raw) || deferred) {
              result <- split_lines_with_buffer(private$buffer, raw)
              private$buffer <- result$remaining
              for (line in result$complete_lines) {
                line <- trimws(line)
                if (!nzchar(line)) next
                # Skip non-JSON lines (e.g. [SandboxDebug])
                if (!startsWith(line, "{")) next

                msg <- tryCatch(
                  parse_message(line),
                  error = function(e) {
                    warning(conditionMessage(e), call. = FALSE)
                    NULL
                  }
                )
                if (is.null(msg)) next
                if (!is.null(private$control_dispatcher) &&
                    private$control_dispatcher$dispatch(msg)) next

                # Route control requests; may return a PermissionRequestMessage
                if (is.list(msg) && identical(msg[["type"]], "control_request")) {
                  ctrl_msg <- private$handle_control_request(msg)
                  if (!is.null(ctrl_msg)) coro::yield(ctrl_msg)
                  if (is.null(private$proc)) return(invisible(NULL))
                  next
                }

                # Cancel requests: R is synchronous so no in-flight tasks
                # to cancel — acknowledge silently, no response needed.
                if (is.list(msg) && identical(msg[["type"]], "control_cancel_request")) {
                  next
                }

                coro::yield(msg)

                if (inherits(msg, "ResultMessage")) return(invisible(NULL))
                # Messages not read yet are dropped after disconnect().
                if (is.null(private$proc)) return(invisible(NULL))
              }
            }
          }

          # disconnect() was called by the code reading the messages: the
          # stream is over, without an error (Python SDK #1635).
          if (is.null(private$proc)) break

          # Process exited
          if (!private$proc$is_alive()) {
            exit_code <- private$proc$get_exit_status()
            if (!is.null(private$control_dispatcher)) {
              private$control_dispatcher$reject_all(
                simpleError("Claude Code process exited")
              )
            }
            if (!is.null(exit_code) && exit_code != 0L) {
              stop(claude_process_error(
                "Claude CLI process exited unexpectedly",
                exit_code = exit_code
              ))
            }
            break
          }
        }
        invisible(NULL)
      })()
    }
  ),

  private = list(
    options         = NULL,
    proc            = NULL,
    buffer          = "",
    ready           = FALSE,
    session_id      = "",
    write_lock      = FALSE,
    req_counter     = 0L,
    hook_callbacks  = NULL,   # named list: callback_id -> function
    next_callback_id = 0L,    # counter for unique IDs
    init_result     = NULL,   # captured from the initialize control_response
    pending_permissions = NULL,    # env: request_id → request list (message-driven approval)
    control_dispatcher = NULL,     # request_id → async control callbacks
    initialize_state = NULL,

    start_process = function() {
      cli_path <- find_claude(private$options$cli_path)
      inherited_env <- as.list(Sys.getenv())
      inherited_env[["CLAUDECODE"]] <- NULL
      process_env <- c(
        inherited_env,
        list(CLAUDE_CODE_ENTRYPOINT = "sdk-r"),
        private$options$env,
        list(CLAUDE_AGENT_SDK_VERSION = as.character(utils::packageVersion("ClaudeAgentSDK")))
      )
      if (isTRUE(private$options$enable_file_checkpointing)) {
        process_env[["CLAUDE_CODE_ENABLE_SDK_FILE_CHECKPOINTING"]] <- "true"
      }
      cwd <- private$options$cwd %||% getwd()
      process_env[["PWD"]] <- cwd
      should_pipe_stderr <- !is.null(private$options$stderr) ||
        "debug-to-stderr" %in% names(private$options$extra_args)
      private$buffer <- .new_stream_line_decoder()
      private$init_result <- NULL
      private$proc <- processx::process$new(
        command = cli_path, args = private$build_command(),
        stdin = "|", stdout = "|", stderr = if (should_pipe_stderr) "|" else NULL,
        wd = cwd, env = unlist(process_env, use.names = TRUE), cleanup = TRUE
      )
      private$ready <- TRUE
      cli_path
    },

    # -----------------------------------------------------------------------
    # CLI command builder — mirrors _build_command() in subprocess_cli.py
    # -----------------------------------------------------------------------
    build_command = function() {
      opts <- private$options
      # Option values go out as one `--flag=value` argument, except the fixed
      # `stream-json` values and where a comment below says why not
      # (Python SDK #1501, v0.2.186).
      args <- c("--output-format", "stream-json", "--verbose")
      fv <- .flag_with_value


      # Skills defaults (mirrors Python _apply_skills_defaults): compute
      # effective allowed_tools + setting_sources from the `skills` option.
      eff_allowed_tools   <- opts$allowed_tools
      eff_setting_sources <- opts$setting_sources
      if (!is.null(opts$skills)) {
        if (identical(opts$skills, "all")) {
          if (!("Skill" %in% eff_allowed_tools)) {
            eff_allowed_tools <- c(eff_allowed_tools, "Skill")
          }
        } else {
          for (.sk in opts$skills) {
            .validate_skill_name(.sk)
            pat <- paste0("Skill(", .sk, ")")
            if (!(pat %in% eff_allowed_tools)) eff_allowed_tools <- c(eff_allowed_tools, pat)
          }
        }
        if (is.null(eff_setting_sources)) eff_setting_sources <- c("user", "project")
      }
      .warn_can_use_tool_shadowed(opts, eff_allowed_tools)

      # system_prompt
      if (is.null(opts$system_prompt)) {
        args <- c(args, fv("--system-prompt", ""))
      } else if (is.character(opts$system_prompt)) {
        args <- c(args, fv("--system-prompt", opts$system_prompt))
      } else if (is.list(opts$system_prompt)) {
        sp <- opts$system_prompt
        if (identical(sp[["type"]], "file")) {
          args <- c(args, fv("--system-prompt-file", sp[["path"]]))
        } else if (identical(sp[["type"]], "custom")) {
          args <- c(args, fv("--system-prompt", sp[["prompt"]]))
        } else if (identical(sp[["type"]], "preset") && !is.null(sp[["append"]])) {
          args <- c(args, fv("--append-system-prompt", sp[["append"]]))
        }
      }

      # tools
      if (!is.null(opts$tools)) {
        if (is.character(opts$tools)) {
          args <- c(args, fv("--tools", paste(opts$tools, collapse = ",")))
        } else if (is.list(opts$tools)) {
          args <- c(args, fv("--tools", "default"))
        }
      }

      if (length(eff_allowed_tools))    args <- c(args, fv("--allowedTools", paste(eff_allowed_tools, collapse = ",")))
      if (!is.null(opts$max_turns))      args <- c(args, fv("--max-turns", opts$max_turns))
      if (!is.null(opts$max_budget_usd)) args <- c(args, fv("--max-budget-usd", opts$max_budget_usd))
      if (length(opts$disallowed_tools)) args <- c(args, fv("--disallowedTools", paste(opts$disallowed_tools, collapse = ",")))
      if (!is.null(opts$task_budget))    args <- c(args, fv("--task-budget", opts$task_budget[["total"]]))
      if (!is.null(opts$model))          args <- c(args, fv("--model", opts$model))
      if (!is.null(opts$fallback_model)) args <- c(args, fv("--fallback-model", opts$fallback_model))
      if (length(opts$betas))            args <- c(args, fv("--betas", paste(opts$betas, collapse = ",")))
      if (!is.null(opts$permission_prompt_tool_name)) {
        args <- c(args, fv("--permission-prompt-tool", opts$permission_prompt_tool_name))
      }
      if (!is.null(opts$permission_mode)) args <- c(args, fv("--permission-mode", opts$permission_mode))
      if (isTRUE(opts$continue_conversation)) args <- c(args, "--continue")
      # Single `=`-joined tokens so a dash-leading value can never be parsed as
      # a separate CLI flag (Python SDK v0.2.121).
      if (!is.null(opts$resume)     && nzchar(opts$resume))     args <- c(args, fv("--resume", opts$resume))
      if (!is.null(opts$session_id) && nzchar(opts$session_id)) args <- c(args, fv("--session-id", opts$session_id))
      # Python SDK v0.2.137: fork at an earlier transcript entry / guard dropped turn.
      if (!is.null(opts$resume_session_at) && nzchar(opts$resume_session_at)) {
        args <- c(args, fv("--resume-session-at", opts$resume_session_at))
      }
      # An explicit empty guard is still sent so the CLI rejects it instead of
      # silently resuming unvalidated (matches Python `is not None`).
      if (!is.null(opts$resume_drops_turn)) {
        args <- c(args, fv("--resume-drops-turn", opts$resume_drops_turn))
      }

      # settings / sandbox. Two arguments: the CLI reads `--settings=<path>`
      # differently from older builds, so a dash-leading path gets `./`.
      settings_val <- private$build_settings_value()
      if (!is.null(settings_val) && nzchar(settings_val)) {
        settings_arg <- .argument_text("--settings", settings_val)
        if (startsWith(settings_arg, "-")) settings_arg <- paste0("./", settings_arg)
        args <- c(args, "--settings", settings_arg)
      }

      # add_dirs
      for (d in opts$add_dirs) args <- c(args, fv("--add-dir", d))

      # mcp_servers
      if (length(opts$mcp_servers) > 0L) {
        if (is.list(opts$mcp_servers)) {
          servers_for_cli <- list()
          for (nm in names(opts$mcp_servers)) {
            cfg <- opts$mcp_servers[[nm]]
            if (is.list(cfg) && identical(cfg[["type"]], "sdk")) {
              servers_for_cli[[nm]] <- cfg[setdiff(names(cfg), "instance")]
            } else {
              servers_for_cli[[nm]] <- cfg
            }
          }
          if (length(servers_for_cli)) {
            # JSON always starts with "{", so two arguments are safe.
            args <- c(args, "--mcp-config",
                      jsonlite::toJSON(list(mcpServers = servers_for_cli),
                                       auto_unbox = TRUE))
          }
        } else {
          args <- c(args, .flag_and_value("--mcp-config", as.character(opts$mcp_servers)))
        }
      }

      if (isTRUE(opts$include_partial_messages)) args <- c(args, "--include-partial-messages")
      if (isTRUE(opts$fork_session))             args <- c(args, "--fork-session")
      if (!is.null(eff_setting_sources))        args <- c(args, fv("--setting-sources",
                                                            paste(eff_setting_sources, collapse = ",")))
      if (isTRUE(opts$strict_mcp_config))       args <- c(args, "--strict-mcp-config")
      if (isTRUE(opts$include_hook_events))     args <- c(args, "--include-hook-events")

      # plugins
      for (plug in opts$plugins) {
        if (identical(plug[["type"]], "local")) {
          args <- c(args, fv("--plugin-dir", plug[["path"]]))
        }
      }

      # extra_args. With sandbox set, extra_args$settings was merged into the
      # --settings value above; a second --settings flag would replace it.
      for (nm in names(opts$extra_args)) {
        if (identical(nm, "settings") && !is.null(opts$sandbox)) next
        val <- opts$extra_args[[nm]]
        flag <- if (startsWith(nm, "--")) nm else paste0("--", nm)
        if (is.null(val)) {
          args <- c(args, flag)
        } else {
          # A dash-leading value is not bound to an optional-value flag in the
          # two-token form; the equals form always binds (Python SDK v0.2.124).
          args <- c(args, .flag_and_value(flag, val))
        }
      }

      # thinking
      if (!is.null(opts$thinking)) {
        t <- opts$thinking
        if (identical(t[["type"]], "adaptive")) {
          args <- c(args, fv("--thinking", "adaptive"))
        } else if (identical(t[["type"]], "enabled")) {
          args <- c(args, fv("--max-thinking-tokens", t[["budget_tokens"]]))
        } else if (identical(t[["type"]], "disabled")) {
          args <- c(args, fv("--thinking", "disabled"))
        }
        if (!identical(t[["type"]], "disabled") && !is.null(t[["display"]])) {
          args <- c(args, fv("--thinking-display", t[["display"]]))
        }
      } else if (!is.null(opts$max_thinking_tokens)) {
        args <- c(args, fv("--max-thinking-tokens", opts$max_thinking_tokens))
      }

      if (!is.null(opts$effort)) args <- c(args, fv("--effort", opts$effort))

      # output_format / json schema
      if (!is.null(opts$output_format) && is.list(opts$output_format) &&
          identical(opts$output_format[["type"]], "json_schema")) {
        schema <- opts$output_format[["schema"]]
        if (!is.null(schema)) {
          args <- c(args, fv("--json-schema",
                             as.character(jsonlite::toJSON(schema, auto_unbox = TRUE))))
        }
      }

      # Always use stream-json input (bidirectional)
      args <- c(args, "--input-format", "stream-json")

      args
    },

    # Build the --settings value, merging the sandbox option into the
    # settings' sandbox block (mirrors _build_settings_value, Python SDK #1500).
    # Settings that can't be loaded raise: launching without them would drop
    # the caller's permission rules and hooks.
    build_settings_value = function() {
      opts <- private$options
      settings <- opts$settings
      if (is.null(opts$sandbox)) return(settings)
      if (is.null(settings)) settings <- opts$extra_args[["settings"]]

      fail <- function(detail) {
        claude_cli_connection_error(paste0("Failed to load settings: ", detail))
      }
      settings_obj <- list()
      if (!is.null(settings)) {
        s <- trimws(as.character(settings)[[1L]])
        inline <- startsWith(s, "{") && endsWith(s, "}")
        text <- s
        if (!inline) {
          # A file path, read as the CLI does: relative to its cwd, with or
          # without a BOM.
          path <- s
          if (!grepl("^(/|~|[A-Za-z]:)", path)) {
            path <- file.path(opts$cwd %||% getwd(), path)
          }
          text <- tryCatch(
            paste(readLines(path, encoding = "UTF-8", warn = FALSE), collapse = "\n"),
            error = function(e) NULL, warning = function(w) NULL
          )
          if (is.null(text)) {
            # Probably malformed inline JSON, which can hold secrets: leave it out.
            if (grepl("{", s, fixed = TRUE)) fail("No such file or directory")
            fail(paste0("cannot read '", s, "'"))
          }
          text <- sub("^\ufeff", "", text)
        }
        parsed <- tryCatch(jsonlite::fromJSON(text, simplifyVector = FALSE),
                           error = function(e) e)
        if (inherits(parsed, "error")) {
          if (inline) fail("the inline JSON is not valid")
          fail(paste0("'", s, "' is not valid JSON"))
        }
        if (!.is_json_object(parsed)) {
          fail(if (inline) "settings must be a JSON object"
               else paste0("'", s, "' must contain a JSON object"))
        }
        settings_obj <- parsed
      }
      settings_obj[["sandbox"]] <- .merge_sandbox_settings(settings_obj[["sandbox"]], opts$sandbox)
      as.character(jsonlite::toJSON(settings_obj, auto_unbox = TRUE, null = "null"))
    },

    # -----------------------------------------------------------------------
    # Send initialize control-request and wait for the CLI's control_response
    # -----------------------------------------------------------------------
    send_initialize_request = function() {
      req_id <- "req_init_1"
      init_req_body <- private$build_initialize_body()
      init_request <- list(
        type       = "control_request",
        request_id = req_id,
        request    = init_req_body
      )
      init_json <- jsonlite::toJSON(init_request, auto_unbox = TRUE, null = "null")
      .write_all_to_process(private$proc, paste0(init_json, "\n"))
      invisible(NULL)
    },

    # Initialize request body (mirrors Python Query.initialize()); also registers
    # hook callbacks with unique ids.
    build_initialize_body = function() {

      # Build hooks config and register callbacks with unique IDs (mirrors query.py:initialize())
      hooks_config <- NULL
      private$hook_callbacks  <- list()
      private$next_callback_id <- 0L
      if (!is.null(private$options$hooks)) {
        hooks_config <- list()
        for (event_name in names(private$options$hooks)) {
          matchers <- private$options$hooks[[event_name]]
          if (!is.null(matchers) && length(matchers) > 0L) {
            hooks_config[[event_name]] <- lapply(matchers, function(m) {
              # Assign a unique callback_id to each hook function
              callback_ids <- character(0)
              for (hook_fn in m$hooks) {
                cb_id <- paste0("hook_", private$next_callback_id)
                private$next_callback_id <- private$next_callback_id + 1L
                private$hook_callbacks[[cb_id]] <- hook_fn
                callback_ids <- c(callback_ids, cb_id)
              }
              matcher_cfg <- list(matcher = m$matcher, hookCallbackIds = callback_ids)
              if (!is.null(m$timeout)) matcher_cfg[["timeout"]] <- m$timeout
              if (!is.null(m$on_failure)) matcher_cfg[["onFailure"]] <- m$on_failure
              matcher_cfg
            })
          }
        }
        if (length(hooks_config) == 0L) hooks_config <- NULL
      }

      # Build agents config (mirrors Python Query.initialize())
      agents_config <- NULL
      if (!is.null(private$options$agents) && length(private$options$agents) > 0L) {
        agents_config <- private$build_agents_config(private$options$agents)
      }

      # exclude_dynamic_sections from SystemPromptPreset (mirrors Python Query.initialize())
      exclude_dyn <- NULL
      snapshot <- NULL
      if (is.list(private$options$system_prompt) &&
          identical(private$options$system_prompt[["type"]], "preset")) {
        exclude_dyn <- private$options$system_prompt[["exclude_dynamic_sections"]]
        snapshot <- private$options$system_prompt[["snapshot"]]
        if (!(is.logical(snapshot) && length(snapshot) == 1L && !is.na(snapshot))) snapshot <- NULL
      }

      init_req_body <- list(
        subtype = "initialize",
        hooks   = hooks_config
      )
      if (!is.null(agents_config))  init_req_body[["agents"]]                 <- agents_config
      if (!is.null(exclude_dyn))    init_req_body[["excludeDynamicSections"]] <- exclude_dyn
      # Python SDK v0.2.153 / v0.2.140.
      if (!is.null(snapshot))       init_req_body[["systemPromptSnapshot"]]   <- snapshot
      if (isTRUE(private$options$forward_subagent_text)) {
        init_req_body[["forwardSubagentText"]] <- TRUE
      }
      # Python SDK #1626: send tool calls auto mode cannot check to the
      # permission callback instead of refusing them (Claude Code >= 2.1.339).
      if (isTRUE(private$options$ask_when_auto_mode_cannot_check)) {
        init_req_body[["askWhenAutoModeCannotCheck"]] <- TRUE
      }
      init_req_body
    },

    read_initialize_reply = function(poll_ms) {
      if (is.null(private$proc) || !private$proc$is_alive()) {
        claude_cli_connection_error("Claude Code process exited before initialize handshake")
      }
      status <- private$proc$poll_io(poll_ms)
      if (!identical(status[["output"]], "ready")) return(list(complete = FALSE))
      raw <- private$proc$read_output(65536L)
      if (!nzchar(raw)) return(list(complete = FALSE))
      result <- split_lines_with_buffer(private$buffer, raw)
      private$buffer <- result$remaining
      observed <- list(complete = FALSE)
      for (line in result$complete_lines) {
        line <- trimws(line)
        if (!nzchar(line) || !startsWith(line, "{")) next
        obj <- jsonlite::fromJSON(line, simplifyVector = FALSE)
        if (identical(obj[["type"]], "control_response") &&
            identical(obj[["response"]][["request_id"]], "req_init_1")) {
          response <- obj[["response"]]
          if (identical(response[["subtype"]], "error")) {
            observed <- list(error = simpleError(
              response[["error"]] %||% "Claude initialize handshake was rejected"
            ))
          } else {
            reply <- response[["response"]] %||% list()
            problem <- private$blocking_hooks_problem(reply)
            observed <- if (is.null(problem)) list(complete = TRUE, reply = reply)
                        else list(error = claude_cli_connection_error(problem))
          }
        } else {
          private$buffer$defer(line)
        }
      }
      observed
    },

    # Python SDK v0.2.177: a hook set to on_failure = "block" must not silently
    # fail open on a CLI that ignores onFailure or did not register the hooks.
    # verbatim_prompts relies on `client_composed`, honoured from Claude Code
    # 2.1.248 (Python SDK v0.2.158); warn on older CLIs.
    minimum_cli_version = function() {
      if (isTRUE(private$options$verbatim_prompts)) "2.1.248" else MINIMUM_CLAUDE_CODE_VERSION
    },

    blocking_hooks_problem = function(reply) {
      blocks <- any(vapply(unlist(private$options$hooks %||% list(), recursive = FALSE),
        function(m) is.list(m) && !is.null(m$on_failure) && !identical(m$on_failure, "continue"),
        logical(1)))
      if (!blocks) return(NULL)
      if (!isTRUE(reply[["hook_on_failure_supported"]])) {
        return(paste(
          "The process answering initialize does not honor on_failure on hook matchers,",
          "so a hook that fails would not block. Update Claude Code, or remove",
          "on_failure = \"block\" from your hooks."))
      }
      if (identical(reply[["hooks_applied"]], FALSE)) {
        return(paste(
          "This session was already running and did not register your hooks, so a hook",
          "set to on_failure = \"block\" would never run. Start a new session, or remove",
          "on_failure = \"block\" from your hooks."))
      }
      NULL
    },

    initialize_timeout = function() {
      timeout_ms <- suppressWarnings(as.numeric(
        Sys.getenv("CLAUDE_CODE_STREAM_CLOSE_TIMEOUT", unset = "60000")
      ))
      if (is.na(timeout_ms) || !is.finite(timeout_ms) || timeout_ms < 60000) timeout_ms <- 60000
      timeout_ms
    },

    wait_for_initialize = function() {
      private$send_initialize_request()
      deadline <- proc.time()[["elapsed"]] + private$initialize_timeout() / 1000
      while (proc.time()[["elapsed"]] < deadline) {
        observed <- private$read_initialize_reply(100L)
        if (!is.null(observed$error)) stop(observed$error)
        if (isTRUE(observed$complete)) {
          private$init_result <- observed$reply
          return(invisible(NULL))
        }
      }
      warning("Timed out waiting for initialize handshake from Claude Code", call. = FALSE)
    },

    # -----------------------------------------------------------------------
    # Control-request handlers
    # -----------------------------------------------------------------------
    # Returns NULL when handled internally, or a PermissionRequestMessage
    # when the caller must approve/deny via approve_tool()/deny_tool().
    handle_control_request = function(req) {
      request_id <- req[["request_id"]]
      request    <- req[["request"]]
      subtype    <- request[["subtype"]]

      # Message-driven approval: yield PermissionRequestMessage when no
      # can_use_tool sync handler is configured (user calls approve_tool/deny_tool)
      if (identical(subtype, "can_use_tool") &&
          is.null(private$options$can_use_tool)) {
        assign(request_id, request, envir = private$pending_permissions)
        return(PermissionRequestMessage(
          request_id      = request_id,
          tool_name       = request[["tool_name"]],
          tool_input      = request[["input"]],
          tool_use_id     = request[["tool_use_id"]],
          agent_id        = request[["agent_id"]],
          suggestions     = request[["permission_suggestions"]],
          blocked_path    = request[["blocked_path"]],
          decision_reason = request[["decision_reason"]],
          title           = request[["title"]],
          display_name    = request[["display_name"]],
          description     = request[["description"]],
          auto_mode_unchecked = isTRUE(request[["auto_mode_unchecked"]])
        ))
      }

      # Priority 3: Sync callback (can_use_tool) or default allow
      response <- tryCatch({
        switch(subtype,
          "initialize"        = private$handle_initialize_request_inline(req),
          "can_use_tool"      = private$handle_permission_request(request),
          "interrupt"         = list(type = "interrupt_response"),
          "hook_callback"     = private$handle_hook(request),
          "mcp_message"       = private$handle_sdk_mcp_request(request),
          NULL  # unknown subtype — no response (forward-compatible)
        )
      }, error = function(e) {
        self$send(build_control_error_response(request_id, conditionMessage(e)))
        return(NULL)
      })

      if (!is.null(response)) {
        self$send(build_control_response(request_id, response))
      }
      NULL
    },

    handle_initialize_request_inline = function(req) {
      list(
        type = "initialize_response",
        sdkVersion = as.character(utils::packageVersion("ClaudeAgentSDK")),
        supportedControlMessages = c(
          "permission_request", "interrupt", "hook_callback", "mcp_message"
        )
      )
    },

    # Route a `mcp_message` control-request to the named in-process SDK MCP
    # server and wrap its JSON-RPC response for the control protocol (mirrors
    # Python query.py `_handle_sdk_mcp_request`).
    handle_sdk_mcp_request = function(request) {
      server_name <- request[["server_name"]]
      message     <- request[["message"]]
      cfg <- private$options$mcp_servers[[server_name]]
      if (is.null(cfg) || !identical(cfg[["type"]], "sdk")) {
        return(list(mcp_response = list(
          jsonrpc = "2.0",
          id      = if (is.list(message)) message[["id"]] else NULL,
          error   = list(
            code    = -32601,
            message = paste0("SDK MCP server '", server_name %||% "", "' not found")
          )
        )))
      }
      list(mcp_response = .sdk_mcp_dispatch(cfg, message))
    },

    handle_permission_request = function(request) {
      if (!is.null(private$options$can_use_tool)) {
        ctx <- ToolPermissionContext(
          suggestions     = request[["permission_suggestions"]] %||% list(),
          tool_use_id     = request[["tool_use_id"]],
          agent_id        = request[["agent_id"]],
          signal          = NULL,
          blocked_path    = request[["blocked_path"]],
          decision_reason = request[["decision_reason"]],
          title           = request[["title"]],
          display_name    = request[["display_name"]],
          description     = request[["description"]],
          auto_mode_unchecked = isTRUE(request[["auto_mode_unchecked"]])
        )
        result <- private$options$can_use_tool(
          request[["tool_name"]],
          request[["input"]],
          ctx
        )
        if (inherits(result, "PermissionResultAllow")) {
          resp <- list(
            behavior     = "allow",
            updatedInput = result$updated_input %||% request[["input"]]
          )
          if (!is.null(result$updated_permissions)) {
            resp[["updatedPermissions"]] <- lapply(
              result$updated_permissions, .permission_update_to_dict
            )
          }
          return(resp)
        } else {
          resp <- list(behavior = "deny",
                       message = .deny_message(result$message, request[["tool_name"]]))
          if (isTRUE(result$interrupt)) resp[["interrupt"]] <- TRUE
          return(resp)
        }
      }
      # Default: allow (behavior field required by CLI protocol)
      list(behavior = "allow")
    },

    handle_hook = function(request) {
      # Dispatch by callback_id (mirrors Python query.py handle_control_request hook_callback branch)
      callback_id <- request[["callback_id"]]
      # Errors propagate to handle_control_request(), which sends a control error
      # response; the CLI then applies the matcher's onFailure policy
      # ("block" fails closed). Mirrors Python query.py.
      if (is.null(callback_id) || is.null(private$hook_callbacks)) {
        stop("Hook callback request without a registered callback id.", call. = FALSE)
      }
      hook_fn <- private$hook_callbacks[[callback_id]]
      if (is.null(hook_fn)) {
        stop(paste0("No hook callback found for ID: ", callback_id), call. = FALSE)
      }
      result <- hook_fn(
        request[["input"]],
        request[["tool_use_id"]],
        list(signal = NULL)
      )
      if (is.null(result)) {
        stop(paste0("Hook callback ", callback_id, " returned NULL."), call. = FALSE)
      }
      # Convert R-style names to CLI-expected names (mirrors Python _convert_hook_output_for_cli):
      # continue_ -> continue,  async_ -> async
      private$convert_hook_output_for_cli(result)
    },

    # Mirrors Python's _convert_hook_output_for_cli().
    # R doesn't have keyword conflicts but we support both continue_ and continue
    # for parity with Python-style hook callbacks.
    convert_hook_output_for_cli = function(hook_output) {
      converted <- list()
      for (nm in names(hook_output)) {
        if (nm == "continue_") {
          converted[["continue"]] <- hook_output[[nm]]
        } else if (nm == "async_") {
          converted[["async"]] <- hook_output[[nm]]
        } else {
          converted[[nm]] <- hook_output[[nm]]
        }
      }
      converted
    },

    # snake_case → camelCase mapping for AgentDefinition fields
    # (Python defines these fields in camelCase directly)
    .agent_field_map = list(
      disallowed_tools = "disallowedTools",
      mcp_servers      = "mcpServers",
      initial_prompt   = "initialPrompt",
      max_turns        = "maxTurns",
      permission_mode  = "permissionMode"
    ),

    build_agents_config = function(agents) {
      # Python sends agents as {name: config} dict; R options uses named list
      result <- list()
      for (nm in names(agents)) {
        ag <- agents[[nm]]
        fields <- as.list(ag)
        fields[["class"]] <- NULL
        fields <- Filter(Negate(is.null), fields)
        # Convert snake_case field names → camelCase for CLI
        converted <- list()
        for (key in names(fields)) {
          cli_key <- private$.agent_field_map[[key]] %||% key
          converted[[cli_key]] <- fields[[key]]
        }
        result[[nm]] <- converted
      }
      result
    }
  )
)


# Skill names are formatted into `--allowedTools`, which the CLI splits on commas
# and spaces outside parentheses. Reject names that cannot ride safely in a
# `Skill(name)` rule or can never match a discovered skill (Python SDK v0.2.129).
.validate_skill_name <- function(name) {
  if (!is.character(name) || length(name) != 1L || is.na(name)) {
    stop("Skill names must be single strings.", call. = FALSE)
  }
  fail <- function(reason) stop(sprintf("Invalid skill name '%s': %s", name, reason), call. = FALSE)
  # Python str.strip() whitespace (incl. Unicode spaces such as U+00A0, U+2028).
  name <- enc2utf8(name)
  space <- c(9:13, 28:32, 133L, 160L, 5760L, 8192:8202, 8232L, 8233L, 8239L, 8287L, 12288L)
  codes <- utf8ToInt(name)
  keep <- which(!codes %in% space)
  stripped <- if (length(keep)) intToUtf8(codes[min(keep):max(keep)]) else ""
  if (!nzchar(stripped)) stop("Skill names must be non-empty strings.", call. = FALSE)
  if (!identical(name, stripped)) fail("leading or trailing whitespace can never match.")
  codes <- utf8ToInt(enc2utf8(name))
  if (grepl("[(),]", name) || any(codes < 32L | (codes >= 127L & codes <= 159L) | codes == 65279L)) {
    fail("parentheses, commas, control characters and byte-order marks are not allowed.")
  }
  if (identical(name, "*")) fail("use skills = \"all\" to enable every skill.")
  if (endsWith(name, ":*") || endsWith(name, " *")) fail("wildcard-suffix names are not allowed.")
  if (startsWith(name, "/")) fail("skill names may not start with '/'.")
  if (grepl("\\\\\\\\", name)) fail("consecutive backslashes are not allowed.")
  if (endsWith(name, "\\")) fail("names may not end with an unpaired backslash.")
  invisible(TRUE)
}


# Python SDK v0.2.111: warn when a permission callback can never fire because a
# whole tool is pre-allowed (`Read`, `Read()`, `Read(*)`, including the bare `Skill`
# injected by skills = "all") or permissions are bypassed. Narrowed rules such as
# `Bash(ls:*)` still reach the callback and do not warn.
.warn_can_use_tool_shadowed <- function(opts, effective_allowed_tools) {
  if (!is.function(opts$can_use_tool)) return(invisible(FALSE))
  rules <- trimws(as.character(unlist(effective_allowed_tools %||% character())))
  rules <- rules[nzchar(rules)]
  whole <- regmatches(rules, regexec("^([A-Za-z_][A-Za-z0-9_:.-]*)(\\(\\*?\\))?$", rules))
  tools <- unique(vapply(Filter(length, whole), `[[`, "", 2L))
  if (identical(opts$permission_mode, "bypassPermissions")) {
    warning(paste(
      "`can_use_tool` is set with permission_mode = \"bypassPermissions\";",
      "the callback will never be called."), call. = FALSE)
  } else if (length(tools)) {
    warning(sprintf(paste(
      "`can_use_tool` will not be called for %s because %s pre-allowed by",
      "`allowed_tools`/`skills`."), paste(tools, collapse = ", "),
      if (length(tools) == 1L) "it is" else "they are"), call. = FALSE)
  }
  invisible(TRUE)
}
