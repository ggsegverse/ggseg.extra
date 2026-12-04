# MNI152 to MNI305 ----

#' Read a tkregister matrix from a register.dat file
#'
#' The format is fixed: subject, in-plane resolution, slice thickness,
#' intensity, a 4x4 matrix, then the registration kind. Only `tkregister`
#' matrices are accepted, because the frame the matrix applies to is what
#' makes it composable at all.
#' @noRd
read_tkregister_matrix <- function(path) {
  lines <- trimws(readLines(path, warn = FALSE))
  lines <- lines[nzchar(lines)]

  if (length(lines) < 9L || !identical(tolower(lines[9]), "tkregister")) {
    cli::cli_abort(c(
      "{.path {path}} is not a tkregister matrix.",
      "i" = "Expected a register.dat whose last line reads {.val tkregister}."
    ))
  }

  values <- scan(text = paste(lines[5:8], collapse = " "), quiet = TRUE)
  if (length(values) != 16L || anyNA(values)) {
    cli::cli_abort("{.path {path}} does not carry a readable 4x4 matrix.")
  }

  matrix(values, nrow = 4L, ncol = 4L, byrow = TRUE)
}


#' Worst distance a transform moves the corners of a grid's field of view
#'
#' Taken over the corners rather than from the translation, for the reason
#' [tkreg_mismatch()] gives: a residual rotation leaves the translation alone
#' while moving the edge of the brain by millimetres.
#' @noRd
corner_displacement_mm <- function(transform, grid) {
  corners <- as.matrix(expand.grid(
    c(0, grid$dim[1]),
    c(0, grid$dim[2]),
    c(0, grid$dim[3])
  ))
  world <- grid$vox2ras %*% rbind(t(corners), 1)
  moved <- transform %*% world
  max(sqrt(colSums((moved - world)[1:3, , drop = FALSE]^2)))
}


#' Is this transform a plausible MNI152-to-MNI305 map?
#'
#' MNI152 and MNI305 are both anatomical RAS spaces describing the same
#' population average, so a map between them is near-identity: a fraction of
#' a degree of rotation and a millimetre or two of shift. Anything else is a
#' composition error, and the two that matter are told apart:
#'
#' - the ROUNDED linear part must be the identity. A determinant check is not
#'   enough and would pass the error this guards against: composing the
#'   registration the wrong way round flips TWO axes, and a double reflection
#'   has a POSITIVE determinant. Measured, that wrong direction scores
#'   det = +0.996 while flipping y and z.
#' - the displacement must stay under [mni152_max_shift_mm()]. The wrong
#'   direction lands 312 mm out against 4 mm for the right one, so this is
#'   not a close call.
#' @noRd
is_plausible_mni305_map <- function(transform, grid) {
  identical(round(transform[1:3, 1:3]), diag(3)) &&
    corner_displacement_mm(transform, grid) <= mni152_max_shift_mm()
}


#' Transform taking a volume's world coordinates into MNI305
#'
#' `mni152.register.dat` is a tkregister matrix, so it maps between tkreg
#' frames rather than between scanner-RAS coordinates, and the frame it
#' targets is `fsaverage`'s. fsaverage is conformed with `c_ras = 0`, which
#' makes its tkreg frame identical to its world frame -- so composing the
#' source grid's scanner-to-tkreg map with the registration lands directly in
#' MNI305, with no fsaverage header needed.
#'
#' Which way round the registration composes is DETERMINED here rather than
#' assumed from tkregister convention: both directions are built and the one
#' that is a plausible MNI152-to-MNI305 map is taken. If both or neither
#' qualify the function aborts instead of guessing, because the failure it is
#' guarding against is a mirrored or grossly displaced atlas.
#' @param grid A voxel grid, as [read_volume_grid()] returns.
#' @param register_path Path to a tkregister register.dat.
#' @return A 4x4 world-to-world transform.
#' @noRd
world_to_mni305 <- function(grid, register_path = mni152_register_path()) {
  registration <- read_tkregister_matrix(register_path)
  to_tkreg <- scanner_to_tkreg(grid)

  candidates <- list(
    inverse = solve(registration) %*% to_tkreg,
    forward = registration %*% to_tkreg
  )
  plausible <- vapply(
    candidates,
    is_plausible_mni305_map,
    logical(1),
    grid = grid
  )

  if (sum(plausible) != 1L) {
    cli::cli_abort(c(
      "Cannot establish the registration's direction for this volume.",
      "x" = "{sum(plausible)} of the two compositions is a plausible
             MNI152-to-MNI305 map; exactly one must be.",
      "i" = "Displacements: {.val {round(vapply(candidates,
             corner_displacement_mm, numeric(1), grid = grid), 1)}} mm.",
      "i" = "Is the volume really on an MNI152 grid?
             {.code space = NULL} records the space as unknown instead."
    ))
  }

  candidates[[which(plausible)]]
}


#' Move a mesh's vertices into MNI305
#' @noRd
mesh_to_mni305 <- function(mesh, transform) {
  if (is.null(mesh) || is.null(transform)) {
    return(mesh)
  }
  moved <- cbind(as.matrix(mesh$vertices[, 1:3]), 1) %*% t(transform)
  mesh$vertices[, 1:3] <- data.frame(
    x = moved[, 1],
    y = moved[, 2],
    z = moved[, 3]
  )
  mesh
}


#' Move a matrix of coordinates into MNI305
#' @noRd
coords_to_mni305 <- function(coords, transform) {
  if (is.null(coords) || is.null(transform)) {
    return(coords)
  }
  moved <- cbind(as.matrix(coords[, 1:3]), 1) %*% t(transform)
  coords[, 1:3] <- moved[, 1:3]
  coords
}


#' Rotate direction vectors into MNI305
#'
#' A tangent is a direction, not a position, so only the linear part applies:
#' translating one would corrupt it. Lengths are restored afterwards because
#' the map carries a fraction of a per cent of scale, and `tract_color =
#' "orientation"` reads these as unit vectors.
#' @noRd
vectors_to_mni305 <- function(vectors, transform) {
  if (is.null(vectors) || is.null(transform)) {
    return(vectors)
  }
  lengths <- sqrt(rowSums(as.matrix(vectors[, 1:3])^2))
  rotated <- as.matrix(vectors[, 1:3]) %*% t(transform[1:3, 1:3])
  scale <- sqrt(rowSums(rotated^2))
  scale[scale == 0] <- 1
  vectors[, 1:3] <- rotated * (lengths / scale)
  vectors
}


#' Bring a tract atlas's centerlines into MNI305
#'
#' Applied at assembly rather than to the cached intermediates: the 2D views
#' are rasterised against the source volume, so the centerlines must still be
#' in that volume's space while the snapshots are drawn.
#' @noRd
centerlines_to_mni305 <- function(centerlines_df, transform) {
  if (is.null(transform)) {
    return(centerlines_df)
  }
  centerlines_df$points <- lapply(
    centerlines_df$points,
    coords_to_mni305,
    transform = transform
  )
  if (!is.null(centerlines_df$tangents)) {
    centerlines_df$tangents <- lapply(
      centerlines_df$tangents,
      vectors_to_mni305,
      transform = transform
    )
  }
  centerlines_df
}


#' The transform an atlas build needs, and the space it lands in
#'
#' `anatomical_space` is what the author declares about the INPUT volume.
#' `"mni152"` earns a conversion; `"mni305"` is already where everything is
#' being brought to, so it is recorded without touching the coordinates; and
#' `NULL` leaves the space unrecorded, which is what an atlas whose source
#' space nobody knows must say.
#' @return `list(transform = NULL | <4x4>, space = NULL | "mni305")`.
#' @noRd
resolve_anatomical_space <- function(anatomical_space, volume_file = NULL) {
  if (is.null(anatomical_space)) {
    return(list(transform = NULL, space = NULL))
  }
  anatomical_space <- rlang::arg_match0(
    anatomical_space,
    c("mni305", "mni152"),
    arg_nm = "anatomical_space"
  )
  if (identical(anatomical_space, "mni305")) {
    return(list(transform = NULL, space = "mni305"))
  }

  grid <- if (is.null(volume_file)) NULL else read_volume_grid(volume_file)
  if (is.null(grid)) {
    cli::cli_abort(c(
      "Cannot convert from {.val mni152} without a readable reference volume.",
      "i" = "The conversion is composed against the volume's own voxel grid.",
      "i" = "Pass {.code anatomical_space = NULL} to record the space as
             unknown instead."
    ))
  }

  list(transform = world_to_mni305(grid), space = "mni305")
}
