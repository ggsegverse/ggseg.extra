#' @noRd
wholebrain_run_cortical <- function(
  config,
  dirs,
  projection,
  split,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "Cortical pipeline ({length(split$cortical_labels)} regions)"
    )
  }

  prep <- wholebrain_cortical_inputs(config, dirs, projection, split, opts)

  step1 <- cortical_read_data(
    prep$config,
    prep$dirs,
    prep$name,
    read_fn = function() prep$data,
    step_label = "Reading projected cortical data",
    cache_label = "Cortical step 1",
    # The data is the input here; the atlas name alone made the key constant.
    inputs = prep$data
  )

  hemisphere <- unique(prep$data$hemi)
  hemi_short <- vapply(
    hemisphere,
    hemi_to_short,
    character(1),
    USE.NAMES = FALSE
  )

  atlas <- cortical_project_and_build(
    components = step1$components,
    atlas_name = prep$name,
    hemisphere = hemi_short,
    views = prep$views,
    config = prep$config,
    dirs = prep$dirs,
    start_time = Sys.time()
  )

  atlas
}

#' Assemble the cortical sub-pipeline inputs (data, dirs, config, views)
#' @noRd
wholebrain_cortical_inputs <- function(config, dirs, projection, split, opts) {
  views <- opts$views
  if (is.null(views)) {
    views <- cortical_views()
  }
  check_cortical_views(views)

  source_label <- projection$atlas_data$source_label
  cortical_data <- projection$atlas_data[
    source_label %in% split$cortical_labels | is_context_region(source_label),
  ]
  cortical_data <- cortical_data[,
    c("hemi", "region", "label", "colour", "vertices")
  ]

  cortical_name <- paste0(config$atlas_name, "_cortical")
  cortical_dirs <- setup_atlas_dirs(
    dirs$base,
    atlas_name = "cortical",
    type = "cortical"
  )

  cortical_config <- validate_surface_config(
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage
  )

  list(
    data = cortical_data,
    name = cortical_name,
    dirs = cortical_dirs,
    config = cortical_config,
    views = views
  )
}

#' The lookup table a sub-pipeline is handed
#'
#' Passed as a data frame rather than written to a LUT file. This table is the
#' pipeline handing itself its own input, and a file would refuse what a data
#' frame carries without complaint -- a label with a space in it, as the
#' Neuromorphometrics tables have.
#' @noRd
sub_pipeline_lut <- function(colortable) {
  columns <- c(
    "idx",
    "label",
    "R",
    "G",
    "B",
    "A",
    intersect("hemi", names(colortable)),
    # Dropping `context`/`display` here is what made the pipeline ignore
    # columns it was handed.
    intersect("context", names(colortable)),
    intersect("display", names(colortable))
  )
  lut <- as.data.frame(colortable[, columns, drop = FALSE])
  rownames(lut) <- NULL
  lut
}

#' @noRd
wholebrain_run_subcortical <- function(
  config,
  dirs,
  split,
  colortable,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "Subcortical pipeline ({length(split$subcortical_labels)} regions)"
    )
  }

  subcort_ct <- colortable[
    colortable$label %in% c(split$subcortical_labels, split$context_labels),
  ]

  subcort_ct <- fill_missing_rgb(subcort_ct, "subcort")
  subcort_ct <- reindex_reserved_subcort_idx(subcort_ct, config$verbose)
  subcort_lut <- sub_pipeline_lut(subcort_ct)

  cortical_idx <- colortable$idx[
    colortable$label %in% split$cortical_labels
  ]

  filtered_vol <- as.character(fs::path(dirs$base, "subcort_volume.nii.gz"))
  prepared <- wholebrain_prepare_subcortical_volume(
    input_volume = config$input_volume,
    subcortical_idx = subcort_ct$source_idx,
    cortical_idx = cortical_idx,
    output_file = filtered_vol,
    target_idx = subcort_ct$idx,
    silhouette = config$context$silhouette,
    cortex_subject = config$context$subject,
    verbose = config$verbose
  )
  subcort_lut <- declare_wholebrain_context(
    subcort_lut,
    prepared$context_idx
  )

  subcort_name <- paste0(config$atlas_name, "_subcortical")

  managed <- list(
    input_volume = filtered_vol,
    input_lut = subcort_lut,
    atlas_name = "subcortical",
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage,
    anatomical_space = config$anatomical_space
  )
  atlas <- do.call(
    create_subcortical_from_volume,
    c(managed, opts)
  )

  # ggseg.formats exports no set_atlas_name(); the property validates.
  atlas <- ggseg.formats::set_atlas_name(atlas, subcort_name)
  atlas
}

#' @noRd
wholebrain_run_cerebellar <- function(
  config,
  dirs,
  split,
  colortable,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "Cerebellar pipeline ({length(split$cerebellar_labels)} regions)"
    )
  }

  cer_ct <- colortable[
    colortable$label %in% split$cerebellar_labels,
  ]
  cer_ct <- fill_missing_rgb(cer_ct, "cerebellar")

  cer_lut <- sub_pipeline_lut(cer_ct)

  filtered_vol <- as.character(fs::path(dirs$base, "cerebellar_volume.nii.gz"))
  wholebrain_filter_volume(
    input_volume = config$input_volume,
    keep_idx = cer_ct$idx,
    output_file = filtered_vol
  )
  filtered_vol <- wholebrain_cerebellar_to_suit(filtered_vol, config, dirs)

  cer_name <- paste0(config$atlas_name, "_cerebellar")

  managed <- list(
    input_volume = filtered_vol,
    input_lut = cer_lut,
    atlas_name = cer_name,
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage
  )
  args <- c(managed, opts)
  do.call(create_cerebellar_from_volume, args)
}

#' Build the white matter labels into their own atlas
#'
#' White matter is kept out of the surface projection on purpose -- it is the
#' interior the cortical mantle encloses, so projecting it would fill the
#' sulci the ribbon exists to show. That argument is about drawing it
#' *alongside* the cortex, not about whether it can be drawn at all, and the
#' same volume already carries the labels. This runs them through the
#' subcortical machinery, which is what `create_white_matter_atlas()` wraps.
#' @noRd
wholebrain_run_white_matter <- function(
  config,
  dirs,
  split,
  colortable,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "White matter pipeline ({length(split$white_matter_labels)} regions)"
    )
  }

  wm_ct <- colortable[
    colortable$label %in% c(split$white_matter_labels, split$context_labels),
  ]
  wm_ct <- fill_missing_rgb(wm_ct, "white matter")
  wm_ct <- reindex_reserved_subcort_idx(
    wm_ct,
    config$verbose,
    what = "white matter"
  )
  wm_lut <- sub_pipeline_lut(wm_ct)

  cortical_idx <- colortable$idx[
    colortable$label %in% split$cortical_labels
  ]

  # White matter floats worse than a nucleus does: it has no neighbours in
  # its own atlas to place it against, so it gets the same brain outline
  # step 4 draws behind the subcortical structures.
  filtered_vol <- as.character(
    fs::path(dirs$base, "white_matter_volume.nii.gz")
  )
  prepared <- wholebrain_prepare_subcortical_volume(
    input_volume = config$input_volume,
    subcortical_idx = wm_ct$source_idx,
    cortical_idx = cortical_idx,
    output_file = filtered_vol,
    target_idx = wm_ct$idx,
    silhouette = config$context$silhouette,
    cortex_subject = config$context$subject,
    verbose = config$verbose
  )
  wm_lut <- declare_wholebrain_context(wm_lut, prepared$context_idx)

  wm_name <- paste0(config$atlas_name, "_white_matter")

  managed <- list(
    input_volume = filtered_vol,
    input_lut = wm_lut,
    atlas_name = wm_name,
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage,
    anatomical_space = config$anatomical_space
  )
  do.call(create_white_matter_atlas, c(managed, opts))
}


#' Draw the hippocampus of a whole-brain volume on the unfolded sheet
#'
#' Unlike its four siblings this is not a share of the label split. The
#' hippocampus keeps whatever type the classifier gave it and still appears
#' in that atlas; this draws the same labels a second way, so it reads the
#' whole volume rather than a filtered copy and asks the geometry, not the
#' names, which labels reach the hippocampus.
#'
#' Labels the lookup table declares as context are passed through and
#' skipped by the builder, which is what keeps a backdrop covering the
#' hippocampus from taking the whole sheet.
#'
#' @inheritParams wholebrain_run_cerebellar
#' @return A `ggseg_atlas` of type `hippocampal`.
#' @noRd
wholebrain_run_hippocampal <- function(config, dirs, colortable, opts) {
  if (config$verbose) {
    cli::cli_h2("Hippocampal pipeline")
  }

  # The context rows stay in: dropping them does not drop the labels, it
  # only leaves the builder unable to name them, and an unnamed backdrop
  # takes the sheet as `region_<idx>`.
  hipp_ct <- fill_missing_rgb(colortable, "hippocampal")
  hipp_lut <- sub_pipeline_lut(hipp_ct)

  managed <- list(
    input_volume = config$input_volume,
    input_lut = hipp_lut,
    atlas_name = paste0(config$atlas_name, "_hippocampal"),
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage
  )
  do.call(create_hippocampal_from_volume, c(managed, opts))
}
