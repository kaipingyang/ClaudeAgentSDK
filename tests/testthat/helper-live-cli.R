# Tests that start the real Claude Code CLI. They need its login and write
# session transcripts under the real Claude config folder, so they never run
# on CRAN, and they use the real config folder instead of the temporary one
# set up in setup-isolate-claude-config.R.
skip_if_no_claude <- function(env = parent.frame()) {
  testthat::skip_on_cran()
  tryCatch(find_claude(), error = function(e) testthat::skip("Claude Code CLI not found"))
  real <- getOption("ClaudeAgentSDK.test_real_config_dir", NA_character_)
  withr::local_envvar(CLAUDE_CONFIG_DIR = real, .local_envir = env)
  invisible(TRUE)
}
