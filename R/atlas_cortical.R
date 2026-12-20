# Unified atlas creation ----

#' Create cortical atlas from FreeSurfer annotation
#'
#' @description
#' `r lifecycle::badge("maturing")`
#'
#' Turn FreeSurfer annotation files into a brain atlas you can plot with
#' ggseg and ggseg3d. Reads the annotation, extracts vertex-to-region
#' assignments, and generates 2D polygon geometry by projecting the
#' inflated mesh triangles to 2D via orthographic projection.
#'
#' @param input_annot Character vector of paths to annotation files.
#'   Files should follow FreeSurfer naming convention with `lh.` or `rh.`
#'   prefix (e.g., `c("lh.aparc.annot", "rh.aparc.annot")`).
#' @template atlas_name
#' @template output_dir
#' @param hemisphere Which hemispheres to include: "lh", "rh", or both.
#' @param views Which views to include: "lateral", "medial",
#'   "superior", "inferior".
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#'
#' @return A `ggseg_atlas` object containing region metadata (core), vertex
#'   indices for 3D rendering, a colour palette, and sf geometry for 2D plots.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#' @importFrom dplyr filter select mutate left_join group_by ungroup
#' @importFrom dplyr tibble bind_rows distinct
#' @importFrom furrr future_pmap furrr_options
#' @importFrom grDevices rgb
#' @importFrom progressr progressor
#' @importFrom sf st_as_sf st_combine
#' @importFrom tools file_path_sans_ext
#'
#' @examples
#' \dontrun{
#' atlas <- create_cortical_from_annotation(
#'   input_annot = c("lh.aparc.DKTatlas.annot", "rh.aparc.DKTatlas.annot")
#' )
#' plot(atlas)
#' }
# nolint next: object_length_linter.
create_cortical_from_annotation <- function(
  input_annot,
  hemisphere = c("rh", "lh"),
  views = cortical_views(),
  verbose = get_verbose(),
  ...,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
) {
  rlang::check_dots_empty()
  check_cortical_views(views, hemisphere)
  if (length(input_annot) == 0) {
    cli::cli_abort("{.arg input_annot} must not be empty")
  }

  config <- validate_surface_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    min_coverage
  )

  if (is.null(atlas_name)) {
    atlas_name <- derive_atlas_name(input_annot[1])
  }

  run_cortical_creation(
    atlas_name = atlas_name,
    config = config,
    read_fn = function() read_annotation_data(input_annot),
    step_label = "Reading annotation files",
    cache_label = "Read annotations",
    header_msg = "Creating brain atlas {.val {atlas_name}}",
    input_files = input_annot,
    hemisphere = hemisphere,
    views = views
  )
}

#' Create brain atlas from label files
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Build an atlas from individual FreeSurfer `.label` files rather than a
#' complete annotation. Each label file defines a single region by listing
#' which surface vertices belong to it.
#'
#' The function detects hemisphere from filename prefixes (`lh.` or `rh.`) and
#' derives region names from the rest of the filename.
#'
#' @param label_files Paths to `.label` files. Each file should follow
#'   FreeSurfer naming: `{hemi}.{regionname}.label` (e.g., `lh.motor.label`).
#' @template input_lut_region
#' @template atlas_name
#' @template output_dir
#' @param views Which views to include: "lateral", "medial",
#'   "superior", "inferior". Defaults to the two lateral-facing views,
#'   unlike the other cortical creators, because a hand-drawn label set is
#'   usually a few regions on the outer surface rather than a whole-cortex
#'   parcellation.
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#'
#' @return A `ggseg_atlas` object of type "cortical" containing region
#'   metadata (core), vertex indices for 3D rendering, a colour palette, and
#'   sf geometry for 2D plots.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#' @importFrom dplyr tibble bind_rows distinct
#' @importFrom grDevices rgb
#' @importFrom tools file_path_sans_ext
#' @importFrom utils read.table
#'
#' @examples
#' \dontrun{
#' labels <- c("lh.region1.label", "lh.region2.label", "rh.region1.label")
#' atlas <- create_cortical_from_labels(labels)
#' }
create_cortical_from_labels <- function(
  label_files,
  views = c("lateral", "medial"),
  verbose = get_verbose(), # nolint: object_usage_linter.
  ...,
  input_lut = NULL,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
) {
  rlang::check_dots_empty()
  check_cortical_views(views)

  config <- validate_surface_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    min_coverage
  )

  if (!all(file.exists(label_files))) {
    missing <- # nolint: object_usage_linter.
      label_files[!file.exists(label_files)]
    cli::cli_abort("Label files not found: {missing}")
  }

  run_label_atlas_creation(
    label_files = label_files,
    atlas_name = atlas_name,
    input_lut = input_lut,
    config = config,
    views = views
  )
}

#' Create cortical atlas from GIFTI annotation files
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Build a brain atlas from GIFTI label files (`.label.gii`).
#' Assumes fsaverage5 surface space (10,242 vertices per hemisphere).
#'
#' @param gifti_files Character vector of paths to `.label.gii` files.
#'   Hemisphere is detected from filename patterns (`lh.`, `rh.`, `.L.`, `.R.`).
#' @template atlas_name
#' @template output_dir
#' @param hemisphere Which hemispheres to include: "lh", "rh", or both.
#' @param views Which views to include: "lateral", "medial",
#'   "superior", "inferior".
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#'
#' @return A `ggseg_atlas` object of type "cortical" containing region
#'   metadata (core), vertex indices for 3D rendering, a colour palette, and
#'   sf geometry for 2D plots.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#'
#' @examples
#' \dontrun{
#' atlas <- create_cortical_from_gifti(
#'   gifti_files = c("lh.aparc.label.gii", "rh.aparc.label.gii")
#' )
#' }
create_cortical_from_gifti <- function(
  gifti_files,
  hemisphere = c("rh", "lh"),
  views = cortical_views(),
  verbose = get_verbose(),
  ...,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
) {
  rlang::check_dots_empty()
  check_cortical_views(views, hemisphere)
  if (length(gifti_files) == 0) {
    cli::cli_abort("{.arg gifti_files} must not be empty")
  }

  config <- validate_surface_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    min_coverage
  )

  if (is.null(atlas_name)) {
    atlas_name <- derive_atlas_name(gifti_files[1])
  }

  run_cortical_creation(
    atlas_name = atlas_name,
    config = config,
    read_fn = function() read_gifti_annotation(gifti_files),
    step_label = "Reading GIFTI annotation files",
    cache_label = "Read GIFTI",
    header_msg = "Creating brain atlas {.val {atlas_name}} from GIFTI",
    input_files = gifti_files,
    hemisphere = hemisphere,
    views = views
  )
}

#' Create cortical atlas from a CIFTI file
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Build a brain atlas from a CIFTI dense label file (`.dlabel.nii`).
#' The file must be in fsaverage5 space (10,242 vertices per hemisphere).
#'
#' @inheritParams read_cifti_annotation
#' @template atlas_name
#' @template output_dir
#' @param hemisphere Which hemispheres to include: "lh", "rh", or both.
#' @param views Which views to include: "lateral", "medial",
#'   "superior", "inferior".
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#'
#' @return A `ggseg_atlas` object of type "cortical" containing region
#'   metadata (core), vertex indices for 3D rendering, a colour palette, and
#'   sf geometry for 2D plots.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#'
#' @examples
#' \dontrun{
#' atlas <- create_cortical_from_cifti(
#'   cifti_file = "parcellation.dlabel.nii"
#' )
#' }
create_cortical_from_cifti <- function(
  cifti_file,
  hemisphere = c("rh", "lh"),
  views = cortical_views(),
  verbose = get_verbose(),
  ...,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
) {
  rlang::check_dots_empty()
  check_cortical_views(views, hemisphere)
  if (!file.exists(cifti_file)) {
    cli::cli_abort("CIFTI file not found: {.path {cifti_file}}")
  }

  config <- validate_surface_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    min_coverage
  )

  if (is.null(atlas_name)) {
    atlas_name <- derive_atlas_name(cifti_file)
  }

  run_cortical_creation(
    atlas_name = atlas_name,
    config = config,
    read_fn = function() read_cifti_annotation(cifti_file),
    step_label = "Reading CIFTI file",
    cache_label = "Read CIFTI",
    header_msg = "Creating brain atlas {.val {atlas_name}} from CIFTI",
    input_files = cifti_file,
    hemisphere = hemisphere,
    views = views
  )
}

#' Create cortical atlas from a neuromaps annotation
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Build a brain atlas directly from a [neuromaps](
#' https://github.com/netneurolab/neuromaps) annotation. The annotation
#' is downloaded via [neuromapr::fetch_neuromaps_annotation()].
#'
#' Supports both surface (`.func.gii`) and volume (`.nii`/`.nii.gz`)
#' annotations. Volume annotations in MNI152 space are automatically
#' projected to fsaverage5 via FreeSurfer's `mri_vol2surf`.
#'
#' @param source Neuromaps source identifier (e.g., `"schaefer"`).
#' @param desc Neuromaps descriptor key (e.g., `"400Parcels7Networks"`).
#' @param space Coordinate space. Defaults to `"fsaverage"`.
#' @param density Surface vertex density. Defaults to `"10k"`.
#' @param label_table Optional data.frame mapping parcel IDs to region names.
#' @inheritParams read_neuromaps_annotation
#' @template atlas_name
#' @template output_dir
#' @param hemisphere Which hemispheres to include: "lh", "rh", or both.
#' @param views Which views to include: "lateral", "medial",
#'   "superior", "inferior".
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#'
#' @return A `ggseg_atlas` object of type "cortical" containing region
#'   metadata (core), vertex indices for 3D rendering, a colour palette, and
#'   sf geometry for 2D plots.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#'
#' @examples
#' \dontrun{
#' atlas <- create_cortical_from_neuromaps(
#'   source = "abagen",
#'   desc = "genepc1",
#'   breaks = 7
#' )
#' }
create_cortical_from_neuromaps <- function(
  source,
  desc,
  space = "fsaverage",
  density = "10k",
  hemisphere = c("rh", "lh"),
  views = cortical_views(),
  verbose = get_verbose(),
  ...,
  label_table = NULL,
  breaks = NULL,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
) {
  rlang::check_dots_empty()
  check_cortical_views(views, hemisphere)
  rlang::check_installed(
    "neuromapr",
    reason = "to download neuromaps annotations"
  )
  check_breaks(breaks)

  config <- validate_surface_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    min_coverage
  )

  run_neuromaps_creation(
    source = source,
    desc = desc,
    space = space,
    density = density,
    label_table = label_table,
    breaks = breaks,
    atlas_name = atlas_name,
    config = config,
    hemisphere = hemisphere,
    views = views
  )
}


#' Derive, read and build a cortical atlas from FreeSurfer label files
#' @noRd
run_label_atlas_creation <- function(
  label_files,
  atlas_name,
  input_lut,
  config,
  views
) {
  if (is.null(atlas_name)) {
    atlas_name <- derive_atlas_name(label_files[1])
  }

  lut_result <- parse_lut_colours(input_lut)
  default_colours <- rep(NA_character_, length(label_files))

  run_cortical_creation(
    atlas_name = atlas_name,
    config = config,
    read_fn = function() {
      labels_read_files(
        label_files,
        lut_result$source_names,
        lut_result$region_names,
        lut_result$colours,
        default_colours
      )
    },
    step_label = cli::format_inline(
      "Reading {length(label_files)} label files"
    ),
    cache_label = "Read labels",
    header_msg = "Creating brain atlas {.val {atlas_name}}",
    input_files = label_files,
    hemisphere_fn = derive_label_hemisphere,
    views = views
  )
}


#' @noRd
derive_label_hemisphere <- function(step1) {
  hemisphere <- unique(
    step1$components$core$hemi[!is.na(step1$components$core$hemi)]
  )
  hemi_short <- vapply(
    hemisphere,
    hemi_to_short,
    character(1),
    USE.NAMES = FALSE
  )
  if (length(hemi_short) == 0) c("lh", "rh") else hemi_short
}


#' Fetch a neuromaps annotation and run the cortical creation sequence
#' @noRd
run_neuromaps_creation <- function(
  source,
  desc,
  space,
  density,
  label_table,
  breaks,
  atlas_name,
  config,
  hemisphere,
  views
) {
  warn_neuromaps_space(space, density)

  gifti_files <- fetch_neuromaps_files(
    source = source,
    desc = desc,
    space = space,
    density = density,
    config = config
  )

  is_volume <- detect_neuromaps_volume(gifti_files, config)

  if (is.null(atlas_name)) {
    atlas_name <- paste(source, desc, sep = "_")
  }

  output_base <- as.character(fs::path(config$output_dir, atlas_name))
  mkdir(output_base)

  read_fn <- if (is_volume) {
    function() {
      read_neuromaps_volume(
        gifti_files[1],
        breaks = breaks,
        label_table = label_table,
        output_dir = output_base
      )
    }
  } else {
    function() {
      read_neuromaps_annotation(gifti_files, label_table, breaks)
    }
  }

  run_cortical_creation(
    atlas_name = atlas_name,
    config = config,
    read_fn = read_fn,
    step_label = "Reading neuromaps annotation",
    cache_label = "Read neuromaps",
    header_msg = "Creating brain atlas {.val {atlas_name}} from neuromaps",
    input_files = gifti_files,
    hemisphere = hemisphere,
    views = views
  )
}


#' Warn when the neuromaps space/density is not fsaverage5
#' @noRd
warn_neuromaps_space <- function(space, density) {
  if (space != "fsaverage" || density != "10k") {
    cli::cli_warn(c(
      "Non-default space/density: {.val {space}} / {.val {density}}",
      "i" = "The cortical pipeline requires fsaverage5 (space='fsaverage',
      density='10k'). Other values may cause vertex count mismatches."
    ))
  }
}


#' Download the neuromaps annotation files
#' @noRd
fetch_neuromaps_files <- function(source, desc, space, density, config) {
  if (config$verbose) {
    cli::cli_alert_info(
      "Fetching neuromaps: source={.val {source}}, desc={.val {desc}}"
    )
  }

  neuromapr::fetch_neuromaps_annotation(
    source = source,
    desc = desc,
    space = space,
    density = density,
    verbose = config$verbose
  )
}


#' Detect a volume annotation and check FreeSurfer is available for it
#' @noRd
detect_neuromaps_volume <- function(gifti_files, config) {
  is_volume <- any(grepl(
    "\\.(nii|nii\\.gz)$",
    gifti_files,
    ignore.case = TRUE
  ))

  if (is_volume) {
    check_fs(abort = TRUE)
    if (config$verbose) {
      cli::cli_alert_info(
        "Volume annotation detected -- projecting to fsaverage5 surface via
        mri_vol2surf",
        wrap = TRUE
      )
    }
  }

  is_volume
}


#' The cortical snapshot views
#'
#' The single definition of the view vocabulary, so a default, a validator and
#' a fallback cannot drift apart. It was written out at eight sites.
#' @noRd
cortical_views <- function() {
  c("lateral", "medial", "superior", "inferior")
}


#' Check the requested cortical views and hemispheres exist
#'
#' An unknown view has no camera, and the projection used to skip it without
#' a word: a misspelt view simply was not in the atlas.
#' @noRd
check_cortical_views <- function(
  views,
  hemisphere = NULL,
  call = rlang::caller_env()
) {
  check_known_values(views, cortical_views(), "views", call)
  if (!is.null(hemisphere)) {
    check_known_values(hemisphere, c("lh", "rh"), "hemisphere", call)
  }
  invisible(NULL)
}


#' Abort unless `x` is a non-empty character vector drawn from `known`
#' @noRd
check_known_values <- function(x, known, arg, call) {
  unknown <- setdiff(as.character(x), known)
  if (is.character(x) && length(x) > 0 && length(unknown) == 0) {
    return(invisible(x))
  }
  cli::cli_abort(
    c(
      "{.arg {arg}} must be one or more of {.val {known}}.",
      "x" = if (length(unknown) > 0) {
        "Got {.val {unknown}}."
      } else {
        "Got nothing."
      }
    ),
    call = call
  )
}


#' Run the standard cortical atlas creation sequence
#'
#' Shared by annotation, GIFTI, CIFTI, and neuromaps entry points.
#' Reads input data (with caching), projects mesh to 2D, and returns atlas.
#' @noRd
run_cortical_creation <- function(
  atlas_name,
  config,
  read_fn,
  step_label,
  cache_label,
  header_msg,
  input_files,
  hemisphere = c("rh", "lh"),
  views = cortical_views(),
  hemisphere_fn = NULL
) {
  start_time <- Sys.time()
  dirs <- setup_atlas_dirs(
    config$output_dir,
    atlas_name = atlas_name,
    type = "cortical",
    cleanup = config$cleanup
  )

  if (config$verbose) {
    cli::cli_h1(header_msg)
    cli::cli_alert_info("Input files: {.path {input_files}}")
  }

  step1 <- cortical_read_data(
    config,
    dirs,
    atlas_name,
    read_fn = read_fn,
    step_label = step_label,
    cache_label = cache_label,
    inputs = input_files
  )

  if (!is.null(hemisphere_fn)) {
    hemisphere <- hemisphere_fn(step1)
  }

  cortical_project_and_build(
    components = step1$components,
    atlas_name = atlas_name,
    hemisphere = hemisphere,
    views = views,
    config = config,
    dirs = dirs,
    start_time = start_time
  )
}


# Cortical pipeline helpers ----

#' @noRd
cortical_read_data <- function(
  config,
  dirs,
  atlas_name,
  read_fn,
  step_label,
  cache_label,
  inputs = NULL
) {
  files <- c(
    as.character(fs::path(dirs$base, "atlas_3d.rds")),
    as.character(fs::path(dirs$base, "components.rds"))
  )
  cached <- load_or_run_step(
    1L,
    config$steps,
    files,
    config$skip_existing,
    cache_label,
    signature = step_signature(inputs, atlas_name)
  )

  if (!cached$run) {
    if (config$verbose) {
      cli::cli_alert_success("Loaded cached atlas data")
    }
    return(list(
      atlas_3d = cached$data[["atlas_3d.rds"]],
      components = cached$data[["components.rds"]]
    ))
  }

  if (config$verbose) {
    cli::cli_progress_step(step_label)
  }

  atlas_data <- read_fn()
  if (nrow(atlas_data) == 0) {
    cli::cli_abort("No regions found in input files")
  }

  components <- build_atlas_components(atlas_data)
  atlas_3d <- quietly_pending_context(ggseg_atlas(
    atlas = atlas_name,
    type = "cortical",
    palette = components$palette,
    core = core_with_display(components$core),
    data = ggseg_data_cortical(vertices = components$vertices_df)
  ))

  save_cache_rds(
    dirs$base,
    atlas_3d.rds = atlas_3d,
    components.rds = components
  )
  cli::cli_progress_done()

  list(atlas_3d = atlas_3d, components = components)
}


#' @noRd
cortical_project_and_build <- function(
  components,
  atlas_name,
  hemisphere,
  views,
  config,
  dirs,
  start_time
) {
  if (config$verbose) {
    cli::cli_progress_step("Projecting mesh to 2D polygons")
  }

  sf_data <- cortical_build_sf_projected(
    components,
    hemisphere,
    views,
    verbose = config$verbose
  )

  if (config$verbose) {
    cli::cli_progress_done()
  }

  components <- drop_labels_without_geometry(components, sf_data)

  atlas <- quietly_pending_context(ggseg_atlas(
    atlas = atlas_name,
    type = "cortical",
    palette = components$palette,
    core = core_with_display(components$core),
    data = ggseg_data_cortical(
      geom = sf_data,
      vertices = components$vertices_df
    )
  ))

  atlas <- ggseg.formats::atlas_view_gather(atlas)
  atlas <- mark_unknown_as_context(atlas)

  cortical_finalize(atlas, config, dirs, start_time)
}


#' Build an atlas whose backdrop is still sitting in `core`
#'
#' The constructor advises moving it out, which is right for an atlas author
#' and noise from a pipeline that calls `mark_unknown_as_context()` a few
#' lines later. Both cortical constructions are intermediates in that sense.
#' @noRd
quietly_pending_context <- function(expr) {
  withCallingHandlers(
    expr,
    ggseg.formats_core_context = function(cnd) rlang::cnd_muffle(cnd)
  )
}


#' Keep unknown and medial-wall regions as grey context geometry
#' @noRd
mark_unknown_as_context <- function(atlas) {
  is_unknown <- is_context_region(ggseg.formats::atlas_regions(atlas))
  if (!any(is_unknown)) {
    return(atlas)
  }
  if (all(is_unknown)) {
    cli::cli_abort(c(
      "Every region in the atlas is an unknown or medial-wall region.",
      "i" = "Check that the parcellation's labels were read correctly."
    ))
  }
  ggseg.formats::atlas_region_contextual(
    atlas,
    context_region_pattern,
    match_on = "region"
  )
}


#' @noRd
cortical_finalize <- function(atlas, config, dirs, start_time) {
  cleanup_working_dir(config, dirs)

  if (config$verbose) {
    n_regions <- n_atlas_regions(atlas) # nolint: object_usage_linter.
    cli::cli_alert_success("Brain atlas created with {n_regions} regions")
    log_elapsed(start_time) # nolint: object_usage_linter.
  }

  check_atlas_coverage(atlas, config$min_coverage %||% get_min_coverage())
  check_vertex_space(atlas)
  warn_if_large_atlas(atlas)
  preview_atlas(atlas)

  if (ggseg.formats::is_atlas_sf(atlas)) {
    atlas <- ggseg.formats::as_polygon_atlas(atlas)
  }
  atlas
}

# Label atlas creation ----

# GIFTI atlas creation ----

# CIFTI atlas creation ----

# Neuromaps atlas creation ----
