# Geometry processing functions for atlas creation ----

#' Round off an atlas's voxel staircase
#'
#' Smooths the outlines in an atlas's sf geometry, turning voxel-edge
#' stair-steps into curves. Shared boundaries between neighbouring regions are
#' closed again afterwards, so the parcellation stays gap-free.
#'
#' @param atlas A `ggseg_atlas` object with sf data.
#' @param smoothness Smoothing strength, 0 to 1. The default 0.4 rounds a
#'   millimetre voxel grid without distorting shapes.
#' @param method How to smooth. `"chaikin"` (the default), `"ksmooth"` and
#'   `"spline"` move vertices, so holes stay open. `"close"` rounds solid
#'   shapes more cleanly but fills holes narrower than the smoothing
#'   distance. See details.
#' @param vertex_budget `"preserve"` (the default) simplifies the rounded
#'   geometry back towards the vertex count it started with; `"free"` lets it
#'   grow. See details.
#' @param close_gaps Whether to close the hairline gaps rounding opens along
#'   shared boundaries. Set `FALSE` for geometry that is not a coverage, such
#'   as separate tract tubes.
#' @param pattern Which labels to smooth: a regular expression, or a function
#'   that takes the atlas and returns one. Pass `context_pattern`, without
#'   calling it, to select the atlas's context.
#' @param span Smoothing window in the atlas's own units, for
#'   `method = "arc"`. Required for that method, ignored by the others.
#' @param exclude Optional regex. Matching labels are left alone. Only one of
#'   `pattern` or `exclude` may be given.
#' @template deprecated_labels_pattern
#'
#' @details
#' # Choosing a method
#'
#' `"chaikin"`, `"ksmooth"` and `"spline"` come from [smoothr::smooth()] and
#' move vertices rather than dilating the shape, so enclosed holes survive.
#' `"chaikin"` is the default because the default must preserve sulci: a
#' brain's shape is largely its holes, and a method that fills them is the
#' wrong thing to do to geometry you have not looked at yet.
#'
#' `"close"` is a morphological closing: a positive then negative
#' [sf::st_buffer()]. It rounds outlines more cleanly than the vertex movers,
#' but **fills holes narrower than the smoothing distance**. On a thin
#' cortical ribbon that erases the sulci and welds the gyri into a solid
#' mantle -- at `smoothness = 0.4` on a millimetre grid it took one aseg
#' backdrop from 463 enclosed rings to 27. Reach for it on solid shapes, such
#' as tract tubes, where there are no holes to lose.
#'
#' `"arc"` is the odd one out, and takes `span` rather than `smoothness`. The
#' others all work between neighbouring vertices, which is the right scale for
#' a voxel staircase, where a step *is* a vertex or two. It is the wrong scale
#' for a small structure traced at high fidelity: there the outline follows a
#' coarse mask with many vertices per bump, the kernel sits far below the bump,
#' and the result comes back looking untouched. On the `suit` atlas's deep
#' nuclei every other method was visually identical to no smoothing at all,
#' at every strength, and `vertex_budget = "free"` added sixteen times the
#' vertices without changing the shape.
#'
#' `"arc"` windows by distance along the outline instead, so `span` means the
#' same thing however finely that outline happens to be traced. Give it the
#' width of the bumps you want gone, in the atlas's own units. It moves
#' vertices without adding any, so `vertex_budget` does not apply, and it
#' keeps a boundary two structures share: rings are reconciled after
#' smoothing, or neighbours pull apart exactly where they touch.
#'
#' `smoothness` means the same amount of smoothing whichever of the other
#' methods you pick, so switching between them does not mean re-finding the
#' value.
#'
#' # What rounding costs
#'
#' Rounding a corner replaces it with an arc, and an arc costs vertices: a
#' morphological close lays down eight segments per quarter turn. Left alone,
#' smoothing can leave an atlas several times larger than it found it and undo
#' any simplification that came before.
#'
#' `vertex_budget = "preserve"` therefore simplifies the rounded geometry back
#' towards its original count. That is a real simplification pass, so shapes
#' move a little beyond what the rounding alone did, and it stops once a pass
#' buys nothing: geometry already as sparse as its shapes allow, such as a raw
#' voxel tracing, keeps some of the growth.
#'
#' @return The `ggseg_atlas`, with its geometry rounded off.
#' @family atlas geometry
#' @seealso [atlas_polish()], which simplifies and smooths in one call and is
#'   what most builds want; [atlas_simplify()] to reduce the vertex count;
#'   [atlas_dilate()] to grow or shrink regions. Simplify before smoothing,
#'   never after.
#' @export
#' @importFrom sf st_make_valid
#'
#' @examplesIf rlang::is_installed("smoothr")
#' dk <- ggseg.formats::dk()
#' aseg <- ggseg.formats::aseg()
#'
#' # Round off the voxel staircase.
#' atlas_smooth(dk, smoothness = 0.4)
#'
#' \dontrun{
#' # Leave the brain outline alone.
#' atlas_smooth(dk, smoothness = 0.4, exclude = context_pattern)
#'
#' # `close` rounds compact structures more smoothly, but fills holes
#' # narrower than the smoothing distance -- so it suits the structures of a
#' # subcortical atlas, not a cortical ribbon and not the brain outline.
#' atlas_smooth(
#'   aseg,
#'   smoothness = 0.4,
#'   method = "close",
#'   exclude = context_pattern
#' )
#' }
atlas_smooth <- function(
  atlas,
  smoothness = 0.4,
  method = c("chaikin", "close", "ksmooth", "spline", "arc"),
  vertex_budget = c("preserve", "free"),
  close_gaps = TRUE,
  pattern = NULL,
  exclude = NULL,
  span = NULL,
  labels = lifecycle::deprecated()
) {
  pattern <- resolve_renamed_arg(
    pattern,
    labels,
    "atlas_smooth",
    "labels",
    "pattern",
    "1.9.9.9174"
  )
  method <- match.arg(method)
  vertex_budget <- match.arg(vertex_budget)
  span <- check_smoothing_strength(method, smoothness, span)
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)
  pattern <- resolve_label_selector(pattern, atlas)
  exclude <- resolve_label_selector(exclude, atlas)
  geom <- ggseg.formats::atlas_geom(atlas)
  if (is.null(geom)) {
    cli::cli_warn("Atlas has no 2D geometry, nothing to smooth")
    return(atlas)
  }

  if (!is.null(pattern) && !is.null(exclude)) {
    cli::cli_abort(
      "Specify only one of {.arg pattern} or {.arg exclude}, not both."
    )
  }

  if (smoothing_does_nothing(method, smoothness, span)) {
    return(atlas)
  }

  was_polygon <- ggseg.formats::is_atlas_polygon(atlas)
  sf_data <- ggseg.formats::atlas_geom(ggseg.formats::as_sf_atlas(atlas))

  before <- sf_data
  selected <- dilate_mask(before$label, pattern, exclude)
  sf_data <- geometry_op_subset(
    sf_data,
    pattern,
    exclude,
    function(d) {
      smooth_sf_light(d, smoothness = smoothness, method = method, span = span)
    },
    what = "smooth"
  )
  if (!identical(sf_data, before)) {
    sf_data <- settle_smoothed_geometry(
      sf_data,
      before,
      selected,
      close_gaps = close_gaps,
      vertex_budget = vertex_budget,
      method = method,
      pattern = pattern,
      exclude = exclude
    )
  }

  out <- rehydrate_smoothed_atlas(atlas, sf_data, was_polygon)
  restore_unselected(out, atlas, pattern, exclude)
}


#' Simplify and smooth an atlas against a vertex budget
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' The two things a finished atlas usually needs at once: fewer vertices, and
#' its voxel staircase rounded off. Doing them separately means deciding which
#' order they go in, and the answer is not obvious - rounding *adds* vertices,
#' so smoothing after simplifying undoes some of the reduction, while
#' simplifying after smoothing replaces the new curves with straight chords
#' and puts the staircase back.
#'
#' `atlas_polish()` owns that order so a build does not have to rediscover it.
#'
#' @details
#' `keep` is a budget on the result, not on an intermediate: the atlas is
#' simplified to `keep` of the vertices it arrived with, then rounded under
#' [atlas_smooth()]'s `"preserve"` budget, which simplifies the rounding back
#' towards that same count.
#'
#' It is a dial rather than a guarantee, and the low end is the loose end.
#' Simplification will not take a ring below the handful of vertices that
#' holds its shape, so an atlas of many small rings lands well above what was
#' asked. On `ggsegJHU`'s tract atlas (14,667 vertices):
#'
#' | `keep` | asked | [atlas_simplify()] alone | `atlas_polish()` |
#' |---|---|---|---|
#' | 0.05 | 733 | 2,636 | 3,989 |
#' | 0.10 | 1,467 | 3,341 | 4,890 |
#' | 0.20 | 2,933 | 4,729 | 6,437 |
#' | 0.50 | 7,334 | 8,570 | 10,417 |
#'
#' Most of that gap is the floor, not the rounding: [atlas_simplify()] on its
#' own misses the same target the same way. Rounding then adds roughly a third
#' more, which the `"preserve"` budget takes back only as far as the floor
#' allows. Ask for what you want, then look at what you got.
#'
#' @param atlas A `ggseg_atlas`.
#' @param keep Proportion of the original vertices to aim for. See details.
#' @param smoothness Smoothing strength between 0 and 1, passed to
#'   [atlas_smooth()].
#' @param method Smoothing method, passed to [atlas_smooth()]. The default
#'   `"chaikin"` keeps holes open; `"close"` rounds solid shapes more cleanly
#'   but fills them.
#' @param pattern Which labels to polish: a regular expression, or a function
#'   that takes the atlas and returns one. Pass `context_pattern`, without
#'   calling it, to select the atlas's context.
#' @param exclude Optional regex. Matching labels are left alone.
#' @template deprecated_labels_pattern
#' @param close_gaps Whether to hand back the slivers the operations open
#'   between neighbouring regions. See [atlas_smooth()].
#'
#' @return The `ggseg_atlas`, simplified and rounded.
#' @family atlas geometry
#' @seealso [atlas_simplify()] and [atlas_smooth()] for the separate steps,
#'   when a build needs to interleave them differently.
#' @export
#'
#' @examplesIf rlang::is_installed("smoothr")
#' dk <- ggseg.formats::dk()
#' sum(count_vertices(dk))
#'
#' polished <- atlas_polish(dk, keep = 0.2)
#' sum(count_vertices(polished))
#'
#' \dontrun{
#' # The usual shape of a build: the context silhouette and the structures
#' # want different budgets, so they get a call each.
#' dk |>
#'   atlas_polish(
#'     keep = 0.4,
#'     smoothness = 0.4,
#'     method = "chaikin",
#'     pattern = context_pattern
#'   ) |>
#'   atlas_polish(keep = 0.1, smoothness = 0.4, exclude = context_pattern)
#' }
atlas_polish <- function(
  atlas,
  keep = 0.1,
  smoothness = 0.4,
  method = c("chaikin", "close", "ksmooth", "spline"),
  close_gaps = TRUE,
  pattern = NULL,
  exclude = NULL,
  labels = lifecycle::deprecated()
) {
  pattern <- resolve_renamed_arg(
    pattern,
    labels,
    "atlas_polish",
    "labels",
    "pattern",
    "1.9.9.9174"
  )
  method <- match.arg(method)
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)

  atlas <- atlas_simplify(
    atlas,
    keep = keep,
    pattern = pattern,
    exclude = exclude,
    close_gaps = close_gaps
  )
  atlas_smooth(
    atlas,
    smoothness = smoothness,
    pattern = pattern,
    exclude = exclude,
    method = method,
    vertex_budget = "preserve",
    close_gaps = close_gaps
  )
}


#' Grow or shrink an atlas's regions
#'
#' @description
#' Buffers region geometry outward, so structures too thin to read at
#' plotting size survive. This is the post-creation counterpart of the
#' snapshot-stage dilation the atlas pipelines used to apply: it works on the
#' finished atlas, so a build does not have to be repeated to retune it.
#'
#' @details
#' `amount` is a distance in the atlas's own geometry units, not voxels or
#' pixels. Start small and look: a value that reads well on one atlas will
#' not transfer to another built on a different grid.
#'
#' Dilate the structures, not the anatomical context. Grown by even a little,
#' a grey brain silhouette closes its sulci and flattens into a blob, so pass
#' `exclude` (or `pattern`) to keep it out.
#'
#' @param atlas A `ggseg_atlas` object with 2D geometry.
#' @param amount Buffer distance in geometry units. Positive grows a region,
#'   negative shrinks it, `0` returns the atlas unchanged.
#' @param pattern,exclude Which labels to dilate, or which to leave alone:
#'   a regular expression, or a function that takes the atlas and returns
#'   one. Pass `context_pattern`, without calling it, to select the atlas's
#'   context. Give at most one.
#' @template deprecated_labels_pattern
#'
#' @return The `ggseg_atlas`, in the representation it arrived in.
#' @family atlas geometry
#' @seealso [atlas_smooth()] and [atlas_simplify()], the other post-creation
#'   geometry steps.
#' @export
#' @examples
#' dk <- ggseg.formats::dk()
#'
#' # Grow the structures and leave the grey brain alone
#' atlas_dilate(dk, 0.5, exclude = context_pattern)
atlas_dilate <- function(
  atlas,
  amount,
  pattern = NULL,
  exclude = NULL,
  labels = lifecycle::deprecated()
) {
  pattern <- resolve_renamed_arg(
    pattern,
    labels,
    "atlas_dilate",
    "labels",
    "pattern",
    "1.9.9.9174"
  )
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)
  pattern <- resolve_label_selector(pattern, atlas)
  exclude <- resolve_label_selector(exclude, atlas)
  check_dilate_args(amount, pattern, exclude)

  if (is.null(ggseg.formats::atlas_geom(atlas))) {
    cli::cli_warn("Atlas has no 2D geometry, nothing to dilate")
    return(atlas)
  }
  if (amount == 0) {
    return(atlas)
  }

  was_polygon <- ggseg.formats::is_atlas_polygon(atlas)
  sf_data <- ggseg.formats::atlas_geom(ggseg.formats::as_sf_atlas(atlas))

  mask <- dilate_mask(sf_data$label, pattern, exclude)
  if (!any(mask)) {
    cli::cli_warn("No labels matched, nothing to dilate")
    return(atlas)
  }

  sf_data$geometry[mask] <- sf::st_buffer(sf_data$geometry[mask], amount)
  emptied <- sf::st_is_empty(sf_data$geometry)
  sf_data <- sf_data[!emptied, , drop = FALSE]

  # The sf round-trip re-creates coordinate columns, so an excluded row
  # must be restored verbatim.
  original <- atlas
  atlas <- rehydrate_smoothed_atlas(atlas, sf_data, was_polygon)
  atlas <- drop_eroded_regions(atlas, unique(sf_data$label), emptied)
  restore_unselected(atlas, original, pattern, exclude)
}


#' Count the vertices an atlas carries
#'
#' Reports how many polygon vertices each region is drawn from. The total is
#' the figure the `create_*()` pipelines warn about when an atlas is large,
#' and the one [atlas_simplify()] brings down, so it is the number to watch
#' when tuning an atlas for size.
#'
#' Counts are summed across views, so a region that appears on the lateral
#' and medial views is reported once.
#'
#' @param atlas A `ggseg_atlas`.
#' @return A named integer vector, one element per geometry label value, in the
#'   order those values appear in the atlas. When geometry is missing a label,
#'   it is counted in a separate `"<NA>"` entry. Take `sum()` of the vector for
#'   the atlas total; that total is every vertex the atlas carries, so it
#'   always agrees with the large-atlas warning.
#' @family atlas geometry
#' @seealso [atlas_simplify()] to bring the count down, and [atlas_smooth()],
#'   which raises it again -- rounding a corner off means inserting points.
#' @export
#' @examples
#' dk <- ggseg.formats::dk()
#'
#' # The total is what the large-atlas warning reports.
#' sum(count_vertices(dk))
#'
#' # Which regions are the expensive ones?
#' head(sort(count_vertices(dk), decreasing = TRUE))
count_vertices <- function(atlas) {
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)
  sf_data <- ggseg.formats::atlas_sf(atlas)
  counts <- vertices_per_row(sf_data)

  # exclude = NULL keeps a missing label as its own level, so its
  # vertices still count toward the total.
  labels <- factor(
    sf_data$label,
    levels = unique(sf_data$label),
    exclude = NULL
  )
  vapply(split(counts, labels), sum, integer(1))
}


#' Reduce an atlas's vertex count
#'
#' @description
#' Drops vertices from region geometry while keeping its topology, so an
#' atlas costs less to store and to draw.
#'
#' @details
#' This is about size, not shape. The silhouette an atlas draws behind its
#' structures usually carries the bulk of the vertices, so it is the part
#' worth simplifying; tiny deep structures have few to spare. Use `pattern`
#' or `exclude` to say which.
#'
#' @param atlas A `ggseg_atlas` object with 2D geometry.
#' @param keep Proportion of vertices to retain, between 0 and 1. Lower is
#'   smaller and blockier; near 1 is an effective no-op. A target rather than
#'   a promise: a ring is never taken below the handful of vertices that holds
#'   its shape, so an atlas of many small rings lands above what was asked -
#'   `keep = 0.05` on a tract atlas came back at 0.18. [atlas_polish()] has
#'   measured figures.
#' @param pattern,exclude Which labels to simplify, or which to leave alone:
#'   a regular expression, or a function that takes the atlas and returns
#'   one. Pass `context_pattern`, without calling it, to select the atlas's
#'   context. Give at most one.
#' @template deprecated_labels_pattern
#' @param close_gaps Whether to hand back any sliver the simplification
#'   opens between neighbouring regions. Simplification is topology-aware,
#'   so on geometry straight out of a pipeline, whose neighbours share their
#'   boundary vertex for vertex, it opens none and this does nothing. It
#'   earns its keep on geometry that has been reshaped since - rounded off by
#'   [atlas_smooth()], or traced region by region from separate masks - where
#'   the rings no longer agree and the shared edge comes apart. With `TRUE`,
#'   the default, area that no longer belongs to any region but borders two
#'   of them is given back to one of them.
#'
#' @return The `ggseg_atlas`, in the representation it arrived in.
#' @family atlas geometry
#' @seealso [atlas_smooth()] to round shapes off, and [atlas_dilate()] to
#'   grow or shrink them. Simplify first and smooth afterwards, so the
#'   smoothing has the last word on the outline.
#' @export
#' @examples
#' dk <- ggseg.formats::dk()
#' sum(count_vertices(dk))
#'
#' simplified <- atlas_simplify(dk, keep = 0.2)
#' sum(count_vertices(simplified))
#'
#' \dontrun{
#' # Simplify the backdrop only, sparing the structures.
#' atlas_simplify(dk, keep = 0.5, pattern = context_pattern)
#' }
atlas_simplify <- function(
  atlas,
  keep = 0.05,
  close_gaps = TRUE,
  pattern = NULL,
  exclude = NULL,
  labels = lifecycle::deprecated()
) {
  pattern <- resolve_renamed_arg(
    pattern,
    labels,
    "atlas_simplify",
    "labels",
    "pattern",
    "1.9.9.9174"
  )
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)
  pattern <- resolve_label_selector(pattern, atlas)
  exclude <- resolve_label_selector(exclude, atlas)
  check_simplify_args(keep, pattern, exclude)

  if (is.null(ggseg.formats::atlas_geom(atlas))) {
    cli::cli_warn("Atlas has no 2D geometry, nothing to simplify")
    return(atlas)
  }

  was_polygon <- ggseg.formats::is_atlas_polygon(atlas)
  sf_data <- ggseg.formats::atlas_geom(ggseg.formats::as_sf_atlas(atlas))

  before <- sf_data
  selected <- dilate_mask(before$label, pattern, exclude)
  sf_data <- geometry_op_subset(
    sf_data,
    pattern,
    exclude,
    function(d) simplify_sf_topology(d, keep = keep),
    what = "simplify"
  )
  if (isTRUE(close_gaps) && !identical(sf_data, before)) {
    sf_data <- close_gaps_by_view(sf_data, before, selected)
  }

  out <- rehydrate_smoothed_atlas(atlas, sf_data, was_polygon)
  restore_unselected(out, atlas, pattern, exclude)
}


#' Take the rounded corners back down to the vertex count they started at
#'
#' Rounding a corner replaces it with an arc, and an arc costs vertices: a
#' morphological close lays down eight segments per quarter turn, so
#' smoothing used to leave an atlas several times larger than it found it and
#' silently undo any simplification that came before. An arc of two or three
#' segments reads the same at plotting size, so the extra ones are dropped
#' again here.
#'
#' Simplification will not take a ring below the handful of vertices that
#' keeps its shape, so one pass lands above what it was asked for and the
#' trim asks again. Geometry already at that floor when it arrived - a raw
#' voxel tracing, say - cannot be brought all the way back, so the trim also
#' stops once a pass has stopped buying anything, and backs a pass out
#' entirely if closing its gaps cost more than it saved.
#' @noRd
trim_rounded_corners <- function(
  sf_data,
  before,
  pattern,
  exclude,
  close_gaps,
  passes = 4L
) {
  rows <- dilate_mask(before$label, pattern, exclude)
  target <- sum(vertices_per_row(before[rows, , drop = FALSE]))
  if (target == 0) {
    return(sf_data)
  }

  grown <- sum(vertices_per_row(sf_data[rows, , drop = FALSE]))
  for (pass in seq_len(passes)) {
    if (grown <= target * 1.1) {
      break
    }
    previous <- sf_data
    sf_data <- geometry_op_subset(
      sf_data,
      pattern,
      exclude,
      function(d) simplify_sf_topology(d, keep = target / grown),
      what = "simplify"
    )
    if (isTRUE(close_gaps)) {
      sf_data <- close_gaps_by_view(sf_data, previous, rows)
    }
    # Closing the gaps can cost more vertices than the pass saved.
    trimmed <- sum(vertices_per_row(sf_data[rows, , drop = FALSE]))
    if (trimmed >= grown) {
      return(previous)
    }
    if (trimmed > grown * 0.95) {
      break
    }
    grown <- trimmed
  }
  sf_data
}


#' Turn a `pattern` or `exclude` argument into a regex
#'
#' Either may be a function, which is asked of the atlas being worked on.
#' Passing [context_pattern] itself, rather than calling it, selects that
#' atlas's own context whatever its shapes are named, and still works in the
#' middle of a pipe where the atlas has no name.
#' @noRd
resolve_label_selector <- function(selector, atlas) {
  if (!is.function(selector)) {
    return(selector)
  }
  pattern <- selector(atlas)
  if (!rlang::is_string(pattern)) {
    cli::cli_abort(c(
      "A function given as {.arg pattern} or {.arg exclude} must return one
      pattern.",
      "x" = "It returned {.obj_type_friendly {pattern}}."
    ))
  }
  pattern
}


#' Validate what atlas_simplify() was handed
#' @noRd
check_simplify_args <- function(keep, pattern, exclude) {
  if (!is.numeric(keep) || length(keep) != 1L || is.na(keep)) {
    cli::cli_abort("{.arg keep} must be a single number between 0 and 1.")
  }
  if (keep <= 0 || keep > 1) {
    cli::cli_abort("{.arg keep} must be between 0 and 1, not {keep}.")
  }
  if (!is.null(pattern) && !is.null(exclude)) {
    cli::cli_abort(
      "Specify only one of {.arg pattern} or {.arg exclude}, not both."
    )
  }
  invisible(NULL)
}


#' Which rows a dilation applies to
#'
#' Mirrors [atlas_smooth()]'s selection: `pattern` opts in, `exclude` opts out,
#' neither means everything. Unlabelled rows are never selected.
#' @noRd
dilate_mask <- function(sf_labels, pattern, exclude) {
  mask <- if (!is.null(pattern)) {
    grepl(pattern, sf_labels, ignore.case = TRUE)
  } else if (!is.null(exclude)) {
    !grepl(exclude, sf_labels, ignore.case = TRUE)
  } else {
    rep(TRUE, length(sf_labels))
  }
  mask[is.na(sf_labels)] <- FALSE
  mask
}

#' @noRd
#' @importFrom dplyr bind_rows group_by summarise
#' @importFrom furrr future_map furrr_options
#' @importFrom progressr progressor
#' @importFrom sf st_is_empty st_combine st_as_sf st_make_valid
#' @importFrom tools file_path_sans_ext
extract_contours <- function(
  input_dir,
  output_dir,
  verbose = get_verbose(), # nolint: object_usage_linter.
  step = "",
  vertex_size_limits = NULL
) {
  rlang::check_installed("terra", reason = "for contour extraction")
  if (verbose) {
    cli::cli_progress_step("{step} Extracting contours")
  }

  regions <- list.files(input_dir, full.names = TRUE, pattern = "\\.rda$")
  region_names <- file_path_sans_ext(basename(regions))

  contourobjs <- map_region_contours(
    regions = regions,
    vertex_size_limits = vertex_size_limits,
    step = step
  )
  names(contourobjs) <- region_names

  contours <- combine_region_contours(contourobjs)
  contours <- filter_valid_geometries(contours)
  if (nrow(contours) == 0) {
    # Carrying on wrote an empty contours.rda, and st_bbox() of nothing
    # gave the first consumer Inf.
    cli::cli_abort(c(
      "No valid contours were extracted.",
      "i" = "An atlas needs at least one polygon; carrying on writes an
             empty cache and an infinite bounding box downstream.",
      "i" = "If {.arg vertex_size_limits} is set, check its range: it counts
             vertices per polygon, so something like {.code c(10, NA)} drops
             slivers while keeping real regions."
    ))
  }
  contours$y_axis <- "up"

  save_cache_rda(contours, output_dir, "contours.rda")

  if (verbose) {
    cli::cli_progress_done()
  }

  invisible(contours)
}


#' Stop when cached contours predate the y-up coordinate convention
#'
#' Kept alongside the manifest check: this asserts the property the
#' downstream code depends on, not the provenance of the file carrying it.
#' @noRd
check_contour_y_axis <- function(contours, contourfile) {
  if (identical(unique(contours$y_axis), "up")) {
    return(invisible(contours))
  }
  cli::cli_abort(c(
    "{.path {contourfile}} was extracted by an older ggseg.extra.",
    "i" = "Its y coordinates may run downward, which draws the atlas upside
      down.",
    "i" = "Rerun the contour extraction steps; cached snapshots and masks
      are reused."
  ))
}


#' Extract contours from each region raster in parallel
#' @noRd
#' @importFrom furrr furrr_options
#' @importFrom progressr progressor
map_region_contours <- function(regions, vertex_size_limits, step) {
  p <- progressor(
    steps = length(regions),
    label = paste(step, "Extracting contours")
  )
  safe_future_map(
    regions,
    function(region_file) {
      r <- projection_raster(read_projection(region_file))
      result <- get_contours(r, vertex_size_limits = vertex_size_limits)
      p()
      result
    },
    .options = furrr::furrr_options(
      packages = "ggseg.extra",
      globals = c("vertex_size_limits", "p")
    )
  )
}


#' Combine per-region contours into a single valid sf data.frame
#' @noRd
#' @importFrom dplyr bind_rows group_by summarise
#' @importFrom sf st_as_sf st_combine st_make_valid
combine_region_contours <- function(contourobjs) {
  kp <- !vapply(contourobjs, is.null, logical(1))
  contourobjs2 <- contourobjs[kp]

  if (length(contourobjs2) == 0) {
    cli::cli_abort(c(
      "No contours were extracted from any region",
      "i" = "Every region raster was empty or below the contour threshold"
    ))
  }

  contours <- bind_rows(contourobjs2, .id = "filenm")
  contours <- group_by(contours, filenm)
  contours <- summarise(contours, geometry = st_combine(geometry))
  contours <- st_as_sf(contours)
  st_make_valid(contours)
}


#' Filter out geometries with non-finite bounds or coordinates
#' @noRd
#' @importFrom sf st_bbox st_is_empty st_coordinates st_make_valid
filter_valid_geometries <- function(sf_obj) {
  if (nrow(sf_obj) == 0) {
    return(sf_obj)
  }

  sf_obj <- st_make_valid(sf_obj)

  valid_idx <- vapply(
    seq_len(nrow(sf_obj)),
    function(i) {
      geom <- sf_obj$geometry[i]

      if (st_is_empty(geom)) {
        return(FALSE)
      }

      coords <- tryCatch(
        st_coordinates(geom),
        error = function(e) NULL
      )
      if (is.null(coords) || nrow(coords) == 0) {
        return(FALSE)
      }
      if (!all(is.finite(coords[, 1:2]))) {
        return(FALSE)
      }

      bbox <- tryCatch(
        st_bbox(geom),
        error = function(e) NULL
      )
      if (is.null(bbox)) {
        return(FALSE)
      }
      if (!all(is.finite(bbox))) {
        return(FALSE)
      }

      TRUE
    },
    logical(1)
  )

  sf_obj[valid_idx, , drop = FALSE]
}


# Atlas geometry post-processing ----

#' Apply a geometry operation to some rows, leaving the rest alone
#'
#' Shared by [atlas_smooth()] and [atlas_simplify()], which rebuild whole
#' rows and so have to put them back in order. [atlas_dilate()] assigns into
#' the geometry column instead and keeps row order for free; the three still
#' share `dilate_mask()`, so `pattern` and `exclude` select the same way.
#'
#' Row order is draw order, so an operation that reshuffled it would change
#' which region is painted over which.
#' @noRd
geometry_op_subset <- function(sf_data, pattern, exclude, op, what) {
  if (is.null(pattern) && is.null(exclude)) {
    return(sf::st_make_valid(op(sf_data)))
  }

  mask <- dilate_mask(sf_data$label, pattern, exclude)
  if (!any(mask)) {
    cli::cli_warn("No labels matched, nothing to {what}")
    return(sf_data)
  }

  sf_data$.op_order <- seq_len(nrow(sf_data))
  # st_make_valid() normalises whether or not repair was needed, so it
  # must not touch unselected rows.
  target <- sf::st_make_valid(op(sf_data[mask, , drop = FALSE]))
  rest <- sf_data[!mask, , drop = FALSE]

  out <- rbind(target, rest)
  out <- out[order(out$.op_order), , drop = FALSE]
  out$.op_order <- NULL
  out
}


#' Put back the geometry of every row the caller did not select
#'
#' `pattern` and `exclude` choose what an operation applies to, and a row
#' outside that choice must come back exactly as it arrived. Keeping it out of
#' the operation itself is not enough: these verbs round-trip the atlas
#' through sf, and steps that run afterwards -- closing gaps, trimming
#' corners -- work on the whole frame. Restoring the unselected geometry
#' verbatim at the end makes the guarantee hold whatever happened in between.
#'
#' Rows are matched on label and view, because one label contributes a row per
#' view it appears in. A row the operation removed is not resurrected; an
#' operation that drops unselected rows is a bug of its own.
#' @noRd
restore_unselected <- function(result, original, pattern, exclude) {
  if (is.null(pattern) && is.null(exclude)) {
    return(result)
  }

  before <- ggseg.formats::atlas_geom(original)
  after <- ggseg.formats::atlas_geom(result)
  if (is.null(before) || is.null(after)) {
    return(result)
  }

  unselected <- !dilate_mask(before$label, pattern, exclude)
  if (!any(unselected)) {
    return(result)
  }

  # paste(label, view) is wrong here: a space is legal in a label.
  key <- function(d) {
    base <- if ("view" %in% names(d)) {
      paste(d$label, d$view, sep = "\x1f")
    } else {
      as.character(d$label)
    }
    paste(
      base,
      stats::ave(seq_along(base), base, FUN = seq_along),
      sep = "\x1f"
    )
  }
  hit <- match(key(before)[unselected], key(after))
  found <- !is.na(hit)
  if (!any(found)) {
    return(result)
  }

  after$geometry[hit[found]] <- before$geometry[unselected][found]

  ggseg.formats::set_atlas_geom(result, after)
}


#' Keep `core` and `palette` in step with geometry an erosion removed
#'
#' A negative `amount` can shrink a region away entirely. Dropping the empty
#' geometry alone leaves `core` and `palette` still claiming it, and the
#' atlas no longer passes `ggseg.formats::ggseg_atlas()` - so the erosion
#' returns an object the caller cannot rebuild or save.
#' @noRd
drop_eroded_regions <- function(atlas, surviving_labels, emptied) {
  if (!any(emptied)) {
    return(atlas)
  }

  lost <- setdiff(ggseg.formats::atlas_labels(atlas), surviving_labels)
  if (length(lost) == 0L) {
    return(atlas)
  }

  cli::cli_warn(c(
    "Eroded {length(lost)} region{?s} away entirely",
    "x" = "Removed from the atlas: {.val {lost}}",
    "i" = "Use a smaller {.arg amount}, or {.arg exclude} these labels."
  ))

  core <- ggseg.formats::atlas_core(atlas)
  ggseg.formats::set_atlas_core(
    atlas,
    core[!core$label %in% lost, , drop = FALSE]
  )
}


#' Write smoothed geometry back and restore the atlas representation
#' @noRd
rehydrate_smoothed_atlas <- function(atlas, sf_data, was_polygon) {
  atlas <- ggseg.formats::set_atlas_geom(atlas, sf_data)
  if (was_polygon) {
    ggseg.formats::as_polygon_atlas(atlas)
  } else {
    ggseg.formats::as_sf_atlas(atlas)
  }
}


#' Topology-preserving simplification of sf polygons
#'
#' Wraps [rmapshaper::ms_simplify()] to reduce vertex count while keeping
#' shared boundaries between adjacent regions aligned. Used by all atlas
#' pipelines and the user-facing [atlas_smooth()]/[atlas_simplify()].
#'
#' @param sf_data An sf data.frame.
#' @param keep Proportion of vertices to retain (0--1). Default 0.05.
#' @return Simplified sf data.frame.
#' @noRd
simplify_sf_topology <- function(sf_data, keep = 0.05) {
  group_col <- if ("view" %in% names(sf_data)) {
    "view"
  } else if ("filenm" %in% names(sf_data)) {
    sf_data$.view_group <- sub("_[^_]+$", "", sf_data$filenm)
    ".view_group"
  } else {
    NULL
  }

  multi_group <- !is.null(group_col) &&
    length(unique(sf_data[[group_col]])) > 1

  if (multi_group) {
    groups <- split(seq_len(nrow(sf_data)), sf_data[[group_col]])
    parts <- lapply(groups, function(rows) {
      group_sf <- sf_data[rows, , drop = FALSE]
      rmapshaper::ms_simplify(group_sf, keep = keep, keep_shapes = TRUE)
    })
    sf_data <- do.call(rbind, parts)
    sf_data <- sf_data[
      order(unlist(groups, use.names = FALSE)),
      ,
      drop = FALSE
    ]
  } else {
    sf_data <- rmapshaper::ms_simplify(sf_data, keep = keep, keep_shapes = TRUE)
  }

  # A stray grouping column breaks rbind() in smooth_sf_subset().
  if (".view_group" %in% names(sf_data)) {
    sf_data$.view_group <- NULL
  }
  sf::st_make_valid(sf_data)
}


#' Light buffer smoothing for polygon edges
#'
#' Applies a small positive then negative buffer to round off jagged edges
#' after simplification. The buffer distance is small enough that gaps
#' between adjacent regions remain negligible.
#'
#' @param sf_data An sf data.frame.
#' @param smoothness Buffer distance in geometry units. 0 skips smoothing.
#' @return Smoothed sf data.frame.
#' @noRd
#' @importFrom sf st_buffer st_make_valid
smooth_sf_light <- function(
  sf_data,
  smoothness = 0,
  method = "close",
  span = NULL
) {
  if (identical(method, "arc")) {
    return(smooth_sf_arc(sf_data, span = span))
  }
  if (smoothness <= 0) {
    return(sf_data)
  }
  if (identical(method, "close")) {
    dist <- native_smoothness(smoothness, "close")
    sf_data <- sf::st_buffer(sf_data, dist = dist, nQuadSegs = 8L)
    sf_data <- sf::st_buffer(sf_data, dist = -dist, nQuadSegs = 8L)
    return(sf::st_make_valid(sf_data))
  }

  rlang::check_installed(
    "smoothr",
    reason = paste0("for the \"", method, "\" smoothing method")
  )
  native <- native_smoothness(smoothness, method)
  args <- switch(
    method,
    chaikin = list(refinements = native),
    ksmooth = list(smoothness = native),
    spline = list(vertex_factor = native)
  )
  sf::st_geometry(sf_data) <- do.call(
    smoothr::smooth,
    c(list(sf::st_geometry(sf_data), method = method), args)
  )
  sf::st_make_valid(sf_data)
}


#' Validate the normalised smoothness strength
#' @noRd
check_smoothness <- function(smoothness) {
  if (is.null(smoothness)) {
    return(invisible(NULL))
  }
  bad <- !is.numeric(smoothness) ||
    length(smoothness) != 1L ||
    is.na(smoothness)
  if (bad) {
    cli::cli_abort("{.arg smoothness} must be a single number between 0 and 1.")
  }
  if (smoothness < 0 || smoothness > 1) {
    cli::cli_abort(c(
      "{.arg smoothness} must be between 0 and 1, not {smoothness}.",
      "i" = "It is a relative strength shared by every {.arg method}, so the
             same value means the same amount of smoothing whichever one you
             pick.",
      "i" = "It previously took each method's native units (a buffer distance,
             a refinement count). Divide an old {.code method = \"close\"}
             distance by {smoothness_scale$close} to convert."
    ))
  }
  invisible(NULL)
}


# spline's multiplier is meaningless below 2, so it scales from there.
smoothness_scale <- list(
  close = 5,
  chaikin = 5,
  ksmooth = 5,
  spline = 10
)


#' Map the normalised 0-1 strength onto a method's native parameter
#' @noRd
native_smoothness <- function(smoothness, method) {
  switch(
    method,
    close = smoothness * smoothness_scale$close,
    chaikin = max(1L, as.integer(round(smoothness * smoothness_scale$chaikin))),
    ksmooth = smoothness * smoothness_scale$ksmooth,
    spline = 2 + smoothness * (smoothness_scale$spline - 2)
  )
}


#' Build sf geometry from volumetric contours
#'
#' Shared by subcortical and tract pipelines. Loads reduced contours,
#' assigns view names, adjusts coordinates, and extracts labels from
#' filenames.
#'
#' @param contours_file Path to `contours.rda`
#' @param slabs data.frame with `name` column of slab names
#' @param cortex_slices Optional data.frame with `name` column for cortex
#'   slice view names (appended to `slabs$name`)
#' @return sf data.frame with `label`, `view`, `geometry` columns, sorted
#'   with cortex rows first
#' @noRd
#' @importFrom dplyr select arrange desc
#' @importFrom sf st_as_sf
build_contour_sf <- function(
  contours_file,
  slabs,
  cortex_slices = NULL,
  context_labels = character()
) {
  conts <- make_multipolygon(contours_file)

  all_view_names <- if (!is.null(cortex_slices)) {
    c(slabs$name, cortex_slices$name)
  } else {
    slabs$name
  }

  conts$view <- match_contour_views(conts$filenm, all_view_names)
  validate_contour_views(conts$view, conts$filenm, all_view_names)

  conts <- layout_volumetric_views(conts) # nolint: object_usage_linter.

  conts$label <- strip_view_prefix(conts$filenm, conts$view)

  sf_data <- arrange_contour_sf(conts, context_labels)
  warn_if_parcel_spans_context(sf_data, context_labels)
  sf_data
}


#' Share of a view's backdrop a single parcel piece may span
#'
#' Calibrated against the 35 shipped volumetric atlases: the largest
#' legitimate piece spans 0.21 of its view's backdrop box (miccai's
#' `Right_Cerebellum_Exterior`), while the four atlases whose backdrop
#' leaked into a parcel span 0.54 to 1.00.
#' @noRd
silhouette_span_limit <- 0.35


#' Warn when a parcel piece spans most of the view's backdrop
#'
#' A lookup table that cannot name a region also cannot declare the
#' cortical-mask index as context, so that index is auto-named and
#' snapshotted as an ordinary parcel. The hemisphere silhouette then
#' travels inside some structure's multipolygon and renders in that
#' structure's data colour. Nothing downstream can tell it apart -- by the
#' structural rule it is a parcel -- so it is caught here, where the
#' finished per-view contours and the backdrop are both in hand.
#'
#' Compared by bounding box rather than area: a leaked silhouette is
#' recognisable by spanning the backdrop's extent, which separates it from
#' a merely large structure far better than area does (cerebellar cortex
#' covers 0.72 of its backdrop's area but only 0.19 of its box), and a
#' box survives the simplification and smoothing that follow.
#'
#' Assumes a backdrop that encloses the parcels, which is what
#' [build_contour_sf()]'s callers -- the volumetric pipelines -- draw. A
#' surface atlas's backdrop is an unlabelled medial wall that encloses
#' nothing, and the ratio means nothing against it.
#' @noRd
warn_if_parcel_spans_context <- function(
  sf_data,
  context_labels = character()
) {
  is_ctx <- is_cortex_outline(sf_data$label) | sf_data$label %in% context_labels
  if (!any(is_ctx) || all(is_ctx)) {
    return(invisible(NULL))
  }

  backdrop <- contour_part_bounds(sf_data[is_ctx, , drop = FALSE])
  extent <- vapply(
    split(backdrop, backdrop$view),
    function(d) {
      (max(d$xmax) - min(d$xmin)) * (max(d$ymax) - min(d$ymin))
    },
    numeric(1)
  )

  parts <- contour_part_bounds(sf_data[!is_ctx, , drop = FALSE])
  parts$ratio <- (parts$xmax - parts$xmin) *
    (parts$ymax - parts$ymin) /
    extent[parts$view]

  over <- parts[!is.na(parts$ratio) & parts$ratio > silhouette_span_limit, ]
  if (nrow(over) == 0L) {
    return(invisible(NULL))
  }

  over <- over[order(-over$ratio), , drop = FALSE]
  over <- over[!duplicated(over$label), , drop = FALSE]
  # nolint start: object_usage_linter.
  offenders <- sprintf(
    "%s (%s, %s of the backdrop)",
    over$label,
    over$view,
    format(round(over$ratio, 2), nsmall = 2)
  )
  # nolint end

  cli::cli_warn(
    c(
      "{nrow(over)} parcel{?s} span{?s/} more than
      {round(silhouette_span_limit * 100)}% of the backdrop outline.",
      "x" = "{.val {offenders}}",
      "i" = "A lookup table that cannot name the cortical-mask index also
      cannot mark it as context, so the hemisphere silhouette is auto-named
      and drawn as a parcel in a data colour.",
      "i" = "Check that {.arg input_lut} names every index in the volume and
      marks the mask index with {.code context = TRUE}."
    ),
    class = "ggseg_parcel_spans_context",
    wrap = TRUE
  )

  invisible(NULL)
}


#' Bounding box of every disjoint piece of every contour
#' @noRd
#' @importFrom sf st_coordinates
contour_part_bounds <- function(sf_data) {
  per_row <- lapply(sf_data$geometry, function(g) {
    co <- sf::st_coordinates(g)
    part <- co[, "L2"]
    data.frame(
      xmin = tapply(co[, "X"], part, min),
      xmax = tapply(co[, "X"], part, max),
      ymin = tapply(co[, "Y"], part, min),
      ymax = tapply(co[, "Y"], part, max)
    )
  })
  bounds <- do.call(rbind, per_row)
  n_parts <- vapply(per_row, nrow, integer(1))
  bounds$label <- rep(sf_data$label, n_parts)
  bounds$view <- rep(sf_data$view, n_parts)
  bounds
}


#' Abort when a contour belongs to no view the atlas is being built from
#'
#' Contours are read from the output directory rather than from the slab table,
#' so a directory carrying files from an earlier run with a different slab
#' layout contributes contours that match no current view. Left alone they
#' travel through the atlas with `view = NA` and fail far downstream, in the
#' view packing, with an error that says nothing about stale files.
#' @noRd
validate_contour_views <- function(views, filenm_base, all_view_names) {
  unmatched <- unique(filenm_base[is.na(views)])
  n <- length(unmatched)
  if (n == 0L) {
    return(invisible(NULL))
  }
  cli::cli_abort(c(
    "{n} contour{?s} match{?es/} none of the atlas's views.",
    "i" = "View{?s}: {.val {all_view_names}}.",
    "x" = "Unmatched: {.val {utils::head(unmatched, 10L)}}.",
    "i" = "Contours left from an earlier slab layout are the usual cause; \\
           rebuild into a clean output directory."
  ))
}


#' Match each contour filename to the view name it starts with
#' @noRd
match_contour_views <- function(filenm_base, all_view_names) {
  vapply(
    filenm_base,
    function(fn) {
      for (vn in all_view_names) {
        if (startsWith(fn, paste0(vn, "_"))) {
          return(vn)
        }
      }
      NA_character_
    },
    character(1)
  )
}


#' Strip the leading view name from each contour filename
#'
#' Every contour has a view by this point: `validate_contour_views()` has
#' already rejected the ones that matched none.
#' @noRd
strip_view_prefix <- function(filenm_base, views) {
  vapply(
    seq_along(filenm_base),
    function(i) sub(paste0("^", views[i], "_"), "", filenm_base[i]),
    character(1)
  )
}


#' Whether a contour label names the atlas's backdrop rather than a structure
#'
#' Matched case-insensitively, as [atlas_simplify()] and [atlas_smooth()] match
#' it: a parcellation's own backdrop arrives capitalised however its author
#' spelled it (`FreeSurfer_Defined_Medial_Wall`), and it has to sort to the
#' bottom layer like a generated one.
#'
#' Anchoring is what makes this safe. A loose `grepl("cortex", ...)` also
#' catches `Cerebellar_Cortex_*` and lets cerebellum sort above the outline
#' (HO2 regression); anchored, it cannot.
#' @noRd
is_cortex_outline <- function(label) {
  grepl(context_pattern(), label, ignore.case = TRUE)
}


#' Select the atlas columns and sort the cortex outline to the bottom layer
#' @noRd
#' @importFrom dplyr arrange select
#' @importFrom sf st_as_sf
arrange_contour_sf <- function(conts, context_labels = character()) {
  sf_data <- dplyr::select(conts, label, view, geometry)
  sf_data <- sf::st_as_sf(sf_data)
  sf_data <- dplyr::arrange(
    sf_data,
    view,
    !(is_cortex_outline(label) | label %in% context_labels)
  )

  sf_data
}


#' @noRd
#' @importFrom dplyr group_by summarise ungroup
#' @importFrom sf st_combine st_coordinates st_geometry
make_multipolygon <- function(contourfile) {
  load_cached_rda(contourfile, contour_rerun_remedy)
  check_contour_y_axis(contours, contourfile)

  contours <- contours |>
    group_by(filenm) |>
    summarise(geometry = st_combine(geometry)) |>
    ungroup()

  bounds <- vapply(
    seq_len(nrow(contours)),
    function(i) {
      coords <- st_coordinates(contours[i, ])
      c(
        xmin = min(coords[, "X"]),
        ymin = min(coords[, "Y"]),
        xmax = max(coords[, "X"]),
        ymax = max(coords[, "Y"])
      )
    },
    numeric(4)
  )

  new_bb <- c(
    xmin = min(bounds["xmin", ]),
    ymin = min(bounds["ymin", ]),
    xmax = max(bounds["xmax", ]),
    ymax = max(bounds["ymax", ])
  )
  attr(new_bb, "class") <- "bbox"
  attr(sf::st_geometry(contours), "bbox") <- new_bb

  contours
}


#' Validate what atlas_dilate() was handed
#' @noRd
check_dilate_args <- function(amount, pattern, exclude) {
  if (!is.numeric(amount) || length(amount) != 1L || is.na(amount)) {
    cli::cli_abort("{.arg amount} must be a single number.")
  }
  if (!is.null(pattern) && !is.null(exclude)) {
    cli::cli_abort(
      "Specify only one of {.arg pattern} or {.arg exclude}, not both."
    )
  }
  invisible(NULL)
}


# Coverage repair ----

#' Give back the slivers a per-region operation opened between neighbours
#'
#' Reshaping a region moves its boundary, and a boundary shared with the
#' region next door moves the other way for the neighbour, so a hairline
#' sliver opens along every shared edge. The area is not lost, it is simply
#' unclaimed: this finds the holes the reshaping left in the parcellation and
#' hands each one to a region that borders it, so the coverage closes again.
#'
#' Only area that *was* covered is handed back. Space that was already open
#' between separate structures is anatomy, not damage, and stays open; so
#' does a shaving along the outside of the coverage, which is what the
#' reshaping was asked for.
#'
#' @param new_sf The sf data.frame after the operation.
#' @param old_sf The same rows before it.
#' @return `new_sf`, with the slivers merged back in.
#' @noRd
close_coverage_gaps <- function(new_sf, old_sf, passes = 3L, selected = NULL) {
  if (nrow(new_sf) < 2L || nrow(new_sf) != nrow(old_sf)) {
    return(new_sf)
  }
  parcels <- which(!is_backdrop_row(old_sf))
  if (length(parcels) < 2L) {
    return(new_sf)
  }
  sf::st_geometry(new_sf)[parcels] <- polygonal_only(
    sf::st_make_valid(sf::st_geometry(new_sf)[parcels])
  )
  covered <- sf::st_union(
    sf::st_make_valid(sf::st_geometry(old_sf)[parcels])
  )
  for (pass in seq_len(passes)) {
    filled <- fill_reopened_area(new_sf, parcels, covered, selected)
    if (is.null(filled)) {
      break
    }
    new_sf <- filled
  }
  new_sf
}


#' Which rows are the picture behind the parcellation, not part of it
#'
#' An atlas often draws a grey brain silhouette under its regions as
#' anatomical context. It covers the parcels rather than abutting them, so it
#' would hide every gap between them: a hole in the parcellation is not a
#' hole in a coverage the backdrop is part of. A row covering most of what
#' the group covers is taken to be one.
#' @noRd
is_backdrop_row <- function(sf_data) {
  geom <- sf::st_make_valid(sf::st_geometry(sf_data))
  total <- as.numeric(sf::st_area(sf::st_union(geom)))
  if (length(total) != 1L || !is.finite(total) || total <= 0) {
    return(rep(FALSE, length(geom)))
  }
  as.numeric(sf::st_area(geom)) / total > 0.5
}


#' One pass of the repair, or `NULL` when there is nothing left to close
#'
#' Merging a sliver back in lands its edge on the neighbour's to within
#' floating-point, which can leave a thinner one behind, so the repair is run
#' again until it finds nothing.
#' @noRd
fill_reopened_area <- function(new_sf, parcels, covered, selected = NULL) {
  parcel_geom <- sf::st_make_valid(sf::st_geometry(new_sf)[parcels])
  pieces <- reopened_area(sf::st_union(parcel_geom), covered)
  if (length(pieces) == 0L) {
    return(NULL)
  }
  owner <- parcels[claim_pieces(pieces, parcel_geom, selected[parcels])]
  merge_pieces_into(new_sf, pieces, owner)
}


#' The holes a reshaping punched in ground the regions used to cover
#' @noRd
reopened_area <- function(new_union, old_union) {
  holes <- union_holes(new_union)
  if (length(holes) == 0L) {
    return(holes)
  }
  reopened <- suppressWarnings(sf::st_intersection(holes, old_union))
  reopened <- polygonal_parts(reopened)
  reopened[as.numeric(sf::st_area(reopened)) > 0]
}


#' Every interior ring of a unioned coverage, as a polygon
#' @noRd
union_holes <- function(geom) {
  polys <- suppressWarnings(
    sf::st_cast(sf::st_cast(geom, "MULTIPOLYGON"), "POLYGON")
  )
  rings <- list()
  for (poly in polys) {
    if (length(poly) < 2L) {
      next
    }
    for (ring in poly[-1L]) {
      rings[[length(rings) + 1L]] <- sf::st_polygon(list(ring))
    }
  }
  sf::st_sfc(rings, crs = sf::st_crs(geom))
}


#' Keep only the polygonal parts of a geometry set
#'
#' Differencing and intersecting coverages returns whatever falls out -
#' polygons, but also the lines and points where two boundaries only touch.
#' Only the polygons carry area worth handing back.
#' @noRd
polygonal_parts <- function(geom) {
  geom <- geom[!sf::st_is_empty(geom)]
  if (length(geom) == 0L) {
    return(geom)
  }
  parts <- list()
  for (g in geom) {
    for (part in polygons_within(g)) {
      parts[[length(parts) + 1L]] <- part
    }
  }
  sf::st_sfc(parts, crs = sf::st_crs(geom))
}


#' Each geometry reduced to its polygonal part, one for one
#'
#' Simplifying can leave a region as a GEOMETRYCOLLECTION whose extra members
#' are degenerate lines and points. GEOS refuses the boundary of a collection
#' and a MULTIPOLYGON cast of one fails, so the repair works on the polygons
#' alone. A geometry with no polygon left becomes an empty MULTIPOLYGON.
#' @noRd
polygonal_only <- function(geom) {
  reduced <- lapply(geom, function(g) {
    parts <- polygons_within(g)
    if (length(parts) == 0L) {
      return(sf::st_multipolygon())
    }
    sf::st_cast(sf::st_union(sf::st_sfc(parts)), "MULTIPOLYGON")[[1L]]
  })
  sf::st_sfc(reduced, crs = sf::st_crs(geom))
}


#' Every POLYGON inside one geometry, however it is nested
#' @noRd
polygons_within <- function(g) {
  switch(
    class(g)[[2L]],
    POLYGON = list(g),
    MULTIPOLYGON = lapply(unclass(g), sf::st_polygon),
    GEOMETRYCOLLECTION = unlist(
      lapply(unclass(g), polygons_within),
      recursive = FALSE
    ),
    list()
  )
}


#' Which row each sliver belongs to
#'
#' A sliver borders the regions it was taken from, so the first of those
#' claims it. One that borders nothing - a rounding artefact adrift inside a
#' single region - goes to whichever region is nearest.
#' @noRd
claim_pieces <- function(pieces, geom, selected = NULL) {
  bordering <- sf::st_intersects(pieces, sf::st_boundary(geom))
  # A sliver merged into an excluded row is undone by the verbatim
  # restore, leaving the gap open.
  prefer <- function(hit) {
    if (length(hit) == 0L) {
      return(NA_integer_)
    }
    if (!is.null(selected)) {
      picked <- hit[selected[hit]]
      if (length(picked) > 0L) {
        return(picked[[1L]])
      }
    }
    hit[[1L]]
  }
  owner <- vapply(bordering, prefer, integer(1))
  adrift <- is.na(owner)
  if (any(adrift)) {
    owner[adrift] <- sf::st_nearest_feature(pieces[adrift], geom)
  }
  owner
}


#' Union each sliver into the row that claimed it
#' @noRd
merge_pieces_into <- function(sf_data, pieces, owner) {
  geom <- sf::st_geometry(sf_data)
  for (row in unique(owner)) {
    addition <- sf::st_union(pieces[owner == row])
    merged <- sf::st_make_valid(sf::st_union(geom[row], addition))
    merged <- polygonal_parts(merged)
    if (length(merged) == 0L) {
      next
    }
    geom[row] <- sf::st_cast(sf::st_union(merged), "MULTIPOLYGON")
  }
  sf::st_geometry(sf_data) <- sf::st_make_valid(geom)
  sf_data
}


#' Repair the coverage one view at a time
#'
#' Views are laid out side by side in one set of coordinates but are separate
#' pictures, so a sliver may only ever be handed to a region in its own view.
#' @noRd
close_gaps_by_view <- function(new_sf, old_sf, selected = NULL) {
  if (!"view" %in% names(new_sf)) {
    return(close_coverage_gaps(new_sf, old_sf, selected = selected))
  }
  for (v in unique(new_sf$view)) {
    rows <- which(new_sf$view == v)
    repaired <- close_coverage_gaps(
      new_sf[rows, , drop = FALSE],
      old_sf[rows, , drop = FALSE],
      selected = selected[rows]
    )
    sf::st_geometry(new_sf)[rows] <- sf::st_geometry(repaired)
  }
  sf::st_make_valid(new_sf)
}


#' Validate whichever strength argument the chosen method actually uses
#'
#' `arc` is measured as a span in atlas units and every other method as a
#' fraction, so only one of the two is meaningful for a given call. Returns
#' `span`, which `check_span()` may normalise.
#' @noRd
check_smoothing_strength <- function(method, smoothness, span) {
  if (identical(method, "arc")) {
    return(check_span(span))
  }
  check_smoothness(smoothness)
  span
}

#' Whether the requested smoothing would leave the geometry untouched
#'
#' A zero or missing strength is a no-op rather than an error, so the atlas
#' comes back as it went in. Which argument carries the strength depends on
#' the method.
#' @noRd
smoothing_does_nothing <- function(method, smoothness, span) {
  strength <- if (identical(method, "arc")) span else smoothness
  !isTRUE(strength > 0)
}

#' Close the gaps smoothing opened, and give back the vertices it added
#' @noRd
settle_smoothed_geometry <- function(
  sf_data,
  before,
  selected,
  close_gaps,
  vertex_budget,
  method,
  pattern,
  exclude
) {
  if (isTRUE(close_gaps)) {
    sf_data <- close_gaps_by_view(sf_data, before, selected)
  }
  if (identical(vertex_budget, "preserve") && !identical(method, "arc")) {
    sf_data <- trim_rounded_corners(
      sf_data,
      before,
      pattern,
      exclude,
      close_gaps
    )
  }
  sf_data
}
