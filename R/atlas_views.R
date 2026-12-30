#' Drop the views a build left nearly empty
#'
#' Slabs tile the bounding box of an atlas's labels, so a slab can land where
#' almost none of the structures are and come back holding a region or two
#' against a full anatomical backdrop. This drops those views, counting what
#' each one actually holds rather than naming the views to remove.
#'
#' @details
#' Count, do not name. A build script that names the views to drop goes stale
#' silently: rename a slab or lay the slabs out again and the pattern matches
#' nothing, the panel survives, and the only sign is a thin view in the
#' finished atlas. Counting degrades to dropping nothing instead.
#'
#' Context does not count. A view showing nothing but the grey brain is the
#' case this exists to remove, so only labels that are drawn as regions are
#' counted; see [ggseg.formats::atlas_context()].
#'
#' Run this after the regions have been removed, not before. A slab full of
#' ventricles looks well populated to the builder and renders empty once
#' [ggseg.formats::atlas_region_remove()] has taken the ventricles out. The
#' pipeline already discards slabs that no labelled voxel falls into, which is
#' the same policy at a threshold of zero, applied to the volume before
#' anything is traced.
#'
#' @inheritParams atlas_dilate
#' @param min_regions Smallest number of drawn regions a view may hold and
#'   still be kept. A view with fewer is dropped.
#'
#' @return The `ggseg_atlas`, in the representation it arrived in.
#' @family atlas geometry
#' @seealso [ggseg.formats::atlas_view_remove()] to drop views by name, and
#'   [ggseg.formats::atlas_prune_small()] to drop slivers within a view
#'   rather than the view itself.
#' @export
#' @examples
#' aseg <- ggseg.formats::aseg()
#'
#' # How many regions each view is carrying
#' atlas_view_region_counts(aseg)
#'
#' atlas_view_remove_sparse(aseg, min_regions = 5)
atlas_view_remove_sparse <- function(atlas, min_regions = 5) {
  check_min_regions(min_regions)
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)

  if (is.null(ggseg.formats::atlas_geom(atlas))) {
    cli::cli_warn("Atlas has no 2D geometry, nothing to drop.")
    return(atlas)
  }

  counts <- atlas_view_region_counts(atlas)
  sparse <- names(counts)[counts < min_regions]

  if (length(sparse) == 0) {
    return(atlas)
  }

  if (length(sparse) == length(counts)) {
    cli::cli_abort(c(
      "{.arg min_regions} of {min_regions} would drop every view.",
      "i" = "The fullest view holds {max(counts)} region{?s}.",
      "i" = "Lower {.arg min_regions}, or check that the regions survived
             the build."
    ))
  }

  cli::cli_alert_info(
    "Dropping {length(sparse)} sparse view{?s}: {.val {sparse}}"
  )
  ggseg.formats::atlas_view_remove(atlas, sparse)
}


#' Drop the views that draw no region at all
#'
#' A view holding nothing but the grey anatomical backdrop takes up room in
#' the layout and carries a title while showing none of the atlas. This drops
#' those views.
#'
#' @details
#' Empty is usually a consequence of editing rather than of the build: take
#' the ventricles out of an `aseg`, or prune small depictions, and a view
#' whose only content was those regions is left drawing nothing.
#'
#' Takes the atlas once, on purpose. [ggseg.formats::atlas_views_empty()]
#' reports the same views without removing them, and pairing the two by hand
#' would mean naming the atlas twice --- which reads as a pipe but is not
#' one, and in a longer pipeline measures the atlas *before* the editing that
#' emptied the view. Asking this verb instead means the atlas it measures is
#' always the atlas it changes.
#'
#' This is the zero case of [atlas_view_remove_sparse()], which drops views a
#' build left *thin* against a threshold. Reach for this one when the
#' threshold is not a judgement call: a view drawing no region is empty by
#' definition, not by a choice of `min_regions`.
#'
#' @inheritParams atlas_dilate
#'
#' @return The `ggseg_atlas`, in the representation it arrived in. An atlas
#'   with no empty view is returned unchanged.
#' @family atlas geometry
#' @seealso [ggseg.formats::atlas_views_empty()] to see which views these are
#'   without removing them, and [atlas_view_remove_sparse()] for views that
#'   are thin rather than empty.
#' @export
#' @examples
#' aseg <- ggseg.formats::aseg()
#'
#' # Nothing to do: every aseg view draws something
#' ggseg.formats::atlas_views_empty(aseg)
#' atlas_view_remove_empty(aseg)
atlas_view_remove_empty <- function(atlas) {
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)

  if (is.null(ggseg.formats::atlas_geom(atlas))) {
    cli::cli_warn("Atlas has no 2D geometry, nothing to drop.")
    return(atlas)
  }

  empty <- ggseg.formats::atlas_views_empty(atlas)

  if (length(empty) == 0) {
    return(atlas)
  }

  if (length(empty) == length(ggseg.formats::atlas_views(atlas))) {
    cli::cli_abort(c(
      "Every view draws no region, so dropping the empty ones would leave
       no view at all.",
      "i" = "Check that the regions survived the build; see
             {.fun ggseg.formats::atlas_undrawn}."
    ))
  }

  cli::cli_alert_info(
    "Dropping {length(empty)} empty view{?s}: {.val {empty}}"
  )
  ggseg.formats::atlas_view_remove(atlas, empty)
}


#' Count the drawn regions in each view
#'
#' @inheritParams atlas_dilate
#' @return A named integer vector, one entry per view, in view order. Views
#'   holding nothing but context count zero.
#' @family atlas geometry
#' @export
#' @examples
#' atlas_view_region_counts(ggseg.formats::aseg())
atlas_view_region_counts <- function(atlas) {
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)
  pairs <- view_label_pairs(atlas)
  context <- ggseg.formats::atlas_context(atlas)
  drawn <- pairs[!pairs$label %in% context, , drop = FALSE]

  views <- ggseg.formats::atlas_views(atlas)
  counts <- stats::setNames(integer(length(views)), views)
  per_view <- tapply(drawn$label, drawn$view, function(x) length(unique(x)))
  counts[names(per_view)] <- as.integer(per_view)
  counts
}


#' Keep only the views that show some region better than any other
#'
#' A slab layout produces more panels than an atlas needs. This keeps a view
#' when it is the largest drawing of at least one region, and drops the rest.
#'
#' @details
#' Coverage is the point, and it falls out rather than being asked for. Every
#' drawn region is largest in exactly one view, that view is kept, so every
#' region survives somewhere. There is no separate coverage pass to keep in
#' step with the rule.
#'
#' This is what [atlas_view_remove_sparse()] approximates and sometimes gets
#' wrong. Counting regions per view measures how busy a panel is, not whether
#' it earns its place: on `aseg` it drops the only view in which the right
#' cerebellar cortex is legible, because that view holds few other structures,
#' while keeping a dense panel that shows nothing better than its neighbours.
#'
#' A view may survive on a single region. That is the intent -- it is the only
#' good look at that structure -- and it leaves the reader a choice of panel
#' depending on which structures they care about. An atlas that ends up with
#' many one-region views is telling you its structures do not share a plane,
#' which is worth seeing rather than smoothing away.
#'
#' Size is read as drawn area, summed per region per view, so a region split
#' into pieces by a slab is judged on the whole of what that view shows.
#'
#' Run this after the regions have been removed, for the reason given in
#' [atlas_view_remove_sparse()]: a slab full of ventricles looks well
#' populated until the ventricles are taken out.
#'
#' @inheritParams atlas_dilate
#'
#' @return The `ggseg_atlas`, in the representation it arrived in.
#' @family atlas geometry
#' @seealso [atlas_view_remove_sparse()] for the region-count rule this
#'   replaces, and [atlas_view_best_regions()] to see which regions each view
#'   wins before dropping anything.
#' @export
#' @examples
#' aseg <- ggseg.formats::aseg()
#'
#' # Which regions each view shows better than any other view does
#' atlas_view_best_regions(aseg)
#'
#' atlas_view_remove_redundant(aseg)
atlas_view_remove_redundant <- function(atlas) {
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)

  if (is.null(ggseg.formats::atlas_geom(atlas))) {
    cli::cli_warn("Atlas has no 2D geometry, nothing to drop.")
    return(atlas)
  }

  best <- atlas_view_best_regions(atlas)
  keep <- names(best)[lengths(best) > 0]
  views <- ggseg.formats::atlas_views(atlas)
  redundant <- setdiff(views, keep)

  if (length(redundant) == 0) {
    return(atlas)
  }

  # Every drawn region wins a view, so a full sweep means nothing was drawn.
  # Fail rather than hand back an atlas with no geometry left.
  if (length(keep) == 0) {
    cli::cli_abort(c(
      "No view draws a region, so every view looks redundant.",
      "i" = "Check that the regions survived the build: an atlas whose
             labels are all context has nothing to compare.",
      "i" = "{.fun atlas_view_best_regions} shows what each view holds."
    ))
  }

  cli::cli_alert_info(
    "Dropping {length(redundant)} redundant view{?s}: {.val {redundant}}"
  )
  ggseg.formats::atlas_view_remove(atlas, redundant)
}


#' The regions each view shows better than any other view does
#'
#' A region belongs to whichever view draws it largest. Views that win nothing
#' show only what their neighbours already show.
#'
#' @inheritParams atlas_dilate
#'
#' @return A named list, one element per view, holding the labels that view
#'   draws larger than any other view does. Views winning nothing are kept in
#'   the list as empty elements, so the result always names every view.
#' @family atlas geometry
#' @seealso [atlas_view_remove_redundant()], which drops the views this
#'   function finds nothing for.
#' @export
#' @examples
#' lengths(atlas_view_best_regions(ggseg.formats::aseg()))
atlas_view_best_regions <- function(atlas) {
  atlas <- ggseg.formats::as_ggseg_atlas(atlas)
  views <- ggseg.formats::atlas_views(atlas)
  empty <- stats::setNames(vector("list", length(views)), views)

  if (is.null(ggseg.formats::atlas_geom(atlas))) {
    cli::cli_warn("Atlas has no 2D geometry, nothing to compare.")
    return(empty)
  }

  sf_data <- ggseg.formats::atlas_sf(atlas)
  geometry <- sf::st_geometry(sf_data)
  drawn <- !sf::st_is_empty(geometry) &
    !sf_data$label %in% ggseg.formats::atlas_context(atlas)
  sf_data <- sf_data[drawn, , drop = FALSE]

  if (nrow(sf_data) == 0) {
    return(empty)
  }

  area <- as.numeric(sf::st_area(sf::st_geometry(sf_data)))
  won <- best_view_per_label(
    sf_data$label,
    as.character(sf_data$view),
    area,
    views
  )
  empty[names(won)] <- lapply(won, sort)
  empty
}


#' Every label/view pair in an atlas's 2D geometry
#'
#' Polygon geometry keeps `view` inside its list-column and sf geometry keeps
#' it in a column, so read whichever the atlas arrived in rather than
#' converting it: counting views should not cost an sf round trip.
#'
#' @inheritParams atlas_dilate
#' @return A data.frame with one row per label and view it appears in.
#' @noRd
view_label_pairs <- function(atlas) {
  geom <- ggseg.formats::atlas_geom(atlas)

  if (!ggseg.formats::is_atlas_polygon(atlas)) {
    return(data.frame(label = geom$label, view = geom$view))
  }

  views <- lapply(geom$geometry, function(g) unique(g$view))
  data.frame(
    label = rep(geom$label, lengths(views)),
    view = unlist(views)
  )
}


#' @noRd
check_min_regions <- function(min_regions, call = rlang::caller_env()) {
  if (
    !is.numeric(min_regions) ||
      length(min_regions) != 1L ||
      is.na(min_regions) ||
      min_regions < 0
  ) {
    cli::cli_abort(
      "{.arg min_regions} must be a single non-negative number.",
      call = call
    )
  }
  invisible(min_regions)
}


#' Give every label to the view that draws it largest
#'
#' The rule behind [atlas_view_best_regions()], kept separate from the atlas
#' so it can be checked on its own.
#'
#' @param label,view,area Equal-length vectors, one element per drawn piece.
#' @param views All view names, so a view that wins nothing still appears.
#'
#' @return A list, named by view, of the labels that view draws largest.
#' @keywords internal
#' @noRd
best_view_per_label <- function(label, view, area, views = unique(view)) {
  if (length(label) == 0) {
    return(list())
  }
  # Summed, because a slab can cut one label into several polygons and the
  # view should be judged on all of what it draws.
  per <- stats::aggregate(
    list(area = area),
    by = list(label = as.character(label), view = as.character(view)),
    FUN = sum
  )
  # Ties go to the first view in `views`, so the result cannot depend on row
  # order; which.max already takes the first maximum.
  per <- per[order(match(per$view, views)), , drop = FALSE]
  winner <- do.call(
    rbind,
    lapply(split(per, per$label), function(d) d[which.max(d$area), ])
  )
  split(winner$label, factor(winner$view, levels = views))
}
