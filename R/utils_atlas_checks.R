#' How many regions an atlas declares, counting `NULL` as none
#'
#' Pipelines that assemble several atlases report a count per part, and a
#' part that was skipped is `NULL` rather than an empty atlas.
#' @noRd
n_atlas_regions <- function(atlas) {
  if (is.null(atlas)) {
    return(0L)
  }
  length(ggseg.formats::atlas_labels(atlas))
}

#' The vertex space a type's indices are expected to address
#'
#' The ecosystem resamples every atlas into one space per type, which is why
#' the type is allowed to imply the space at all. The count is read from the
#' mesh rather than written down, so it cannot drift from the surface the
#' renderer will actually use. A type that stores no vertices has no space.
#' @noRd
vertex_space_size <- function(type) {
  switch(
    type,
    cortical = nrow(ggseg.formats::get_brain_mesh("lh")$vertices),
    cerebellar = nrow(ggseg.formats::get_cerebellar_mesh()$vertices),
    hippocampal = nrow(ggseg.formats::get_hippocampal_mesh("lh")$vertices),
    NULL
  )
}

#' Warn when a freshly built atlas's vertices do not fit its space
#'
#' A vertex index means nothing without the surface it counts into, so an
#' atlas built against a denser surface than its type implies is not slightly
#' wrong -- the indices that happen to fit point at different anatomy, and
#' the renderer discards the rest. Three distributed atlases carry fsaverage7
#' indices on a fsaverage5 type for exactly this reason, and nothing caught
#' it at build time.
#'
#' This warns rather than aborting because the 2D geometry is unaffected and
#' still correct: a build whose flat maps are right should not be thrown away
#' over its 3D indices.
#' @noRd
check_vertex_space <- function(atlas) {
  if (is.null(atlas) || !ggseg.formats::is_ggseg_atlas(atlas)) {
    return(invisible(atlas))
  }

  # Type first: the accessor below signals 'no vertices' by erroring.
  size <- vertex_space_size(ggseg.formats::atlas_type(atlas))
  if (is.null(size)) {
    return(invisible(atlas))
  }

  vertices <- tryCatch(
    ggseg.formats::atlas_vertices(atlas),
    error = function(e) NULL
  )
  if (!is.data.frame(vertices) || is.null(vertices$vertices)) {
    return(invisible(atlas))
  }

  idx <- unlist(vertices$vertices, use.names = FALSE)
  outside <- sum(idx + 1L > size | idx < 0L)
  if (outside == 0) {
    return(invisible(atlas))
  }

  pct <- round(100 * outside / length(idx), 1) # nolint: object_usage_linter.
  cli::cli_warn(
    c(
      "Vertex indices do not fit the {.field {ggseg.formats::atlas_type(atlas)}}
      vertex space.",
      "x" = "{outside} of {length(idx)} ({pct}%) fall outside its {size}
      vertices.",
      "i" = "The source was most likely a denser surface; resample it before
      building, or the 3D rendering draws the wrong vertices.",
      "i" = "The 2D geometry is unaffected."
    ),
    wrap = TRUE
  )

  invisible(atlas)
}

#' Report a freshly built atlas whose 2D geometry covers too little of `core`
#'
#' A post-condition on a build, not a property of an atlas. The pipelines prune
#' labels that fail to tessellate one at a time (see
#' [drop_labels_without_geometry()]), which keeps `core` and the geometry in
#' step but says nothing about *how much* of the parcellation survived the
#' projection. A build that lost a fifth of its regions between the view
#' assembly, the view gathering and the polygon conversion is almost always
#' badly tuned slabs, a wrong hemisphere or a projection the structures are too
#' small for -- and the author is still at the keyboard, so this is the moment
#' to say it.
#'
#' Warn rather than abort: the shortest of these pipelines reads a surface, and
#' the longest runs for hours. Throwing the result away over a threshold would
#' cost more than the mis-built atlas it saved. The warning is not gated on
#' `verbose`, for the same reason the label drops are not: it reports data loss.
#'
#' A 3D-only build has no 2D geometry to measure and is left alone.
#'
#' @param atlas A finished `ggseg_atlas`, or `NULL` for a run that stopped
#'   before assembling one.
#' @param min_coverage Share of `core` labels that must carry geometry, between
#'   0 and 1. `0` turns the check off.
#' @return `atlas`, unchanged, invisibly.
#' @noRd
check_atlas_coverage <- function(atlas, min_coverage = get_min_coverage()) {
  if (is.null(atlas) || min_coverage <= 0) {
    return(invisible(atlas))
  }

  # Pipeline tests hand the finalizers a bare list with the class on it.
  if (!ggseg.formats::is_ggseg_atlas(atlas)) {
    return(invisible(atlas))
  }

  geom <- ggseg.formats::atlas_geom(atlas)
  if (!is.data.frame(geom)) {
    return(invisible(atlas))
  }

  # Accessors return the raw `core` column, so take the vocabulary
  # explicitly rather than counting rows.
  labels <- ggseg.formats::atlas_labels(atlas)
  named <- unique(labels[!is.na(labels)])
  if (length(named) == 0) {
    return(invisible(atlas))
  }
  drawn <- unique(geom$label[!is.na(geom$label)])
  missing <- setdiff(named, drawn)
  coverage <- 1 - length(missing) / length(named)

  if (coverage < min_coverage) {
    cli::cli_warn(
      c(
        "2D geometry covers {.strong {round(coverage * 100)}%} of the
        {length(named)} {.field core} label{?s}, below
        {.strong {round(min_coverage * 100)}%}.",
        "x" = "No geometry: {.val {missing}}",
        "i" = "Raise {.arg min_coverage} to accept this build, or {.val 0}
        to turn the check off."
      ),
      wrap = TRUE
    )
  }

  invisible(atlas)
}
