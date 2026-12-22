#' Get cleanup setting
#'
#' Returns the cleanup setting from options or environment variable.
#' Controls whether intermediate files are removed after pipeline completion.
#'
#' @param cleanup Optional explicit value. If NULL, reads from options/env.
#' @return Logical TRUE to remove intermediate files
#' @noRd
get_cleanup <- function(cleanup = NULL) {
  get_bool_option(cleanup, "ggseg.extra.cleanup", "GGSEG_EXTRA_CLEANUP", TRUE)
}

#' Get skip_existing setting
#'
#' Whether a step whose cache already exists may reuse it instead of running.
#'
#' Defaults to `FALSE`. A step cache is stamped with
#' [cache_format_version()] -- a format version, not a signature of what it
#' was built from -- so reusing one says the cache was written by this
#' ggseg.extra, and nothing about whether the volume or lookup table has
#' changed since. Defaulting to reuse therefore meant a changed input could
#' yield an atlas built from the old one, with nothing said. Running the step
#' costs time; reusing it can cost correctness, so the default is the
#' expensive one and reuse is asked for.
#'
#' Resuming an interrupted run still works: pass `skip_existing = TRUE`, or
#' exclude the finished steps from `steps`, which reuses their cache because
#' they were not requested.
#'
#' @param skip_existing Optional explicit value.
#'   If NULL, reads from options/env.
#' @return Logical, `TRUE` to reuse an existing cache.
#' @noRd
get_skip_existing <- function(skip_existing = NULL) {
  get_bool_option(
    skip_existing,
    "ggseg.extra.skip_existing",
    "GGSEG_EXTRA_SKIP_EXISTING",
    FALSE
  )
}

#' Get the polygon coverage threshold for a freshly built atlas
#'
#' The share of `core` labels that must carry 2D geometry before
#' [check_atlas_coverage()] speaks up. This used to live in ggseg.formats as a
#' hard gate on every atlas, which made the legitimate act of narrowing a
#' finished atlas to one view invalid: filtering views thins the geometry while
#' `core` stays whole, and no single anatomical slice holds every structure.
#' Coverage is a statement about a *build*, so it belongs at build time, where
#' the author can still go back and fix the input.
#'
#' @param min_coverage Optional explicit value. If NULL, reads from
#'   options/env.
#' @return A numeric scalar between 0 and 1.
#' @noRd
get_min_coverage <- function(min_coverage = NULL, call = rlang::caller_env()) {
  value <- get_numeric_option(
    min_coverage,
    "ggseg.extra.min_coverage",
    "GGSEG_EXTRA_MIN_COVERAGE",
    0.8
  )
  check_share(value, "min_coverage", call = call)
  value
}

#' Helper to get numeric option with fallback
#'
#' Unparseable values are passed through as `NA` rather than silently falling
#' back to the default, so the caller can say which channel was wrong.
#' @noRd
get_numeric_option <- function(explicit, option_name, env_name, default) {
  if (!is.null(explicit)) {
    return(coerce_numeric(explicit))
  }

  opt <- getOption(option_name)
  if (!is.null(opt)) {
    return(coerce_numeric(opt))
  }

  env <- Sys.getenv(env_name, unset = NA)
  if (!is.na(env) && nzchar(env)) {
    return(coerce_numeric(env))
  }

  default
}

#' @noRd
coerce_numeric <- function(x) {
  if (is.numeric(x)) {
    return(x)
  }
  if (is.character(x) && length(x) == 1L) {
    return(suppressWarnings(as.numeric(x)))
  }
  NA_real_
}

#' Helper to get boolean option with fallback
#' @noRd
get_bool_option <- function(explicit, option_name, env_name, default) {
  if (!is.null(explicit)) {
    return(coerce_bool(explicit))
  }

  opt <- getOption(option_name)
  if (!is.null(opt)) {
    return(coerce_bool(opt))
  }

  env <- Sys.getenv(env_name, unset = NA)
  if (!is.na(env)) {
    return(coerce_bool(env))
  }

  default
}

#' Match a spelled-out boolean string, returning `NA` for anything else
#'
#' Numeric strings like `"0"`/`"1"` deliberately return `NA` so callers that
#' also accept numbers (e.g. [as_verbosity()]) route them through their own
#' numeric handling instead.
#' @noRd
match_bool_word <- function(x) {
  word <- tolower(trimws(as.character(x)))
  if (word %in% c("true", "yes", "on")) {
    return(TRUE)
  }
  if (word %in% c("false", "no", "off")) {
    return(FALSE)
  }
  NA
}

#' Coerce a value to a single logical, accepting common string spellings
#'
#' Applied uniformly to the explicit, option, and environment-variable
#' channels so `"yes"`, `"1"`, and `TRUE` mean the same thing however they
#' are supplied. Unrecognised strings are `FALSE` rather than `NA`, so a
#' downstream `if ()` never errors on a stray option value.
#' @noRd
coerce_bool <- function(x) {
  if (is.logical(x)) {
    return(isTRUE(x))
  }
  tolower(trimws(as.character(x))) %in% c("true", "1", "yes", "on")
}

#' Helper to get string option with fallback
#' @noRd
get_string_option <- function(explicit, option_name, env_name, default) {
  if (!is.null(explicit)) {
    return(as.character(explicit))
  }

  opt <- getOption(option_name)
  if (!is.null(opt)) {
    return(as.character(opt))
  }

  env <- Sys.getenv(env_name, unset = NA)
  if (!is.na(env) && nzchar(env)) {
    return(env)
  }

  default
}

#' Get output_dir setting
#'
#' Returns the output directory from options or environment variable.
#' Used as default output directory for atlas creation pipelines.
#'
#' @param output_dir Optional explicit value. If NULL, reads from options/env.
#' @return Character path to output directory
#' @noRd
get_output_dir <- function(output_dir = NULL) {
  get_string_option(
    output_dir,
    "ggseg.extra.output_dir",
    "GGSEG_EXTRA_OUTPUT_DIR",
    tempdir(check = TRUE)
  )
}
