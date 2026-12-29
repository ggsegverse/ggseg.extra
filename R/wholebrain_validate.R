# nolint start: object_name_linter.
# 3/42 cortex, 7/8/46/47 cerebellum, 16 brainstem.
SUBCORT_RESERVED_IDX <- c(3L, 7L, 8L, 16L, 42L, 46L, 47L)

SUB_PIPELINE_MANAGED_ARGS <- c(
  "anatomical_space",
  "input_volume",
  "input_lut",
  "atlas_name",
  "output_dir",
  "verbose",
  "cleanup",
  "skip_existing",
  "min_coverage"
)

CORTICAL_ALLOWED_ARGS <- "views"

WHOLEBRAIN_CEREBELLAR_SPACES <- c(
  "suit",
  "MNI152NLin6AsymC",
  "MNI152NLin2009cSymC"
)
# nolint end

#' Validate every sub-pipeline opts list for the wholebrain pipeline
#' @noRd
validate_wholebrain_opts <- function(
  cortical_opts,
  subcortical_opts,
  cerebellar_opts,
  white_matter_opts,
  hippocampal_opts = list()
) {
  allowed <- function(fn) {
    setdiff(names(formals(fn)), c(SUB_PIPELINE_MANAGED_ARGS, "..."))
  }

  list(
    cortical = validate_pipeline_opts(
      cortical_opts,
      "cortical_opts",
      CORTICAL_ALLOWED_ARGS
    ),
    subcortical = validate_pipeline_opts(
      subcortical_opts,
      "subcortical_opts",
      allowed(create_subcortical_from_volume)
    ),
    cerebellar = validate_pipeline_opts(
      cerebellar_opts,
      "cerebellar_opts",
      allowed(create_cerebellar_from_volume)
    ),
    white_matter = validate_pipeline_opts(
      white_matter_opts,
      "white_matter_opts",
      allowed(create_white_matter_atlas)
    ),
    hippocampal = validate_pipeline_opts(
      hippocampal_opts,
      "hippocampal_opts",
      allowed(create_hippocampal_from_volume)
    )
  )
}

#' Validate a named-list of extra arguments for a sub-pipeline
#'
#' @param opts User-supplied list.
#' @param pipeline One of "cortical", "subcortical", "cerebellar"; used in
#'   error messages.
#' @param allowed Character vector of permitted entry names.
#' @return Validated list (empty list if `opts` was NULL or empty).
#' @noRd
validate_pipeline_opts <- function(opts, arg_name, allowed) {
  if (is.null(opts)) {
    return(list())
  }
  if (!is.list(opts)) {
    cli::cli_abort(
      "{.arg {arg_name}} must be a named list, not {.cls {class(opts)}}"
    )
  }
  if (length(opts) == 0L) {
    return(list())
  }
  if (is.null(names(opts)) || !all(nzchar(names(opts)))) {
    cli::cli_abort("All entries in {.arg {arg_name}} must be named")
  }
  dupes <- names(opts)[duplicated(names(opts))]
  if (length(dupes)) {
    cli::cli_abort(
      "Duplicate {.arg {arg_name}} name{?s}: {.val {dupes}}"
    )
  }
  invalid <- setdiff(names(opts), allowed)
  if (length(invalid)) {
    cli::cli_abort(c(
      "Unknown {.arg {arg_name}} entr{?y/ies}: {.val {invalid}}",
      "i" = "Allowed: {.val {allowed}}"
    ))
  }
  opts
}

#' @noRd
validate_wholebrain_config <- function(
  input_volume,
  input_lut,
  atlas_name,
  output_dir,
  projfrac,
  projfrac_range,
  subject,
  registration,
  min_vertices,
  verbose,
  cleanup,
  skip_existing,
  steps,
  cerebellar_space = "suit",
  context = WHOLEBRAIN_CONTEXT_DEFAULTS,
  anatomical_space = NULL,
  min_coverage = NULL
) {
  config <- resolve_common_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    steps,
    max_step = 6L,
    min_coverage = min_coverage
  )

  check_fs(abort = TRUE)

  if (!file.exists(input_volume)) {
    cli::cli_abort("Volume file not found: {.path {input_volume}}")
  }
  if (
    !is.null(input_lut) && is.character(input_lut) && !file.exists(input_lut)
  ) {
    cli::cli_abort("Color lookup table not found: {.path {input_lut}}")
  }
  lut <- if (is.character(input_lut)) read_lut(input_lut) else input_lut
  check_lut_type(lut)
  check_lut_hemi(lut)
  check_lut_label_collisions(lut)

  validate_registration(registration, subject, input_volume)

  config$output_dir <- absolute_path(config$output_dir)

  if (is.null(atlas_name)) {
    atlas_name <- basename(input_volume)
    atlas_name <- sub(
      "\\.(nii\\.gz|nii|mgz)$",
      "",
      atlas_name,
      ignore.case = TRUE
    )
  }

  config$input_volume <- input_volume
  config$input_lut <- input_lut
  config$lut <- lut
  config$atlas_name <- atlas_name
  config$projfrac <- projfrac
  config$projfrac_range <- projfrac_range
  config$subject <- subject
  config$registration <- registration
  config$min_vertices <- as.integer(min_vertices)
  config$cerebellar_space <- match.arg(
    cerebellar_space,
    WHOLEBRAIN_CEREBELLAR_SPACES
  )
  config$context <- validate_context_opts(context)
  config$anatomical_space <- anatomical_space
  config
}

#' Check the resolved `context_opts` entries
#' @noRd
validate_context_opts <- function(context) {
  context$silhouette <- rlang::arg_match0(
    context$silhouette,
    WHOLEBRAIN_SILHOUETTES,
    arg_nm = "context_opts$silhouette"
  )
  if (!rlang::is_string(context$subject)) {
    cli::cli_abort(
      "{.code context_opts$subject} must be a single FreeSurfer subject name."
    )
  }
  context
}
