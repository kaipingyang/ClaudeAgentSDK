# Changelog

## ClaudeAgentSDK 0.3.1

Resubmission after the 0.3.0 CRAN pretest failed on Windows. No change
to the package code.

- Tests that need symbolic links, paths longer than the Windows limit,
  or a temporary folder without junctions now skip or compare paths in a
  way that works on Windows.
- Description spells out the acronym SDK.

## ClaudeAgentSDK 0.3.0

First CRAN release candidate since 0.2.0. Collects 0.2.1 to 0.2.5.9004
below.

#### CRAN preparation

- The examples of
  [`rename_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/rename_session.md),
  [`tag_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/tag_session.md),
  [`delete_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/delete_session.md)
  and
  [`fork_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/fork_session.md)
  run again: they build a throwaway Claude config folder under
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html)
  (`CLAUDE_CONFIG_DIR`), so they never touch `~/.claude`.
- [`find_claude()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/find_claude.md)’s
  example runs when a `claude` binary is on the `PATH`.
- The remaining `\dontrun{}` examples (they start the Claude Code CLI
  and call the model) say so in a comment.
- Title is now “Agent SDK for ‘Claude Code’”. `knitr` and `rmarkdown`
  left `Suggests` (the package ships no vignettes).
- Tests pass on macOS and Windows: the session mutation tests resolve
  the temporary directory the same way the package does (it is a symlink
  on macOS and a short 8.3 path on Windows), and the asynchronous
  connect tests, whose fake CLI is a python3 script, skip on Windows and
  where python3 is missing.

## ClaudeAgentSDK 0.2.5.9004

#### CRAN policy: nothing writes to the user’s home

- The examples of
  [`rename_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/rename_session.md),
  [`tag_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/tag_session.md),
  [`delete_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/delete_session.md)
  and
  [`fork_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/fork_session.md)
  are now `\dontrun{}`. They changed the newest real session under
  `~/.claude`, and `R CMD check --as-cran` runs `\donttest{}` examples.
- The tests point `CLAUDE_CONFIG_DIR` at a temporary directory for the
  whole run (`tests/testthat/setup-isolate-claude-config.R`). The
  session mutation tests used to create and delete project folders under
  the real `~/.claude/projects`. A test now checks that the resolved
  config directory is not under the home folder.
- Tests that start the real Claude Code CLI are skipped on CRAN. They
  need a login and leave session transcripts and CLI temp folders
  behind. Off CRAN they use the real config folder
  (`tests/testthat/helper-live-cli.R`).
- `.Rbuildignore` excludes a local `claude-agent-sdk-typescript/`
  checkout.
- Regenerated the
  [`split_lines_with_buffer()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/split_lines_with_buffer.md)
  and
  [`.new_stream_line_decoder()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/dot-new_stream_line_decoder.md)
  help pages, which had not been rebuilt after the chunked decoder
  change.

## ClaudeAgentSDK 0.2.5.9003

Parity follow-up against the official Python `claude-agent-sdk` v0.2.184
-\> v0.2.193, plus three changes on upstream `main` (fbab8c5) that no
release carries yet
([\#1620](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1620),
[\#1626](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1626),
[\#1635](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1635)).

#### Security

- Every option value now goes to the CLI as one `--flag=value` argument
  (`--model=`, `--add-dir=`, `--system-prompt=`, `--permission-mode=`,
  `--allowedTools=`, …), so a value that begins with dashes or looks
  like another option is always read as the value. `--settings` stays
  two arguments and a dash-leading path gets `./`;
  `--output-format`/`--input-format stream-json` and a JSON
  `--mcp-config` are unchanged. A list where a single value is expected
  raises a `claude_error_cli_connection` (Python
  [\#1501](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1501),
  v0.2.190).

#### New features

- `ClaudeAgentOptions(ask_when_auto_mode_cannot_check = TRUE)` asks the
  permission callback (or yields a `PermissionRequestMessage`) about
  tool calls auto mode cannot check, instead of the CLI refusing them.
  [`ToolPermissionContext()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ToolPermissionContext.md)
  and
  [`PermissionRequestMessage()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/PermissionRequestMessage.md)
  gain `auto_mode_unchecked`. Requires Claude Code \>= 2.1.339 (Python
  [\#1626](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1626),
  unreleased).
- `system_prompt = list(type = "custom", prompt = ...)` is sent as
  `--system-prompt=` (the Python SDK already supported this form).

#### Bug fixes

- The `sandbox` option is merged into the settings’ own `sandbox` block
  instead of replacing it: nested objects merge key by key,
  `filesystem.denyRead`/`denyWrite`, `network.deniedDomains` and
  `credentials.files`/`envVars` are combined, `ripgrep` and
  `network.tlsTerminate` are replaced whole, a
  `filesystem.disabled: true` and the settings’ proxy ports are dropped
  where they would bypass the option. With `sandbox` set,
  `extra_args$settings` is merged when `settings` is unset and is not
  sent as a second `--settings`. Settings that cannot be read or parsed
  now raise instead of being silently dropped, without quoting inline
  JSON (Python
  [\#1500](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1500),
  v0.2.191).
- A blank deny message, from
  [`PermissionResultDeny()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/PermissionResultDeny.md)
  or `deny_tool()`, becomes “Permission to use has been denied.” because
  the API refuses an empty error tool result (Python
  [\#1504](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1504),
  v0.2.191).
- For paths longer than 200 characters, the prefix fallback that finds a
  project’s session directory only returns a directory whose sessions
  record this path (last `relocated` entry, else first top-level `cwd`),
  so two long paths sharing a prefix no longer see each other’s sessions
  (Python
  [\#1503](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1503),
  v0.2.191).
- `disconnect()` called while a
  `receive_messages()`/`receive_response()` loop is reading ends the
  loop without an error; messages not read yet are dropped. Previously
  the next iteration failed with “attempt to apply non-function” (Python
  [\#1635](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1635),
  unreleased).
- `disconnect()` says so (with the pid) when Claude Code was still
  running 3 seconds after it was asked to stop and has to be killed
  (Python
  [\#1620](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1620),
  unreleased).

#### Not ported

- `wait_for_background_agents` (Python
  [\#1620](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1620)):
  needs the CLI’s `session_state_changed` frames and prompt uuids; R
  callers that keep background agents use `receive_messages()` or the
  async readers and stop on their own condition. Left for a later
  release.
- `session_store` follow-ups (Python
  [\#1388](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1388),
  [\#1621](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1621)):
  this package has no `session_store`.
- `--await-initialize` and keeping stdin open for an in-progress run
  (Python
  [\#1602](https://github.com/kaipingyang/ClaudeAgentSDK/issues/1602)):
  only used with the bundled CLI, which this package does not ship. With
  Claude Code \>= 2.1.261 it can be passed as
  `extra_args = list("await-initialize" = NULL)`.
- TypeScript SDK: new CLI fields (for example `notText` and `part` on a
  Read result) are kept as-is in `tool_use_result`. `settingsDelivery`
  may be added in a future release.

## ClaudeAgentSDK 0.2.5.9002

Parity follow-up against the official Python `claude-agent-sdk` v0.2.110
-\> v0.2.184.

#### Security

- `--resume`, `--session-id`, `--resume-session-at` and
  `--resume-drops-turn` are passed as single `--flag=value` argv tokens,
  and dash-leading `extra_args` values use `--flag=value`, so a value
  starting with `-` can never be parsed as a separate CLI flag (Python
  v0.2.121/v0.2.124).
- Skill names in `skills` are validated before being formatted into
  `--allowedTools` (parentheses, commas, control characters, BOM, `*`,
  `:*`/`*` suffixes, leading `/`, surrounding whitespace, consecutive or
  trailing backslashes are rejected) (Python v0.2.129).
- A warning is raised when `can_use_tool` is combined with
  `allowed_tools` or `permission_mode = "bypassPermissions"`, which
  would stop the callback firing (Python v0.2.111).

#### New features

- `ResultMessage$terminal_reason` and `origin` on
  `UserMessage`/`ResultMessage` (Python v0.2.126/v0.2.137).
- `ConversationResetMessage` for the CLI’s `conversation_reset` frame,
  e.g. after `/clear` (Python v0.2.137).
- [`result_error()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/result_error.md)
  builds a structured `claude_result_error` condition from an error
  `ResultMessage` (Python v0.2.140).
- `ClaudeAgentOptions(verbatim_prompts = TRUE)` delivers user text as
  written, with no `@path` expansion or slash-command dispatch (Python
  v0.2.158).
- `ClaudeAgentOptions(forward_subagent_text = TRUE)` and
  `SystemPromptPreset(snapshot = TRUE)` are sent in the initialize
  request (Python v0.2.140/v0.2.153).
- `ClaudeAgentOptions(resume_session_at =, resume_drops_turn =)` (Python
  v0.2.137).
- `HookMatcher(on_failure = "block" | "continue")`, sent as `onFailure`
  (Python v0.2.177).

#### Bug fixes

- [`get_session_messages()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/get_session_messages.md)
  keeps every tool call and result of turns that ran tools in parallel;
  the parentUuid walk previously kept only one branch (Python v0.2.170).

## ClaudeAgentSDK 0.2.5.9001

- Add callback-based `ClaudeSDKClient$connect_async()` and transport
  initialization with one nonblocking poll timer. The returned
  cancellation function settles once and reclaims its initializing
  process; sending or polling before completion is rejected. The
  synchronous `connect()` API remains available.
- Preserve frames before and after an initialization ACK, including when
  they arrive in the same stdout read. Failed handshakes, process death,
  and deadlines reject explicitly; the default deadline still honors
  `CLAUDE_CODE_STREAM_CLOSE_TIMEOUT` with a 60-second minimum.

## ClaudeAgentSDK 0.2.5.9000

- Added `ClaudeSDKClient$is_alive()` for side-effect-free subprocess
  liveness checks and `stop_task_async()` for correlated, nonblocking
  stop acknowledgements. A stop acknowledgement is distinct from a
  terminal task event.
- Nonblocking and asynchronous receives preserve buffered final messages
  after process exit. An empty `poll_messages()` on a dead connection
  now raises an explicit connection error instead of looking like an
  indefinitely idle peer.

## ClaudeAgentSDK 0.2.5 (2026-09-07)

Additive release for event-loop-safe control requests and more robust
stream/session handling.

#### New Features

- **Nonblocking context usage and model controls.**
  `get_context_usage_async()` and `set_model_async()` return a
  [`promises::promise`](https://rstudio.github.io/promises/reference/promise.html)
  by default or accept `on_fulfilled` / `on_rejected` callbacks.
  Responses are correlated through the transport’s normal stdout
  dispatcher, so Shiny integrations do not start a competing reader or
  block the event loop.
- **Callback-mode control dispatch.** `send_async_callback()` provides a
  Promise-free path with correlated response delivery and bounded
  timeout rejection, used by `shinyAssistantUI` for `/context` and
  context-ring updates.

#### Bug Fixes

- Incremental stream decoding now preserves fragmented NDJSON records
  across subprocess reads, and session/history parsing retains the
  metadata needed for compacted-session reconstruction.

## ClaudeAgentSDK 0.2.4 (2026-08-26)

Performance-focused bug-fix release (no API changes).

#### Performance

- **Claude Code version checks no longer block `connect()`.** A
  successful initialize schedules a separate short-lived `claude -v`
  process; `later` polls it without blocking the R/Shiny event loop.
  Checks are deduplicated per normalized CLI executable and file
  signature, failures/timeouts never affect the usable connection, and
  only an unsupported version emits an asynchronous warning.
  `CLAUDE_AGENT_SDK_SKIP_VERSION_CHECK` still disables the advisory
  check.

## ClaudeAgentSDK 0.2.3 (2026-08-05)

Bug-fix and additive release (no breaking changes).

#### Bug Fixes

- **Large messages no longer hang the CLI.** `transport$send()` (and the
  `initialize` handshake) wrote the whole message to the CLI’s stdin
  with a single non-blocking `processx::write_input()` and ignored its
  return value. Any message larger than the OS pipe buffer (~200 KB) was
  silently truncated, so the CLI never received the line’s terminating
  newline and the turn hung forever — this hit large text prompts and
  (especially) image attachments. Writes now loop until the entire
  payload is flushed, re-feeding the unwritten remainder and briefly
  yielding for stdin backpressure, matching the official Python SDK’s
  awaited full stdin write.

#### New Features

- **[`mcp_serve_stdio()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/mcp_serve_stdio.md)**
  — serve SDK-defined MCP tools over stdio, avoiding the in-process idle
  stall.

#### Internal

- Documentation regenerated with roxygen2 8.0.0; minor build hygiene
  (`.Rbuildignore`, `.gitignore`).

## ClaudeAgentSDK 0.2.2 (2026-07-24)

Additive feature release (no breaking changes).

#### New Features

- **In-process SDK MCP servers.** Define MCP tools that run *inside* the
  R session — no subprocess — and register them via
  `ClaudeAgentOptions(mcp_servers = list(<name> = create_sdk_mcp_server(...)))`.
  New exports
  [`sdk_mcp_tool()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/sdk_mcp_tool.md)
  and
  [`create_sdk_mcp_server()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/create_sdk_mcp_server.md)
  mirror the Python SDK’s `tool()` /
  [`create_sdk_mcp_server()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/create_sdk_mcp_server.md)
  (the tool constructor is named
  [`sdk_mcp_tool()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/sdk_mcp_tool.md)
  to avoid masking `ellmer::tool()`). The CLI routes each tool call back
  over the stream-json control protocol (`control_request` with
  `subtype = "mcp_message"` carrying JSON-RPC `initialize` /
  `tools/list` / `tools/call`), and the handler runs in-process with
  direct access to session state. **Depends only on `jsonlite` — no new
  dependencies** (notably no `ellmer` / `httr2` / `curl`), so it is safe
  in `curl`-pinned `renv` projects. This complements the existing
  external-server helper
  [`r_mcp_server()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/r_mcp_server.md).
  Verified end-to-end against the live Claude Code CLI.

## ClaudeAgentSDK 0.2.1 (2026-07-05)

Parity upgrade against the official Python `claude-agent-sdk` v0.2.110.
All changes are additive (no breaking changes).

#### New Features

- **Server-side tool blocks**: parse `server_tool_use` and
  `advisor_tool_result` content blocks into new
  [`ServerToolUseBlock()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ServerToolUseBlock.md)
  /
  [`ServerToolResultBlock()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ServerToolResultBlock.md)
  types (used by `web_search`, `web_fetch`, `advisor`, etc.). Added the
  `SERVER_TOOL_NAMES` constant.
- **`TaskUpdatedMessage`**: parse `system`/`task_updated` events,
  exposing `task_id`, `patch`, and `status` (from `patch$status`).
  Terminal task completion sometimes arrives only via `task_updated` (no
  `task_notification`). Added `TASK_UPDATED_STATUSES` /
  `TERMINAL_TASK_STATUSES` constants.
- **`HookEventMessage`**: parse `hook_started` / `hook_response` system
  messages (emitted when the new `include_hook_events` option is
  `TRUE`).
- **`DeferredToolUse`** type plus `ResultMessage$deferred_tool_use` and
  `ResultMessage$api_error_status` fields.
- **New `ClaudeAgentOptions`**: `strict_mcp_config`
  (`--strict-mcp-config`), `skills` (injects `Skill` / `Skill(name)`
  into allowed tools and defaults setting sources), and
  `include_hook_events` (`--include-hook-events`).
- **Thinking display**:
  [`ThinkingConfigAdaptive()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ThinkingConfigAdaptive.md)
  /
  [`ThinkingConfigEnabled()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ThinkingConfigEnabled.md)
  gain a `display` argument (`"summarized"` / `"omitted"`), emitted as
  `--thinking-display` (relevant for Opus 4.7+, which defaults to
  signature-only).
- **Sandbox network config**:
  [`SandboxNetworkConfig()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/SandboxNetworkConfig.md)
  gains `allowed_domains`, `denied_domains`,
  `allow_managed_domains_only`, and `allow_mach_lookup`.
- **Permission UI context**:
  [`ToolPermissionContext()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ToolPermissionContext.md)
  and
  [`PermissionRequestMessage()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/PermissionRequestMessage.md)
  gain `blocked_path`, `decision_reason`, `title`, `display_name`, and
  `description` (populated from the incoming request).
- **[`PostToolUseHookSpecificOutput()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/PostToolUseHookSpecificOutput.md)**
  gains `updated_tool_output` (rewrite a regular tool’s output,
  alongside the existing `updated_mcp_tool_output`).
- Added `RATE_LIMIT_STATUSES` / `RATE_LIMIT_TYPES` constants.

## ClaudeAgentSDK 0.2.0 (2026-04-12)

#### Breaking Changes

- **Removed `on_tool_request` in `receive_response_async()`**: The
  callback-based async tool approval API introduced in 0.1.4 has been
  removed. Use the message-driven API instead: set
  `permission_prompt_tool_name = "stdio"` in `ClaudeAgentOptions`,
  handle `PermissionRequestMessage` in your message loop, and call
  `client$approve_tool()` / `client$deny_tool()` from your UI event
  handlers. This design gives reliable interrupt support when combined
  with [`coro::async`](https://coro.r-lib.org/reference/async.html) +
  `poll_messages()`.
- **Removed `transport$set_tool_request_callback()`**: Internal method
  removed along with the callback API.

#### New Features

- **[`coro::async`](https://coro.r-lib.org/reference/async.html) +
  `poll_messages()` Shiny integration pattern**: Recommended pattern for
  Shiny streaming + interrupt. Uses
  [`await()`](https://coro.r-lib.org/reference/async.html) to yield the
  R event loop between message batches, allowing `observeEvent` handlers
  (interrupt button, approval buttons) to fire between tokens.
  Documented in `CLAUDE.md` with a full code template.
- **Shiny examples 14–19**: Six complete Shiny examples covering simple
  non-streaming (14), streaming with interrupt (13), modal approval
  (15), inline approval bar (16), conversational approval (17), insertUI
  approval cards (18), and native tool cards + thinking + inline
  approval with blank-bubble fix (19).

#### Bug Fixes

- **Drain stale `ResultMessage` after interrupt**: After calling
  `client$interrupt()`, the loop now continues polling until
  `ResultMessage` arrives, ensuring no stale messages bleed into the
  next turn.
- **Suppress `system2` timeout warning in
  [`check_claude_version()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/check_claude_version.md)**:
  Eliminated spurious warning on systems where `claude --version` exits
  non-zero.

#### Examples

- `16_shinychat_tool_approval_inline.R`: Fixed approval bar below
  `chat_ui`
- `17_shinychat_tool_approval_conversational.R`: Type `allow`/`deny` in
  chat
- `18_shinychat_tool_approval_insertui.R`: `insertUI` approval cards in
  chat history
- `19_shinychat_tool_cards.R`: Native `<shiny-tool-request/result>` tool
  cards + `<details>` thinking blocks + inline approval. Fixes
  blank-bubble issue caused by `shiny-tool-request-hide` by replacing
  the `<shiny-tool-request>` element with a plain div before appending
  the approval card.

------------------------------------------------------------------------

## ClaudeAgentSDK 0.1.4 (2026-04-10)

#### New Features

- **`PermissionRequestMessage` + `approve_tool()` / `deny_tool()`**:
  Message-driven tool approval API. When no `can_use_tool` handler is
  configured and `permission_prompt_tool_name = "stdio"` is set,
  `can_use_tool` control requests are yielded as
  `PermissionRequestMessage` objects through the message stream. Call
  `client$approve_tool(request_id)` or `client$deny_tool(request_id)` to
  respond asynchronously (e.g., from a Shiny button handler).
- **Example 15**: `15_shinychat_tool_approval_msgdriven.R` — Streaming
  chat with message-driven modal approval and interrupt button.
- **Example 13**: Added interrupt button to streaming chat.

#### Tests

- 661 tests total (up from 643)
- Added unit tests: approve/deny_tool before connect,
  PermissionRequestMessage constructor
- Added integration tests: message-driven approve_tool/deny_tool
  allow/deny

## ClaudeAgentSDK 0.1.3 (2026-04-10)

#### New Features

- **`client$receive_response_async()`**: Promise-based async receive
  method for Shiny `ExtendedTask` integration. Returns a
  [`promises::promise`](https://rstudio.github.io/promises/reference/promise.html)
  that resolves to the `ResultMessage`, with an `on_message` callback
  for real-time streaming of intermediate messages. Uses non-blocking
  10ms polling via
  [`later::later()`](https://later.r-lib.org/reference/later.html) +
  `transport$read_available_messages()`.
- **`transport$read_available_messages()`**: Non-blocking single-cycle
  read method on `SubprocessCLITransport`. Polls stdout with 0ms
  timeout, parses available data, handles control requests internally,
  returns list of SDK messages.

#### Tests

- 643 tests total (up from 637)
- Added unit test: `receive_response_async()` before connect errors
- Added integration tests: async round-trip resolves `ResultMessage`,
  `on_message` receives `AssistantMessage`

## ClaudeAgentSDK 0.1.2 (2026-04-09)

#### New Features

- **`client$query()` method**: Added
  [`query()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/query.md)
  as alias for `send()` on `ClaudeSDKClient`, matching the Python SDK’s
  `client.query()` API
- **MCP status types**: Added `McpToolInfo`, `McpServerInfo`,
  `McpServerStatus`, `McpStatusResponse` constructors
- **Thinking configuration types**: Added `ThinkingConfigAdaptive`,
  `ThinkingConfigEnabled`, `ThinkingConfigDisabled` constructors
- **Task budget/usage types**: Added `TaskBudget`, `TaskUsage`
  constructors
- **Context usage types**: Added `ContextUsageCategory`,
  `ContextUsageResponse` constructors
- **Pre-push hook**: Added `scripts/pre-push` and
  `scripts/initial-setup.sh` for running tests before push

#### Tests

- 637 tests total (up from 608)

## ClaudeAgentSDK 0.1.1 (2026-04-09)

#### Bug Fixes

- **Rate limit event parsing**: Fixed parser to accept both snake_case
  (`resets_at`, `overage_status`) and camelCase (`resetsAt`,
  `overageStatus`) field names from CLI wire format
- **`toggle_mcp_server` param name**: Renamed `enable` to `enabled` to
  match Python SDK API

#### New Features

- **Hook input type constructors**: Added `PreToolUseHookInput`,
  `PostToolUseHookInput`, `PostToolUseFailureHookInput`,
  `UserPromptSubmitHookInput`, `StopHookInput`, `SubagentStopHookInput`,
  `PreCompactHookInput`, `NotificationHookInput`,
  `SubagentStartHookInput`, `PermissionRequestHookInput`
- **Hook output type constructors**: Added `SyncHookOutput`,
  `AsyncHookOutput`
- **Permission update types**: Added `PermissionRuleValue`,
  `PermissionUpdate`
- **System prompt types**: Added `SystemPromptPreset`,
  `SystemPromptFile`
- **Sandbox types**: Added `SandboxNetworkConfig`,
  `SandboxIgnoreViolations`, `SandboxSettings`

#### Tests

- Added `test-rate-limit-event.R`: rate limit event parsing edge cases
  (5 tests)
- Added `test-buffering.R`: line buffer / split_lines_with_buffer edge
  cases (9 tests)
- Expanded `test-types.R`: hook inputs, hook outputs, permission types,
  system prompt types, sandbox types (20+ new tests)

#### Examples

- Added `00_quick_start.R`: simple getting-started example
- Added `12_filesystem_agents.R`: loading agents from `.claude/agents/`
  via `setting_sources`

## ClaudeAgentSDK 0.1.0 (2026-04-08)

#### Initial Release

- Full R implementation of the Claude Agent SDK mirroring Python SDK
- `ClaudeSDKClient` R6 class for interactive, stateful conversations
- [`claude_run()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/claude_run.md)
  /
  [`claude_query()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/claude_query.md)
  one-shot query functions
- `SubprocessCLITransport` with bidirectional control protocol
- `send_and_wait()` synchronous polling for status queries
- `get_server_info()`, `get_mcp_status()`, `get_context_usage()`
- `AgentDefinition` with all 13 fields (parity with Python SDK)
- Named dict serialization with camelCase conversion for agents
- Session management:
  [`list_sessions()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/list_sessions.md),
  [`get_session_info()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/get_session_info.md),
  [`get_session_messages()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/get_session_messages.md)
- Session mutations:
  [`rename_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/rename_session.md),
  [`tag_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/tag_session.md),
  [`delete_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/delete_session.md),
  [`fork_session()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/fork_session.md)
- Hook system with `HookMatcher` and bidirectional callback protocol
- `can_use_tool` permission callback with
  `PermissionResultAllow`/`PermissionResultDeny`
- Streaming via `include_partial_messages` and `StreamEvent` objects
- Structured output via `output_format` with JSON schema
- `stderr` callback for CLI debug output capture
- 509 unit + integration tests
