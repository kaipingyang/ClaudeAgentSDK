# Fork a session

Copies transcript messages from the source session into a new JSONL file
with fresh UUIDs, preserving the `parentUuid` chain. Supports
`up_to_message_id` for branching from a specific point.

## Usage

``` r
fork_session(
  session_id,
  directory = NULL,
  up_to_message_id = NULL,
  title = NULL
)
```

## Arguments

- session_id:

  Character. UUID of the source session.

- directory:

  Character or NULL. Project directory.

- up_to_message_id:

  Character or NULL. Slice transcript up to this message UUID
  (inclusive). `NULL` copies the full transcript.

- title:

  Character or NULL. Custom title for the fork. If `NULL`, derives title
  from the original + " (fork)".

## Value

A `ForkSessionResult` object with a `session_id` field.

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

fork <- fork_session(sid, title = "Forked copy")
fork$session_id
#> [1] "03efa1a2-d8d5-4a86-9fb4-450895fe099f"
length(list_sessions())
#> [1] 2

unlink(cfg, recursive = TRUE)
if (is.na(old)) Sys.unsetenv("CLAUDE_CONFIG_DIR") else Sys.setenv(CLAUDE_CONFIG_DIR = old)
```
