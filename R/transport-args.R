# CLI argument and settings helpers for SubprocessCLITransport.
# Mirror subprocess_cli.py in Python claude-agent-sdk (#1501, #1500).

# The text of a flag's value, as it would be as an argument of its own.
# NULL and lists raise: the CLI would get no value or a deparsed list.
.argument_text <- function(flag, value) {
  if (is.null(value)) {
    claude_cli_connection_error(paste0(
      "The value for ", flag, " is NULL. ",
      "Set it to a string or path, or remove the option."
    ))
  }
  if (is.list(value) || length(value) != 1L) {
    claude_cli_connection_error(paste0(
      "The value for ", flag, " is a ",
      if (is.list(value)) "list" else paste0("vector of length ", length(value)),
      ". Set it to a string or path."
    ))
  }
  if (is.character(value)) return(enc2utf8(value))
  if (is.numeric(value)) return(format(value, scientific = FALSE, trim = TRUE, digits = 15))
  as.character(value)
}

# One `--flag=value` argument. For an option the CLI declares with a value,
# everything after the first `=` is that value, even when it is empty, begins
# with dashes or looks like another option.
.flag_with_value <- function(flag, value) {
  paste0(flag, "=", .argument_text(flag, value))
}

# One argument when the value begins with "-" (so the CLI cannot read it as
# an option), otherwise two. Used for extra_args and a string mcp config.
.flag_and_value <- function(flag, value) {
  if (is.list(value) || length(value) > 1L) {
    value <- paste(utils::capture.output(dput(value)), collapse = "")
  }
  text <- .argument_text(flag, value)
  if (startsWith(text, "-")) return(.flag_with_value(flag, text))
  c(flag, text)
}

# ---------------------------------------------------------------------------
# Sandbox merge (#1500)
# ---------------------------------------------------------------------------

# Lists in a sandbox block that the option adds to instead of replacing.
.SANDBOX_COMBINED_LISTS <- c(
  "filesystem.denyRead", "filesystem.denyWrite", "network.deniedDomains",
  "credentials.files", "credentials.envVars"
)

# Nested objects the option replaces whole instead of merging key by key.
.SANDBOX_REPLACED_WHOLE <- c("ripgrep", "network.tlsTerminate")

.is_json_object <- function(x) is.list(x) && !is.null(names(x)) && all(nzchar(names(x)))
.is_json_array  <- function(x) (is.list(x) && is.null(names(x))) || (is.atomic(x) && length(x) != 1L)

# Drop every NULL from the option, at any depth.
.without_null <- function(value) {
  if (!is.list(value)) return(value)
  kept <- Filter(Negate(is.null), value)
  if (!is.null(names(value))) {
    out <- lapply(kept, .without_null)
    names(out) <- names(kept)
    return(out)
  }
  lapply(unname(kept), .without_null)
}

# `base` followed by `option`, dropping repeated strings.
.combine_sandbox_lists <- function(base, option) {
  combined <- list()
  seen <- character(0)
  for (entry in c(as.list(base), as.list(option))) {
    if (is.character(entry) && length(entry) == 1L) {
      if (entry %in% seen) next
      seen <- c(seen, entry)
    }
    combined[[length(combined) + 1L]] <- entry
  }
  combined
}

.merge_sandbox_block <- function(base, option, path = "") {
  merged <- if (.is_json_object(base)) base else list()
  for (key in names(option)) {
    value <- option[[key]]
    key_path <- if (nzchar(path)) paste0(path, ".", key) else key
    existing <- merged[[key]]
    if (key_path %in% .SANDBOX_COMBINED_LISTS &&
        .is_json_array(existing) && .is_json_array(value)) {
      merged[[key]] <- .combine_sandbox_lists(existing, value)
    } else if (.is_json_object(existing) && .is_json_object(value) &&
               !(key_path %in% .SANDBOX_REPLACED_WHOLE)) {
      merged[[key]] <- .merge_sandbox_block(existing, value, key_path)
    } else {
      merged[key] <- list(value)
    }
  }
  merged
}

.merge_sandbox_settings <- function(base, sandbox) {
  option <- .without_null(sandbox)
  merged <- .merge_sandbox_block(base, option)

  option_fs   <- option[["filesystem"]]
  credentials <- option[["credentials"]]
  files <- if (is.list(credentials)) credentials[["files"]] else NULL
  configures_fs <- "filesystem" %in% names(option) || length(files) > 0L
  sets_disabled <- is.list(option_fs) && "disabled" %in% names(option_fs)
  merged_fs <- merged[["filesystem"]]
  # Claude Code would otherwise turn off filesystem isolation and its denies.
  if (configures_fs && !sets_disabled && is.list(merged_fs) &&
      isTRUE(merged_fs[["disabled"]])) {
    merged_fs[["disabled"]] <- NULL
    merged[["filesystem"]] <- merged_fs
  }

  option_net <- option[["network"]]
  merged_net <- merged[["network"]]
  if (.is_json_object(option_net) && .is_json_object(merged_net)) {
    denied <- option_net[["deniedDomains"]]
    # Traffic to the settings' own proxy would otherwise skip these lists.
    if ("allowedDomains" %in% names(option_net) || length(denied) > 0L ||
        isTRUE(option_net[["strictAllowlist"]])) {
      for (port in c("httpProxyPort", "socksProxyPort")) {
        if (!(port %in% names(option_net))) merged_net[[port]] <- NULL
      }
      merged[["network"]] <- merged_net
    }
  }
  merged
}

# Claude Code can put a deny message in an error tool result, and the API
# refuses one with empty content (Python SDK #1504).
.deny_message <- function(message, tool_name) {
  if (is.null(message) || !length(message) || is.na(message[[1L]]) ||
      !nzchar(trimws(message[[1L]]))) {
    return(paste0("Permission to use ", tool_name %||% "this tool", " has been denied."))
  }
  message[[1L]]
}
