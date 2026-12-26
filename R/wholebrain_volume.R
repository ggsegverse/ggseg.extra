#' Put the cerebellar volume in the space its flatmap is drawn in
#'
#' Step 5 samples onto the bundled SUIT surfaces, so a volume in any other
#' space renders onto a flatmap it does not correspond to -- a picture that
#' looks like an atlas and is not one. Nothing in a NIfTI header says which
#' space it is, and the two MNI templates need different deformation fields,
#' so `cerebellar_space` is the only thing that knows.
#'
#' Nearest-neighbour is not a quality choice here: this is a label volume, and
#' interpolating between two label ids gives an id that means nothing.
#' @noRd
wholebrain_cerebellar_to_suit <- function(filtered_vol, config, dirs) {
  if (identical(config$cerebellar_space %||% "suit", "suit")) {
    if (config$verbose) {
      cli::cli_alert_info(
        "Treating the cerebellar volume as already in SUIT space
        ({.code cerebellar_space = \"suit\"}).",
        wrap = TRUE
      )
    }
    return(filtered_vol)
  }

  if (config$verbose) {
    cli::cli_alert_info(
      "Transforming the cerebellar volume from
      {.val {config$cerebellar_space}} into SUIT space."
    )
  }

  suit_vol <- as.character(
    fs::path(dirs$base, "cerebellar_volume_suit.nii.gz")
  )
  transform_mni_to_suit(
    input_volume = filtered_vol,
    deformation_field = suit_deformation_field(
      template = config$cerebellar_space
    ),
    output_file = suit_vol,
    interpolation = "nearest"
  )
  suit_vol
}

#' Does a colour table carry no colour at all?
#'
#' True when every row is black, whether written as zeros or left `NA`. A
#' table like that says nothing about how its structures should be told
#' apart, so it is treated as unpainted and given a generated palette rather
#' than shipping one colour for everything.
#'
#' Only an entirely black table counts. One black row among coloured ones is
#' a choice, and the `aseg`'s own `Unknown` is exactly that.
#' @param ct A colour table with `R`, `G` and `B` columns.
#' @noRd
colortable_is_unpainted <- function(ct) {
  if (is.null(ct) || nrow(ct) == 0L) {
    return(FALSE)
  }
  if (!all(c("R", "G", "B") %in% names(ct))) {
    return(FALSE)
  }
  zero_or_na <- function(x) is.na(x) | x == 0L
  all(zero_or_na(ct$R) & zero_or_na(ct$G) & zero_or_na(ct$B))
}

#' Fill NA or missing R/G/B/A columns with an auto-generated palette
#'
#' Keeps any real colours already present. Only rows where R, G, and B are
#' all NA (or entirely missing) are replaced with values from an evenly
#' spaced HCL palette so generic LUTs render as something other than black.
#' @noRd
fill_missing_rgb <- function(ct, label = "structures") {
  for (col in c("R", "G", "B", "A")) {
    if (!col %in% names(ct)) ct[[col]] <- NA_integer_
  }
  # Colours are never invented: no palette means plotting generates one.
  if (colortable_is_unpainted(ct)) {
    ct$A[is.na(ct$A)] <- 0L
    return(ct)
  }
  missing_rows <- is.na(ct$R) & is.na(ct$G) & is.na(ct$B)
  n_missing <- sum(missing_rows)
  if (n_missing > 0L) {
    cli::cli_alert_info(c(
      "Auto-generating colours for {n_missing} {label} ",
      "{cli::qty(n_missing)}region{?s}"
    ))
    hex <- generate_region_palette(n_missing)
    rgb_mat <- grDevices::col2rgb(hex)
    ct$R[missing_rows] <- as.integer(rgb_mat["red", ])
    ct$G[missing_rows] <- as.integer(rgb_mat["green", ])
    ct$B[missing_rows] <- as.integer(rgb_mat["blue", ])
  }
  ct$A[is.na(ct$A)] <- 0L
  ct
}

#' The source volume's own affine, or an abort saying what it costs
#'
#' Every use of this is a placement: without the source's affine a structure
#' is placed by a default one, which plots as a mirrored or displaced atlas.
#' @noRd
source_vox2ras <- function(input_volume, call = rlang::caller_env()) {
  vox2ras <- volume_vox2ras(input_volume)
  if (is.null(vox2ras)) {
    cli::cli_abort(
      c(
        "Could not read a voxel-to-world affine from {.path {input_volume}}.",
        "x" = "Placing structures by a default affine rather than the
               source's plots as a mirrored or displaced atlas.",
        "i" = "Convert the volume with {.code mri_convert}, or pass one whose
               header carries a valid affine."
      ),
      call = call
    )
  }
  vox2ras
}

#' Build a derived volume that carries the source's geometry
#'
#' `read_volume()` returns a `niftiImage` for NIfTI input, which carries the
#' affine, but a bare array for MGZ -- `freesurferformats` hands back the data
#' and the affine separately, and only the data survives. Passing that array
#' to `RNifti::asNifti()` as `reference` left the derived volume on a default
#' affine, so every structure sat in the wrong place in world space and the
#' meshes tessellated from it followed. That is how whole-brain atlases built
#' from an MGZ came out mirrored.
#'
#' A reference that already carries geometry is used as-is, so a NIfTI source
#' keeps its own orientation, xform codes and voxel sizes exactly as before.
#'
#' @param result Array to wrap.
#' @param input_volume Path to the volume `result` was derived from.
#' @param reference What `read_volume()` returned for that volume.
#' @return A `niftiImage` on the source's grid.
#' @noRd
nifti_with_source_geometry <- function(
  result,
  input_volume,
  reference,
  call = rlang::caller_env()
) {
  if (inherits(reference, "niftiImage")) {
    return(RNifti::asNifti(result, reference = reference))
  }

  out <- RNifti::asNifti(result)
  vox2ras <- source_vox2ras(input_volume, call)

  # `pixdim<-` rescales the xforms already set, so sizes go on first.
  RNifti::pixdim(out) <- sqrt(colSums(vox2ras[1:3, 1:3]^2))
  # An affine without an xform code is read as unknown; RNifti keeps the
  # identity silently.
  RNifti::qform(out) <- structure(vox2ras, code = 1L)
  RNifti::sform(out) <- structure(vox2ras, code = 1L)
  out
}

#' Prepare volume for cerebellar pipeline
#'
#' Keeps only cerebellar labels in the volume and zeros everything else.
#' @noRd
# nolint next: object_length_linter.
wholebrain_filter_volume <- function(
  input_volume,
  keep_idx,
  output_file
) {
  vol <- read_volume(input_volume, reorient = FALSE)
  arr <- as.array(vol)
  result <- array(0L, dim = dim(arr))
  keep <- arr %in% keep_idx
  result[keep] <- arr[keep]
  out <- nifti_with_source_geometry(result, input_volume, vol)
  if (RNifti::orientation(out) != "RAS") {
    RNifti::orientation(out) <- "RAS"
  }
  RNifti::writeNifti(out, output_file)
  invisible(output_file)
}

#' Move subcortical indices off the values reserved for the brain outline
#'
#' The subcortical volume carries the cortical hemispheres alongside the
#' subcortical structures, under the indices in `SUBCORT_RESERVED_IDX`. An
#' atlas LUT that uses one of those values for a real structure would have
#' that structure fused with a whole hemisphere of cortex, so the silhouette
#' ends up as a legended `core` region instead of grey context. Reindexing is
#' invisible in the finished atlas: regions are identified by label, and the
#' LUT written for the pipeline carries the new indices.
#'
#' @param ct Colortable with `idx` and `label` columns
#' @param verbose Report the reindexed labels
#' @param what The noun for the reindexed labels in that report; the
#'   subcortical and white matter steps both reindex against the same
#'   reserved values
#'
#' @return `ct` with a `source_idx` column holding the original indices and
#'   `idx` moved off the reserved values
#' @noRd
reindex_reserved_subcort_idx <- function(
  ct,
  verbose = TRUE,
  what = "subcortical"
) {
  ct$source_idx <- ct$idx
  clashing <- ct$idx %in% SUBCORT_RESERVED_IDX
  if (!any(clashing)) {
    return(ct)
  }

  taken <- union(ct$idx, SUBCORT_RESERVED_IDX)
  available <- setdiff(seq_len(max(taken) + sum(clashing)), taken)
  ct$idx[clashing] <- available[seq_len(sum(clashing))]

  if (verbose) {
    # nolint next: object_usage_linter.
    moved <- paste0(
      ct$label[clashing],
      " (",
      ct$source_idx[clashing],
      " -> ",
      ct$idx[clashing],
      ")"
    )
    cli::cli_alert_info(
      "Reindexed {sum(clashing)} {what} {cli::qty(sum(clashing))}label{?s}
      clashing with the
      brain outline: {moved}",
      wrap = TRUE
    )
  }

  ct
}

#' Prepare volume for subcortical pipeline with cortex reference
#'
#' Keeps subcortical labels (optionally reindexed through `target_idx`) and
#' adds the FreeSurfer cortex indices 3 (left) and 42 (right) as context, so
#' the subcortical pipeline can generate brain outline geometry via
#' `detect_cortex_labels()`. All other labels are zeroed.
#'
#' Which voxels become context decides whether that outline reads as a brain
#' or as a potato. `silhouette = "atlas"`, the default, draws the union of
#' this parcellation's own cortical labels, split at the midline, which on a
#' parcellation covering both banks of every sulcus is a solid mantle.
#' `silhouette = "aseg"` substitutes FreeSurfer's cortical ribbon, where
#' sulcal CSF is unlabelled: it is resampled onto this volume's own grid and
#' written wherever no structure claims the voxel, along with the posterior
#' fossa. That is another subject's anatomy, so it is asked for rather than
#' inferred; without a usable `aseg`, or on a grid too coarse to carry a
#' ribbon, it falls back to the atlas's own mask.
#' @noRd
# nolint next: object_length_linter.
wholebrain_prepare_subcortical_volume <- function(
  input_volume,
  subcortical_idx,
  cortical_idx,
  output_file,
  target_idx = subcortical_idx,
  silhouette = "atlas",
  cortex_subject = "fsaverage5",
  verbose = get_verbose()
) {
  vol <- read_volume(input_volume, reorient = FALSE)
  arr <- as.array(vol)
  wants_aseg <- identical(silhouette, "aseg")
  coarse <- wants_aseg && grid_too_coarse_for_ribbon(input_volume, verbose)
  carries <- !wants_aseg ||
    (!coarse &&
      grid_carries_a_ribbon(
        input_volume,
        arr,
        cortical_idx,
        cortex_subject,
        verbose = verbose
      ))
  if (!carries) {
    regridded <- regrid_onto_aseg(input_volume, cortex_subject, verbose)
    if (!is.null(regridded)) {
      on.exit(unlink(regridded), add = TRUE)
      input_volume <- regridded
      vol <- read_volume(regridded, reorient = FALSE)
      arr <- as.array(vol)
    }
  }
  result <- array(0L, dim = dim(arr))
  # match() first-hit, not a per-label scan: a later duplicate used to win.
  last <- !duplicated(subcortical_idx, fromLast = TRUE)
  hit <- match(arr, subcortical_idx[last])
  found <- !is.na(hit)
  result[found] <- target_idx[last][hit[found]]
  result <- wholebrain_write_cortex_context(
    result = result,
    arr = arr,
    vol = vol,
    cortical_idx = cortical_idx,
    input_volume = input_volume,
    silhouette = silhouette,
    cortex_subject = cortex_subject,
    force_ribbon = coarse,
    verbose = verbose
  )
  out <- nifti_with_source_geometry(result, input_volume, vol)
  if (RNifti::orientation(out) != "RAS") {
    RNifti::orientation(out) <- "RAS"
  }
  RNifti::writeNifti(out, output_file)
  invisible(list(
    file = output_file,
    context_idx = written_context_idx(result)
  ))
}

#' Write the cortex context indices into the volume
#'
#' The atlas's own cortical mask, split at the midline, unless the caller
#' asked for the `aseg` silhouette. Having asked, only a solid mantle is
#' replaced, with the resampled `aseg` ribbon written into voxels no
#' structure claims, and only where the grid is fine enough to carry a
#' ribbon; the same midline split is the fallback when no ribbon can be had.
#' An atlas with no cortical labels at all gets no context either way: the
#' whole-brain split decided this parcellation has no cortex to draw.
#' @noRd
# nolint next: object_length_linter.
wholebrain_write_cortex_context <- function(
  result,
  arr,
  vol,
  cortical_idx,
  input_volume,
  silhouette,
  cortex_subject,
  verbose,
  force_ribbon = FALSE
) {
  cortical_mask <- arr %in% cortical_idx
  if (!any(cortical_mask)) {
    return(result)
  }
  if (!identical(silhouette, "aseg")) {
    return(
      wholebrain_cortex_by_midline(result, cortical_mask, vol, input_volume)
    )
  }

  aseg <- aseg_context_volume(
    input_volume = input_volume,
    subject = cortex_subject,
    dims = dim(arr),
    brain_mask = arr != 0,
    verbose = verbose
  )
  if (is.null(aseg)) {
    return(
      wholebrain_cortex_by_midline(result, cortical_mask, vol, input_volume)
    )
  }

  result <- wholebrain_write_cerebrum(
    result,
    cortical_mask,
    vol,
    aseg,
    input_volume,
    verbose,
    force_ribbon = force_ribbon
  )
  write_aseg_context(result, aseg, aseg_fossa_idx())
}

#' Cerebral cortex context: the `aseg` ribbon, or the atlas's own mask
#'
#' Two things have to hold before the ribbon is worth substituting: the
#' atlas's own mask has to be a solid mantle, and the grid has to be fine
#' enough to carry a ribbon at all.
#' @noRd
wholebrain_write_cerebrum <- function(
  result,
  cortical_mask,
  vol,
  aseg,
  input_volume,
  verbose,
  force_ribbon = FALSE
) {
  solid <- force_ribbon || cortex_mask_is_solid(cortical_mask, aseg, verbose)
  if (!solid || !ribbon_is_resolved(aseg, verbose)) {
    return(
      wholebrain_cortex_by_midline(result, cortical_mask, vol, input_volume)
    )
  }
  write_aseg_context(result, aseg, aseg_cortex_idx())
}

#' Copy `aseg` labels into the voxels no structure claims
#' @noRd
write_aseg_context <- function(result, aseg, idx) {
  free <- result == 0L
  written <- integer(0)
  for (i in idx) {
    hit <- free & aseg == i
    if (!any(hit)) {
      next
    }
    result[hit] <- i
    written <- c(written, i)
  }
  record_context_idx(result, written)
}

#' Split a cortical mask into hemispheres at the volume midline
#'
#' The fallback when no `aseg` ribbon is available. Left-hemisphere voxels
#' map to label 3 (FS left cortex), right-hemisphere to label 42.
#'
#' `read_volume()` hands back a bare array for an MGZ, and `RNifti::xform()`
#' of one -- or of an image whose header declares no affine -- is the
#' identity: the midline would land at voxel 1 and all but the first column
#' would come out right cortex. The source's own affine is read from the file
#' in that case.
#' @noRd
wholebrain_cortex_by_midline <- function(
  result,
  cortical_mask,
  vol,
  input_volume
) {
  carries_affine <- inherits(vol, "niftiImage") &&
    nifti_affine_is_set(RNifti::xform(vol))
  xform <- if (carries_affine) {
    RNifti::xform(vol)
  } else {
    source_vox2ras(input_volume)
  }
  # xform is 0-based, slice.index() is 1-based.
  x0_voxel <- round(solve(xform, c(0, 0, 0, 1))[1]) + 1L
  x_idx <- slice.index(result, 1)
  left_is_high <- xform[1, 1] < 0
  cortex <- aseg_cortex_idx()
  low <- if (left_is_high) cortex[["right"]] else cortex[["left"]]
  high <- if (left_is_high) cortex[["left"]] else cortex[["right"]]
  in_low <- cortical_mask & x_idx <= x0_voxel
  in_high <- cortical_mask & x_idx > x0_voxel
  result[in_low] <- low
  result[in_high] <- high
  record_context_idx(
    result,
    c(if (any(in_low)) low, if (any(in_high)) high)
  )
}
