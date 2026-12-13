# Rename a session

Appends a `custom-title` JSONL entry to the session file.
[`list_sessions()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/list_sessions.md)
reads the LAST custom-title from the tail, so repeated calls are safe —
most recent wins.

## Usage

``` r
rename_session(session_id, title, directory = NULL)
```

## Arguments

- session_id:

  Character. UUID of the session.

- title:

  Character. New title. Leading/trailing whitespace is stripped; must be
  non-empty after stripping.

- directory:

  Character or NULL. Project directory (same semantics as
  `list_sessions(directory = ...)`). When `NULL`, all project
  directories are searched.

## Value

Invisibly `NULL`.

## Examples

``` r
# Works on a throwaway Claude config folder, so ~/.claude is never touched.
old <- Sys.getenv("CLAUDE_CONFIG_DIR", unset = NA)
cfg <- tempfile("claude-config-")
Sys.setenv(CLAUDE_CONFIG_DIR = cfg)
proj <- file.path(cfg, "projects", "-tmp-demo")
dir.create(proj, recursive = TRUE)
sid <- "1b4e28ba-2fa1-4d3b-a3f5-ef19b5a7633b"
u1 <- "6a1f0c2e-0d1b-4c4e-9a52-1b2c3d4e5f60"
writeLines(c(
  paste0('{"type":"user","uuid":"', u1, '","sessionId":"', sid,
         '","parentUuid":null,"message":{"role":"user","content":"hello"}}'),
  paste0('{"type":"assistant","uuid":"7b2e1d3f-1e2c-4d5f-8b63-2c3d4e5f6071",',
         '"sessionId":"', sid, '","parentUuid":"', u1, '","message":',
         '{"role":"assistant","content":[{"type":"text","text":"hi"}],"model":"m"}}')
), file.path(proj, paste0(sid, ".jsonl")))

rename_session(sid, "My renamed session")
get_session_info(sid)$custom_title
#> [1] "My renamed session"

unlink(cfg, recursive = TRUE)
if (is.na(old)) Sys.unsetenv("CLAUDE_CONFIG_DIR") else Sys.setenv(CLAUDE_CONFIG_DIR = old)
```
