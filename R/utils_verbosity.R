#' Coerce a value to a verbosity level
#'
#' Converts logical, numeric, or character input to an integer verbosity
#' level: `0L` (silent), `1L` (standard), or `2L` (debug).
#'
#' @param x Value to coerce. Logical `FALSE` becomes `0L`, `TRUE` becomes
#'   `1L`. A number above 2 is capped at `2L`. Anything else - a negative
#'   number, an unrecognised string, `NA`, `NULL`, or a value that is not
#'   length 1 - falls back to the default `1L`.
#' @return Integer `0L`, `1L`, or `2L`
#' @export
#' @examples
#' as_verbosity(FALSE)
#' as_verbosity(TRUE)
#' as_verbosity(2)
as_verbosity <- function(x) {
  if (length(x) != 1L) {
    return(1L)
  }
  if (is.logical(x) && !is.na(x)) {
    return(as.integer(x))
  }
  # A factor's integer value is its level index: factor("2") must mean 2.
  if (is.factor(x)) {
    x <- as.character(x)
  }
  word_bool <- if (is.character(x)) match_bool_word(x) else NA
  if (!is.na(word_bool)) {
    return(as.integer(word_bool))
  }
  clamp_verbosity(suppressWarnings(as.integer(x)))
}

#' Get verbose setting
#'
#' Returns the verbosity level from option, environment variable, or default.
#' Checks in order: `ggseg.extra.verbose` option, `GGSEG_EXTRA_VERBOSE` env var,
#' then defaults to `1L`.
#'
#' Verbosity levels:
#' - `0` — Silent: no console output
#' - `1` — Standard (default): pipeline progress and step summaries
#' - `2` — Debug: includes FreeSurfer command output
#'
#' Logical values are accepted for backward compatibility
#' (`FALSE` = 0, `TRUE` = 1).
#'
#' @param verbose Optional explicit level, which wins over the option and the
#'   environment variable. `NULL`, the default, consults those instead.
#' @return Integer `0L`, `1L`, or `2L`
#' @export
#' @examples
#' get_verbose()
#' get_verbose(2)
#'
#' # The option is read when no explicit level is given. options() returns
#' # the previous value, so the caller's setting can be put back; resetting
#' # to NULL instead would discard it.
#' old <- options(ggseg.extra.verbose = 0)
#' get_verbose()
#' options(old)
get_verbose <- function(verbose = NULL) {
  if (!is.null(verbose)) {
    return(as_verbosity(verbose))
  }
  val <- getOption("ggseg.extra.verbose")
  if (!is.null(val)) {
    return(as_verbosity(val))
  }
  env <- Sys.getenv("GGSEG_EXTRA_VERBOSE", unset = NA)
  if (!is.na(env)) {
    return(as_verbosity(env))
  }
  1L
}

#' Hold a parsed verbosity to 0-2, falling back to the default
#' @noRd
clamp_verbosity <- function(n) {
  if (is.na(n) || n < 0L) {
    return(1L)
  }
  min(n, 2L)
}

#' Log elapsed pipeline time
#'
#' @param start_time POSIXct start time
#' @return Invisible NULL, called for side effect
#' @noRd
log_elapsed <- function(start_time) {
  seconds <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))
  duration <- format_duration(seconds) # nolint: object_usage_linter.
  cli::cli_alert_info("Pipeline completed {.timestamp {duration}}")
}

#' Format a duration the way cli formats progress step timings
#'
#' cli keeps its own formatter internal, so this mirrors it: milliseconds
#' under a second, one decimal under a minute, then whole units with zero
#' units left out.
#'
#' @param seconds Non-negative number of seconds
#' @return Character duration such as "40ms", "2.5s" or "1h 2m 5s"
#' @noRd
format_duration <- function(seconds) {
  if (seconds < 1) {
    return(paste0(round(seconds * 1000), "ms"))
  }
  if (seconds < 60) {
    return(paste0(round(seconds, 1), "s"))
  }
  seconds <- round(seconds)
  units <- c(
    d = seconds %/% 86400,
    h = seconds %% 86400 %/% 3600,
    m = seconds %% 3600 %/% 60,
    s = seconds %% 60
  )
  units <- units[units > 0]
  paste0(units, names(units), collapse = " ")
}
