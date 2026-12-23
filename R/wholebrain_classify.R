#' @noRd
wholebrain_resolve_split <- function(
  config,
  dirs,
  projection,
  cortical_labels = NULL,
  subcortical_labels = NULL,
  cerebellar_labels = NULL,
  white_matter_labels = NULL
) {
  files <- as.character(fs::path(dirs$base, "label_split.rds"))
  cached <- load_or_run_step(
    2L,
    config$steps,
    files,
    config$skip_existing,
    "Step 2 (Split labels)",
    signature = step_signature(config$input_volume, config$input_lut)
  )

  if (!cached$run) {
    if (config$verbose) {
      cli::cli_h2("Label classification")
      cli::cli_alert_success("Loaded existing label classification")
    }
    return(cached$data[["label_split.rds"]])
  }

  if (config$verbose) {
    cli::cli_h2("Label classification")
    cli::cli_progress_step(
      "Classifying cortical/subcortical/cerebellar labels"
    )
  }

  split <- wholebrain_classify_labels(
    atlas_data = projection$atlas_data,
    colortable = projection$colortable,
    min_vertices = config$min_vertices,
    cortical_labels = cortical_labels,
    subcortical_labels = subcortical_labels,
    cerebellar_labels = cerebellar_labels,
    white_matter_labels = white_matter_labels,
    verbose = config$verbose
  )

  save_cache_rds(dirs$base, label_split.rds = split)
  if (config$verbose) {
    cli::cli_progress_done()
  }

  split
}

#' Classify volume labels as cortical, subcortical, or cerebellar
#'
#' Classification priority:
#' 1. `cortical_labels`/`subcortical_labels`/`cerebellar_labels`/
#'    `white_matter_labels` function arguments (highest)
#' 2. `type` column on the colortable (`"cortical"`, `"subcortical"`,
#'    `"cerebellar"` or `"white_matter"`)
#' 3. Vertex-count heuristic: labels with >= `min_vertices` on the surface
#'    projection are cortical, the rest subcortical (lowest). It warns
#'    whenever it runs, because it measures a label's surface area rather
#'    than its depth.
#'
#' @param atlas_data Tibble from `wholebrain_project_to_surface()` with
#'   `source_label` and `vertices` columns.
#' @param colortable Colortable data.frame. If it has a `type` column with
#'   values `"cortical"` / `"subcortical"` / `"cerebellar"` /
#'   `"white_matter"`, that is used.
#' @param min_vertices Minimum vertex count on the surface projection for
#'   cortical classification, summed over every region sharing a label name.
#' @param cortical_labels Manual override: force these labels as cortical.
#' @param subcortical_labels Manual override: force these labels as subcortical.
#' @param cerebellar_labels Manual override: force these labels as cerebellar.
#' @param white_matter_labels Manual override: force these labels as white
#'   matter.
#' @param verbose Print classification summary.
#'
#' @return Named list with `cortical_labels`, `subcortical_labels`,
#'   `cerebellar_labels` and `white_matter_labels` (character vectors of
#'   source label names). White matter is kept apart from the three grey
#'   classes because it is the interior the mantle encloses: projected onto
#'   the surface alongside them it would fill the sulci the ribbon exists to
#'   show. Step 6 builds it as its own atlas instead, where nothing it
#'   encloses is being drawn.
#' @noRd
wholebrain_classify_labels <- function(
  atlas_data,
  min_vertices = 50L,
  verbose = FALSE,
  colortable = NULL,
  cortical_labels = NULL,
  subcortical_labels = NULL,
  cerebellar_labels = NULL,
  white_matter_labels = NULL
) {
  declared <- declared_context_labels(colortable)
  if (length(declared)) {
    colortable <- slice(colortable, which(!colortable$label %in% declared))
    # Keys on `source_label`: `label` already carries its hemisphere prefix.
    if (!is.null(atlas_data) && "source_label" %in% names(atlas_data)) {
      keep <- which(!atlas_data$source_label %in% declared)
      atlas_data <- slice(atlas_data, keep)
    }
  }

  prep <- classify_labels_inputs(atlas_data, colortable)
  vertex_counts <- prep$vertex_counts

  assigned <- classify_labels_assign(
    prep,
    colortable,
    cortical_labels,
    subcortical_labels,
    cerebellar_labels,
    white_matter_labels
  )
  classified_cortical <- assigned$cortical
  classified_subcortical <- assigned$subcortical
  classified_cerebellar <- assigned$cerebellar
  classified_white <- assigned$white_matter

  if (length(assigned$remaining) > 0) {
    auto <- classify_labels_auto(assigned, prep, min_vertices)
    classified_cortical <- c(classified_cortical, auto$cortical)
    classified_subcortical <- c(classified_subcortical, auto$subcortical)
  }

  if (verbose) {
    classify_labels_log_summary(
      classified_cortical,
      classified_subcortical,
      classified_cerebellar,
      classified_white,
      vertex_counts
    )
  }

  list(
    cortical_labels = classified_cortical,
    subcortical_labels = classified_subcortical,
    cerebellar_labels = classified_cerebellar,
    white_matter_labels = classified_white,
    context_labels = declared,
    vertex_counts = vertex_counts
  )
}

#' The labels a whole-brain lookup table declares as backdrop
#'
#' A row the author marked as context is not a region, so it is withheld
#' from classification rather than being sorted into one of the three
#' outputs. The declaration is the author's; the pipeline does not infer it
#' from the label's name.
#' @param colortable The loaded lookup table, or `NULL`.
#' @return Character vector of labels, empty when nothing is declared.
#' @noRd
declared_context_labels <- function(colortable) {
  if (is.null(colortable) || !nrow(colortable)) {
    return(character(0))
  }
  as.character(colortable$label[lut_is_context(colortable)])
}

#' Vertex counts and the full label universe used for classification
#' @noRd
classify_labels_inputs <- function(atlas_data, colortable) {
  parcels <- atlas_data[!is_context_region(atlas_data$source_label), ]
  vertex_counts <- tapply(
    vapply(parcels$vertices, length, integer(1)),
    parcels$source_label,
    sum
  )

  projected_labels <- names(vertex_counts)

  volume_labels <- if (!is.null(colortable)) colortable$label else character(0)
  all_labels <- union(projected_labels, volume_labels)

  list(
    vertex_counts = vertex_counts,
    projected_labels = projected_labels,
    all_labels = all_labels
  )
}

#' Assign labels from the manual overrides and the LUT `type` column
#'
#' @return List with the labels classified so far plus the still-unassigned
#'   `remaining` labels.
#' @noRd
classify_labels_assign <- function(
  prep,
  colortable,
  cortical_labels,
  subcortical_labels,
  cerebellar_labels,
  white_matter_labels = NULL
) {
  manual <- classify_labels_manual(
    prep$all_labels,
    cortical_labels,
    subcortical_labels,
    cerebellar_labels,
    white_matter_labels
  )
  classified_cortical <- manual$cortical
  classified_subcortical <- manual$subcortical
  classified_cerebellar <- manual$cerebellar

  remaining <- setdiff(
    prep$all_labels,
    c(
      classified_cortical,
      classified_subcortical,
      classified_cerebellar,
      manual$white_matter
    )
  )

  check_lut_type(colortable)
  classified_white <- manual$white_matter
  has_type <- !is.null(colortable) && "type" %in% names(colortable)
  if (has_type && length(remaining) > 0) {
    by_type <- classify_labels_by_type(colortable, remaining)
    classified_cortical <- c(classified_cortical, by_type$cortical)
    classified_subcortical <- c(classified_subcortical, by_type$subcortical)
    classified_cerebellar <- c(classified_cerebellar, by_type$cerebellar)
    classified_white <- c(classified_white, by_type$white_matter)
    remaining <- setdiff(
      remaining,
      c(
        classified_cortical,
        classified_subcortical,
        classified_cerebellar,
        classified_white
      )
    )
  }

  list(
    cortical = classified_cortical,
    subcortical = classified_subcortical,
    cerebellar = classified_cerebellar,
    white_matter = classified_white,
    remaining = remaining
  )
}

#' Classify the still-unassigned labels with the vertex-count heuristic
#'
#' The last resort: it measures how much surface a label covers, not where
#' the label sits, so a small cortical parcel is indistinguishable from a
#' deep structure. Warns unconditionally, because silently guessing this is
#' how atlases have shipped with half their parcels in the wrong table.
#' @noRd
classify_labels_auto <- function(assigned, prep, min_vertices) {
  vertex_counts <- prep$vertex_counts
  projected_remaining <- intersect(assigned$remaining, prep$projected_labels)
  volume_only <- setdiff(assigned$remaining, prep$projected_labels)

  warn_vertex_count_fallback(length(projected_remaining))
  warn_volume_only_subcortical(volume_only)

  auto_cortical <- projected_remaining[
    vertex_counts[projected_remaining] >= min_vertices
  ]
  auto_subcortical <- c(
    projected_remaining[vertex_counts[projected_remaining] < min_vertices],
    volume_only
  )

  list(cortical = auto_cortical, subcortical = auto_subcortical)
}

#' Say that labels absent from the surface were taken to be subcortical
#'
#' A label in the volume that reached no cortical vertex is put in the
#' subcortical bucket. That is a reasonable default -- a structure the
#' cortical surface does not see is usually deep -- but it is a default, not a
#' measurement, and it was applied in silence.
#'
#' Reported separately from the vertex-count fallback because the two are
#' different claims. That one says a label was sized and found small; this one
#' says a label was never measured at all. They were easy to confuse when only
#' the first was reported: a run that put nineteen labels in the subcortical
#' bucket while announcing fourteen vertex-count guesses left the other five
#' unaccounted for.
#' @noRd
warn_volume_only_subcortical <- function(volume_only) {
  if (length(volume_only) == 0L) {
    return(invisible(NULL))
  }
  cli::cli_warn(
    c(
      "{length(volume_only)} label{?s} {?is/are} in the volume but not on the
      cortical surface, and {?was/were} taken to be subcortical.",
      "x" = "Assumed subcortical: {.val {volume_only}}",
      "i" = "Nothing measured these; a structure the cortical surface does
      not reach is usually deep, but declare them with a {.field type} column
      if any is not."
    ),
    wrap = TRUE
  )
  invisible(NULL)
}

#' Warn that labels were classified by size rather than by anatomy
#' @noRd
warn_vertex_count_fallback <- function(n) {
  if (n == 0L) {
    return(invisible(NULL))
  }
  cli::cli_warn(
    c(
      "Classified {n} label{?s} by surface vertex count, not by anatomy.",
      "!" = "The vertex count measures how much surface a label covers, so a
      small cortical parcel and a deep structure look the same to it.",
      "i" = "Declare the labels instead: {.fn lut_classify_anatomy} fills in
      a {.field type} column from FreeSurfer's {.field aparc+aseg}, or pass
      {.code force_type = list(cortical = , subcortical = , cerebellar = )}."
    ),
    wrap = TRUE
  )
  invisible(NULL)
}

#' Apply explicit cortical/subcortical/cerebellar/white-matter overrides
#'
#' Returns the labels matched by the manual override vectors. Warns about
#' subcortical labels that are not present in the data.
#' @noRd
classify_labels_manual <- function(
  all_labels,
  cortical_labels,
  subcortical_labels,
  cerebellar_labels,
  white_matter_labels = NULL
) {
  requested <- list(
    cortical = cortical_labels,
    subcortical = subcortical_labels,
    cerebellar = cerebellar_labels,
    white_matter = white_matter_labels
  )

  warn_unmatched_overrides(requested, all_labels)

  lapply(requested, function(labels) {
    if (is.null(labels)) character(0) else intersect(labels, all_labels)
  })
}

#' Say which manually classified labels the atlas does not have
#'
#' An override names labels the caller knows better than the pipeline does.
#' One that matches nothing is almost always a typo or a spelling from another
#' parcellation, and `intersect()` drops it without a word -- so the label the
#' caller meant is never overridden and goes to automatic classification
#' instead. The override does not fail; it is quietly replaced by a guess,
#' which is worse than being refused.
#'
#' Every override argument is checked through one path. Near-identical
#' branches are how only `subcortical_labels` came to be checked: the other
#' two were written by copying the branch that did the work and dropping the
#' part that validates.
#'
#' @param requested Named list of the override arguments, `NULL` where not
#'   supplied.
#' @param all_labels Every label the volume and the projection have between
#'   them.
#' @noRd
warn_unmatched_overrides <- function(requested, all_labels) {
  unmatched <- lapply(requested, setdiff, y = all_labels)
  unmatched <- unmatched[lengths(unmatched) > 0L]
  if (length(unmatched) == 0L) {
    return(invisible(NULL))
  }

  bullets <- vapply(
    names(unmatched),
    function(group) {
      cli::format_inline(
        "{.arg {paste0(group, '_labels')}}: {.val {unmatched[[group]]}}"
      )
    },
    character(1),
    USE.NAMES = FALSE
  )
  total <- sum(lengths(unmatched)) # nolint: object_usage_linter.

  cli::cli_warn(
    c(
      "{total} manually classified label{?s} {?is/are} not in this atlas, so
      {?that override/those overrides} had no effect.",
      stats::setNames(bullets, rep("x", length(bullets))),
      "i" = "Check the spelling against the lookup table. A label named here
      that the atlas does not have leaves the one you meant to be classified
      automatically instead."
    ),
    wrap = TRUE
  )
  invisible(NULL)
}

#' Classify the still-unassigned labels using the LUT `type` column
#' @noRd
classify_labels_by_type <- function(colortable, remaining) {
  of_type <- function(type) {
    intersect(remaining, colortable$label[colortable$type == type])
  }
  list(
    cortical = of_type("cortical"),
    subcortical = of_type("subcortical"),
    cerebellar = of_type("cerebellar"),
    white_matter = of_type("white_matter")
  )
}

#' Print the cortical/subcortical/cerebellar classification summary
#' @noRd
classify_labels_log_summary <- function(
  classified_cortical,
  classified_subcortical,
  classified_cerebellar,
  classified_white,
  vertex_counts
) {
  cli::cli_alert_info(
    "{length(classified_cortical)} cortical,
    {length(classified_subcortical)} subcortical,
    {length(classified_cerebellar)} cerebellar labels",
    wrap = TRUE
  )
  if (length(classified_white) > 0) {
    cli::cli_alert_info(
      "{length(classified_white)} white matter label{?s}:
      {.val {classified_white}}",
      wrap = TRUE
    )
  }
  if (length(classified_subcortical) > 0) {
    # nolint start: object_usage_linter.
    sub_info <- paste(
      classified_subcortical,
      paste0("(", vertex_counts[classified_subcortical], "v)"),
      collapse = ", "
    )
    # nolint end
    cli::cli_alert("Subcortical: {sub_info}")
  }
  if (length(classified_cerebellar) > 0) {
    # nolint start: object_usage_linter.
    cer_info <- paste(
      classified_cerebellar,
      paste0("(", vertex_counts[classified_cerebellar], "v)"),
      collapse = ", "
    )
    # nolint end
    cli::cli_alert("Cerebellar: {cer_info}")
  }
  invisible(NULL)
}
