#' Resolve config for the surface-based pipelines
#'
#' Shared by the cortical and cerebellar builders, which both run two steps and
#' support refinement smoothing.
#' @noRd
validate_surface_config <- function(
  output_dir,
  verbose,
  cleanup,
  skip_existing,
  min_coverage = NULL
) {
  resolve_common_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    steps = NULL,
    max_step = 2L,
    min_coverage = min_coverage
  )
}

#' @noRd
resolve_common_config <- function(
  output_dir,
  verbose,
  cleanup,
  skip_existing,
  steps,
  max_step,
  min_coverage = NULL
) {
  list(
    output_dir = get_output_dir(output_dir),
    verbose = get_verbose(verbose),
    cleanup = get_cleanup(cleanup),
    skip_existing = get_skip_existing(skip_existing),
    steps = validate_steps(steps, max_step),
    max_step = max_step,
    min_coverage = get_min_coverage(min_coverage)
  )
}

#' Did the caller stop short of the pipeline's last step?
#'
#' A run that stops early is a run whose cache is the input to the next one.
#' @noRd
run_stopped_early <- function(config) {
  !is.null(config$max_step) && max(config$steps) < config$max_step
}

#' Resolve and bounds-check the `steps` argument
#'
#' `steps` was only ever used to pick a default, so a value above the last
#' step ran nothing and reported success. Checking it here costs nothing and
#' turns a silent no-op into an error that names the steps there are.
#' @noRd
validate_steps <- function(steps, max_step) {
  if (is.null(steps)) {
    return(seq_len(max_step))
  }
  if (!all_whole_in_range(steps, 1L, max_step)) {
    cli::cli_abort(c(
      "{.arg steps} must be whole numbers between 1 and {max_step}.",
      "x" = "Got {.val {steps}}."
    ))
  }
  as.integer(steps)
}

#' Whether every element is a whole number within `[lo, hi]`
#'
#' Checked before any coercion: `as.integer()` makes a fractional step
#' whole, so validating afterwards accepts the typo it was meant to catch.
#' @noRd
all_whole_in_range <- function(x, lo, hi) {
  if (!is.numeric(x) || length(x) == 0L || anyNA(x)) {
    return(FALSE)
  }
  all(x == trunc(x) & x >= lo & x <= hi)
}

#' Validate a grouped-argument list and fill it out with its defaults
#' @noRd
resolve_opts <- function(opts, arg_name, defaults) {
  opts <- validate_pipeline_opts(opts, arg_name, names(defaults))
  utils::modifyList(defaults, opts)
}
