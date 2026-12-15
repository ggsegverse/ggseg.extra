# Centerline extraction ----

#' Extract centerline from streamlines
#'
#' Compute a single representative path from a bundle of streamlines.
#' Useful for creating a tube mesh that summarises a tract.
#'
#' The `"mean"` method resamples all streamlines to the same number of points
#' and averages coordinates. The `"medoid"` method picks the single streamline
#' that's most similar to all others (minimises total distance).
#'
#' @param streamlines A list of Nx3 matrices (one per streamline), or a
#'   single matrix if you have just one streamline.
#' @param method How to compute the centerline: `"mean"` averages point-wise,
#'   `"medoid"` selects the most representative streamline.
#' @template n_points
#'
#' @return A matrix with `n_points` rows and 3 columns (x, y, z).
#' @keywords internal
#' @noRd
extract_centerline <- function(
  streamlines,
  method = c("mean", "medoid"),
  n_points = 50
) {
  method <- match.arg(method)

  if (is.matrix(streamlines)) {
    return(resample_streamline(streamlines, n_points))
  }

  if (!is.list(streamlines) || length(streamlines) == 0) {
    return(NULL)
  }

  if (length(streamlines) == 1) {
    return(resample_streamline(streamlines[[1]], n_points))
  }

  resampled <- resample_valid_streamlines(streamlines, n_points)

  if (length(resampled) == 0) {
    return(NULL)
  }
  resampled <- align_streamline_directions(resampled)

  switch(
    method,
    mean = centerline_mean(resampled),
    medoid = centerline_medoid(resampled),
    # nocov start
    # match.arg() restricts method to mean/medoid; default is unreachable
    NULL
    # nocov end
  )
}


#' Resample streamlines and keep only those with the target point count
#' @noRd
resample_valid_streamlines <- function(streamlines, n_points) {
  resampled <- lapply(streamlines, resample_streamline, n_points = n_points)
  valid <- vapply(
    resampled,
    function(x) !is.null(x) && nrow(x) == n_points,
    logical(1)
  )
  resampled[valid]
}


#' Average resampled streamlines point-wise
#' @noRd
centerline_mean <- function(resampled) {
  centerline <- Reduce(`+`, resampled) / length(resampled)
  colnames(centerline) <- c("x", "y", "z")
  centerline
}


#' Make every streamline in a bundle run the same way
#'
#' Tractography stores each streamline in whichever direction it was traced,
#' so a bundle is a mix of both. Averaging point by point across that mix
#' pulls every point towards the middle of the bundle, and a medoid compares
#' streamlines end to opposite end. Each streamline is reversed when that
#' brings it closer to the reference: first to the first streamline, then to
#' the mean of the result, which stops one stray first streamline from
#' deciding the direction for all.
#'
#' @param resampled List of point matrices with the same number of rows.
#' @return The list, with some matrices reversed row-wise.
#' @noRd
align_streamline_directions <- function(resampled) {
  for (pass in 1:2) {
    reference <- if (pass == 1L) resampled[[1]] else centerline_mean(resampled)
    resampled <- lapply(resampled, function(streamline) {
      reversed <- streamline[rev(seq_len(nrow(streamline))), , drop = FALSE]
      if (sum((reversed - reference)^2) < sum((streamline - reference)^2)) {
        reversed
      } else {
        streamline
      }
    })
  }
  resampled
}


#' Select the most representative resampled streamline
#' @noRd
centerline_medoid <- function(resampled) {
  distances <- vapply(
    resampled,
    function(sl) {
      mean(vapply(
        resampled,
        function(other) sqrt(sum((sl - other)^2)),
        numeric(1)
      ))
    },
    numeric(1)
  )
  resampled[[which.min(distances)]]
}


#' Resample streamline to fixed number of points
#' @keywords internal
#' @noRd
resample_streamline <- function(streamline, n_points) {
  if (!is.matrix(streamline) || nrow(streamline) < 2) {
    return(NULL)
  }

  diffs <- apply(streamline, 2, diff)
  if (is.matrix(diffs)) {
    segment_lengths <- sqrt(rowSums(diffs^2))
  } else {
    segment_lengths <- sqrt(sum(diffs^2))
  }
  cumulative_length <- c(0, cumsum(segment_lengths))
  total_length <- cumulative_length[length(cumulative_length)]

  if (total_length == 0) {
    return(NULL)
  }

  target_positions <- seq(0, total_length, length.out = n_points)
  resampled <- matrix(0, nrow = n_points, ncol = 3)

  for (i in seq_len(n_points)) {
    target_pos <- target_positions[i]
    segment_idx <- findInterval(target_pos, cumulative_length)
    segment_idx <- max(1, min(segment_idx, nrow(streamline) - 1))

    segment_start <- cumulative_length[segment_idx]
    segment_end <- cumulative_length[segment_idx + 1]

    t <- if (segment_end == segment_start) {
      0
    } else {
      (target_pos - segment_start) / (segment_end - segment_start)
    }
    resampled[i, ] <- (1 - t) *
      streamline[segment_idx, ] +
      t * streamline[segment_idx + 1, ]
  }

  colnames(resampled) <- c("x", "y", "z")
  resampled
}


# Tube mesh generation ----

#' Generate tube mesh from centerline
#'
#' Build a 3D tube mesh around a path. The tube follows the centerline with
#' consistent orientation (no twisting) using parallel transport frames.
#' Useful for visualising tracts as smooth tubes rather than raw streamlines.
#'
#' @param centerline A matrix with N rows and columns x, y, z defining the
#'   path the tube follows.
#' @param radius Tube radius. Either a single value for uniform thickness,
#'   or a vector of length N to vary the radius along the path.
#' @param segments Number of segments around the tube circumference. Higher
#'   values make smoother tubes but larger meshes.
#'
#' @return A list with:
#'   \itemize{
#'     \item `vertices`: data.frame with x, y, z columns
#'     \item `faces`: data.frame with i, j, k columns
#'       (1-indexed triangle vertices)
#'     \item metadata: list with n_centerline_points, centerline, tangents
#'   }
#' @keywords internal
#' @noRd
generate_tube_mesh <- function(centerline, radius = 0.5, segments = 8) {
  if (!is.matrix(centerline) || nrow(centerline) < 2) {
    cli::cli_abort("centerline must be a matrix with at least 2 rows")
  }

  n_points <- nrow(centerline)
  frames <- compute_parallel_transport_frames(centerline)

  if (length(radius) == 1) {
    radius <- rep(radius, n_points)
  } else if (length(radius) != n_points) {
    cli::cli_abort(
      "radius must be length 1 or {n_points}, got {length(radius)}"
    )
  }

  vertices <- tube_ring_vertices(centerline, radius, frames, segments)
  faces <- tube_ring_faces(n_points, segments)

  list(
    vertices = data.frame(
      x = vertices[, 1],
      y = vertices[, 2],
      z = vertices[, 3]
    ),
    faces = data.frame(i = faces[, 1], j = faces[, 2], k = faces[, 3]),
    metadata = list(
      n_centerline_points = n_points,
      centerline = centerline,
      tangents = frames$tangents
    )
  )
}


#' Offset centerline points into a ring of tube vertices
#' @noRd
tube_ring_vertices <- function(centerline, radius, frames, segments) {
  n_points <- nrow(centerline)
  angles <- seq(0, 2 * pi, length.out = segments + 1)[seq_len(segments)]

  grid <- expand.grid(j = seq_len(segments), i = seq_len(n_points))
  cos_a <- cos(angles[grid$j])
  sin_a <- sin(angles[grid$j])
  r <- radius[grid$i]
  offsets <- r *
    (cos_a * frames$normals[grid$i, ] + sin_a * frames$binormals[grid$i, ])
  centerline[grid$i, ] + offsets
}


#' Triangulate consecutive tube rings into faces
#' @noRd
tube_ring_faces <- function(n_points, segments) {
  n_faces <- (n_points - 1) * segments * 2

  fg <- expand.grid(j = seq_len(segments), i = seq_len(n_points - 1))
  j_next <- ifelse(fg$j == segments, 1L, fg$j + 1L)
  v1 <- (fg$i - 1L) * segments + fg$j
  v2 <- (fg$i - 1L) * segments + j_next
  v3 <- fg$i * segments + fg$j
  v4 <- fg$i * segments + j_next
  faces <- matrix(0L, nrow = n_faces, ncol = 3)
  odds <- seq(1, n_faces, by = 2)
  faces[odds, ] <- cbind(v1, v2, v3)
  faces[odds + 1L, ] <- cbind(v2, v4, v3)
  faces
}


#' Compute parallel transport frames along curve
#'
#' Uses the parallel transport method to compute stable perpendicular frames
#' along a 3D curve, avoiding the twisting artifacts of Frenet-Serret frames.
#'
#' @param curve Matrix with N rows and 3 columns
#' @return List with tangents, normals, and binormals matrices
#' @keywords internal
#' @noRd
# nolint next: object_length_linter.
compute_parallel_transport_frames <- function(curve) {
  n <- nrow(curve)

  tangents <- matrix(0, nrow = n, ncol = 3)
  for (i in seq_len(n - 1)) {
    tangents[i, ] <- curve[i + 1, ] - curve[i, ]
    len <- sqrt(sum(tangents[i, ]^2))
    if (len > 0) tangents[i, ] <- tangents[i, ] / len
  }
  tangents[n, ] <- tangents[n - 1, ]

  t0 <- tangents[1, ]
  arbitrary <- if (abs(t0[1]) < 0.9) c(1, 0, 0) else c(0, 1, 0)
  n0 <- cross_product(t0, arbitrary)
  n0_norm <- sqrt(sum(n0^2))
  if (n0_norm < 1e-10) {
    # Degenerate leading tangent: any unit vector serves as initial normal.
    n0 <- c(1, 0, 0)
    n0_norm <- 1
  }
  n0 <- n0 / n0_norm

  normals <- matrix(0, nrow = n, ncol = 3)
  binormals <- matrix(0, nrow = n, ncol = 3)

  normals[1, ] <- n0
  binormals[1, ] <- cross_product(t0, n0)

  for (i in seq_len(n - 1)) {
    t_curr <- tangents[i, ]
    t_next <- tangents[i + 1, ]

    cross_t <- cross_product(t_curr, t_next)
    cross_norm <- sqrt(sum(cross_t^2))

    if (cross_norm < 1e-10) {
      normals[i + 1, ] <- normals[i, ]
      binormals[i + 1, ] <- binormals[i, ]
    } else {
      axis <- cross_t / cross_norm
      angle <- acos(max(-1, min(1, sum(t_curr * t_next))))

      normals[i + 1, ] <- rotate_vector(normals[i, ], axis, angle)
      normals[i + 1, ] <- normals[i + 1, ] / sqrt(sum(normals[i + 1, ]^2))
      binormals[i + 1, ] <- cross_product(t_next, normals[i + 1, ])
    }
  }

  list(tangents = tangents, normals = normals, binormals = binormals)
}


#' Rotate vector around axis by angle (Rodrigues' formula)
#' @keywords internal
#' @noRd
rotate_vector <- function(v, axis, angle) {
  cos_a <- cos(angle)
  sin_a <- sin(angle)
  v *
    cos_a +
    cross_product(axis, v) * sin_a +
    axis * sum(axis * v) * (1 - cos_a)
}


#' Compute streamline density for tract bundles
#'
#' Calculates how many streamlines pass through each point along the centerline.
#'
#' @param streamlines List of streamline matrices
#' @param centerline Centerline matrix (Nx3)
#' @param search_radius Radius around centerline points to count streamlines
#'
#' @return Numeric vector of density values (one per centerline point)
#' @keywords internal
#' @noRd
compute_streamline_density <- function(
  streamlines,
  centerline,
  search_radius = 2
) {
  if (is.matrix(streamlines)) {
    streamlines <- list(streamlines)
  }
  valid_sl <- Filter(function(sl) is.matrix(sl) && nrow(sl) > 0, streamlines)

  vapply(
    seq_len(nrow(centerline)),
    function(i) {
      center <- centerline[i, ]
      sum(vapply(
        valid_sl,
        function(sl) {
          any(rowSums(sweep(sl, 2, center)^2) <= search_radius^2)
        },
        logical(1)
      ))
    },
    numeric(1)
  )
}


# 2D geometry creation for tracts (volumetric approach) ----

#' Convert streamlines/centerline to volumetric representation
#'
#' Creates a 3D volume where voxels containing tract coordinates are labeled.
#' Uses a template volume to define the output space dimensions and voxel size.
#'
#' The vox2ras matrix maps to the file's **native** voxel layout, so the
#' tract volume is built in native orientation, then reoriented to RAS+ at
#' the end for consistent downstream use.
#'
#' @param centerline Matrix with x, y, z columns
#' @param template_file Path to template volume (.mgz, .nii) that
#'   defines the output space
#' @param label_value Integer label value to assign to tract voxels (default 1)
#' @param radius Dilation radius in voxels to thicken the tract (default 2)
#' @param coords_are_voxels Logical. If TRUE, coordinates are
#'   already in voxel space
#'   (1-indexed). If FALSE (default), coordinates are in RAS space and will be
#'   transformed using the volume's vox2ras matrix.
#'
#' @return 3D array in RAS+ orientation, tract voxels set to label_value
#' @keywords internal
#' @noRd
streamlines_to_volume <- function(
  centerline,
  template_file,
  label_value = 1L,
  radius = 2,
  coords_are_voxels = FALSE
) {
  if (!file.exists(template_file)) {
    cli::cli_abort("Template file not found: {.path {template_file}}")
  }

  dims <- dim(read_volume(template_file, reorient = FALSE))
  # Always resolve the affine: reorienting the finished volume needs it.
  grid <- load_tract_grid(template_file, coords_are_voxels = FALSE)
  vox2ras <- grid$vox2ras
  vol <- array(0L, dim = dims)

  for (i in seq_len(nrow(centerline))) {
    vox_idx <- coord_to_voxel(
      centerline[i, ],
      dims,
      if (coords_are_voxels) NULL else vox2ras,
      coords_are_voxels,
      grid$voxel_size
    )
    vol <- set_sphere_voxels(vol, vox_idx, radius, label_value, dims)
  }

  if (is.null(vox2ras)) {
    return(vol)
  }
  # vol is in the template's native layout; downstream slicing wants RAS+.
  reorient_volume_to_ras(vol, vox2ras)
}


#' Everything known about the template's voxel grid
#'
#' `vox2ras` is the full affine whenever the header carries one. When it does
#' not, `voxel_size` is the header's voxel size, which is all the fallback in
#' `coord_to_voxel()` needs to stop treating every grid as 1mm isotropic; it
#' is `NULL` when even that cannot be read.
#' @noRd
load_tract_grid <- function(template_file, coords_are_voxels) {
  if (coords_are_voxels) {
    return(list(vox2ras = NULL, voxel_size = NULL))
  }

  vox2ras <- read_vox2ras(template_file)
  if (!is.null(vox2ras)) {
    return(list(vox2ras = vox2ras, voxel_size = NULL))
  }

  voxel_size <- read_voxel_size(template_file)
  scale_note <- if (is.null(voxel_size)) {
    "The header's voxel size is unreadable too, so the fallback assumes 1mm \\
     isotropic; on any other grid a coordinate lands at a multiple of its \\
     true distance from the centre."
  } else {
    paste0(
      "Falling back to origin-centering scaled by the header voxel size (",
      paste(voxel_size, collapse = " x "),
      "mm)."
    )
  }

  cli::cli_warn(c(
    "Could not read a voxel-to-world affine from {.path {template_file}}.",
    "!" = scale_note,
    "!" = "The volume is not reoriented to RAS on this path either, so \\
           placement stays approximate whatever the voxel size.",
    "i" = "Install the matching reader package, or pass a volume whose \\
           header carries a valid affine."
  ))

  list(vox2ras = NULL, voxel_size = voxel_size)
}


#' Read a volume's voxel size in mm, or `NULL` if it can't be read
#'
#' Same sources and same failure modes as `read_vox2ras()`; a header can carry
#' a usable voxel size while its affine is missing or flagged invalid, which is
#' exactly the case this exists to serve.
#' @noRd
read_voxel_size <- function(template_file) {
  ext <- volume_ext(template_file)
  if (ext == "mgz") {
    if (!requireNamespace("freesurferformats", quietly = TRUE)) {
      return(NULL)
    }
    return(tryCatch(
      {
        mgh <- freesurferformats::read.fs.mgh(template_file, with_header = TRUE)
        usable_voxel_size(c(
          mgh$header$internal$xsize,
          mgh$header$internal$ysize,
          mgh$header$internal$zsize
        ))
      },
      error = function(e) NULL
    ))
  }
  if (ext == "nii") {
    if (!requireNamespace("RNifti", quietly = TRUE)) {
      return(NULL)
    }
    return(tryCatch(
      usable_voxel_size(
        RNifti::pixdim(RNifti::niftiHeader(template_file))[1:3]
      ),
      error = function(e) NULL
    ))
  }
  NULL
}


#' A voxel size is only usable if it is three finite, positive millimetres
#' @noRd
usable_voxel_size <- function(size) {
  if (length(size) != 3L || !all(is.finite(size)) || any(size <= 0)) {
    return(NULL)
  }
  size
}


#' Read a volume's voxel-to-world affine AND its dimensions
#'
#' Returns `list(vox2ras =, dim =)`, or `NULL` for an unsupported extension, a
#' missing reader package, a header read error, or a NIfTI header that declares
#' no affine at all; the caller decides how to report the fallback.
#'
#' Dimensions travel with the affine because a tkregister transform depends on
#' the field of view (`dim * voxel size`), not on the affine alone, and an mgz
#' costs a whole-volume read -- there is no header-only reader in
#' freesurferformats -- so reading twice to get them separately would double it.
#' @noRd
read_volume_grid <- function(template_file) {
  switch(
    volume_ext(template_file),
    mgz = read_mgz_grid(template_file),
    nii = read_nifti_grid(template_file),
    NULL
  )
}


#' Voxel grid of an `.mgz`, or `NULL` when its header cannot be read
#'
#' A plainly written mgz carries `ras_good_flag = -1`, and
#' `mghheader.vox2ras()` errors rather than returning something unusable, so
#' the whole read sits inside one `tryCatch()`.
#' @noRd
read_mgz_grid <- function(template_file) {
  if (!requireNamespace("freesurferformats", quietly = TRUE)) {
    return(NULL)
  }
  tryCatch(
    {
      mgh <- freesurferformats::read.fs.mgh(template_file, with_header = TRUE)
      vox2ras <- freesurferformats::mghheader.vox2ras(mgh$header)
      # Same affine screen as read_nifti_grid(), or an unreadable header passes.
      if (affine_is_invertible(vox2ras)) {
        list(vox2ras = vox2ras, dim = dim(mgh$data)[1:3])
      } else {
        NULL
      }
    },
    error = function(e) NULL
  )
}


#' Voxel grid of a `.nii`, or `NULL` when its header declares no affine
#' @noRd
read_nifti_grid <- function(template_file) {
  if (!requireNamespace("RNifti", quietly = TRUE)) {
    return(NULL)
  }
  header <- tryCatch(
    RNifti::niftiHeader(template_file),
    error = function(e) NULL
  )
  if (is.null(header)) {
    return(NULL)
  }
  xform <- tryCatch(RNifti::xform(header), error = function(e) NULL)
  if (is.null(xform) || !nifti_affine_is_set(xform)) {
    return(NULL)
  }
  list(vox2ras = xform, dim = as.integer(header$dim[2:4]))
}


#' Read a volume's voxel-to-world affine, or `NULL` if it can't be read
#'
#' Thin accessor over [read_volume_grid()], kept because most callers place
#' coordinates and do not care about the field of view.
#' @noRd
read_vox2ras <- function(template_file) {
  read_volume_grid(template_file)$vox2ras
}


#' Convert world coordinate to voxel index
#'
#' Maps 3D coordinates to 1-based voxel array indices.
#' When coords_are_voxels is TRUE, assumes 0-based voxel indices and adds 1
#' for R indexing.
#' @noRd
coord_to_voxel <- function(
  coord,
  dims,
  vox2ras,
  coords_are_voxels,
  voxel_size = NULL
) {
  if (coords_are_voxels) {
    return(round(coord) + 1L)
  }
  if (!is.null(vox2ras)) {
    ras2vox <- solve(vox2ras)
    vox_coord <- ras2vox %*% c(coord, 1)
    return(round(vox_coord[1:3]) + 1)
  }
  size <- if (is.null(voxel_size)) c(1, 1, 1) else voxel_size
  c(
    round(dims[1] / 2 - coord[1] / size[1]) + 1,
    round(dims[2] / 2 + coord[2] / size[2]) + 1,
    round(dims[3] / 2 + coord[3] / size[3]) + 1
  )
}


#' Set voxels within a sphere around center point
#' @noRd
set_sphere_voxels <- function(vol, center, radius, label_value, dims) {
  offsets <- as.matrix(expand.grid(
    dx = seq(-radius, radius),
    dy = seq(-radius, radius),
    dz = seq(-radius, radius)
  ))
  offsets <- offsets[rowSums(offsets^2) <= radius^2, , drop = FALSE]

  coords <- sweep(offsets, 2, center, "+")
  in_bounds <- coords[, 1] >= 1 &
    coords[, 1] <= dims[1] &
    coords[, 2] >= 1 &
    coords[, 2] <= dims[2] &
    coords[, 3] >= 1 &
    coords[, 3] <= dims[3]
  coords <- coords[in_bounds, , drop = FALSE]

  vol[coords] <- label_value
  vol
}


#' Detect if streamline coordinates are in voxel space
#'
#' A guess, and only used when the caller did not declare the space. Voxel
#' indices run from 0 to the volume dimensions; RAS world coordinates are
#' millimetres about an origin near the centre of the head, so roughly half of
#' them are negative. The thresholds:
#'
#' * `-10`: a voxel index is never negative, but a RAS volume's origin is not
#'   exactly at the centre either, so a small negative excursion is tolerated
#'   before the coordinates are called RAS. Ten millimetres is comfortably
#'   inside the ~70mm a real RAS bundle reaches on its negative side.
#' * `300`: an upper bound on plausible voxel indices. A conformed FreeSurfer
#'   volume is 256^3 and few research grids exceed that, whereas RAS
#'   millimetres for a head stay well under 150 -- so a value above 300 is
#'   neither, and the coordinates are not trusted as voxels.
#' * `1.1` in `coords_fit_dims()`: 10% slack so streamlines that graze or
#'   slightly overrun the volume bounds still read as voxel indices.
#'
#' The bounds overlap for a small bundle sitting entirely in the positive
#' octant, which is why `resolve_tract_coord_space()` reports what it decided
#' and why callers can declare the space outright with `coord_space`.
#'
#' @param streamlines List of streamline matrices (each with x, y, z columns)
#' @param dims Optional volume dimensions for validation
#' @return TRUE if likely voxel space, FALSE if likely RAS
#' @noRd
detect_coords_are_voxels <- function(streamlines, dims = NULL) {
  all_coords <- collect_streamline_coords(streamlines)

  if (is.null(all_coords) || nrow(all_coords) == 0) {
    return(FALSE)
  }

  min_coord <- min(all_coords, na.rm = TRUE)
  max_coord <- max(all_coords, na.rm = TRUE)

  if (min_coord < -10) {
    return(FALSE)
  }

  if (min_coord >= 0 && max_coord <= 300) {
    return(coords_fit_dims(max_coord, dims))
  }

  FALSE
}


#' Stack streamline xyz coordinates into a single matrix
#' @noRd
collect_streamline_coords <- function(streamlines) {
  do.call(
    rbind,
    lapply(streamlines, function(s) {
      if (is.matrix(s) && nrow(s) > 0) {
        s[, 1:3, drop = FALSE]
      } else {
        NULL
      }
    })
  )
}


#' Check whether the coordinate range is consistent with voxel dims
#' @noRd
coords_fit_dims <- function(max_coord, dims) {
  if (!is.null(dims) && max(dims) > 0) {
    return(max_coord <= max(dims) * 1.1)
  }
  TRUE
}


#' Snapshot every tract volume across every projection view
#'
#' @keywords internal
#' @noRd
#' @importFrom dplyr bind_rows left_join select
#' @importFrom furrr future_pmap furrr_options
#' @importFrom progressr progressor
snapshot_tract_views <- function(
  tract_volumes,
  tract_labels,
  slabs,
  dirs,
  skip_existing
) {
  snapshot_grid <- expand.grid(
    view_idx = seq_len(nrow(slabs)),
    label = tract_labels,
    stringsAsFactors = FALSE
  )

  p <- progressor(steps = nrow(snapshot_grid))

  manifest <- read_snapshot_manifest(dirs$snapshots)
  # One signature per tract-and-view, so adding a view redraws that view
  # rather than every image in the directory.
  signatures <- tract_snapshot_signatures(tract_volumes, slabs, snapshot_grid)

  written <- safe_future_pmap(
    list(
      view_type = slabs$type[snapshot_grid$view_idx],
      view_start = slabs$start[snapshot_grid$view_idx],
      view_end = slabs$end[snapshot_grid$view_idx],
      view_name = slabs$name[snapshot_grid$view_idx],
      label = snapshot_grid$label,
      signature = unname(signatures)
    ),
    function(view_type, view_start, view_end, view_name, label, signature) {
      tract_vol <- tract_volumes[[label]]
      hemi <- extract_hemi_from_view(view_type, view_name)

      outfile <- snapshot_partial_projection(
        vol = tract_vol,
        view = view_type,
        start = view_start,
        end = view_end,
        view_name = view_name,
        label = label,
        output_dir = dirs$snapshots,
        hemi = hemi,
        skip_existing = skip_existing,
        signature = signature,
        manifest = manifest
      )
      p()
      outfile
    },
    .options = furrr_options(
      packages = "ggseg.extra",
      globals = c("tract_volumes", "dirs", "skip_existing", "manifest", "p")
    )
  )
  stamp_cache_files(written)
  signatures
}


#' A signature per tract-and-view projection
#'
#' Keyed on the one tract's voxels and the one view's extent, so a rerun that
#' adds a view leaves every other signature unchanged and redraws only what
#' it asked for. The subcortical pipeline has had this since snapshots were
#' signed; the tract pipeline hashed its whole view set into the step
#' signature instead, and so redrew everything whenever the set changed.
#' @noRd
tract_snapshot_signatures <- function(tract_volumes, slabs, snapshot_grid) {
  voxels <- vapply(
    tract_volumes,
    function(v) rlang::hash(which(v > 0)),
    character(1)
  )

  signatures <- vapply(
    seq_len(nrow(snapshot_grid)),
    function(i) {
      view <- slabs[snapshot_grid$view_idx[i], ]
      snapshot_signature(
        voxels[[snapshot_grid$label[i]]],
        view$type,
        view$start,
        view$end,
        view$name
      )
    },
    character(1)
  )
  names(signatures) <- basename(projection_file(
    "",
    slabs$name[snapshot_grid$view_idx],
    sanitize_label(snapshot_grid$label)
  ))
  signatures
}


#' Snapshot cortex reference slices for anatomical context
#' @noRd
snapshot_cortex_views <- function(
  cortex_vol,
  cortex_slices,
  dirs,
  skip_existing
) {
  p2 <- progressor(steps = nrow(cortex_slices))

  manifest <- read_snapshot_manifest(dirs$snapshots)
  signatures <- cortex_slice_signatures(cortex_vol, cortex_slices)

  written <- safe_future_pmap(
    list(
      x = cortex_slices$x,
      y = cortex_slices$y,
      z = cortex_slices$z,
      start = cortex_slices$start,
      end = cortex_slices$end,
      slice_view = cortex_slices$view,
      view_name = cortex_slices$name,
      signature = unname(signatures)
    ),
    function(x, y, z, start, end, slice_view, view_name, signature) {
      hemi <- extract_hemi_from_view(slice_view, view_name)

      outfile <- snapshot_cortex_slice(
        vol = cortex_vol,
        x = x,
        y = y,
        z = z,
        start = start,
        end = end,
        slice_view = slice_view,
        view_name = view_name,
        hemi = hemi,
        output_dir = dirs$snapshots,
        skip_existing = skip_existing,
        signature = signature,
        manifest = manifest
      )
      p2()
      outfile
    },
    .options = furrr_options(
      packages = "ggseg.extra",
      globals = c("cortex_vol", "dirs", "skip_existing", "manifest", "p2")
    )
  )
  stamp_cache_files(written)
  signatures
}


#' A signature per cortex reference slice
#'
#' The slab and the share are in the key, which is what lets a projected
#' sagittal slice be reused at all: before this it was redrawn every run
#' because nothing recorded what it had been drawn from.
#' @noRd
cortex_slice_signatures <- function(cortex_vol, cortex_slices) {
  voxels <- rlang::hash(which(cortex_vol > 0))

  signatures <- vapply(
    seq_len(nrow(cortex_slices)),
    function(i) {
      slice <- cortex_slices[i, ]
      snapshot_signature(
        voxels,
        slice$view,
        slice$x,
        slice$y,
        slice$z,
        slice$start,
        slice$end,
        slice$name
      )
    },
    character(1)
  )
  # extract_hemi_from_view() answers for one view, so it is asked once per
  # slice rather than handed the column.
  labels <- vapply(
    seq_len(nrow(cortex_slices)),
    function(i) {
      sanitize_label(cortex_slice_label(
        extract_hemi_from_view(cortex_slices$view[i], cortex_slices$name[i])
      ))
    },
    character(1)
  )
  names(signatures) <- basename(projection_file(
    "",
    cortex_slices$name,
    labels
  ))
  signatures
}


#' Settle the tract coordinate space, by declaration or by inference
#'
#' `coords_are_voxels` is the caller's `coord_space` resolved to a flag;
#' `NULL` asks for the heuristic. Either way the space in force is reported
#' when verbose, because getting it wrong does not error -- it places the
#' tract in the wrong space and produces a plausible-looking atlas.
#' @noRd
resolve_tract_coord_space <- function(
  streamlines,
  verbose,
  coords_are_voxels = NULL
) {
  if (!is.null(coords_are_voxels)) {
    if (verbose) {
      space <- if (coords_are_voxels) "voxel" else "mm" # nolint: object_usage_linter
      cli::cli_alert_info("Coordinate space (as declared): {.val {space}}")
    }
    return(coords_are_voxels)
  }

  # Flatten: in-memory input is a list of matrices, one per tract.
  all_streamlines <- unlist(
    lapply(streamlines, function(x) if (is.matrix(x)) list(x) else x),
    recursive = FALSE
  )
  coords_are_voxels <- detect_coords_are_voxels(all_streamlines)
  if (verbose) {
    space <- if (coords_are_voxels) "voxel" else "mm" # nolint: object_usage_linter
    cli::cli_inform(c(
      "i" = "Auto-detected coordinate space: {.val {space}}",
      "i" = "Set {.arg coord_space} to declare it instead of relying on the \\
             heuristic."
    ))
  }
  coords_are_voxels
}
