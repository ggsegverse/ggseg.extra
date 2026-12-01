# General utilities ----

fsaverage5_nverts <- 10242L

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
  # A factor's integer value is its level index, not its label, so read it
  # as text: factor("2") must mean 2, as "2" does.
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


#' Cross product of two 3D vectors
#' @noRd
cross_product <- function(a, b) {
  c(
    a[2] * b[3] - a[3] * b[2],
    a[3] * b[1] - a[1] * b[3],
    a[1] * b[2] - a[2] * b[1]
  )
}

#' Run a furrr map, muffling future's export warning
#'
#' `plan(multicore)` is left alone. It used to be downgraded to
#' `multisession` because fork is incompatible with chromote, but nothing
#' renders through a headless browser any more, and the downgrade was the
#' whole reason parallelism stopped paying: a `multisession` worker needs its
#' own copy of the volume, which costs more than the projection it computes.
#' @noRd
with_safe_plan <- function(expr) {
  withCallingHandlers(
    force(expr),
    warning = function(w) {
      if (
        grepl(
          "may not be available when loading",
          conditionMessage(w),
          fixed = TRUE
        )
      ) {
        invokeRestart("muffleWarning")
      }
    }
  )
}

#' @noRd
safe_future_pmap <- function(
  .l,
  .f,
  .options = furrr_options(seed = NULL),
  ...
) {
  with_safe_plan(future_pmap(.l, .f, ..., .options = .options))
}

#' @noRd
safe_future_map <- function(
  .x,
  .f,
  .options = furrr_options(seed = NULL),
  ...
) {
  with_safe_plan(future_map(.x, .f, ..., .options = .options))
}

#' @noRd
safe_future_map2 <- function(
  .x,
  .y,
  .f,
  .options = furrr_options(seed = NULL),
  ...
) {
  with_safe_plan(future_map2(.x, .y, .f, ..., .options = .options))
}

mkdir <- function(path, ...) {
  dir.create(path, recursive = TRUE, showWarnings = FALSE, ...)
}


#' @noRd
load_rda <- function(path, envir = parent.frame()) {
  if (!file.exists(path)) {
    cli::cli_abort("Required file not found: {.file {path}}")
  }
  load(path, envir = envir)
}


# Interactive preview ----

is_interactive <- function() rlang::is_interactive()
prompt_user <- function(msg) readline(msg)

#' Preview atlas plots interactively
#'
#' Shows ggseg (2D) and ggseg3d (3D) plots of the atlas one at a time,
#' waiting for user input between each. Only runs in interactive sessions.
#'
#' @param atlas A ggseg_atlas object
#' @return Invisible atlas
#' @importFrom ggseg3d ggseg3d pan_camera set_legend
#' @noRd
preview_atlas <- function(atlas) {
  if (!is_interactive()) {
    return(invisible(atlas))
  }

  payload <- ggseg.formats::atlas_data(atlas)
  has_3d <- !is.null(payload$vertices) || !is.null(payload$meshes)

  if (!has_3d) {
    cli::cli_alert_danger(
      "Atlas malformed and doesn't contain compatible data."
    )
    return(invisible(atlas))
  }

  tryCatch(
    {
      if (ggseg.formats::is_cortical_atlas(atlas)) {
        for (hemi in c("left", "right")) {
          p3d <- ggseg3d::ggseg3d(atlas = atlas, hemisphere = hemi) |>
            ggseg3d::pan_camera(paste(hemi, "lateral")) |>
            ggseg3d::set_legend(show = FALSE)
          print(p3d)
          prompt_user(sprintf("3D %s hemisphere. Press Enter for next", hemi))
        }
      } else {
        p3d <- ggseg3d::ggseg3d(atlas = atlas) |>
          ggseg3d::set_legend(show = FALSE)
        print(p3d)
        prompt_user("3D preview. Press Enter to continue")
      }
    },
    error = function(e) {
      cli::cli_alert_warning("3D preview failed: {conditionMessage(e)}")
    }
  )

  invisible(atlas)
}


# Verbosity control ----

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


#' Make a path absolute the same way on every platform
#'
#' normalizePath() leaves a path that does not exist yet untouched on Unix
#' but makes it absolute on Windows, so a new relative output directory used
#' to stay relative everywhere but Windows.
#'
#' @param path Path, possibly relative or starting with `~`
#' @return Absolute path as a character string
#' @noRd
absolute_path <- function(path) {
  as.character(fs::path_abs(path.expand(path)))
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


# Step data handling ----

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


#' Send a step off to run, recording what it is being built from
#'
#' Written before the step rather than after it because the format stamp is
#' what marks the output complete: a step that dies halfway leaves its files
#' unstamped, and [recomputes_stale_cache()] catches them on the next run
#' whatever the signature says.
#' @noRd
dispatch_step <- function(files, signature, stale = FALSE) {
  if (!is.null(signature) && all(dir.exists(dirname(files)))) {
    record_step_signature(files, signature)
  }
  # `stale` says WHY the step runs: TRUE when a cache existed and was
  # rejected, FALSE when there was nothing to reuse. A step whose own
  # per-item files are reusable needs that difference -- see
  # subcort_resolve_meshes().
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
  missing <- files[!file.exists(files)] # nolint: object_usage_linter
  # nolint start
  cli::cli_abort(c(
    "{step_name} was not run but required files are missing",
    "i" = "Missing: {.path {missing}}",
    "i" = "Include step {step_num} in the steps argument to
      generate these files"
  ))
  # nolint end
}


# Pipeline parameter defaults ----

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


# Atlas validation ----

#' @noRd
warn_if_large_atlas <- function(
  atlas,
  max_vertices = 10000,
  per_region = NULL
) {
  if (is.null(ggseg.formats::atlas_geom(atlas))) {
    return(invisible(NULL))
  }

  n_vertices <- sum(vertices_per_row(ggseg.formats::atlas_sf(atlas)))
  n_regions <- n_atlas_regions(atlas)
  type <- ggseg.formats::atlas_type(atlas)
  per_region <- per_region %||% atlas_vertex_budget(type)
  threshold <- max(max_vertices, per_region * n_regions)

  if (n_vertices > threshold) {
    cli::cli_warn(
      c(
        "Atlas has {.val {n_vertices}} vertices, against a budget of
        {.val {threshold}} for {cli::qty(n_regions)}{n_regions}
        {type} region{?s}.",
        "i" = "A large atlas is slow to plot and makes the package that
        ships it bigger.",
        "i" = "{.code atlas_polish(atlas)} simplifies and smooths it in one
        step."
      ),
      wrap = TRUE
    )
  }

  invisible(NULL)
}


#' Vertices a region may have before an atlas counts as heavy, by atlas type
#'
#' One allowance for every atlas could not work: the geometry types differ in
#' how many vertices a region naturally needs, by about sevenfold. A single
#' `50 * regions` budget therefore fired on 76 of the 109 atlases installed
#' here, including shipped, polished ones -- a warning that fires on seven
#' atlases in ten teaches the reader to ignore warnings, and its advice could
#' not clear it, because polishing a dense subcortical atlas does not bring it
#' under a cortical budget.
#'
#' Measured per-region vertex counts across those 109 atlases:
#'
#' | type        |  n | median |  p90 |  max |
#' |-------------|----|--------|------|------|
#' | cerebellar  | 11 |    225 |  442 |  451 |
#' | cortical    | 55 |    293 |  914 | 6082 |
#' | subcortical | 41 |    646 | 1486 | 3456 |
#' | tract       |  2 |   1675 | 1792 | 1822 |
#'
#' Each budget sits just above its type's 90th percentile, so the warning
#' flags the heaviest tenth of a family rather than the majority of it. That
#' takes the hit rate from 76 of 109 to 9, and the nine are the genuine
#' outliers: `aal3_cortical` at 207k vertices, `schaefer*_100` at 106k, and
#' `yeo7` at 85k for fourteen regions.
#'
#' An unknown type gets the cortical budget, the commonest and the stricter of
#' the two large families.
#' @noRd
atlas_vertex_budget <- function(type) {
  budgets <- c(
    cerebellar = 500L,
    cortical = 1000L,
    subcortical = 1600L,
    tract = 2000L
  )
  if (length(type) != 1L || is.na(type) || !type %in% names(budgets)) {
    return(budgets[["cortical"]])
  }
  budgets[[type]]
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
