#' Load or run a pipeline step
#'
#' Handles the logic for loading cached data or running a step:
#' - If the cached files were written by an older ggseg.extra, recompute when
#'   the step was requested and abort with the step to rerun when it was not
#' - If skip_existing and files exist, load and return data
#' - If step is in steps list, return NULL to signal step should run
#' - If step not in steps and files don't exist, throw error
#'
#' @param step_num Integer step number
#' @param steps Integer vector of steps to run
#' @param files Character vector of file paths that must exist
#' @param skip_existing Logical, try to load existing files first
#' @param step_name Human-readable step name for error messages
#'
#' @return List with loaded data if files exist and should be skipped,
#'   NULL if step should run, or throws error if files missing
#' @noRd
load_or_run_step <- function(
  step_num,
  steps,
  files,
  skip_existing,
  step_name = cli::format_inline("Step {step_num}"),
  signature = NULL
) {
  files_exist <- all(file.exists(files))
  step_requested <- step_num %in% steps

  reuses_cache <- files_exist && (skip_existing || !step_requested)

  recompute <- reuses_cache &&
    (recomputes_stale_cache(files, step_num, step_name, step_requested) ||
      recomputes_changed_inputs(
        files,
        signature,
        step_num,
        step_name,
        step_requested
      ))

  if (recompute) {
    return(dispatch_step(files, signature, stale = TRUE))
  }

  if (files_exist && skip_existing) {
    warn_unverified_reuse(step_name)
    return(list(run = FALSE, data = read_step_cache(files), stale = FALSE))
  }

  if (step_requested) {
    return(dispatch_step(files, signature))
  }

  if (!files_exist) {
    abort_missing_step_files(files, step_num, step_name)
  }

  warn_unverified_reuse(step_name)
  list(run = FALSE, data = read_step_cache(files), stale = FALSE)
}

#' Say that a step's cached output was reused without being re-checked
#'
#' A step cache carries [cache_format_version()], which says it was written by
#' this ggseg.extra and nothing about what it was built from. So reuse is
#' always reuse-on-trust: if the volume or lookup table has changed since, the
#' atlas is built from the old one.
#'
#' Reported for both ways a cache is reused -- `skip_existing`, and a step left
#' out of `steps` -- because the exposure is the same either way, and the
#' second is how the documented two-phase workflow continues a build. Not
#' gated on `verbose`: which data an atlas was built from is not progress
#' chatter.
#' @noRd
warn_unverified_reuse <- function(step_name) {
  cli::cli_warn(
    c(
      "{step_name}: reused cached output without checking it against the
      current inputs.",
      "i" = "The cache records which ggseg.extra wrote it, not what it was
      built from. If the volume or lookup table has changed, rerun this step
      to rebuild it."
    ),
    wrap = TRUE
  )
  invisible(NULL)
}

#' Whether a step's cache must be recomputed rather than reused
#'
#' Aborts instead when the step was not requested: the alternatives are
#' reusing output this ggseg.extra cannot vouch for, or silently running
#' work the caller excluded.
#' @noRd
recomputes_stale_cache <- function(files, step_num, step_name, step_requested) {
  stale <- stale_cache_files(files)
  if (length(stale) == 0L) {
    return(FALSE)
  }
  if (!step_requested) {
    check_cache_current(stale, step_rerun_remedy(step_num))
  }
  cli::cli_alert_info(
    "{step_name}: cached output predates this ggseg.extra; recomputing."
  )
  TRUE
}

#' Send a step off to run, holding what it is being built from
#'
#' The signature is held in memory rather than written now: a step that is
#' interrupted has written nothing, and provenance on disk for work that did
#' not happen is what let an interrupted rebuild be reused. It reaches the
#' manifest from [stamp_cache_files()], once the output exists.
#' @noRd
dispatch_step <- function(files, signature, stale = FALSE) {
  hold_step_signature(files, signature)
  # `stale` says WHY the step runs, not whether it must.
  list(run = TRUE, data = NULL, stale = stale)
}

#' Whether a step's cache was built from something other than this run's input
#'
#' The mirror of [recomputes_stale_cache()] for inputs rather than format.
#' Aborts instead when the step was not requested, for the same reason: the
#' alternatives are building the atlas from the wrong thing, or silently
#' running work the caller left out.
#' @noRd
recomputes_changed_inputs <- function(
  files,
  signature,
  step_num,
  step_name,
  step_requested
) {
  if (is.null(signature) || step_cache_matches(files, signature)) {
    return(FALSE)
  }
  if (!step_requested) {
    cli::cli_abort(c(
      "{step_name}: the cache was built from different inputs.",
      "i" = "Rerun this step, or include it in {.arg steps}."
    ))
  }
  cli::cli_alert_info(
    "{step_name}: inputs changed since the cache was written; recomputing."
  )
  TRUE
}

#' Read a step's cached files, named by the file they came from
#' @noRd
read_step_cache <- function(files) {
  data <- lapply(files, readRDS)
  names(data) <- basename(files)
  data
}

#' @noRd
abort_missing_step_files <- function(files, step_num, step_name) {
  missing <- files[!file.exists(files)] # nolint: object_usage_linter.
  # nolint start
  cli::cli_abort(c(
    "{step_name} was not run but required files are missing",
    "i" = "Missing: {.path {missing}}",
    "i" = "Include step {step_num} in the steps argument to
      generate these files"
  ))
  # nolint end
}

#' Empty a step's working directory before it is rebuilt
#'
#' Only for a step whose cache was rejected: its per-item files were built
#' from inputs this run does not use, and the step's own `skip_existing`
#' would otherwise read them back by name.
#' @noRd
clear_step_dir <- function(dir, verbose = get_verbose()) {
  if (is.null(dir) || !dir.exists(dir)) {
    return(invisible(FALSE))
  }
  existing <- list.files(dir, full.names = TRUE)
  if (length(existing) == 0L) {
    return(invisible(FALSE))
  }
  if (verbose) {
    cli::cli_alert_info(
      "Clearing {length(existing)} file{?s} built from the previous inputs."
    )
  }
  unlink(existing, recursive = TRUE, force = TRUE)
  invisible(TRUE)
}
