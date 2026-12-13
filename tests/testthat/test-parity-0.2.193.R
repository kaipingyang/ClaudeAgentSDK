# Parity with Python claude-agent-sdk v0.2.185 – v0.2.193 (plus unreleased
# main fbab8c5): argv `--flag=value` (#1501), sandbox merge (#1500), blank deny
# message (#1504), project-dir ownership (#1503), auto mode unchecked calls
# (#1626), disconnect ends a reading loop (#1635), stop warning (#1620) and
# tolerance of new CLI fields.

new_transport <- function(opts) ClaudeAgentSDK:::SubprocessCLITransport$new(opts)
priv <- function(t) t$.__enclos_env__$private
build_args <- function(opts) priv(new_transport(opts))$build_command()
init_body <- function(opts) priv(new_transport(opts))$build_initialize_body()

# ---------------------------------------------------------------------------
# #1501: option values go out as one `--flag=value` argument
# ---------------------------------------------------------------------------
test_that("value options are single --flag=value arguments", {
  args <- build_args(ClaudeAgentOptions(
    model = "-m", fallback_model = "fb", permission_mode = "plan",
    max_turns = 3, max_budget_usd = 1.5, allowed_tools = c("Read", "Bash"),
    disallowed_tools = "Write", betas = "b1", effort = "high",
    add_dirs = c("-d1", "d2"), permission_prompt_tool_name = "stdio",
    setting_sources = c("user", "project"),
    plugins = list(list(type = "local", path = "-p")),
    task_budget = list(total = 100),
    thinking = list(type = "adaptive", display = "summarized")
  ))
  expect_true(all(c(
    "--model=-m", "--fallback-model=fb", "--permission-mode=plan",
    "--max-turns=3", "--max-budget-usd=1.5", "--allowedTools=Read,Bash",
    "--disallowedTools=Write", "--betas=b1", "--effort=high",
    "--add-dir=-d1", "--add-dir=d2", "--permission-prompt-tool=stdio",
    "--setting-sources=user,project", "--plugin-dir=-p", "--task-budget=100",
    "--thinking=adaptive", "--thinking-display=summarized"
  ) %in% args))
  for (flag in c("--model", "--add-dir", "--permission-mode", "--thinking")) {
    expect_false(flag %in% args)
  }
  # Fixed stream-json values stay two arguments.
  expect_equal(args[which(args == "--output-format") + 1L], "stream-json")
  expect_equal(args[which(args == "--input-format") + 1L], "stream-json")
})

test_that("system prompt variants use the equals form", {
  expect_true("--system-prompt=" %in% build_args(ClaudeAgentOptions()))
  expect_true("--system-prompt=--x" %in%
                build_args(ClaudeAgentOptions(system_prompt = "--x")))
  expect_true("--system-prompt-file=-f.md" %in% build_args(ClaudeAgentOptions(
    system_prompt = list(type = "file", path = "-f.md"))))
  expect_true("--system-prompt=custom text" %in% build_args(ClaudeAgentOptions(
    system_prompt = list(type = "custom", prompt = "custom text"))))
  expect_true("--append-system-prompt=extra" %in% build_args(ClaudeAgentOptions(
    system_prompt = list(type = "preset", preset = "claude_code", append = "extra"))))
})

test_that("tools, thinking budget and json schema use the equals form", {
  expect_true("--tools=" %in% build_args(ClaudeAgentOptions(tools = character(0))))
  expect_true("--tools=Read,Bash" %in% build_args(ClaudeAgentOptions(tools = c("Read", "Bash"))))
  expect_true("--max-thinking-tokens=2048" %in% build_args(ClaudeAgentOptions(
    thinking = list(type = "enabled", budget_tokens = 2048))))
  expect_true("--max-thinking-tokens=512" %in% build_args(ClaudeAgentOptions(max_thinking_tokens = 512)))
  args <- build_args(ClaudeAgentOptions(output_format = list(
    type = "json_schema", schema = list(type = "object"))))
  expect_true('--json-schema={"type":"object"}' %in% args)
})

test_that("--settings stays two arguments and a dash-leading path gets ./", {
  args <- build_args(ClaudeAgentOptions(settings = "-s.json"))
  expect_equal(args[which(args == "--settings") + 1L], "./-s.json")
  args <- build_args(ClaudeAgentOptions(settings = "s.json"))
  expect_equal(args[which(args == "--settings") + 1L], "s.json")
})

test_that("a string mcp config keeps two arguments unless it starts with a dash", {
  args <- build_args(ClaudeAgentOptions(mcp_servers = "cfg.json"))
  expect_equal(args[which(args == "--mcp-config") + 1L], "cfg.json")
  expect_true("--mcp-config=-cfg.json" %in%
                build_args(ClaudeAgentOptions(mcp_servers = "-cfg.json")))
})

test_that("a list value for a single-value option is refused", {
  expect_error(build_args(ClaudeAgentOptions(model = list("a"))), "--model",
               class = "claude_error_cli_connection")
})

# ---------------------------------------------------------------------------
# #1500: sandbox option merges into the settings' sandbox block
# ---------------------------------------------------------------------------
settings_json <- function(opts) {
  args <- build_args(opts)
  jsonlite::fromJSON(args[which(args == "--settings") + 1L], simplifyVector = FALSE)
}

test_that("sandbox merges key by key and combines deny lists", {
  base <- jsonlite::toJSON(list(
    permissions = list(allow = list("Read")),
    sandbox = list(
      enabled = FALSE,
      filesystem = list(denyRead = list("/a", "/b"), allowWrite = list("/w")),
      network = list(allowedDomains = list("x.example"), deniedDomains = list("d1")),
      ripgrep = list(command = "rg", args = list("--a"))
    )
  ), auto_unbox = TRUE)
  out <- settings_json(ClaudeAgentOptions(settings = base, sandbox = list(
    enabled = TRUE,
    filesystem = list(denyRead = list("/b", "/c"), allowWrite = list("/w2")),
    network = list(deniedDomains = list("d2")),
    ripgrep = list(command = "rg2")
  )))
  expect_equal(out$permissions$allow, list("Read"))
  sb <- out$sandbox
  expect_true(sb$enabled)
  expect_equal(sb$filesystem$denyRead, list("/a", "/b", "/c"))
  expect_equal(sb$filesystem$allowWrite, list("/w2"))
  expect_equal(sb$network$deniedDomains, list("d1", "d2"))
  expect_equal(sb$network$allowedDomains, list("x.example"))
  expect_equal(sb$ripgrep, list(command = "rg2"))
})

test_that("sandbox drops disabled filesystem and the settings' proxy ports", {
  base <- jsonlite::toJSON(list(sandbox = list(
    filesystem = list(disabled = TRUE),
    network = list(httpProxyPort = 1, socksProxyPort = 2)
  )), auto_unbox = TRUE)
  out <- settings_json(ClaudeAgentOptions(settings = base, sandbox = list(
    filesystem = list(denyWrite = list("/x")),
    network = list(allowedDomains = list("y.example"))
  )))
  expect_null(out$sandbox$filesystem$disabled)
  expect_null(out$sandbox$network$httpProxyPort)
  expect_null(out$sandbox$network$socksProxyPort)

  kept <- settings_json(ClaudeAgentOptions(settings = base, sandbox = list(
    filesystem = list(disabled = TRUE),
    network = list(allowedDomains = list("y.example"), httpProxyPort = 9)
  )))
  expect_true(kept$sandbox$filesystem$disabled)
  expect_equal(kept$sandbox$network$httpProxyPort, 9)
  expect_null(kept$sandbox$network$socksProxyPort)
})

test_that("sandbox without settings uses extra_args settings and sends one --settings", {
  args <- build_args(ClaudeAgentOptions(
    extra_args = list(settings = '{"model":"m"}'),
    sandbox = list(enabled = TRUE)
  ))
  expect_equal(sum(args == "--settings"), 1L)
  out <- jsonlite::fromJSON(args[which(args == "--settings") + 1L], simplifyVector = FALSE)
  expect_equal(out$model, "m")
  expect_true(out$sandbox$enabled)
})

test_that("settings that cannot be loaded raise without echoing inline JSON", {
  expect_error(build_args(ClaudeAgentOptions(settings = tempfile(fileext = ".json"),
                                             sandbox = list(enabled = TRUE))),
               "Failed to load settings", class = "claude_error_cli_connection")
  err <- tryCatch(build_args(ClaudeAgentOptions(settings = '{"secret": oops}',
                                                sandbox = list(enabled = TRUE))),
                  error = function(e) e)
  expect_s3_class(err, "claude_error_cli_connection")
  expect_false(grepl("secret", conditionMessage(err), fixed = TRUE))
  expect_error(build_args(ClaudeAgentOptions(settings = "[1,2]", sandbox = list(enabled = TRUE))),
               "Failed to load settings", class = "claude_error_cli_connection")
})

# ---------------------------------------------------------------------------
# #1504: a blank deny message names the tool
# ---------------------------------------------------------------------------
test_that("a blank deny message becomes a sentence naming the tool", {
  t <- new_transport(ClaudeAgentOptions(
    can_use_tool = function(tool, input, ctx) PermissionResultDeny(message = "  ")
  ))
  resp <- priv(t)$handle_permission_request(list(tool_name = "Bash", input = list()))
  expect_equal(resp$message, "Permission to use Bash has been denied.")

  t2 <- new_transport(ClaudeAgentOptions(
    can_use_tool = function(tool, input, ctx) PermissionResultDeny(message = "no")
  ))
  expect_equal(priv(t2)$handle_permission_request(list(tool_name = "Bash", input = list()))$message, "no")
})

test_that("deny_tool with a blank message names the tool", {
  sent <- NULL
  transport <- list(
    connect = function() invisible(NULL), disconnect = function() invisible(NULL),
    is_alive = function() TRUE, get_init_result = function() list(),
    get_pending_permission = function(id) list(tool_name = "Write", input = list()),
    resolve_pending_permission = function(id, resp) sent <<- resp
  )
  client <- ClaudeSDKClient$new(transport = transport)
  client$connect()
  client$deny_tool("r1", message = "")
  expect_equal(sent$message, "Permission to use Write has been denied.")
  client$deny_tool("r1", message = "stop")
  expect_equal(sent$message, "stop")
})

# ---------------------------------------------------------------------------
# #1626: ask about tool calls auto mode cannot check
# ---------------------------------------------------------------------------
test_that("ask_when_auto_mode_cannot_check reaches the initialize request", {
  expect_false(ClaudeAgentOptions()$ask_when_auto_mode_cannot_check)
  expect_true(init_body(ClaudeAgentOptions(ask_when_auto_mode_cannot_check = TRUE))$askWhenAutoModeCannotCheck)
  expect_null(init_body(ClaudeAgentOptions())$askWhenAutoModeCannotCheck)
})

test_that("auto_mode_unchecked reaches the permission context and message", {
  seen <- NULL
  t <- new_transport(ClaudeAgentOptions(
    can_use_tool = function(tool, input, ctx) { seen <<- ctx; PermissionResultAllow() }
  ))
  priv(t)$handle_permission_request(list(tool_name = "Bash", input = list(),
                                         auto_mode_unchecked = TRUE))
  expect_true(seen$auto_mode_unchecked)
  priv(t)$handle_permission_request(list(tool_name = "Bash", input = list(),
                                         auto_mode_unchecked = "yes"))
  expect_false(seen$auto_mode_unchecked)
  expect_false(ToolPermissionContext()$auto_mode_unchecked)

  msg <- PermissionRequestMessage("r", "Bash", list(), auto_mode_unchecked = TRUE)
  expect_true(msg$auto_mode_unchecked)
  expect_false(PermissionRequestMessage("r", "Bash", list())$auto_mode_unchecked)
})

# ---------------------------------------------------------------------------
# #1503: a prefix-matched project directory must record this path
# ---------------------------------------------------------------------------
test_that("long-path fallback only returns a directory whose sessions record the path", {
  cfg <- withr::local_tempdir()
  withr::local_envvar(CLAUDE_CONFIG_DIR = cfg)
  projects <- file.path(cfg, "projects")
  long_a <- paste0("/", strrep("a", 220), "/one")
  long_b <- paste0("/", strrep("a", 220), "/two")
  prefix <- substr(ClaudeAgentSDK:::.sanitize_path(long_a), 1L, 200L)
  dir_b <- file.path(projects, paste0(prefix, "-aaaa"))
  dir_a <- file.path(projects, paste0(prefix, "-zzzz"))
  dir.create(dir_b, recursive = TRUE, showWarnings = FALSE)
  dir.create(dir_a, recursive = TRUE, showWarnings = FALSE)
  # The project folders are about 220 characters deep; on Windows that can
  # exceed the path length limit, so skip where such files cannot be written.
  probe <- file.path(dir_a, "probe")
  skip_if_not(isTRUE(suppressWarnings(file.create(probe))),
              "cannot create files under a long path on this system")
  unlink(probe)
  writeLines(jsonlite::toJSON(list(type = "user", cwd = long_b), auto_unbox = TRUE),
             file.path(dir_b, "s1.jsonl"))
  writeLines(c(
    jsonlite::toJSON(list(type = "user", cwd = "/old",
                          message = list(content = list(list(cwd = long_b)))),
                     auto_unbox = TRUE),
    jsonlite::toJSON(list(type = "relocated", relocatedCwd = long_a), auto_unbox = TRUE)
  ), file.path(dir_a, "s2.jsonl"))

  expect_equal(basename(ClaudeAgentSDK:::.find_project_dir(long_a)), basename(dir_a))
  expect_equal(basename(ClaudeAgentSDK:::.find_project_dir(long_b)), basename(dir_b))
  expect_null(ClaudeAgentSDK:::.find_project_dir(paste0("/", strrep("a", 220), "/three")))
})

# ---------------------------------------------------------------------------
# #1635: disconnect ends a loop that is reading messages
# ---------------------------------------------------------------------------
test_that("disconnect during a receive loop ends it without an error", {
  t <- new_transport(ClaudeAgentOptions())
  p <- priv(t)
  # Two lines per read: the second must be dropped after disconnect().
  line <- strrep('{"type":"system","subtype":"status"}\n', 2L)
  alive <- TRUE
  p$proc <- list(
    is_alive = function() alive,
    poll_io = function(timeout) c(output = "ready", error = "timeout"),
    read_output = function(max) line,
    interrupt = function() { alive <<- FALSE; invisible(TRUE) },
    wait = function(timeout) invisible(NULL),
    kill = function() invisible(TRUE)
  )
  n <- 0L
  expect_no_error(coro::loop(for (msg in t$receive_messages()) {
    n <- n + 1L
    if (n == 1L) t$disconnect()
    if (n > 10L) break
  }))
  expect_equal(n, 1L)
})

# ---------------------------------------------------------------------------
# #1620: say so when Claude Code has to be stopped
# ---------------------------------------------------------------------------
test_that("disconnect warns when the CLI is still running after the grace period", {
  t <- new_transport(ClaudeAgentOptions())
  p <- priv(t)
  alive <- TRUE
  p$proc <- list(
    is_alive = function() alive,
    get_pid = function() 4242L,
    interrupt = function() invisible(TRUE),
    wait = function(timeout) invisible(NULL),
    kill = function() { alive <<- FALSE; invisible(TRUE) }
  )
  expect_message(t$disconnect(), "4242.*still running")

  p$proc <- list(
    is_alive = function() FALSE, get_pid = function() 1L,
    interrupt = function() invisible(TRUE), wait = function(timeout) invisible(NULL),
    kill = function() invisible(TRUE)
  )
  expect_no_message(t$disconnect())
})

# ---------------------------------------------------------------------------
# TypeScript SDK: new fields from the CLI are kept, not rejected
# ---------------------------------------------------------------------------
test_that("unknown tool_use_result fields such as notText and part are kept", {
  line <- jsonlite::toJSON(list(
    type = "user",
    message = list(role = "user", content = list(list(
      type = "tool_result", tool_use_id = "t1", content = "x"))),
    tool_use_result = list(type = "text", notText = TRUE,
                           part = list(index = 1, total = 3))
  ), auto_unbox = TRUE)
  msg <- ClaudeAgentSDK:::parse_message(line)
  expect_s3_class(msg, "UserMessage")
  expect_true(msg$tool_use_result$notText)
  expect_equal(msg$tool_use_result$part$total, 3)
})

test_that("a settings file with a BOM, relative to cwd, is merged with the sandbox", {
  dir <- withr::local_tempdir()
  con <- file(file.path(dir, "s.json"), "wb")
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw('{"model":"m"}')), con)
  close(con)
  out <- settings_json(ClaudeAgentOptions(cwd = dir, settings = "s.json",
                                          sandbox = list(enabled = TRUE)))
  expect_equal(out$model, "m")
  expect_true(out$sandbox$enabled)
})
