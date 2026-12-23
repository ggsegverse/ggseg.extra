# Convenience helpers shared by subcortical atlas build scripts ----

#' Build subcortical slabs from a label bounding box
#'
#' Computes evenly spaced coronal, axial and/or sagittal slabs spanning the
#' bounding box of the requested labels, ready to pass as the `slabs`
#' argument of [create_subcortical_from_volume()].
#'
#' The volume is read with the **same** axis reorientation the builder uses
#' internally, so the returned slab indices are in the projection frame. This
#' avoids a subtle trap: `RNifti::readNifti()` and the builder's reader can
#' return different axis orders, so a bounding box computed from the RNifti
#' array points the slabs at the wrong slices (silently producing empty
#' views). Always derive slabs with this function rather than indexing the
#' volume by hand.
#'
#' @param volume Path to a label volume, or an integer array already in the
#'   builder's frame.
#' @param idx Integer label ids whose combined bounding box frames the
#'   slabs.
#' @template deprecated_labels_idx
#' @param coronal,axial,sagittal Number of slabs to produce for each
#'   orientation (`0` = none).
#' @param pad Voxels by which to expand the bounding box before slabbing.
#' @param reorient Passed to the internal volume reader; must match the value
#'   [create_subcortical_from_volume()] uses (default `TRUE`).
#' @return A data.frame with columns `name`, `type`, `start`, `end`.
#' @seealso [create_subcortical_from_volume()]
#' @export
#' @examples
#' vol <- array(0L, dim = c(20, 20, 20))
#' vol[8:12, 6:14, 9:11] <- 17L
#' subcortical_views(vol, idx = 17, coronal = 3, axial = 2)
subcortical_views <- function(
  volume,
  idx = NULL,
  coronal = 0,
  axial = 0,
  sagittal = 0,
  pad = 0,
  reorient = TRUE,
  labels = lifecycle::deprecated()
) {
  idx <- resolve_renamed_arg(
    idx,
    labels,
    "subcortical_views",
    "labels",
    "idx",
    "1.9.9.9174"
  )
  if (is.null(idx)) {
    cli::cli_abort("{.arg idx} must name at least one label id.")
  }
  vol <- if (is.character(volume)) {
    read_volume(volume, reorient = reorient)
  } else {
    volume
  }
  dims <- dim(vol)

  # array() restores the dim that %in% drops — the bbox must stay 3D.
  mask <- array(as.vector(vol) %in% idx, dim = dims)
  hits <- which(mask, arr.ind = TRUE)
  if (nrow(hits) == 0) {
    cli::cli_abort("None of {.arg idx} are present in {.arg volume}.")
  }

  axis_range <- function(d) {
    r <- range(hits[, d])
    c(max(1L, r[1] - pad), min(dims[d], r[2] + pad))
  }

  # Sagittal dim1, coronal dim2, axial dim3: keep in lockstep.
  specs <- list(
    list(type = "coronal", n = coronal, d = 2L),
    list(type = "axial", n = axial, d = 3L),
    list(type = "sagittal", n = sagittal, d = 1L)
  )
  out <- do.call(
    rbind,
    lapply(specs, function(s) {
      if (s$n <= 0) {
        return(NULL)
      }
      b <- axis_range(s$d)
      view_slabs(b[1], b[2], s$n, s$type)
    })
  )

  if (is.null(out) || nrow(out) == 0) {
    cli::cli_abort(
      "Request at least one slab via {.arg coronal}, {.arg axial} or
      {.arg sagittal}."
    )
  }
  rownames(out) <- NULL
  out
}


#' Build a slab table from a bounding box
#'
#' @description
#' `r lifecycle::badge("deprecated")`
#'
#' Renamed to [subcortical_views()]. The table it returns names the atlas's
#' views, and `view` is the word the rest of the ecosystem uses for them ---
#' `name` here becomes the `view` column of the built atlas, and the value
#' [ggseg.formats::atlas_views()] reports.
#'
#' @inheritParams subcortical_views
#' @return A data.frame with columns `name`, `type`, `start`, `end`.
#' @keywords internal
#' @examples
#' # Deprecated. Use subcortical_views():
#' vol <- array(0L, dim = c(20, 20, 20))
#' vol[8:12, 6:14, 9:11] <- 17L
#' subcortical_views(vol, idx = 17, coronal = 3, axial = 2)
#' @export
subcortical_slabs <- function(
  volume,
  idx = NULL,
  coronal = 0,
  axial = 0,
  sagittal = 0,
  pad = 0,
  reorient = TRUE,
  labels = lifecycle::deprecated()
) {
  lifecycle::deprecate_warn(
    "1.9.9.9142",
    "subcortical_slabs()",
    "subcortical_views()"
  )
  idx <- resolve_renamed_arg(
    idx,
    labels,
    "subcortical_slabs",
    "labels",
    "idx",
    "1.9.9.9174"
  )
  subcortical_views(
    volume = volume,
    idx = idx,
    coronal = coronal,
    axial = axial,
    sagittal = sagittal,
    pad = pad,
    reorient = reorient
  )
}


#' Accept the renamed `views` argument, warning on the old `slabs` spelling
#'
#' The volumetric creators called this argument `slabs` for one dev cycle.
#' The table it takes defines the atlas's views --- its `name` column becomes
#' the `view` column of the built atlas --- so it is spelled `views`, the
#' word the rest of the ecosystem uses. The internals keep calling the table
#' a slab table, because a row of it carries the slice bounds a view is
#' projected through, and the on-disk cache key is unchanged.
#' @noRd
resolve_renamed_views <- function(views, slabs, fn) {
  resolve_renamed_arg(
    views,
    slabs,
    fn,
    "slabs",
    "views",
    "1.9.9.9142",
    call = rlang::caller_env(),
    user_env = rlang::caller_env()
  )
}


#' Take a renamed argument's value from whichever spelling was supplied
#'
#' Aborts BEFORE warning when both are given: warning first leaves the user
#' with a deprecation notice they cannot act on, followed by an error about
#' the thing they were just told to do.
#'
#' @param new,old The new argument, and the deprecated one.
#' @param fn,from,to The function and the two spellings, for the message.
#' @param when The version the rename happened in.
#' @param call The frame to blame, so the error names the function the user
#'   called rather than this helper.
#' @param user_env The caller's frame, so the deprecation warning blames the
#'   caller rather than this package.
#' @noRd
resolve_renamed_arg <- function(
  new,
  old,
  fn,
  from,
  to,
  when,
  call = rlang::caller_env(),
  user_env = rlang::caller_env(2)
) {
  force(user_env)
  if (!lifecycle::is_present(old) || is.null(old)) {
    return(new)
  }
  if (!is.null(new)) {
    cli::cli_abort(
      c(
        "Pass either {.arg {to}} or the deprecated {.arg {from}}, not both.",
        "i" = "{.arg {from}} was renamed to {.arg {to}}."
      ),
      call = call
    )
  }
  lifecycle::deprecate_warn(
    when = when,
    what = paste0(fn, "(", from, ")"),
    with = paste0(fn, "(", to, ")"),
    user_env = user_env
  )
  old
}

#' Evenly spaced, contiguous slabs covering `lo` to `hi` along one axis
#'
#' Slab i spans `edges[i]` to `edges[i + 1] - 1`; the final slab is inclusive
#' of `hi` so the whole bounding box is covered.
#' @noRd
view_slabs <- function(lo, hi, n, type) {
  edges <- round(seq(lo, hi, length.out = n + 1))
  do.call(
    rbind,
    lapply(seq_len(n), function(i) {
      end <- if (i == n) edges[i + 1] else edges[i + 1] - 1L
      data.frame(
        name = sprintf("%s_%d", type, i),
        type = type,
        start = edges[i],
        end = max(end, edges[i]),
        stringsAsFactors = FALSE
      )
    })
  )
}
