# HippUnfold surface helpers ----

#' Path to the bundled HippUnfold unfolded surface
#'
#' Returns the path to the HippUnfold unfolded hippocampal surface
#' (`tpl-avg_space-unfold_den-0p5mm_midthickness.surf.gii`) shipped with
#' ggseg.extra. It is the 2D sheet a hippocampal atlas is drawn on: one
#' template for both hemispheres, in HippUnfold's `0p5mm` vertex order, the
#' same order as the per-hemisphere 3D meshes from
#' [ggseg.formats::get_hippocampal_mesh()].
#'
#' @return File path to the unfolded `.surf.gii` file.
#' @export
#' @examples
#' hippunfold_flatmap_path()
hippunfold_flatmap_path <- function() {
  hippunfold_extdata("unfold_midthickness.surf.gii")
}

#' Template spaces a hippocampal volume can be sampled in
#'
#' HippUnfold publishes its surfaces for several standard templates, every
#' one in the same vertex order. A volume is therefore sampled on the surface
#' belonging to *its own* template and still lands on the shared unfolded
#' sheet, with no registration anywhere. These are the templates whose
#' surfaces ggseg.extra bundles.
#'
#' @return A character vector of template names.
#' @seealso [create_hippocampal_from_volume()], which takes one.
#' @export
#' @examples
#' hippunfold_templates()
hippunfold_templates <- function() {
  c("MNI152NLin2009cAsym", "MNI152NLin6Asym")
}

#' Path to a bundled HippUnfold folded surface
#'
#' Returns the path to the HippUnfold midthickness surface of one hemisphere
#' in one template space. Unlike [hippunfold_flatmap_path()], which is the
#' flat sheet an atlas is drawn on, these carry the hippocampus where the
#' template puts it, which is what a volume is sampled against.
#'
#' @param hemi `"lh"` or `"rh"`.
#' @param template One of [hippunfold_templates()].
#' @return File path to a `.surf.gii` file.
#' @seealso [hippunfold_flatmap_path()] for the unfolded sheet.
#' @export
#' @examples
#' hippunfold_surface_path("lh")
hippunfold_surface_path <- function(
  hemi = c("lh", "rh"),
  template = hippunfold_templates()
) {
  hemi <- match.arg(hemi)
  template <- match.arg(template)
  hippunfold_extdata(sprintf(
    "%s_%s_midthickness.surf.gii",
    template,
    c(lh = "L", rh = "R")[[hemi]]
  ))
}

#' Create hippocampal atlas from HippUnfold label files
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Reads HippUnfold surface label files (`.label.gii`), one per hemisphere,
#' and projects them onto the HippUnfold unfolded hippocampus for 2D polygon
#' geometry. The vertex indices are kept for 3D rendering on the
#' per-hemisphere midthickness meshes in ggseg.formats. The labels must be at
#' HippUnfold's `0p5mm` density (7262 vertices per hemisphere).
#'
#' The two hemispheres share one unfolded template, so the right sheet is
#' drawn to the right of the left one; both keep HippUnfold's orientation.
#'
#' @param gifti_files Character vector of paths to HippUnfold label files.
#'   The hemisphere of each is read from a BIDS `hemi-L`/`hemi-R` entity in
#'   its file name, or from the vector's names (`"lh"`, `"rh"`, `"left"`,
#'   `"right"`) when the file name carries none.
#' @template atlas_name
#' @template output_dir
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#'
#' @return A `ggseg_atlas` object of type "hippocampal" containing region
#'   metadata (core), a colour palette, sf geometry for 2D flatmap plots, and
#'   vertex indices for 3D rendering.
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result.
#' @export
#'
#' @examples
#' \dontrun{
#' atlas <- create_hippocampal_from_gifti(
#'   gifti_files = c(
#'     "hemi-L_den-0p5mm_label-hipp_subfields.label.gii",
#'     "hemi-R_den-0p5mm_label-hipp_subfields.label.gii"
#'   ),
#'   atlas_name = "hippunfold"
#' )
#' }
create_hippocampal_from_gifti <- function(
  gifti_files,
  verbose = get_verbose(),
  ...,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
) {
  rlang::check_dots_empty()
  if (length(gifti_files) == 0) {
    cli::cli_abort("{.arg gifti_files} must not be empty")
  }
  hemis <- hippunfold_hemi_of(gifti_files)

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

  start_time <- Sys.time()
  dirs <- setup_atlas_dirs(
    config$output_dir,
    atlas_name = atlas_name,
    type = "hippocampal",
    cleanup = config$cleanup
  )

  if (config$verbose) {
    cli::cli_h1("Creating hippocampal atlas {.val {atlas_name}}")
    cli::cli_alert_info("Input files: {.path {gifti_files}}")
    cli::cli_progress_step("Reading HippUnfold labels")
  }

  atlas_data <- read_hippunfold_labels(gifti_files, hemis)

  hippocampal_build_atlas(atlas_data, atlas_name, config, dirs, start_time)
}

#' Create hippocampal atlas from a labelled volume
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Samples a labelled volume at the HippUnfold hippocampal surface and
#' projects the result onto the unfolded hippocampus. This is how an atlas
#' that was never built on the hippocampal surface -- a whole-brain
#' parcellation, a subfield segmentation delineated in a volume -- is drawn
#' on the same sheet as [create_hippocampal_from_gifti()] produces.
#'
#' No registration is performed, and none is needed: HippUnfold publishes its
#' surface for several templates in one shared vertex order, so the volume is
#' sampled on the surface belonging to its own template and the labels land on
#' the shared sheet regardless. Give `template` the space the volume is in;
#' sampling in the wrong one shifts every region by the difference between the
#' two templates.
#'
#' Only the hippocampal ribbon is sampled, so a whole-brain volume contributes
#' whatever it happens to put there, commonly amygdala at the hippocampal
#' head. Use `pattern` to keep only the labels you mean. A vertex the volume
#' says nothing about is left unclaimed and becomes backdrop, so the grey on
#' a finished sheet is a coverage report on the source atlas.
#'
#' @param input_volume Path to a labelled NIfTI volume.
#' @param input_lut Lookup table naming the volume's indices: a path to a
#'   FreeSurfer-style LUT, or a data.frame with `idx` and `label` and
#'   optionally `R`, `G`, `B`. `NULL` names each index `region_<idx>`.
#' @param template The template space `input_volume` is in; one of
#'   [hippunfold_templates()].
#' @param pattern Optional regular expression matched against each label's
#'   name in `input_lut`. Only matching labels become regions. `NULL`, the
#'   default, keeps everything the surface samples.
#' @template atlas_name
#' @template output_dir
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#'
#' @return A `ggseg_atlas` object of type "hippocampal".
#' @template dots_post_creation
#' @family atlas creation
#' @seealso [create_hippocampal_from_gifti()] when the parcellation is
#'   already on the HippUnfold surface, and [atlas_polish()] to simplify the
#'   result.
#' @export
#'
#' @examples
#' \dontrun{
#' atlas <- create_hippocampal_from_volume(
#'   input_volume = "julich_mpm.nii.gz",
#'   input_lut = julich_lut,
#'   template = "MNI152NLin2009cAsym",
#'   pattern = "Hippocampus"
#' )
#' }
# nolint next: object_length_linter.
create_hippocampal_from_volume <- function(
  input_volume,
  input_lut = NULL,
  template = hippunfold_templates(),
  pattern = NULL,
  verbose = get_verbose(),
  ...,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
) {
  rlang::check_dots_empty()
  rlang::check_installed("RNifti", reason = "to read NIfTI volumes")
  template <- match.arg(template)

  if (length(input_volume) != 1L || !file.exists(input_volume)) {
    cli::cli_abort(
      "{.arg input_volume} must be one existing file, not
       {.path {input_volume}}"
    )
  }

  config <- validate_surface_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    min_coverage
  )

  if (is.null(atlas_name)) {
    atlas_name <- derive_atlas_name(input_volume)
  }

  start_time <- Sys.time()
  dirs <- setup_atlas_dirs(
    config$output_dir,
    atlas_name = atlas_name,
    type = "hippocampal",
    cleanup = config$cleanup
  )

  if (config$verbose) {
    cli::cli_h1("Creating hippocampal atlas {.val {atlas_name}}")
    cli::cli_alert_info("Volume: {.path {input_volume}}")
    cli::cli_alert_info("Sampling on the {.val {template}} surfaces")
    cli::cli_progress_step("Sampling the volume at the hippocampal surfaces")
  }

  atlas_data <- read_hippunfold_volume(
    input_volume,
    template = template,
    input_lut = input_lut,
    pattern = pattern
  )

  hippocampal_build_atlas(atlas_data, atlas_name, config, dirs, start_time)
}

#' Locate a bundled HippUnfold surface
#'
#' Two naming constraints meet here, neither obvious. The directory is
#' `hippocampus` rather than `hippunfold`, because R CMD build silently drops
#' any directory whose name ends in "old". The files are shortened from their
#' upstream BIDS names, because a tarball path over 100 bytes is a portability
#' NOTE and the BIDS names reach 120. `inst/extdata/hippocampus/README.md`
#' maps each file back to the one it came from.
#' @noRd
hippunfold_extdata <- function(file) {
  path <- system.file("extdata", "hippocampus", file, package = "ggseg.extra")
  if (path == "") {
    # nocov start
    cli::cli_abort(
      "HippUnfold surface {.file {file}} not found in the ggseg.extra
       installation"
    )
    # nocov end
  }
  path
}


# Hippocampal atlas creation ----

#' Project hippocampal atlas rows onto the sheet and assemble the atlas
#'
#' The tail both hippocampal pipelines share: the rows differ, what is done
#' with them does not.
#'
#' @param atlas_data Tibble with hemi, region, label, colour, vertices.
#' @inheritParams run_cerebellar_creation
#' @return A finished `ggseg_atlas` of type `hippocampal`.
#' @noRd
hippocampal_build_atlas <- function(
  atlas_data,
  atlas_name,
  config,
  dirs,
  start_time
) {
  components <- build_atlas_components(atlas_data)

  if (config$verbose) {
    cli::cli_progress_step("Projecting labels onto the unfolded hippocampus")
  }

  sf_data <- hippocampal_build_sf_flatmap(components, verbose = config$verbose)
  components <- drop_labels_without_geometry(components, sf_data)

  atlas <- ggseg.formats::ggseg_atlas(
    atlas = atlas_name,
    type = "hippocampal",
    palette = components$palette,
    core = core_with_display(components$core),
    data = ggseg.formats::ggseg_data_hippocampal(
      geom = sf_data,
      vertices = components$vertices_df
    )
  )

  cortical_finalize(atlas, config, dirs, start_time)
}

#' Hemisphere of each HippUnfold label file
#'
#' The BIDS `hemi-` entity in the file name wins; the vector's names are the
#' fallback for files named otherwise.
#' @return Character vector of `"left"`/`"right"`, one per file.
#' @noRd
hippunfold_hemi_of <- function(gifti_files) {
  from_name <- regmatches(
    basename(gifti_files),
    regexpr("(?<=hemi-)[LR]", basename(gifti_files), perl = TRUE)
  )
  entity <- grepl("hemi-[LR]", basename(gifti_files))
  hemis <- rep(NA_character_, length(gifti_files))
  hemis[entity] <- c(L = "left", R = "right")[from_name]
  given <- names(gifti_files) %||% rep("", length(gifti_files))
  hemis[!entity] <- vapply(given[!entity], normalise_hemi, character(1))

  bad <- is.na(hemis) | !hemis %in% c("left", "right")
  if (any(bad)) {
    cli::cli_abort(c(
      "Cannot tell the hemisphere of {.path {gifti_files[bad]}}.",
      "i" = "Name the file with a BIDS {.code hemi-L}/{.code hemi-R} entity,
             or name the vector element {.val lh}/{.val rh}."
    ))
  }
  if (anyDuplicated(hemis)) {
    cli::cli_abort("Each hemisphere may be given once in {.arg gifti_files}.")
  }
  hemis
}

#' Read HippUnfold label files into atlas rows
#'
#' Each hemisphere indexes the same unfolded template, so vertex overlap is
#' checked within a file, not across the pair.
#' @return A tibble with columns hemi, region, label, colour, vertices.
#' @noRd
read_hippunfold_labels <- function(gifti_files, hemis) {
  rlang::check_installed("gifti", reason = "to read GIFTI label files")
  missing <- gifti_files[!file.exists(gifti_files)]
  if (length(missing)) {
    cli::cli_abort("GIFTI file{?s} not found: {.path {missing}}")
  }

  n_sheet <- read_flatmap_surface(hippunfold_flatmap_path())$n_vertices
  rows <- Map(
    function(file, hemi) {
      check_hippunfold_density(file, n_sheet)
      read_suit_gifti_rows(file, integer(0), hemi = hemi)$rows
    },
    gifti_files,
    hemis
  )
  rows <- unlist(rows, recursive = FALSE, use.names = FALSE)
  if (length(rows) == 0) {
    cli::cli_abort("No regions found in input files")
  }
  dplyr::bind_rows(rows)
}

hippunfold_rows <- function(sampled, lut, pattern) {
  rows <- list()
  mismatched <- character()

  for (hemi in names(sampled)) {
    labels <- sampled[[hemi]]
    for (id in sort(unique(labels[labels > 0L]))) {
      decided <- hippunfold_label_row(id, hemi, labels, lut, pattern)
      rows <- c(rows, decided$row)
      mismatched <- c(mismatched, decided$mismatch)
    }
  }

  list(rows = rows, mismatched = mismatched)
}

hippunfold_label_row <- function(id, hemi, labels, lut, pattern) {
  nothing <- list(row = NULL, mismatch = NULL)

  row <- lut[lut$idx == id, , drop = FALSE]
  if (nrow(row) > 1L) {
    cli::cli_warn(
      "Lookup table gives index {id} {nrow(row)} rows; using the first."
    )
  }
  if (nrow(row) && lut_is_context(row[1L, , drop = FALSE])) {
    return(nothing)
  }
  name <- if (nrow(row)) row$label[1] else paste0("region_", id)

  if (!is.null(pattern) && !grepl(pattern, name)) {
    return(nothing)
  }

  declared <- detect_hemi(name)
  if (declared %in% c("left", "right") && !identical(declared, hemi)) {
    return(list(row = NULL, mismatch = name))
  }

  list(
    row = list(dplyr::tibble(
      hemi = hemi,
      region = label_to_region(name),
      label = paste(hemi, sanitize_label(source_name(name)), sep = "_"),
      colour = lut_colour(row),
      vertices = list(which(labels == id) - 1L)
    )),
    mismatch = NULL
  )
}

#' Refuse a label file that is not at the sheet's density
#'
#' Every index in a coarser file is in range, so nothing downstream notices:
#' the parcels are placed by raw index correspondence between two unrelated
#' meshes and the atlas looks plausible.
#' @noRd
check_hippunfold_density <- function(file, n_sheet) {
  gii <- gifti::readgii(file)
  n <- length(unlist(gii$data[[1]], use.names = FALSE))
  if (!identical(as.integer(n), as.integer(n_sheet))) {
    cli::cli_abort(c(
      "{.path {basename(file)}} is not at the unfolded sheet's density.",
      "x" = "It carries {n} values; the sheet has {n_sheet} vertices.",
      "i" = "Use HippUnfold's {.val 0p5mm} labels."
    ))
  }
  invisible(n)
}


#' Horizontal gap between the left and right unfolded sheets, in sheet units
#' @noRd
hippunfold_sheet_gap <- 5

#' Area below which a hole or gap in the unfolded sheet is filled
#'
#' The sheet is 40 by 20 units, so these are the SUIT thresholds scaled to it.
#' @noRd
hippunfold_hole_threshold <- 1
hippunfold_gap_threshold <- 2

#' Project a hippocampal parcellation onto the unfolded hippocampus
#'
#' One pass per hemisphere, because both index the same template. The right
#' sheet is then translated to sit right of the left one, so the stored
#' geometry is already laid out, as the cortical sf is.
#' @noRd
hippocampal_build_sf_flatmap <- function(
  components,
  surface_path = hippunfold_flatmap_path(),
  verbose = FALSE
) {
  sheets <- lapply(c("left", "right"), function(hemi) {
    labels <- components$core$label[components$core$hemi == hemi]
    if (length(labels) == 0) {
      return(NULL)
    }
    part <- components
    part$vertices_df <- part$vertices_df[part$vertices_df$label %in% labels, ]
    flatmap_build_sf(
      part,
      surface_path,
      context = paste0(hemi, "_hippocampus"),
      view = "flatmap",
      hole_threshold = hippunfold_hole_threshold,
      gap_threshold = hippunfold_gap_threshold,
      verbose = verbose
    )
  })
  names(sheets) <- c("left", "right")
  sheets <- Filter(Negate(is.null), sheets)

  if (length(sheets) == 2) {
    left_bbox <- sf::st_bbox(sheets$left)
    right_bbox <- sf::st_bbox(sheets$right)
    shift <- c(
      left_bbox[["xmax"]] - right_bbox[["xmin"]] + hippunfold_sheet_gap,
      0
    )
    sf::st_geometry(sheets$right) <- sf::st_geometry(sheets$right) + shift
  }

  sf_data <- do.call(rbind, unname(sheets))
  sf::st_as_sf(sf_data)
}


# Hippocampal atlas creation from a volume ----

#' Sample a labelled volume at both hippocampal surfaces
#'
#' The hemisphere of a row comes from the surface that sampled it, never from
#' the label's name: a volume is free to name a structure without saying
#' which side it is on, and the surface always knows.
#'
#' @inheritParams create_hippocampal_from_volume
#' @return A tibble with columns hemi, region, label, colour, vertices.
#' @noRd
read_hippunfold_volume <- function(
  input_volume,
  template,
  input_lut = NULL,
  pattern = NULL
) {
  vol <- read_volume(input_volume, reorient = FALSE)
  n_sheet <- read_flatmap_surface(hippunfold_flatmap_path())$n_vertices

  sampled <- lapply(c(left = "lh", right = "rh"), function(hemi) {
    surface <- hippunfold_surface_path(hemi, template)
    # Not grown: the hippocampal ribbon is the whole subject here, so a
    # vertex the volume says nothing about must stay unclaimed rather than
    # borrow a label from three voxels away.
    labels <- sample_volume_at_surface(
      vol,
      input_volume,
      surface,
      grow = FALSE
    )
    if (length(labels) != n_sheet) {
      # nocov start
      cli::cli_abort(c(
        "The {.val {template}} {.val {hemi}} surface does not match the
         unfolded sheet.",
        "x" = "It has {length(labels)} vertices, the sheet has {n_sheet}.",
        "i" = "Both must be at HippUnfold's {.val 0p5mm} density."
      ))
      # nocov end
    }
    labels
  })

  lut <- resolve_cerebellar_lut(
    vol,
    unlist(sampled, use.names = FALSE),
    input_lut
  )

  built <- hippunfold_rows(sampled, lut, pattern)
  warn_hemisphere_mismatch(built$mismatched)

  if (length(built$rows) == 0L) {
    cli::cli_abort(c(
      "No labels fall on the hippocampal surfaces.",
      "i" = "Check that {.arg input_volume} is in {.val {template}} space,
             and that {.arg pattern} matches labels the volume carries."
    ))
  }

  dplyr::bind_rows(built$rows)
}

hippunfold_rows <- function(sampled, lut, pattern) {
  rows <- list()
  mismatched <- character()

  for (hemi in names(sampled)) {
    labels <- sampled[[hemi]]
    for (id in sort(unique(labels[labels > 0L]))) {
      decided <- hippunfold_label_row(id, hemi, labels, lut, pattern)
      rows <- c(rows, decided$row)
      mismatched <- c(mismatched, decided$mismatch)
    }
  }

  list(rows = rows, mismatched = mismatched)
}

hippunfold_label_row <- function(id, hemi, labels, lut, pattern) {
  nothing <- list(row = NULL, mismatch = NULL)

  row <- lut[lut$idx == id, , drop = FALSE]
  if (nrow(row) > 1L) {
    cli::cli_warn(
      "Lookup table gives index {id} {nrow(row)} rows; using the first."
    )
  }
  if (nrow(row) && lut_is_context(row[1L, , drop = FALSE])) {
    return(nothing)
  }
  name <- if (nrow(row)) row$label[1] else paste0("region_", id)

  if (!is.null(pattern) && !grepl(pattern, name)) {
    return(nothing)
  }

  declared <- detect_hemi(name)
  if (declared %in% c("left", "right") && !identical(declared, hemi)) {
    return(list(row = NULL, mismatch = name))
  }

  list(
    row = list(dplyr::tibble(
      hemi = hemi,
      region = label_to_region(name),
      label = paste(hemi, sanitize_label(source_name(name)), sep = "_"),
      colour = lut_colour(row),
      vertices = list(which(labels == id) - 1L)
    )),
    mismatch = NULL
  )
}

#' The colour a resolved lookup-table row gives, or none
#' @noRd
lut_colour <- function(row) {
  if (nrow(row) && "color" %in% names(row) && !is.na(row$color[1])) {
    return(row$color[1])
  }
  NA_character_
}

#' Report labels naming one hemisphere that the other's surface sampled
#'
#' Dropping them silently would hide the two cases that produce them: a
#' volume in a different space from the one it was sampled in, and a left and
#' right structure that genuinely touch. Both are worth seeing.
#' @noRd
warn_hemisphere_mismatch <- function(mismatched) {
  if (length(mismatched) == 0L) {
    return(invisible(NULL))
  }
  labels <- unique(mismatched) # nolint: object_usage_linter.
  cli::cli_warn(c(
    "Dropped {length(labels)} label{?s} sampled by the opposite
     hemisphere's surface: {.val {labels}}.",
    "i" = "A label naming one side has no business on the other's surface.",
    "i" = "If many were dropped, check that {.arg template} is the space the
           volume is actually in."
  ))
}
