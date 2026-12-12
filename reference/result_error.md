# Build a ResultError condition from a terminal error ResultMessage

Mirrors the Python SDK's `ResultError` (v0.2.140): a process error
carrying the structured terminal payload (`subtype`, `errors`, `result`,
`api_error_status`, `terminal_reason`, `session_id`). Returned, not
signalled; use `stop(cond)`. Unlike Python, the SDK does not raise it
automatically on process exit: R clients receive the error
`ResultMessage` itself and can convert it.

## Usage

``` r
result_error(result, exit_code = NULL, stderr = NULL)
```

## Arguments

- result:

  A `ResultMessage` with `is_error = TRUE`.

- exit_code, stderr:

  Optional process exit details.

## Value

A condition of class `claude_result_error` (also
`claude_process_error`).
