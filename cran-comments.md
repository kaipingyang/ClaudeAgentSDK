## Resubmission

This is a resubmission. The 0.3.0 submission (13 December 2026) was rejected at
the incoming pretest because four test expectations failed on Windows. The
package code is unchanged; only the tests and DESCRIPTION changed:

1. `test-parity-0.2.193.R`: the test builds project folders about 220
   characters deep, which exceeds the Windows path length limit. It now skips
   when a file cannot be created at that depth.
2. `test-sessions-unit.R`: on the Windows check machine the temporary folder sits
   behind a junction, so `git` reported `D:\d\temp\...` while
   `normalizePath()` gave `D:\temp\...`. The test now accepts the repository
   path in both R's form and `git`'s own form (`git rev-parse --show-toplevel`);
   on Linux and macOS these are identical, so the check is unchanged there.
3. `test-version-check.R`: `file.symlink()` needs extra privileges on Windows.
   The test now skips when a symbolic link cannot be created.
4. "Possibly misspelled words in DESCRIPTION": the Description now spells out
   SDK as "software development kit (SDK)". The Title keeps the acronym, so the
   NOTE still lists it (2:14 in the Title, 6:42 where it is spelled out). Anthropic is the name of the company that publishes
   'Claude Code'; both words are spelled correctly.

Version is bumped to 0.3.1.

Earlier history: the 0.2.0 submission (April 2026) raised two points, both
addressed in 0.3.0: no example or test writes to `~/.claude` (the tests point
`CLAUDE_CONFIG_DIR` at a folder under `tempdir()`, and the session examples use a
throwaway folder under `tempdir()`), and software names are quoted in Title and
Description.

## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new submission.

## Test environments

* Posit Workbench pod: Linux x86_64 (Ubuntu 22.04), R 4.4.3:
  `R CMD check --as-cran`: 1 NOTE ("unable to verify current time"; the build
  machine is offline, the NOTE does not occur on connected check servers).
* win-builder, R-devel (2026-12-12 r91071 ucrt): 1 NOTE (new submission;
  possibly misspelled word SDK, see above).
* R-hub (GitHub Actions), R-devel (2026-12-13):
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
