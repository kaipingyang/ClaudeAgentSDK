# CRAN policy: tests must not write in the user's home filespace. Session
# helpers (rename/tag/delete/fork, list/get) resolve Claude Code's data under
# CLAUDE_CONFIG_DIR, falling back to ~/.claude. Point it at a temporary
# directory for the whole test run. Only the live CLI tests (skipped on CRAN,
# see helper-live-cli.R) switch back to the real folder.
local({
  options(ClaudeAgentSDK.test_real_config_dir = Sys.getenv("CLAUDE_CONFIG_DIR", NA_character_))
  config_dir <- tempfile("claude-config-")
  dir.create(file.path(config_dir, "projects"), recursive = TRUE, showWarnings = FALSE)
  withr::local_envvar(CLAUDE_CONFIG_DIR = config_dir, .local_envir = testthat::teardown_env())
  withr::defer(unlink(config_dir, recursive = TRUE), envir = testthat::teardown_env())
})
