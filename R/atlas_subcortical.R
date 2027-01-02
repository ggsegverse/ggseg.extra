# Subcortical atlas creation ----

#' Create brain atlas from subcortical segmentation
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Turn a subcortical segmentation volume (like `aseg.mgz`) into a brain
#' atlas with 3D meshes for each structure. The function extracts each labelled
#' region from the volume, creates a surface mesh, and smooths it.
#'
#' For 2D plotting, the function can also generate slice views by taking
#' snapshots at specified coordinates and extracting contours.
#'
#' Requires FreeSurfer for mesh generation.
#'
#' @param input_volume Path to the segmentation volume. Supports `.mgz`, `.nii`,
#'   and `.nii.gz` formats. Typically this is `aseg.mgz` or a custom
#'   segmentation in the same space. May also be the
#'   `list(volume, lut, id_offset)` returned by
#'   [prepare_subcortical_anatomical()] /
#'   [project_volume_anatomical()], in which case its `volume` and `lut`
#'   are used (an explicit `input_lut` takes precedence over the bundled one).
#' @param input_lut Path to a FreeSurfer-style colour lookup table that maps
#'   label IDs to region names and colours (e.g., `FreeSurferColorLUT.txt`
#'   or `ASegStatsLUT.txt`), or a data.frame with columns `idx`, `label`,
#'   `R`, `G`, `B` and `A` (see [is_lut()]).
#'
#'   The table decides what is a region and what is context, the grey
#'   anatomy the regions are drawn against. Nothing is recognised by its id
#'   or its name:
#'
#'   * A row is a **region** unless it says otherwise. It gets a mesh, a
#'     colour and a shape in each 2D view.
#'   * A row whose optional `context` column is `TRUE` is **context**, the
#'     grey anatomy the regions are drawn against. It keeps its name, is
#'     traced on one slice per view rather than projected through the slab,
#'     and gets no mesh.
#'   * A row whose `context` column names something else joins the
#'     silhouette of that name: every row sharing it is traced as one shape,
#'     called after the group. A parcellation's cortical labels marked
#'     `context = "cortex"` become one ribbon rather than a hundred patches.
#'   * A label in the volume that the table does not list is **not drawn**.
#'     Nothing has said what it is, and guessing fills the sulci a backdrop
#'     exists to show -- white matter drawn as context turns a ribbon into a
#'     solid blob. List it to draw it.
#'
#'   To leave a context shape out of the atlas altogether, remove it
#'   afterwards with [ggseg.formats::atlas_context_remove()]. To treat the
#'   context differently when polishing, pass `context_pattern` as `labels`
#'   or `exclude`; see [context_pattern()].
#'
#'   Either form may also carry a
#'   `hemi` column (`"left"`, `"right"` or `"midline"`) that sets each
#'   region's hemisphere; a row left `NA`, or a table without the column, has
#'   it read from the label's name, and any other value is an error.
#'   [write_lut()] stores the column in a file.
#'
#'   A data.frame may also carry a `names` column: the display name each
#'   region shows in a legend. A row left `NA`, or a table without the
#'   column, is named after its region.
#'
#'   For schematic views, a `schematic` column names the template structure
#'   each label is drawn as; see [schematic_views()].
#'
#'   If NULL, every label is a region with a generic name (e.g.,
#'   "region_0010"), there is no context, and the atlas will have no
#'   palette.
#' @template atlas_name
#' @template output_dir
#' @template views_subcortical
#' @template vertex_size_limits
#' @template decimate
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#' @param steps Which pipeline steps to run. Default NULL runs all six:
#'   \itemize{
#'     \item 1: Extract labels from the volume and read the colour table
#'     \item 2: Create a mesh for each structure
#'     \item 3: Build atlas data (3D only if stopping here)
#'     \item 4: Create projection snapshots
#'     \item 5: Extract contours
#'     \item 6: Build the final atlas with 2D geometry
#'   }
#'   Use `steps = 1:3` for a 3D-only atlas. Geometry is shaped after the
#'   build, not during it: see [atlas_polish()].
#' @param anatomical_space Which anatomical space `input_volume` -- and so
#'   the meshes built from it -- is in. `"mni152"` converts the finished
#'   meshes to MNI305, so the atlas can be drawn beside one built on
#'   `fsaverage`; `"mni305"` records that they are already there; `NULL`, the
#'   default, leaves the space unrecorded, and [ggseg3d::add_atlas()] then
#'   refuses to combine the atlas with another rather than risk misplacing
#'   it. See `ggseg.formats::atlas_space()`.
#' @param type Type of the finished atlas: `"subcortical"` (the default) or
#'   `"white_matter"`. The two are built identically and store the same
#'   things; the type is what lets a plot name the anatomy correctly, and a
#'   white-matter atlas is not drawn as a 2D backdrop. Reach for
#'   [create_white_matter_atlas()] rather than passing the type here.
#'   `"wm"` is accepted, deprecated, as the pre-0.1.0 spelling.
#' @details
#' `views` may also be given as a named list of [subcortical_views()]
#' arguments (e.g. `views = list(idx = 801:810, coronal = 3, axial = 2)`),
#' which is expanded with `volume` defaulting to `input_volume` so the slice
#' indices are computed in the builder's own frame.
#'
#' @return A `ggseg_atlas` object with region metadata (core), 3D meshes,
#'   a colour palette, and optionally sf geometry for 2D slice plots.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#' @importFrom dplyr tibble bind_rows left_join filter distinct
#' @importFrom furrr future_pmap furrr_options
#' @importFrom progressr progressor
#' @importFrom tools file_path_sans_ext
#'
#' @examples
#' \dontrun{
#' # Create 3D-only subcortical atlas from aseg
#' atlas <- create_subcortical_from_volume(
#'   input_volume = "path/to/aseg.mgz",
#'   input_lut = "path/to/FreeSurferColorLUT.txt",
#'   steps = 1:3
#' )
#'
#' # View with ggseg3d
#' ggseg3d::ggseg3d(atlas = atlas)
#'
#' # Full atlas with 2D slices
#' atlas <- create_subcortical_from_volume(
#'   input_volume = "path/to/aseg.mgz",
#'   input_lut = "path/to/ASegStatsLUT.txt"
#' )
#'
#' # Post-process to remove/modify regions (functions from ggseg.formats)
#' atlas <- atlas |>
#'   atlas_region_remove("White-Matter", match_on = "label") |>
#'   atlas_region_contextual("Cortex", match_on = "label")
#' }
create_subcortical_from_volume <- function(
  input_volume,
  decimate = 0.5,
  verbose = get_verbose(), # nolint: object_usage_linter.
  ...,
  input_lut = NULL,
  atlas_name = NULL,
  output_dir = NULL,
  views = NULL,
  vertex_size_limits = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL,
  steps = NULL,
  anatomical_space = NULL,
  type = "subcortical",
  slabs = lifecycle::deprecated()
) {
  rlang::check_dots_empty()
  views <- resolve_renamed_views(views, slabs, "create_subcortical_from_volume")
  type <- migrate_atlas_type_arg(type)
  type <- rlang::arg_match0(type, c("subcortical", "white_matter"))
  slabs <- views
  # Before anything else, including looking for FreeSurfer: resolving a
  # drawing name needs no volume and no tools, so a misspelt one should fail
  # in seconds rather than after the meshes are built.
  check_schematic_drawings(
    split_schematic_views(declared_views(views))$schematic
  )
  unpacked <- unpack_anatomical_input(input_volume, input_lut)

  start_time <- Sys.time()

  setup <- subcort_setup_pipeline(
    unpacked = unpacked,
    atlas_name = atlas_name,
    output_dir = output_dir,
    verbose = verbose,
    cleanup = cleanup,
    skip_existing = skip_existing,
    decimate = decimate,
    steps = steps,
    min_coverage = min_coverage,
    anatomical_space = anatomical_space,
    type = type
  )

  subcort_run_pipeline(
    setup,
    start_time,
    slabs,
    vertex_size_limits
  )
}


#' Create a white-matter atlas from a label volume
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Builds a white-matter atlas from a volumetric label map. This is
#' [create_subcortical_from_volume()] under another name: a white-matter
#' atlas stores what a subcortical one stores -- polygons for the slab views
#' and a mesh per structure -- and is built the same way. Only the type of
#' the finished atlas differs, which is what lets a plot label it as white
#' matter while every method written for a subcortical atlas still applies.
#'
#' Use this for a parcellation of white-matter *regions*. White-matter
#' *tracts* reconstructed as bundles are a different shape and belong in
#' [create_tract_from_volume()], which also carries centerlines.
#'
#' @inheritParams create_subcortical_from_volume
#'
#' @return A `ggseg_atlas` of type `"white_matter"`.
#' @seealso [create_subcortical_from_volume()], which this delegates to, and
#'   [create_tract_from_volume()] for bundles.
#' @family atlas creation
#' @export
#'
#' @examples
#' \dontrun{
#' atlas <- create_white_matter_atlas(
#'   input_volume = "JHU-ICBM-labels-1mm.nii.gz",
#'   input_lut = "JHU_LUT.txt"
#' )
#' }
create_white_matter_atlas <- function(
  input_volume,
  decimate = 0.5,
  verbose = get_verbose(),
  ...,
  input_lut = NULL,
  atlas_name = NULL,
  output_dir = NULL,
  views = NULL,
  vertex_size_limits = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL,
  steps = NULL,
  anatomical_space = NULL,
  slabs = lifecycle::deprecated()
) {
  views <- resolve_renamed_views(
    views,
    slabs,
    "create_white_matter_atlas"
  )
  create_subcortical_from_volume(
    input_volume = input_volume,
    decimate = decimate,
    verbose = verbose,
    ...,
    input_lut = input_lut,
    atlas_name = atlas_name,
    output_dir = output_dir,
    views = views,
    vertex_size_limits = vertex_size_limits,
    min_coverage = min_coverage,
    cleanup = cleanup,
    skip_existing = skip_existing,
    steps = steps,
    anatomical_space = anatomical_space,
    type = "white_matter"
  )
}


#' @rdname create_white_matter_atlas
#' @export
create_wm_from_volume <- function(...) {
  lifecycle::deprecate_warn(
    "1.9.9.9156",
    "create_wm_from_volume()",
    "create_white_matter_atlas()"
  )
  create_white_matter_atlas(...)
}


#' Repair the pre-0.1.0 spelling of the white-matter type
#'
#' `wm` became `white_matter` in ggseg.formats 0.1.0. A build script written
#' against the old spelling keeps working, loudly, rather than hitting
#' `arg_match0()`.
#' @noRd
migrate_atlas_type_arg <- function(type) {
  if (!identical(type, "wm")) {
    return(type)
  }
  lifecycle::deprecate_warn(
    "1.9.9.9156",
    I('`type = "wm"`'),
    I('`type = "white_matter"`')
  )
  "white_matter"
}


#' Validate arguments, create the output directories and log the header
#' @noRd
subcort_setup_pipeline <- function(
  unpacked,
  atlas_name,
  output_dir,
  verbose,
  cleanup,
  skip_existing,
  decimate,
  steps,
  min_coverage = NULL,
  anatomical_space = NULL,
  type = "subcortical"
) {
  config <- validate_subcort_config(
    input_volume = unpacked$input_volume,
    input_lut = unpacked$input_lut,
    atlas_name = atlas_name,
    output_dir = output_dir,
    verbose = verbose,
    cleanup = cleanup,
    skip_existing = skip_existing,
    decimate = decimate,
    steps = steps,
    min_coverage = min_coverage
  )

  dirs <- setup_atlas_dirs(
    config$output_dir,
    atlas_name = config$atlas_name,
    type = type,
    cleanup = config$cleanup
  )
  subcort_log_header(config)

  config$type <- type
  config$anatomical_space <- anatomical_space
  list(config = config, dirs = dirs)
}


#' Number of steps in the subcortical pipeline
#'
#' The last step assembles the 2D atlas, so this is both the ceiling `steps`
#' is validated against and the step that assembly is gated on. One value,
#' because it was once three and they drifted apart.
#' @noRd
subcort_total_steps <- function() 6L


#' Run the subcortical pipeline steps and assemble the atlas
#' @noRd
subcort_run_pipeline <- function(
  setup,
  start_time,
  slabs,
  vertex_size_limits
) {
  config <- setup$config
  dirs <- setup$dirs

  # Resolved before the build so a bad declaration fails in seconds, not
  # after the meshes.
  space <- resolve_anatomical_space(
    config$anatomical_space,
    config$input_volume
  )
  views <- split_schematic_views(
    resolve_subcort_slabs_spec(slabs, config$input_volume)
  )
  labels <- subcort_resolve_labels(config, dirs)
  if (!is.null(views$schematic)) {
    schematic_structures(labels$colortable)
  }
  meshes_list <- subcort_resolve_meshes(config, dirs, labels$colortable)
  components <- subcort_resolve_components(
    config,
    dirs,
    labels$colortable,
    meshes_list
  )

  if (max(config$steps) == 3L) {
    atlas <- subcort_assemble_3d(
      config$atlas_name,
      components,
      config$type,
      space
    )
    return(subcort_finalize(atlas, config, dirs, start_time))
  }

  draw_schematics <- function() {
    schematic_view_geometry(
      views$schematic,
      labels$colortable,
      components$core,
      config$verbose,
      schematic_volume_voxels(
        config$input_volume,
        labels$colortable$idx,
        config$anatomical_space
      )
    )
  }
  if (!is.null(views$schematic) && is.null(views$projection)) {
    atlas <- NULL
    if (subcort_total_steps() %in% config$steps) {
      atlas <- subcort_assemble_geometry(
        config$atlas_name,
        components,
        draw_schematics(),
        config$type,
        space,
        keep_undrawn = TRUE
      )
      atlas <- order_views_as_given(atlas, views$schematic$name)
    }
    return(subcort_finalize(atlas, config, dirs, start_time))
  }
  slabs <- views$projection
  snaps <- subcort_resolve_snapshots(
    config,
    dirs,
    labels$colortable,
    slabs,
    labels$context
  )
  prune_stale_snapshots(
    dirs,
    subcort_snapshot_names(
      labels$colortable,
      snaps$slabs,
      snaps$cortex_slices,
      snaps$context$label
    ),
    verbose = config$verbose
  )
  subcort_extract_contours(config, dirs, vertex_size_limits)

  if (subcort_total_steps() %in% config$steps) {
    schematic_geom <- if (!is.null(views$schematic)) draw_schematics()
    atlas <- subcort_build_2d_atlas(
      config,
      components,
      dirs,
      snaps,
      space,
      schematic_geom
    )
    if (!is.null(views$schematic)) {
      atlas <- order_views_as_given(atlas, views$given)
    }
    return(subcort_finalize(atlas, config, dirs, start_time))
  }

  subcort_finalize(NULL, config, dirs, start_time)
}


#' @noRd
subcort_finalize <- function(atlas, config, dirs, start_time) {
  finalize_atlas(
    atlas,
    config,
    dirs,
    start_time,
    type_label = "Subcortical",
    unit = "structures",
    early_step = 3L
  )
}


#' @noRd
subcort_extract_contours <- function(config, dirs, vertex_size_limits) {
  if (!(5L %in% config$steps)) {
    return(invisible(NULL))
  }
  extract_contours(
    dirs$snapshots,
    dirs$base,
    step = sprintf("5/%d", subcort_total_steps()),
    verbose = config$verbose,
    vertex_size_limits = vertex_size_limits
  )
}


#' @noRd
subcort_build_2d_atlas <- function(
  config,
  components,
  dirs,
  snaps,
  space = list(),
  schematic_geom = NULL
) {
  subcort_assemble_full(
    config$atlas_name,
    components,
    dirs,
    snaps$slabs,
    snaps$cortex_slices,
    snaps$context$label,
    config$type,
    space,
    schematic_geom
  )
}


#' Unpack a `prepare_subcortical_anatomical()` result into volume + lut
#'
#' [prepare_subcortical_anatomical()] / [project_volume_anatomical()] return a
#' `list(volume, lut, id_offset)`. Accepting that list directly as
#' `input_volume` lets the anatomical-context pipeline compose without the
#' caller hand-threading the shifted colour table. An explicit `input_lut`
#' still wins over the bundled one.
#' @noRd
unpack_anatomical_input <- function(input_volume, input_lut) {
  if (
    is.list(input_volume) &&
      all(c("volume", "lut") %in% names(input_volume))
  ) {
    if (is.null(input_lut)) {
      input_lut <- input_volume$lut
    }
    input_volume <- input_volume$volume
  }
  list(input_volume = input_volume, input_lut = input_lut)
}


#' Resolve the `slabs` argument of `create_subcortical_from_volume()`
#'
#' Passes a data.frame through unchanged; expands a list spec into a slab
#' table via [subcortical_views()], defaulting `volume` to the atlas volume.
#' @noRd
#' The views as the caller declared them, with no volume needed
#'
#' Only the `subcortical_views()` spec form needs the volume to resolve, and
#' that form makes slabs, never schematic views, so the declared views are
#' enough to check the drawings against.
#' @noRd
declared_views <- function(views) {
  if (is_views_list(views)) {
    return(bind_views(views))
  }
  if (is.data.frame(views)) {
    return(views)
  }
  NULL
}


resolve_subcort_slabs_spec <- function(slabs, input_volume) {
  if (is.null(slabs) || is.data.frame(slabs)) {
    return(slabs)
  }
  if (is_views_list(slabs)) {
    return(bind_views(slabs))
  }
  if (!is.list(slabs)) {
    cli::cli_abort(c(
      "{.arg slabs} must be a data.frame, a list of views tables, or a
       list of {.fn subcortical_views} arguments.",
      "i" = "Got {.cls {class(slabs)}}."
    ))
  }
  do.call(subcortical_views, c(list(volume = input_volume), slabs))
}


# Subcortical pipeline helpers ----

#' @noRd
validate_subcort_config <- function(
  input_volume,
  input_lut,
  atlas_name,
  output_dir,
  verbose,
  cleanup,
  skip_existing,
  decimate,
  steps,
  min_coverage = NULL
) {
  config <- resolve_common_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    steps,
    max_step = subcort_total_steps(),
    min_coverage = min_coverage
  )

  validate_decimate(decimate)

  check_fs(abort = TRUE)

  validate_subcort_inputs(input_volume, input_lut)

  config$output_dir <- absolute_path(config$output_dir)

  if (is.null(atlas_name)) {
    atlas_name <- default_atlas_name_from_volume(input_volume)
  }

  config$input_volume <- input_volume
  config$input_lut <- input_lut
  config$atlas_name <- atlas_name
  config$decimate <- decimate
  config
}


#' @noRd
validate_decimate <- function(decimate) {
  if (
    !is.null(decimate) &&
      (!is.numeric(decimate) ||
        length(decimate) != 1 || # nolint: indentation_linter.
        decimate <= 0 ||
        decimate >= 1)
  ) {
    cli::cli_abort(c(
      "{.arg decimate} must be a single number between 0 and 1 (exclusive)",
      "x" = "Got {.val {decimate}}",
      "i" = "Use {.code NULL} to skip mesh decimation"
    ))
  }
  invisible(NULL)
}


#' Derive a default atlas name from a volume file path
#'
#' Strips the directory and the full extension, including the `.gz`/`.bz2`
#' compression suffix, so `aseg.nii.gz` and `aseg.mgz` both become `aseg`
#' rather than leaving a stray `.nii` on gzipped inputs.
#' @noRd
default_atlas_name_from_volume <- function(input_volume) {
  file_path_sans_ext(basename(input_volume), compression = TRUE)
}


#' @noRd
validate_subcort_inputs <- function(input_volume, input_lut) {
  if (!file.exists(input_volume)) {
    cli::cli_abort("Volume file not found: {.path {input_volume}}")
  }
  if (
    !is.null(input_lut) && is.character(input_lut) && !file.exists(input_lut)
  ) {
    cli::cli_abort("Color lookup table not found: {.path {input_lut}}")
  }
  check_lut_hemi(input_lut)
  check_lut_label_collisions(input_lut)
  check_lut_context(input_lut)
  invisible(NULL)
}


#' @noRd
subcort_log_header <- function(config) {
  if (!config$verbose) {
    return(invisible(NULL))
  }
  cli::cli_h1("Creating subcortical atlas {.val {config$atlas_name}}")
  cli::cli_alert_info("Volume: {.path {config$input_volume}}")
  if (!is.null(config$input_lut) && is.character(config$input_lut)) {
    cli::cli_alert_info("Color LUT: {.path {config$input_lut}}")
  }
  cli::cli_alert_info(
    "Setting output directory to {.path {config$output_dir}}"
  )
}


#' @noRd
subcort_resolve_labels <- function(config, dirs) {
  files <- c(
    as.character(fs::path(dirs$base, "colortable.rds")),
    as.character(fs::path(dirs$base, "vol_labels.rds")),
    as.character(fs::path(dirs$base, "context.rds"))
  )
  cached <- load_or_run_step(
    1L,
    config$steps,
    files,
    config$skip_existing,
    "Step 1 (Extract labels)",
    signature = step_signature(config$input_volume, config$input_lut)
  )

  if (!cached$run) {
    return(subcort_cached_labels(cached, config$verbose))
  }

  if (config$verbose) {
    cli::cli_progress_step(
      "1/{subcort_total_steps()} Extracting labels from volume"
    )
  }

  loaded <- load_volume_colortable(
    config$input_lut,
    config$input_volume,
    config$verbose
  )
  vol_labels <- loaded$vol_labels
  split <- split_lut_context(loaded$colortable)
  colortable <- split$regions
  context <- split$context

  if (config$verbose) {
    cli::cli_alert_success("Found {nrow(colortable)} subcortical structures")
    if (nrow(context) > 0) {
      cli::cli_alert_info(
        "{nrow(context)} label{?s} declared as context in the lookup table"
      )
    }
  }

  save_cache_rds(
    dirs$base,
    colortable.rds = colortable,
    vol_labels.rds = vol_labels,
    context.rds = context
  )
  if (config$verbose) {
    cli::cli_progress_done()
  }

  list(colortable = colortable, vol_labels = vol_labels, context = context)
}


#' Split a lookup table into its regions and its declared context
#'
#' The table's `context` column decides: a row it marks is backdrop, every
#' other row is a region. Labels are made filesystem-safe here, once, because
#' both halves name snapshot files.
#' @param colortable Lookup table restricted to labels present in the volume.
#' @return List of `regions`, the table without its context rows, and
#'   `context`, a data frame of `idx` and `label`.
#' @noRd
split_lut_context <- function(colortable) {
  colortable$label <- sanitize_label(colortable$label)
  is_context <- lut_is_context(colortable)
  if (all(is_context)) {
    cli::cli_abort(c(
      "{.arg input_lut} marks every label in the volume as context.",
      "i" = "An atlas needs at least one region: a row whose
      {.field context} is not {.val TRUE}."
    ))
  }
  list(
    regions = colortable[!is_context, , drop = FALSE],
    context = data.frame(
      idx = as.integer(colortable$idx[is_context]),
      label = colortable$label[is_context],
      group = lut_context_group(colortable)[is_context],
      stringsAsFactors = FALSE
    )
  )
}


#' @noRd
subcort_cached_labels <- function(cached, verbose) {
  if (verbose) {
    cli::cli_alert_success("1/{subcort_total_steps()} Loaded existing labels")
  }
  list(
    colortable = cached$data[["colortable.rds"]],
    vol_labels = cached$data[["vol_labels.rds"]],
    context = cached$data[["context.rds"]]
  )
}


#' @noRd
subcort_resolve_meshes <- function(config, dirs, colortable) {
  files <- as.character(fs::path(dirs$base, "meshes_list.rds"))
  cached <- load_or_run_step(
    2L,
    config$steps,
    files,
    config$skip_existing,
    "Step 2 (Create meshes)",
    signature = step_signature(
      config$input_volume,
      config$input_lut,
      config$decimate
    )
  )

  if (!cached$run) {
    if (any(config$steps > 2L)) {
      if (config$verbose) {
        cli::cli_alert_success(
          "2/{subcort_total_steps()} Loaded existing meshes"
        )
      }
      return(cached$data[["meshes_list.rds"]])
    }
    return(NULL)
  }

  if (config$verbose) {
    cli::cli_progress_step(
      "2/{subcort_total_steps()} Creating meshes for each structure"
    )
  }

  # A rejected cache means the volume, LUT or `decimate` changed.
  if (isTRUE(cached$stale)) {
    clear_step_dir(dirs$meshes, config$verbose)
  }

  meshes_list <- subcort_create_meshes(
    config$input_volume,
    colortable,
    dirs,
    config$skip_existing,
    config$verbose,
    decimate = config$decimate
  )

  if (config$verbose) {
    cli::cli_progress_done()
  }
  save_cache_rds(dirs$base, meshes_list.rds = meshes_list)
  meshes_list
}


#' @noRd
subcort_resolve_components <- function(config, dirs, colortable, meshes_list) {
  files <- as.character(fs::path(dirs$base, "components.rds"))
  cached <- load_or_run_step(
    3L,
    config$steps,
    files,
    config$skip_existing,
    "Step 3 (Build atlas data)",
    signature = step_signature(config$input_volume, config$input_lut)
  )

  if (!cached$run) {
    if (any(config$steps > 3L)) {
      if (config$verbose) {
        cli::cli_alert_success(
          "3/{subcort_total_steps()} Loaded existing components"
        )
      }
      return(cached$data[["components.rds"]])
    }
    return(NULL)
  }

  if (config$verbose) {
    cli::cli_progress_step("3/{subcort_total_steps()} Building atlas data")
  }

  components <- subcort_build_components(colortable, meshes_list)
  save_cache_rds(dirs$base, components.rds = components)
  if (config$verbose) {
    cli::cli_progress_done()
  }
  components
}


#' @noRd
subcort_resolve_snapshots <- function(
  config,
  dirs,
  colortable,
  slabs,
  context = NULL
) {
  files <- c(
    as.character(fs::path(dirs$base, "slabs.rds")),
    as.character(fs::path(dirs$base, "cortex_slices.rds")),
    as.character(fs::path(dirs$base, "context_labels.rds"))
  )
  cached <- load_or_run_step(
    4L,
    config$steps,
    files,
    config$skip_existing,
    "Step 4 (Create snapshots)",
    signature = step_signature(
      config$input_volume,
      config$input_lut,
      slabs
    )
  )

  # Reuse unseen snapshots only when step 4 was excluded on purpose.
  if (!cached$run && !(4L %in% config$steps)) {
    if (config$verbose) {
      cli::cli_alert_success(
        "4/{subcort_total_steps()} Loaded existing slabs"
      )
    }
    return(list(
      slabs = cached$data[["slabs.rds"]],
      cortex_slices = cached$data[["cortex_slices.rds"]],
      context = cached$data[["context_labels.rds"]]
    ))
  }

  if (config$verbose) {
    cli::cli_progress_step(
      "4/{subcort_total_steps()} Creating projection snapshots"
    )
  }

  result <- subcort_create_snapshots(
    config$input_volume,
    colortable,
    slabs,
    dirs,
    config$skip_existing,
    context
  )

  save_cache_rds(
    dirs$base,
    slabs.rds = result$slabs,
    cortex_slices.rds = result$cortex_slices,
    context_labels.rds = result$context
  )
  if (config$verbose) {
    cli::cli_progress_done()
  }
  result
}


#' The data constructor an atlas of this type carries
#'
#' A white-matter atlas stores exactly what a subcortical one stores, but
#' `ggseg_atlas()` requires the data object to match the type, so the
#' constructor has to follow it. `ggseg_data_white_matter()` inherits
#' `ggseg_data_subcortical`, so nothing downstream has to care which it got.
#' @noRd
subcort_data_for <- function(type, ...) {
  if (identical(type, "white_matter")) {
    ggseg.formats::ggseg_data_white_matter(...)
  } else {
    ggseg_data_subcortical(...)
  }
}


#' @noRd
subcort_assemble_3d <- function(
  atlas_name,
  components,
  type = "subcortical",
  space = list()
) {
  check_mesh_hemispheres(
    components$meshes_df,
    hemi = hemi_for_labels(components$core, components$meshes_df$label)
  )
  ggseg_atlas(
    atlas = atlas_name,
    type = type,
    palette = components$palette,
    core = core_with_display(components$core),
    data = subcort_data_for(
      type,
      meshes = subcort_meshes_in_space(components$meshes_df, space$transform)
    ),
    space = space$space
  )
}


#' Move a frame of structure meshes into MNI305
#'
#' Applied at assembly, not to the cached meshes: the 2D views are rasterised
#' against the source volume, so the geometry must still be in that volume's
#' space while the snapshots are drawn.
#' @noRd
subcort_meshes_in_space <- function(meshes_df, transform) {
  if (is.null(transform) || is.null(meshes_df$mesh)) {
    return(meshes_df)
  }
  meshes_df$mesh <- lapply(meshes_df$mesh, mesh_to_mni305, transform)
  meshes_df
}


#' @noRd
subcort_assemble_full <- function(
  atlas_name,
  components,
  dirs,
  slabs,
  cortex_slices,
  context_labels = character(),
  type = "subcortical",
  space = list(),
  schematic_geom = NULL
) {
  contours_file <- as.character(fs::path(dirs$base, "contours.rda"))
  if (!file.exists(contours_file)) {
    cli::cli_abort(c(
      "Step {subcort_total_steps()} needs {.path contours.rda}, which does
      not exist.",
      "i" = "Run step 5 first to extract contour data."
    ))
  }

  sf_data <- build_contour_sf(
    contours_file,
    slabs,
    cortex_slices,
    context_labels
  )
  if (!is.null(schematic_geom)) {
    sf_data <- rbind(sf_data, schematic_geom)
  }
  subcort_assemble_geometry(
    atlas_name,
    components,
    sf_data,
    type,
    space,
    keep_undrawn = !is.null(schematic_geom)
  )
}

#' Build the atlas from its components and 2D geometry
#' @noRd
subcort_assemble_geometry <- function(
  atlas_name,
  components,
  sf_data,
  type = "subcortical",
  space = list(),
  keep_undrawn = FALSE
) {
  components <- if (keep_undrawn) {
    report_undrawn_labels(components, sf_data)
  } else {
    drop_labels_without_geometry(components, sf_data)
  }
  check_mesh_hemispheres(
    components$meshes_df,
    hemi = hemi_for_labels(components$core, components$meshes_df$label)
  )

  atlas <- ggseg_atlas(
    atlas = atlas_name,
    type = type,
    palette = components$palette,
    core = core_with_display(components$core),
    data = subcort_data_for(
      type,
      geom = sf_data,
      meshes = subcort_meshes_in_space(components$meshes_df, space$transform)
    ),
    space = space$space
  )

  atlas <- ggseg.formats::atlas_view_gather(atlas)

  warn_if_large_atlas(atlas)
  preview_atlas(atlas)
  atlas
}
