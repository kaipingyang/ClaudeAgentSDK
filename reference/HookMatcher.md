# Create a HookMatcher

Pairs a tool/event matcher with a list of hook callback functions.
Mirrors Python's `HookMatcher` dataclass in `types.py`.

## Usage

``` r
HookMatcher(matcher = NULL, hooks = list(), timeout = NULL, on_failure = NULL)
```

## Arguments

- matcher:

  Character or NULL. Tool name or pattern to match (e.g., `"Bash"`,
  `"Write"`). Pass `NULL` to match all events.

- hooks:

  List of functions. Each function has signature
  `function(input_data, tool_use_id, context)` and returns a named list.

- timeout:

  Integer or NULL. Timeout in milliseconds for each hook call.

- on_failure:

  `"block"`, `"continue"` or NULL. With `"block"` the action is blocked
  when a callback errors or returns NULL; the CLI must support it
  (checked at connect). NULL/`"continue"` treats failure as no decision.

## Value

Object of class `HookMatcher`.

## Examples

``` r
hm <- HookMatcher(
  matcher = "Bash",
  hooks   = list(function(input, id, ctx) list(continue_ = TRUE))
)
hm$matcher
#> [1] "Bash"
```
