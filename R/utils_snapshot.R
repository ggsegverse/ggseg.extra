# Command execution ----

#' @noRd
run_cmd <- function(cmd, verbose = get_verbose(), no_ui = FALSE) {
  # nolint: object_usage_linter
  # nocov start
  # Rewrites the command to launch the Freeview GUI headlessly via `open -g`
  # (macOS) or `fsxvfb` (Linux virtual framebuffer); neither can run under a
  # headless CI without a display, so this branch is excluded from coverage.
  if (no_ui) {
    if (Sys.info()["sysname"] == "Darwin") {
      fv_args <- sub("^freeview[[:space:]]*", "", cmd)
      cmd <- paste(
        "open -g -j -n -W",
        shQuote(as.character(fs::path(
          Sys.getenv("FREESURFER_HOME"),
          "Freeview.app"
        ))),
        "--args",
        fv_args
      )
    } else {
      cmd <- paste("fsxvfb", cmd)
    }
  }
  # nocov end
  full_cmd <- paste0(freesurfer::get_fs(), cmd)
  # `bash -c` stays: freesurfer::get_fs() returns a shell prologue that sources
  # FreeSurferEnv.sh, so a shell has to evaluate it. One shell interprets the
  # command before and after this change -- `system()` passed a single-quoted
  # string to /bin/sh, which handed it to bash verbatim -- so what goes is the
  # extra process, not a round of quoting.
  #
  # shortcut: processx buffers all stdout in memory where `ignore.stdout`
  # discarded it at the file descriptor. Only the last 10 lines are ever
  # read, and only on failure, so a very chatty tool over a multi-hour run
  # holds more than it needs. Upgrade to stdout_line_callback with a ring
  # buffer if a build ever runs out of memory here.
  # stderr is captured rather than discarded even when it is not being shown:
  # it is the only thing that says *why* a FreeSurfer tool failed, and these
  # builds run for hours before they get the chance to.
  proc <- tryCatch(
    processx::run(
      "bash",
      c("-c", full_cmd),
      error_on_status = FALSE,
      echo = verbose >= 2
    ),
    # `error_on_status = FALSE` only covers a process that started. A spawn
    # failure throws from C, which would lose both the command being run and
    # the condition class callers catch.
    error = function(cnd) {
      cli::cli_abort(
        c(
          "Could not start {.code bash} to run a FreeSurfer command.",
          "x" = "{cmd}"
        ),
        class = "ggseg_extra_fs_command_error",
        parent = cnd
      )
    }
  )
  exit_code <- proc$status
  if (exit_code != 0) {
    # processx reports a signal as its negation where system() reported
    # 128 + signal. Keep the number users can search for: an OOM-killed
    # mris_* tool has always been 137 here.
    # nolint next: object_usage_linter. Used in the cli template below.
    reported <- if (exit_code < 0) 128L - exit_code else exit_code
    cli::cli_abort(
      c(
        "FreeSurfer command failed (exit {reported}).",
        "x" = "{cmd}",
        # Both streams: several FreeSurfer tools print their fatal
        # `ERROR:` line to stdout, which was genuinely discarded before
        # and is captured for free now.
        fs_stderr_bullets(split_stream_lines(c(proc$stdout, proc$stderr)))
      ),
      class = "ggseg_extra_fs_command_error"
    )
  }
  exit_code
}


#' Split a captured stream into non-blank lines
#'
#' processx hands back one string per stream, which may be empty if the
#' command said nothing. Takes one or several, so a caller can pass both
#' streams at once. Splits on a lone carriage return as well as a
#' newline, because `readLines()` did and FreeSurfer tools draw progress with
#' bare CRs: without it a whole progress log arrives as one line, which then
#' fills the error report as a single bullet that the terminal overwrites in
#' place.
#' @noRd
split_stream_lines <- function(txt) {
  txt <- txt[!is.na(txt)]
  if (length(txt) == 0) {
    return(character())
  }
  lines <- unlist(strsplit(txt, "\r\n|\r|\n"))
  lines[nzchar(trimws(lines))]
}


#' Render captured stderr as cli bullets for an abort message
#'
#' Only the tail is shown: FreeSurfer tools are chatty on the way to failing
#' and the diagnosis is almost always in the last few lines. Each bullet is a
#' cli template, so braces in the output are doubled first -- `mri_info` prints
#' matrices and `mris_*` prints glue-looking text, and an unescaped brace turns
#' the report of the failure into a second, unrelated failure.
#' @noRd
fs_stderr_bullets <- function(stderr_lines, max_lines = 10L) {
  if (length(stderr_lines) == 0) {
    return(c("i" = "The command produced no error output."))
  }
  shown <- cli_escape_braces(utils::tail(stderr_lines, max_lines))
  bullets <- stats::setNames(shown, rep(" ", length(shown)))
  c("i" = "FreeSurfer said:", bullets)
}


#' Escape braces so external text is not read as a cli template
#' @noRd
cli_escape_braces <- function(x) {
  gsub("}", "}}", gsub("{", "{{", x, fixed = TRUE), fixed = TRUE)
}


# Contour extraction ----

#' @noRd
#' @importFrom sf st_as_sf st_is_empty st_geometry
get_contours <- function(
  raster_object,
  vertex_size_limits = c(3 * 10^6, 3 * 10^7)
) {
  rlang::check_installed("terra", reason = "for contour extraction")
  mx <- terra::global(raster_object, fun = "max", na.rm = TRUE)[1, 1]

  # A projection holds presence, not brightness: anything above zero is the
  # region. The old grey-level gate existed to find what value libpng had
  # handed back for white, which a matrix never needs.
  if (is.na(mx) || mx <= 0) {
    return(NULL)
  }

  tmp_rst <- raster_object
  tmp_rst[tmp_rst == 0] <- NA

  contours_raw <- terra::as.polygons(tmp_rst, values = TRUE, na.rm = TRUE)

  coords <- st_as_sf(contours_raw)

  keep <- !st_is_empty(coords)
  if (nrow(coords) > 0 && any(keep)) {
    coords <- coords[keep, ]
    coords <- to_coords(coords, 1)
    coords <- coords2sf(coords, vertex_size_limits)

    return(coords)
  }
  NULL
}


# Direct polygonisation ----

#' Raster of an image-shaped matrix, with the first row spanning the largest y
#'
#' Stated rather than left to `terra::rast()`, whose handling of
#' non-georeferenced input is not stable across versions.
#' `check_contour_y_axis()` aborts downstream on anything that disagrees.
#' @noRd
raster_y_up <- function(values) {
  terra::rast(
    values,
    extent = terra::ext(0, ncol(values), 0, nrow(values))
  )
}


#' Raster of a projection matrix, in voxel coordinates with y running up
#'
#' A projection matrix is indexed (x, y); a raster is stored top row first.
#' The transpose and reverse are that change of convention, and keeping the
#' voxel grid means the coordinates need no scale to interpret. Rendering the
#' projection to a PNG instead puts it on a fixed 400x400 canvas, which
#' letterboxes and quantises it -- a region whose true width:height is 2 comes
#' back as 1.985, in canvas pixels.
#'
#' `drop = FALSE` matters: a one-row projection would otherwise subset to a
#' vector and transpose into a shape that contradicts the extent below.
#' @noRd
projection_raster <- function(proj) {
  rlang::check_installed("terra", reason = "to polygonise projections")

  raster_y_up(t(proj[, rev(seq_len(ncol(proj))), drop = FALSE]))
}


# View generation utilities ----

#' Create cortex reference slices from slabs
#'
#' Generates cortex slice positions that match the slab specifications.
#' For sagittal slabs, uses hemisphere-appropriate x positions.
#' For axial/coronal slabs, uses the midpoint of the projection range.
#'
#' @param slabs data.frame with columns: name, type, start, end
#' @param dims Volume dimensions (3-element vector)
#' @param cortex_x X coordinate for non-hemisphere-specific sagittal slices
#' @param ids Label ids the slice is chosen on. When `NULL`, the cortex
#'   labels detected in `vol`.
#'
#' @return data.frame with columns: x, y, z, view, name
#' @noRd
create_cortex_slices <- function(
  slabs,
  dims,
  cortex_x = NULL,
  vol = NULL,
  ids = NULL
) {
  cortex_ids <- if (!is.null(ids)) {
    ids
  } else if (is.null(vol)) {
    NULL
  } else {
    unlist(detect_cortex_labels(vol), use.names = FALSE)
  }

  slices <- lapply(seq_len(nrow(slabs)), function(i) {
    cortex_slice_for_slab(slabs[i, ], dims, cortex_x, vol, cortex_ids)
  })
  do.call(rbind, slices)
}


#' Cortex reference slice for a single slab
#'
#' @param v One row of the slab data.frame.
#' @inheritParams create_cortex_slices
#' @param cortex_ids Cortical label values, or `NULL` to skip slice selection.
#' @return One-row data.frame with columns x, y, z, view, name.
#' @noRd
cortex_slice_for_slab <- function(v, dims, cortex_x, vol, cortex_ids) {
  mid_pos <- round((v$start + v$end) / 2)

  if (v$type == "sagittal") {
    return(data.frame(
      x = sagittal_cortex_x(v, dims, cortex_x, vol, cortex_ids, mid_pos),
      y = NA,
      z = NA,
      view = v$type,
      name = v$name,
      stringsAsFactors = FALSE
    ))
  }

  axis <- if (v$type == "coronal") 2L else 3L
  pos <- densest_cortex_slice(vol, cortex_ids, dims, axis, v$start, v$end) %||%
    mid_pos
  data.frame(
    x = NA,
    y = if (v$type == "coronal") pos else NA,
    z = if (v$type == "axial") pos else NA,
    view = v$type,
    name = v$name,
    stringsAsFactors = FALSE
  )
}


#' Resolve the x position of a sagittal cortex reference slice
#'
#' An explicit `cortex_x` wins; otherwise prefer the densest cortical slice,
#' then a hemisphere-appropriate plane for hemisphere-named views, and finally
#' the slab's own midpoint rather than a fixed plane, so a sagittal slab at an
#' explicit position gets its cortex reference from the same place -- axial and
#' coronal already do this.
#'
#' @inheritParams cortex_slice_for_slab
#' @param mid_pos Midpoint of the slab's range.
#' @return A single x index.
#' @noRd
sagittal_cortex_x <- function(v, dims, cortex_x, vol, cortex_ids, mid_pos) {
  if (!is.null(cortex_x)) {
    return(cortex_x)
  }
  thinnest <- thinnest_cortex_slice(vol, cortex_ids, dims, 1L, v$start, v$end)
  if (!is.null(thinnest)) {
    return(thinnest)
  }
  if (grepl("left", v$name, ignore.case = TRUE)) {
    return(round(dims[1] * 0.45))
  }
  if (grepl("right", v$name, ignore.case = TRUE)) {
    return(round(dims[1] * 0.55))
  }
  mid_pos
}


#' Index of the slice holding the most cortex within a slab
#'
#' Within a slab, take the slice holding the most cortex rather than the slab
#' midpoint. The silhouette is context, not a measurement, so it should be
#' chosen for legibility -- and a midpoint can land somewhere with almost
#' nothing to draw. A mid-sagittal slab centred exactly on the midline cuts
#' the interhemispheric fissure: cvs_avg35_inMNI152 has 797 cortical voxels
#' at x=128 against 6703 four voxels away, so the outline came out in
#' fragments while the structures in front of it were fine.
#'
#' @inheritParams cortex_slice_for_slab
#' @param axis Which array margin to slice along (1, 2 or 3).
#' @param from,to Slab bounds along `axis`.
#' @return The chosen index, or `NULL` when no cortex is present.
#' @noRd
densest_cortex_slice <- function(vol, cortex_ids, dims, axis, from, to) {
  if (is.null(cortex_ids) || !length(cortex_ids)) {
    return(NULL)
  }
  idx <- seq.int(max(1L, from), min(dims[axis], to))
  if (!length(idx)) {
    return(NULL)
  }
  counts <- vapply(
    idx,
    function(i) sum(slice_along_axis(vol, axis, i) %in% cortex_ids),
    numeric(1)
  )
  if (all(counts == 0)) {
    return(NULL)
  }
  # Break ties toward the slab midpoint, so a slab whose slices are equally
  # informative keeps the position it would have had anyway.
  best <- idx[counts == max(counts)]
  mid <- (from + to) / 2
  best[which.min(abs(best - mid))]
}


#' Extract one slice from a 3D array along a given axis
#' @noRd
slice_along_axis <- function(vol, axis, i) {
  if (axis == 1L) {
    return(vol[i, , ])
  }
  if (axis == 2L) {
    return(vol[, i, ])
  }
  # nolint next: commas_linter. air formats empty subscripts unspaced.
  vol[,, i]
}


#' Detect cortex labels from segmentation volume
#'
#' Auto-detects cortical voxel labels from a segmentation volume.
#' Handles both aparc+aseg (labels 1000-2999) and plain aseg (labels 3, 42).
#'
#' @param vol 3D array of segmentation labels
#'
#' @return Named list with "left" and "right" vectors of label values
#' @noRd
detect_cortex_labels <- function(vol) {
  vol_labels <- unique(as.vector(vol))

  # The plain-aseg cortex labels win whenever the volume carries both of them.
  # An aparc+aseg parcellates the whole ribbon into 1000+/2000+ and keeps
  # essentially no 3/42 behind, so their presence says the cortex is labelled
  # the plain way -- whatever else happens to sit in the 1000-2999 range.
  #
  # That distinction matters because a subcortical parcellation embedded in an
  # aseg routinely shifts its parcel ids clear of the aseg's own, and landing
  # them in the 1000s used to be read as "this is an aparc+aseg". The parcels
  # were then taken for left cortex, the right hemisphere came up empty, and
  # the brain silhouette was drawn from the parcels instead of the ribbon.
  if (all(c(3L, 42L) %in% vol_labels)) {
    return(list(left = 3L, right = 42L))
  }

  if (any(vol_labels >= 1000 & vol_labels < 3000)) {
    return(list(
      left = intersect(1000:1999, vol_labels),
      right = intersect(2000:2999, vol_labels)
    ))
  }

  list(left = 3L, right = 42L)
}


#' Subcortical structures used as anatomical context
#'
#' The cortical ribbon alone leaves tracts that descend through the brainstem
#' or reach into deep grey hanging outside the silhouette, which reads as a
#' misalignment. These structures are added to the reference so those tracts
#' have context.
#'
#' White matter is deliberately excluded, both cerebral and cerebellar: tracts
#' live there, and filling it would bury them in grey. Excluding it also keeps
#' the cerebellum a foliated shell like the cerebral ribbon rather than a solid
#' mass, which otherwise merges with the occipital lobe in sagittal views.
#'
#' @param vol 3D array of segmentation labels
#'
#' @return Integer vector of label values present in `vol`
#' @noRd
detect_context_labels <- function(vol) {
  context <- c(
    16, # brainstem
    8,
    47, # cerebellar cortex (white matter excluded, as for the cerebrum)
    28,
    60, # ventral DC
    10,
    49, # thalamus
    11,
    50, # caudate
    12,
    51, # putamen
    13,
    52, # pallidum
    17,
    53, # hippocampus
    18,
    54, # amygdala
    26,
    58 # accumbens
  )
  intersect(context, unique(as.vector(vol)))
}


#' Extract hemisphere from sagittal view name
#'
#' Determines hemisphere from view name for sagittal projections.
#' Returns NULL for non-sagittal views.
#'
#' @param view_type View type: "axial", "coronal", or "sagittal"
#' @param view_name View name (e.g., "sagittal_left", "axial_3")
#'
#' @return "left", "right", or NULL
#' @noRd
extract_hemi_from_view <- function(view_type, view_name) {
  if (view_type != "sagittal") {
    return(NULL)
  }
  if (grepl("left", view_name, ignore.case = TRUE)) {
    "left"
  } else if (grepl("right", view_name, ignore.case = TRUE)) {
    "right"
  } else {
    NULL
  }
}
#' The sagittal slice that cuts the cortex rather than skimming it
#'
#' Sagittal is the one view where picking the slice with the most cortex is
#' actively wrong. Cortex area peaks at both tangential extremes - the medial
#' wall near the midline, and the lateral surface - where the slice skims
#' along the sheet and returns a solid blob. A true cross-section, the one
#' that reads as a gyrified ribbon, is where the area is *lowest*.
#'
#' The ends of the slab are trimmed before taking the minimum, so the search
#' cannot fall off into the midline gap or past the lateral surface, where
#' the cortex thins out for the opposite reason.
#'
#' @param trim Fraction of the slab to drop from each end before searching.
#' @noRd
thinnest_cortex_slice <- function(
  vol,
  cortex_ids,
  dims,
  axis,
  from,
  to,
  trim = 0.2
) {
  if (is.null(cortex_ids) || !length(cortex_ids)) {
    return(NULL)
  }
  idx <- seq.int(max(1L, from), min(dims[axis], to))
  if (length(idx) < 3L) {
    return(NULL)
  }

  drop <- floor(trim * length(idx))
  inner <- idx[seq.int(drop + 1L, length(idx) - drop)]
  if (!length(inner)) {
    inner <- idx
  }

  counts <- vapply(
    inner,
    function(i) sum(slice_along_axis(vol, axis, i) %in% cortex_ids),
    numeric(1)
  )
  if (all(counts == 0)) {
    return(NULL)
  }

  inner[which.min(replace(counts, counts == 0, Inf))]
}
