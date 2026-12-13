# Tag a session

Appends a `tag` JSONL entry. Pass `NULL` to clear the tag.
[`list_sessions()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/list_sessions.md)
reads the LAST tag — most recent wins. Tags are Unicode-sanitized before
storing.

## Usage

``` r
tag_session(session_id, tag = NULL, directory = NULL)
```

## Arguments

- session_id:

  Character. UUID of the session.

- tag:

  Character or NULL. Tag string, or `NULL` to clear.

- directory:

  Character or NULL. Project directory.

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

tag_session(sid, "experiment")
get_session_info(sid)$tag
#> [1] "experiment"
tag_session(sid, NULL)  # clear the tag

unlink(cfg, recursive = TRUE)
if (is.na(old)) Sys.unsetenv("CLAUDE_CONFIG_DIR") else Sys.setenv(CLAUDE_CONFIG_DIR = old)
```
