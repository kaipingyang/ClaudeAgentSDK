## Resubmission

This is a resubmission of ClaudeAgentSDK (previous submission: 0.2.0, April 2026).
The earlier review raised two points; both are addressed:

1. **Writing to `~/.claude`.** No example or test reads or writes the user's home
   filespace any more:
   - The test suite points `CLAUDE_CONFIG_DIR` at a directory under `tempdir()`
     for the whole run (`tests/testthat/setup-isolate-claude-config.R`), and a
     test checks that the resolved config directory is not under the home folder.
   - The examples of `rename_session()`, `tag_session()`, `delete_session()` and
     `fork_session()` build a throwaway config folder under `tempdir()`, run
     against it, and remove it again.
   - Tests that start the Claude Code CLI are skipped on CRAN.
   - The package never downloads or installs the CLI; when it is missing,
     functions that need it stop with an install hint.
   The session mutation functions only modify files when a user calls them
   explicitly; the package never writes anything on load.

2. **Spelling in DESCRIPTION.** Software names are quoted ('Claude Code', 'JSON',
   'Shiny', 'claude-agent-sdk', 'subprocess'), and the Title now quotes
   'Claude Code' as well.

## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new submission (the earlier 0.2.0 submission was not accepted).

The offline build machine also reports "checking for future file timestamps ...
NOTE: unable to verify current time"; it does not occur on connected check
servers.

## Test environments

* Local: Linux x86_64 (Ubuntu 22.04), R 4.4.3: `R CMD check --as-cran`
* R-hub (GitHub Actions), R-devel (2026-12-11/12):
  - linux (Ubuntu, R-devel): OK
  - windows (Windows Server, R-devel UCRT): OK
  - macos-arm64 (macOS, Apple silicon, R-devel): OK

## SystemRequirements: Claude Code CLI

The package drives the Claude Code command-line tool (`claude`, >= 2.0.0),
published by Anthropic, as a subprocess. It is declared in `SystemRequirements`.

* The CLI is proprietary software from Anthropic. Installing it is free; calling
  the model requires an Anthropic account with a subscription or API credits.
  This is comparable to packages on CRAN that drive other external commercial
  tools.
* Without the CLI the package still installs, loads and passes its unit tests.
  Functions that need the CLI stop with an informative error from
  `find_claude()`. Examples that start the CLI and call the model are wrapped in
  `\dontrun{}` with a comment saying so; all other examples run.
* The package is an unofficial community port of the Python `claude-agent-sdk`
  and is not affiliated with or endorsed by Anthropic (stated in Description).

## Reverse dependencies

None (new package).
