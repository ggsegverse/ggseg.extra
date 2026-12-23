#' Give a core table its `display` column
#'
#' Every atlas a pipeline builds carries `names`, the display name of each
#' region. Rows without one take their region, so the column is always
#' complete and always a character vector.
#' @param core Core data frame with at least `region`.
#' @return `core` with a `names` column after `label`.
#' @noRd
core_with_display <- function(core, source = NULL) {
  given <- if ("display" %in% names(core)) {
    as.character(core$display)
  } else {
    rep(NA_character_, nrow(core))
  }
  blank <- function(x) is.na(x) | !nzchar(trimws(x))

  missing <- blank(given)
  if (!is.null(source)) {
    from_source <- as.character(source)
    take <- missing & !blank(from_source)
    given[take] <- from_source[take]
    missing <- blank(given)
  }
  given[missing] <- as.character(core$region)[missing]
  core$display <- given
  core
}

#' Build core, palette, and vertices/meshes from atlas data
#'
#' Consolidates the repeated pattern of building atlas components from a
#' data frame containing hemi, region, label, colour, and vertices/mesh columns.
#'
#' Labels are sanitized to be filesystem-safe (spaces, parentheses, and
#' slashes are replaced). Human-readable names are kept in the `region` column.
#'
#' Labels with empty vertices are filtered out (these are context-only regions
#' like the medial wall that will only appear in sf geometry).
#'
#' @param atlas_data Data frame with hemi, region, label, colour columns
#'   and either vertices (list column) or mesh (list column)
#' @return Named list with core, palette, and either vertices_df or meshes_df
#' @noRd
#' @importFrom dplyr distinct bind_rows
build_atlas_components <- function(atlas_data) {
  atlas_data$label <- sanitize_label(atlas_data$label)

  if ("vertices" %in% names(atlas_data)) {
    vertex_lengths <- vapply(atlas_data$vertices, length, integer(1))
    atlas_data <- atlas_data[vertex_lengths > 0, , drop = FALSE]
  }

  core_columns <- intersect(
    c("hemi", "region", "label", "display"),
    names(atlas_data)
  )
  core <- distinct(atlas_data[core_columns])
  core <- core_with_display(core, source = source_name(core$label))

  raw_colours <- stats::setNames(atlas_data$colour, atlas_data$label)
  raw_colours <- raw_colours[!duplicated(names(raw_colours))]

  # Colours are never invented: no lookup table means no palette.
  palette <- if (carries_no_colour(raw_colours)) NULL else raw_colours

  result <- list(core = core, palette = palette)

  if ("vertices" %in% names(atlas_data)) {
    vertices_df <- data.frame(
      label = atlas_data$label,
      stringsAsFactors = FALSE
    )
    vertices_df$vertices <- atlas_data$vertices
    result$vertices_df <- vertices_df
  }

  if ("mesh" %in% names(atlas_data)) {
    meshes_df <- data.frame(
      label = atlas_data$label,
      stringsAsFactors = FALSE
    )
    meshes_df$mesh <- atlas_data$mesh
    result$meshes_df <- meshes_df
  }

  if ("vol_idx" %in% names(atlas_data)) {
    result$vol_idx <- stats::setNames(
      atlas_data$vol_idx,
      atlas_data$label
    )
  }

  result
}

#' @noRd
finalize_atlas <- function(
  atlas,
  config,
  dirs,
  start_time,
  type_label = "Brain",
  unit = "regions",
  early_step = 1L
) {
  cleanup_working_dir(config, dirs)

  steps <- config$steps

  if (config$verbose) {
    if (!is.null(atlas)) {
      # fmt: skip
      type <- if (max(steps) == early_step) { # nolint
        "3D"
      } else {
        type_label
      }
      n_units <- n_atlas_regions(atlas) # nolint: object_usage_linter.
      cli::cli_alert_success("{type} atlas created with {n_units} {unit}")
    } else {
      cli::cli_alert_success(
        "Completed {cli::qty(length(steps))}step{?s} {.val {steps}}"
      )
    }
    log_elapsed(start_time) # nolint: object_usage_linter.
  }

  if (is.null(atlas)) {
    return(invisible(NULL))
  }

  check_atlas_coverage(atlas, config$min_coverage %||% get_min_coverage())
  check_vertex_space(atlas)

  if (ggseg.formats::is_atlas_sf(atlas)) {
    atlas <- ggseg.formats::as_polygon_atlas(atlas)
  }
  atlas
}
