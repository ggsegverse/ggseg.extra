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
  # The directory is not named after the tool: R CMD build drops any
  # directory whose name ends in "old", and "hippunfold" does.
  path <- system.file(
    "extdata",
    "hippocampus",
    "tpl-avg_space-unfold_den-0p5mm_midthickness.surf.gii",
    package = "ggseg.extra"
  )
  if (path == "") {
    # nocov start
    cli::cli_abort(
      "HippUnfold unfolded surface not found in ggseg.extra installation"
    )
    # nocov end
  }
  path
}


# Hippocampal atlas creation ----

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

  rows <- Map(
    function(file, hemi) {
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
