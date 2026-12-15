# White matter tract atlas creation ----

#' Create brain atlas from white matter tracts
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Turn tractography streamlines into a brain atlas where each tract is
#' rendered as a 3D tube. The function computes a centerline from the
#' streamlines and generates a tube mesh around it.
#'
#' You can provide tract data in several formats: TRK files from TrackVis,
#' TCK files from MRtrix, or coordinate matrices directly in R. The function
#' reads the streamlines, extracts a representative centerline (by averaging
#' or selecting the medoid), and builds a tube mesh for 3D rendering.
#'
#' For tracts with many streamlines, set `tube_radius = "density"` to make
#' the tube thicker where more streamlines pass through.
#'
#' @param input_tracts Paths to tractography files (`.trk` or `.tck`), or a
#'   named list of coordinate matrices where each matrix has N rows and 3
#'   columns (x, y, z).
#' @param input_aseg Path to a segmentation volume (`.mgz`, `.nii`) used to
#'   draw cortex outlines in 2D views. Required unless `steps = 1`; the build
#'   stops before reading any tract when it is missing.
#' @param input_lut Path to a color lookup table (LUT) file, or a data.frame
#'   with a `region` column (or a FreeSurfer-style `label` column) plus
#'   colour columns (R, G, B or hex). Rows must be in the same order as
#'   `input_tracts`. Use this to provide tract names and colours. If NULL,
#'   names are derived from filenames or list names, and colours will be
#'   auto-generated.
#' @template atlas_name
#' @template output_dir
#' @param tube_opts Named list controlling how a bundle of streamlines
#'   becomes a 3D tube mesh, with these entries and defaults:
#'   \itemize{
#'     \item `centerline_method` (`"mean"`) and `n_points` (`50`): how one
#'       centerline is derived from many streamlines, and how many points it
#'       is resampled to. All tracts are resampled to the same length so the
#'       tubes are consistent.
#'     \item `tube_radius` (`5`) and `tube_segments` (`8`): the thickness of
#'       the tube drawn along that centerline, and how many segments go
#'       around its circumference. `tube_radius` also takes `"density"`, to
#'       scale thickness by how many streamlines pass through each point.
#'   }
#'   Unknown entries error.
#' @template views_volumetric
#' @template vertex_size_limits
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#' @param steps Which pipeline steps to run. Default NULL runs all steps.
#'   Steps are:
#'   \itemize{
#'     \item 1: Read tractography and create tube meshes
#'     \item 2: Create projection snapshots
#'     \item 3: Extract contours
#'     \item 4: Build the atlas
#'   }
#'   Use `steps = 1` for a 3D-only atlas. Geometry is shaped after the build,
#'   not during it: see [atlas_polish()].
#' @param coord_space The space the streamline coordinates are in, when
#'   `input_tracts` is a list of coordinate matrices. One of `"infer"` (the
#'   default), `"voxel"` for voxel indices, or `"mm"` for RAS world
#'   millimetres. Inference is a heuristic: it cannot always tell, and a
#'   wrong guess does not error -- it places the tract in the wrong space and
#'   produces a plausible-looking atlas. Declare the space when you know it.
#'   Whichever applies is reported at `verbose >= 1`.
#' @param anatomical_space Which anatomical space `input_aseg` -- and so the
#'   streamlines -- are in. `coord_space` says whether the numbers are voxels
#'   or millimetres; this says what those millimetres mean. `"mni152"`
#'   converts the finished centerlines to MNI305, so the atlas can be drawn
#'   beside one built on `fsaverage`; `"mni305"` records that they are
#'   already there; `NULL`, the default, leaves the space unrecorded, and
#'   [ggseg3d::add_atlas()] then refuses to combine the atlas with another
#'   rather than risk misplacing it. See `ggseg.formats::atlas_space()`.
#'
#'   Tractography files need no declaration: `.trk` and `.tck` files are
#'   always read into RAS world millimetres, and `"voxel"` is an error for
#'   them.
#'
#' @return A `ggseg_atlas` object with type `"tract"`, containing region
#'   metadata, tube meshes for 3D rendering, colours, and optionally sf
#'   geometry for 2D projection plots. A run that stops before the final step
#'   returns `NULL`, invisibly.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#' @importFrom dplyr tibble bind_rows distinct
#' @importFrom furrr future_map2 furrr_options
#' @importFrom grDevices rgb
#' @importFrom progressr progressor
#' @importFrom tools file_path_sans_ext file_ext
#'
#' @examples
#' \dontrun{
#' # From TRK files (names derived from filenames)
#' atlas <- create_tract_from_tractography(
#'   input_tracts = c("cst_left.trk", "cst_right.trk"),
#'   input_aseg = "aparc+aseg.mgz"
#' )
#'
#' # With custom names and colours via LUT
#' atlas <- create_tract_from_tractography(
#'   input_tracts = c("cst_left.trk", "cst_right.trk"),
#'   input_aseg = "aparc+aseg.mgz",
#'   input_lut = "tract_colors.txt"
#' )
#'
#' # A 3D-only atlas from coordinate matrices, which needs no segmentation.
#' # Declare their space rather than letting it be inferred
#' atlas <- create_tract_from_tractography(
#'   input_tracts = list(cst_left = cst_left_points),
#'   coord_space = "mm",
#'   steps = 1
#' )
#'
#' # View with ggseg3d
#' ggseg3d::ggseg3d(atlas = atlas)
#' }
create_tract_from_tractography <- function(
  input_tracts,
  verbose = get_verbose(), # nolint: object_usage_linter
  ...,
  input_aseg = NULL,
  input_lut = NULL,
  atlas_name = NULL,
  output_dir = NULL,
  tube_opts = list(),
  views = NULL,
  vertex_size_limits = NULL,
  steps = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL,
  coord_space = c("infer", "voxel", "mm"),
  anatomical_space = NULL,
  slabs = lifecycle::deprecated()
) {
  rlang::check_dots_empty()
  views <- resolve_renamed_views(
    views,
    slabs,
    "create_tract_from_tractography"
  )
  slabs <- views
  tube <- resolve_opts(tube_opts, "tube_opts", TRACT_TUBE_DEFAULTS)

  start_time <- Sys.time()

  setup <- tract_setup_pipeline(
    input_tracts = input_tracts,
    input_aseg = input_aseg,
    input_lut = input_lut,
    atlas_name = atlas_name,
    output_dir = output_dir,
    verbose = verbose,
    cleanup = cleanup,
    skip_existing = skip_existing,
    coord_space = coord_space,
    anatomical_space = anatomical_space,
    steps = steps,
    centerline_method = tube$centerline_method,
    tube_radius = tube$tube_radius,
    tube_segments = tube$tube_segments,
    n_points = tube$n_points,
    min_coverage = min_coverage
  )

  tract_run_pipeline(setup, start_time, slabs, vertex_size_limits)
}


# nolint start: object_name_linter.
#' Defaults for the grouped `tube_opts` argument
#'
#' Everything about turning a bundle of streamlines into a 3D tube mesh.
#' `vertex_size_limits` is deliberately not here: it filters finished 2D
#' polygons by vertex count, so it belongs with `slabs` rather than with the
#' mesh, whatever its name suggests.
#' @noRd
TRACT_TUBE_DEFAULTS <- list(
  tube_radius = 5,
  tube_segments = 8,
  n_points = 50,
  centerline_method = c("mean", "medoid")
)
# nolint end

#' Validate arguments, create the output directories and parse the LUT
#' @noRd
tract_setup_pipeline <- function(
  input_tracts,
  input_aseg,
  input_lut,
  atlas_name,
  output_dir,
  verbose,
  cleanup,
  skip_existing,
  coord_space,
  anatomical_space,
  steps,
  centerline_method,
  tube_radius,
  tube_segments,
  n_points,
  min_coverage = NULL
) {
  config <- validate_tract_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    steps,
    centerline_method,
    tube_radius,
    tube_segments,
    n_points,
    min_coverage
  )

  tract_check_aseg(input_aseg, config$steps)

  if (is.null(atlas_name)) {
    atlas_name <- default_tract_atlas_name(input_tracts)
  }

  dirs <- setup_atlas_dirs(
    config$output_dir,
    atlas_name = atlas_name,
    type = "tract",
    cleanup = config$cleanup
  )
  lut_result <- parse_lut_colours(input_lut)
  tract_log_header(config, input_tracts, input_aseg)

  config$input_tracts <- input_tracts
  config$input_aseg <- input_aseg
  config$coords_are_voxels <- coord_space_to_voxels(
    coord_space,
    from_files = is.character(input_tracts)
  )
  config$atlas_name <- atlas_name
  config$anatomical_space <- anatomical_space
  list(config = config, dirs = dirs, lut = lut_result)
}


#' Run the tract pipeline steps and assemble the atlas
#' @noRd
tract_run_pipeline <- function(
  setup,
  start_time,
  slabs,
  vertex_size_limits
) {
  config <- setup$config
  dirs <- setup$dirs

  step1 <- tract_resolve_step1(
    config,
    dirs,
    config$input_tracts,
    setup$lut$region_names,
    setup$lut$colours
  )

  if (max(config$steps) == 1L) {
    atlas <- tract_assemble_3d(step1, tract_space(config))
    return(tract_finalize(atlas, config, dirs, start_time))
  }

  snaps <- tract_resolve_snapshots(
    config,
    dirs,
    step1,
    config$input_aseg,
    slabs
  )

  prune_stale_snapshots(
    dirs,
    tract_snapshot_names(
      step1$core$label,
      snaps$slabs,
      snaps$cortex_slices
    ),
    verbose = config$verbose
  )
  tract_extract_contours(config, dirs, vertex_size_limits)

  if (tract_total_steps() %in% config$steps) {
    atlas <- tract_assemble_full(
      step1,
      dirs,
      snaps$slabs,
      snaps$cortex_slices,
      tract_space(config)
    )
    return(tract_finalize(atlas, config, dirs, start_time))
  }

  tract_finalize(NULL, config, dirs, start_time)
}


#' @noRd
tract_finalize <- function(atlas, config, dirs, start_time) {
  finalize_atlas(
    atlas,
    config,
    dirs,
    start_time,
    type_label = "Tract",
    unit = "tracts",
    early_step = 1L
  )
}


#' Number of steps in the tract pipeline
#'
#' The last step assembles the atlas, so this is both the ceiling `steps` is
#' validated against and the step assembly is gated on.
#' @noRd
tract_total_steps <- function() 4L


#' @noRd
tract_extract_contours <- function(config, dirs, vertex_size_limits) {
  if (!(3L %in% config$steps)) {
    return(invisible(NULL))
  }
  extract_contours(
    dirs$snapshots,
    dirs$base,
    step = sprintf("3/%d", tract_total_steps()),
    verbose = config$verbose,
    vertex_size_limits = vertex_size_limits
  )
}


# Tract pipeline helpers ----

#' @noRd
validate_tract_config <- function(
  output_dir,
  verbose,
  cleanup,
  skip_existing,
  steps,
  centerline_method,
  tube_radius,
  tube_segments,
  n_points,
  min_coverage = NULL
) {
  config <- resolve_common_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    steps,
    max_step = tract_total_steps(),
    min_coverage = min_coverage
  )
  config$output_dir <- absolute_path(config$output_dir)

  config$centerline_method <- match.arg(
    centerline_method,
    c("mean", "medoid")
  )
  config$tube_radius <- tube_radius
  if (
    !is.numeric(tube_segments) ||
      length(tube_segments) != 1L ||
      is.na(tube_segments) ||
      tube_segments < 3
  ) {
    cli::cli_abort(c(
      "{.arg tube_segments} must be a single integer >= 3.",
      "x" = "Got: {.val {tube_segments}}"
    ))
  }
  config$tube_segments <- as.integer(tube_segments)
  config$n_points <- n_points
  config$density_radius_range <- c(0.2, 1.0)
  config$tract_radius <- 3
  config
}


#' @noRd
tract_log_header <- function(config, input_tracts, input_aseg) {
  if (!config$verbose) {
    return(invisible(NULL))
  }
  cli::cli_h1("Creating tractography atlas")
  if (is.character(input_tracts)) {
    cli::cli_alert_info("Tract files: {.path {input_tracts}}")
  } else {
    cli::cli_alert_info(
      "Tracts: {length(input_tracts)} in-memory coordinate matri{?x/ces}"
    )
  }
  if (!is.null(input_aseg)) {
    cli::cli_alert_info("Anatomical reference: {.path {input_aseg}}")
  }
}


#' @noRd
tract_resolve_step1 <- function(
  config,
  dirs,
  input_tracts,
  tract_names,
  colours
) {
  files <- as.character(fs::path(dirs$base, "step1_data.rds"))
  cached <- load_or_run_step(
    1L,
    config$steps,
    files,
    config$skip_existing,
    "Step 1 (Read tracts & create tube meshes)",
    signature = step_signature(
      config$input_tracts,
      config$input_lut,
      # tube_opts is the argument name; hashing the group hashed NULL.
      config$tube_radius,
      config$tube_segments,
      config$n_points,
      config$centerline_method
    )
  )

  if (!cached$run && tract_cache_fits_coord_space(cached, config)) {
    if (config$verbose) {
      cli::cli_alert_success(
        "1/{tract_total_steps()} Loaded existing tract data"
      )
    }
    return(cached$data[["step1_data.rds"]])
  }

  prepared <- tract_prepare_inputs(
    input_tracts,
    tract_names,
    colours,
    config$verbose,
    config$coords_are_voxels
  )

  meshes_list <- tract_build_meshes(
    config,
    prepared$streamlines_data,
    prepared$tract_names
  )

  built <- tract_build_core(
    meshes_list,
    prepared$colours,
    prepared$tract_names
  )

  step1_data <- tract_step1_data(config, prepared, built)

  save_cache_rds(dirs$base, step1_data.rds = step1_data)
  step1_data
}


#' Does a cached step 1 answer the coordinate space the caller asked for?
#'
#' `coord_space` cannot go in step 1's cache signature. The documented
#' two-phase build runs phase 2 with the default `"infer"`, which resolves to
#' `NULL` rather than the flag phase 1 recorded, so hashing the requested
#' value would rebuild step 1 on every second phase.
#'
#' The resolved flag is persisted in `step1_data.rds`, so it is compared
#' instead. `NULL` means the caller asked the pipeline to work it out and will
#' accept whatever it worked out before; a concrete `TRUE`/`FALSE` that
#' disagrees with the cache means the cache answers a different question --
#' which is exactly the documented `coord_space = "mm"` recovery, and used to
#' return the mis-placed streamlines it was run to replace.
#' @noRd
tract_cache_fits_coord_space <- function(cached, config) {
  requested <- config$coords_are_voxels
  if (is.null(requested)) {
    return(TRUE)
  }
  cached_value <- cached$data[["step1_data.rds"]]$coords_are_voxels
  if (identical(cached_value, requested)) {
    return(TRUE)
  }
  # A cache that records no space cannot be compared against a request. It
  # is reused rather than rebuilt: the alternative rebuilds every tree
  # written before the field existed, which is a worse failure than the one
  # being guarded against, and the package's own `steps = 3` pipeline tests
  # run against exactly such a cache.
  if (is.null(cached_value)) {
    return(TRUE)
  }
  # nolint start: object_usage_linter.
  # Used only inside cli's glue interpolation below, which lintr cannot see.
  as_space <- function(flag) if (isTRUE(flag)) "voxel" else "mm"
  # nolint end
  if (!(1L %in% config$steps)) {
    cli::cli_abort(c(
      "Step 1 (Read tracts & create tube meshes): the cache holds
       {.val {as_space(cached_value)}} coordinates and this run asks for
       {.val {as_space(requested)}}.",
      "i" = "Rerun this step, or include it in {.arg steps}."
    ))
  }
  cli::cli_alert_info(
    "Step 1 (Read tracts & create tube meshes): the cache holds
     {.val {as_space(cached_value)}} coordinates and
     {.arg coord_space} asks for {.val {as_space(requested)}}; recomputing.",
    wrap = TRUE
  )
  FALSE
}


#' Turn the declared coordinate space into the internal three-state flag
#'
#' `NULL` for `"infer"`, so the rest of the pipeline sees the same
#' three-state value it always did. Resolved at setup rather than where it is
#' used, so a misspelled space fails before the pipeline spends its first hour
#' reading streamlines.
#' @noRd
coord_space_to_voxels <- function(coord_space, from_files = FALSE) {
  coord_space <- rlang::arg_match(coord_space, c("infer", "voxel", "mm"))
  if (!from_files) {
    return(switch(coord_space, infer = NULL, voxel = TRUE, mm = FALSE))
  }
  if (coord_space == "voxel") {
    cli::cli_abort(c(
      "{.arg coord_space} cannot be {.val voxel} for tractography files.",
      "i" = "{.file .trk} and {.file .tck} files are read into RAS world
      millimetres, whatever space they store.",
      "i" = "{.arg coord_space} describes streamlines passed as coordinate
      matrices. Leave it out for files."
    ))
  }
  FALSE
}


#' Read the tractography input, sanitize names and resolve colours
#' @noRd
tract_prepare_inputs <- function(
  input_tracts,
  tract_names,
  colours,
  verbose,
  coords_are_voxels = NULL
) {
  input_result <- tract_read_input(input_tracts, tract_names)
  streamlines_data <- input_result$streamlines_data
  tract_names <- sanitize_label(input_result$tract_names)
  names(streamlines_data) <- tract_names

  if (is.character(input_tracts)) {
    coords_are_voxels <- FALSE
    if (verbose) {
      cli::cli_alert_info(
        "Coordinate space (from the tractography files): {.val mm}"
      )
    }
  } else {
    coords_are_voxels <- resolve_tract_coord_space(
      streamlines_data,
      verbose,
      coords_are_voxels
    )
  }

  if (is.null(colours)) {
    colours <- rep(NA_character_, length(streamlines_data))
  }
  names(colours) <- tract_names

  list(
    streamlines_data = streamlines_data,
    tract_names = tract_names,
    colours = colours,
    coords_are_voxels = coords_are_voxels
  )
}


#' @noRd
tract_build_meshes <- function(config, streamlines_data, tract_names) {
  if (config$verbose) {
    cli::cli_progress_step(
      "1/{tract_total_steps()} Creating tube meshes for
      {length(streamlines_data)} tracts"
    )
  }

  meshes_list <- tract_create_meshes(
    streamlines_data,
    tract_names,
    config$centerline_method,
    config$n_points,
    config$tube_radius,
    config$tube_segments,
    config$density_radius_range
  )

  if (config$verbose) {
    cli::cli_progress_done()
  }

  meshes_list
}


#' @noRd
tract_step1_data <- function(config, prepared, built) {
  list(
    streamlines_data = prepared$streamlines_data,
    centerlines_df = built$centerlines_df,
    core = built$core,
    palette = built$palette,
    atlas_name = config$atlas_name %||% built$atlas_name,
    tube_radius = config$tube_radius,
    tube_segments = config$tube_segments,
    coords_are_voxels = prepared$coords_are_voxels
  )
}


#' @noRd
tract_check_aseg <- function(input_aseg, steps) {
  if (all(steps == 1L)) {
    return(invisible(NULL))
  }
  if (is.null(input_aseg)) {
    cli::cli_abort(c(
      "{.arg input_aseg} is required for steps 2-{tract_total_steps()}.",
      "i" = "The 2D views are drawn against a segmentation volume, such as
      {.file aparc+aseg.mgz}.",
      "i" = "Pass {.code steps = 1} for a 3D-only atlas, which needs none."
    ))
  }
  if (!file.exists(input_aseg)) {
    cli::cli_abort("{.arg input_aseg} not found: {.path {input_aseg}}")
  }
  invisible(NULL)
}


#' Name a tract atlas after its one tract, or `"tracts"` for several
#' @noRd
default_tract_atlas_name <- function(input_tracts) {
  tract_names <- if (is.character(input_tracts)) {
    file_path_sans_ext(basename(input_tracts))
  } else {
    names(input_tracts)
  }
  if (length(tract_names) == 1L && nzchar(tract_names)) {
    return(sanitize_label(tract_names))
  }
  "tracts"
}


#' Every snapshot filename a tract run can produce
#'
#' The mirror of [subcort_snapshot_names()]. A superset: a tract with no
#' voxels in a slab is skipped rather than drawn.
#' @noRd
tract_snapshot_names <- function(labels, slabs, cortex_slices = NULL) {
  if (is.null(slabs) || nrow(slabs) == 0L) {
    cli::cli_abort(
      "A slab table is required to name this run's snapshots",
      .internal = TRUE
    )
  }
  grid <- expand.grid(
    label = labels,
    view = slabs$name,
    stringsAsFactors = FALSE
  )
  tracts <- projection_name(grid$view, sanitize_label(grid$label))

  if (is.null(cortex_slices) || nrow(cortex_slices) == 0L) {
    return(tracts)
  }

  context <- unlist(Map(
    function(view, name) {
      cortex_slice_label(extract_hemi_from_view(view, name))
    },
    cortex_slices$view,
    cortex_slices$name
  ))
  c(tracts, projection_name(cortex_slices$name, context))
}


#' @noRd
tract_resolve_snapshots <- function(config, dirs, step1, input_aseg, slabs) {
  files <- c(
    as.character(fs::path(dirs$base, "slabs.rds")),
    as.character(fs::path(dirs$base, "cortex_slices.rds"))
  )
  cached <- load_or_run_step(
    2L,
    config$steps,
    files,
    config$skip_existing,
    "Step 2 (Create projection snapshots)",
    # Two tiers, and both are load-bearing. `slabs` belongs here: it decides
    # whether this step runs at all, and dropping it means a rerun that adds
    # a view skips the step and never draws the new view. Which images that
    # run then redraws is decided per snapshot, so the rest are reused.
    signature = step_signature(
      config$input_tracts,
      config$input_aseg,
      slabs,
      # Without this, the documented `coord_space` recovery rebuilt step 1
      # and kept step 2's snapshots: 3D centerlines in one space, 2D
      # projections drawn from the other.
      step1$coords_are_voxels
    )
  )

  if (!cached$run) {
    return(tract_cached_snapshots(cached, config))
  }

  tract_run_snapshots(config, dirs, step1, input_aseg, slabs, files)
}


# nocov start
# Reads a real aseg and caches projections, so unavailable on CI.
#' @noRd
tract_run_snapshots <- function(config, dirs, step1, input_aseg, slabs, files) {
  if (config$verbose) {
    cli::cli_progress_step(
      "2/{tract_total_steps()} Creating projection snapshots"
    )
  }

  coords_are_voxels <- step1$coords_are_voxels
  if (is.null(coords_are_voxels)) {
    coords_are_voxels <- resolve_tract_coord_space(
      step1$streamlines_data,
      config$verbose,
      config$coords_are_voxels
    )
  }

  result <- tract_create_snapshots(
    step1$centerlines_df,
    input_aseg,
    slabs,
    dirs,
    coords_are_voxels,
    config$skip_existing,
    config$tract_radius,
    config$verbose
  )

  save_cache_rds(
    dirs$base,
    slabs.rds = result$slabs,
    cortex_slices.rds = result$cortex_slices
  )
  if (config$verbose) {
    cli::cli_progress_done()
  }
  result
}
# nocov end

#' @noRd
tract_cached_snapshots <- function(cached, config) {
  if (any(config$steps > 2L)) {
    if (config$verbose) {
      cli::cli_alert_success(
        "2/{tract_total_steps()} Loaded existing snapshots"
      )
    }
    return(list(
      slabs = cached$data[["slabs.rds"]],
      cortex_slices = cached$data[["cortex_slices.rds"]]
    ))
  }
  list(slabs = NULL, cortex_slices = NULL)
}


#' The space a tract build lands in, and how to get there
#'
#' Resolved against `input_aseg`: the streamlines are in that volume's space,
#' and the conversion is composed against its voxel grid.
#' @noRd
tract_space <- function(config) {
  resolve_anatomical_space(config$anatomical_space, config$input_aseg)
}


#' @noRd
tract_assemble_3d <- function(step1, space = list()) {
  check_centerline_hemispheres(
    step1$centerlines_df,
    hemi = hemi_for_labels(step1$core, step1$centerlines_df$label)
  )
  ggseg_atlas(
    atlas = step1$atlas_name,
    type = "tract",
    palette = step1$palette,
    core = core_with_display(
      step1$core,
      source = source_name(step1$core$label)
    ),
    data = ggseg_data_tract(
      centerlines = centerlines_to_mni305(
        step1$centerlines_df,
        space$transform
      )
    ),
    space = space$space
  )
}


#' @noRd
tract_assemble_full <- function(
  step1,
  dirs,
  slabs,
  cortex_slices,
  space = list()
) {
  contours_file <- as.character(fs::path(dirs$base, "contours.rda"))
  if (!file.exists(contours_file)) {
    cli::cli_abort(c(
      "Step {tract_total_steps()} needs {.path contours.rda}, which does not
      exist.",
      "i" = "Run step 3 first to extract contour data."
    ))
  }

  sf_data <- build_contour_sf(
    contours_file,
    slabs,
    cortex_slices
  )

  check_centerline_hemispheres(
    step1$centerlines_df,
    hemi = hemi_for_labels(step1$core, step1$centerlines_df$label)
  )

  atlas <- ggseg_atlas(
    atlas = step1$atlas_name,
    type = "tract",
    palette = step1$palette,
    core = core_with_display(
      step1$core,
      source = source_name(step1$core$label)
    ),
    data = ggseg_data_tract(
      geom = sf_data,
      centerlines = centerlines_to_mni305(
        step1$centerlines_df,
        space$transform
      )
    ),
    space = space$space
  )

  atlas <- ggseg.formats::atlas_view_gather(atlas)

  warn_if_large_atlas(atlas)
  preview_atlas(atlas)
  atlas
}
