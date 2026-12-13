# Create a PermissionRequestMessage

Yielded by the message stream when a `can_use_tool` control request
arrives and no handler (`can_use_tool` / `on_tool_request`) is
configured. The caller must eventually call
[ClaudeSDKClient](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ClaudeSDKClient.md)`$approve_tool()`
or `$deny_tool()` with the `request_id` to unblock the CLI.

## Usage

``` r
PermissionRequestMessage(
  request_id,
  tool_name,
  tool_input,
  tool_use_id = NULL,
  agent_id = NULL,
  suggestions = NULL,
  blocked_path = NULL,
  decision_reason = NULL,
  title = NULL,
  display_name = NULL,
  description = NULL,
  auto_mode_unchecked = FALSE
)
```

## Arguments

- request_id:

  Character. Unique ID for this control request.

- tool_name:

  Character. Name of the tool Claude wants to use.

- tool_input:

  List. Input arguments for the tool.

- tool_use_id:

  Character or NULL.

- agent_id:

  Character or NULL.

- suggestions:

  List or NULL. Permission suggestions from the CLI.

- blocked_path:

  Character or NULL. File path that triggered the request.

- decision_reason:

  Character or NULL. Why the request was triggered.

- title:

  Character or NULL. Full permission prompt sentence.

- display_name:

  Character or NULL. Short noun phrase for the action.

- description:

  Character or NULL. Subtitle for the permission UI.

- auto_mode_unchecked:

  Logical. `TRUE` when auto mode's safety check did not run for this
  call (see
  [`ToolPermissionContext()`](https://kaipingyang.github.io/ClaudeAgentSDK/reference/ToolPermissionContext.md)).

## Value

Object of class `PermissionRequestMessage`.

## Examples

``` r
msg <- PermissionRequestMessage(
  request_id = "req1",
  tool_name  = "Bash",
  tool_input = list(command = "ls /tmp")
)
msg$tool_name
#> [1] "Bash"
```
