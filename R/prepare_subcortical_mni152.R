#' Lumped aseg subcortical structures a parcellation typically subdivides
#'
#' The FreeSurfer `aseg` ids for the bilateral subcortical structures that a
#' finer subcortical parcellation replaces: thalamus, caudate, putamen,
#' pallidum, hippocampus, amygdala and nucleus accumbens (left and right). Use
#' as (or extend) the `replace_idx` argument of
#' [prepare_subcortical_mni152()] — for example add `16L` (brain-stem) when a
#' parcel covers it.
#'
#' @return An integer vector of 14 `aseg` label ids.
#' @seealso [prepare_subcortical_mni152()]
#' @export
#' @examples
#' aseg_subcortical_idx()
#' c(aseg_subcortical_idx(), 16L) # add brain-stem
aseg_subcortical_idx <- function() {
  c(10L, 49L, 11L, 50L, 12L, 51L, 13L, 52L, 17L, 53L, 18L, 54L, 26L, 58L)
}

#' Lumped aseg subcortical structures a parcellation typically subdivides
#'
#' @description
#' `r lifecycle::badge("deprecated")`
#'
#' Renamed to [aseg_subcortical_idx()]: it returns integer `aseg` ids, and
#' `labels` means an atlas's region labels everywhere else.
#'
#' @return An integer vector of 14 `aseg` label ids.
#' @keywords internal
#' @examples
#' aseg_subcortical_idx()
#' @export
aseg_subcortical_labels <- function() {
  lifecycle::deprecate_warn(
    "1.9.9.9174",
    "aseg_subcortical_labels()",
    "aseg_subcortical_idx()"
  )
  aseg_subcortical_idx()
}

#' Embed MNI152 subcortical parcels in a FreeSurfer aseg for grey-brain context
#'
#' @description
#' Registers a subcortical parcellation supplied in fixed FSL-MNI152 space into
#' a FreeSurfer subject's `aseg`, replacing the lumped aseg structures the
#' parcels subdivide, so [create_subcortical_from_volume()] can render the
#' parcels as coloured structures inside a grey brain silhouette (cortex, white
#' matter, cerebellum and brain-stem context).
#'
#' This is the *fixed-registration* counterpart to
#' [prepare_subcortical_anatomical()]. Use this when the atlas already lives in
#' a standard MNI152 template: the registration is the known
#' `mni152.register.dat` transform (no `mri_coreg` search needed) and the
#' context is taken from `fsaverage5`, matching the rest of the ecosystem. Use
#' [prepare_subcortical_anatomical()] instead when the registration must be
#' computed from an arbitrary volume (it targets `cvs_avg35_inMNI152` via
#' `mri_coreg`).
#'
#' @param input_volume Path or `RNifti` image of the parcellation in FSL-MNI152
#'   space. Only voxels whose value is in `idx` are embedded.
#' @param idx Integer ids of the parcels to embed. Defaults to every non-zero
#'   id in `input_volume`. Ids must not collide with the surviving `aseg`
#'   context ids; remap them upstream (e.g. add a fixed offset) if they do.
#'   A collision is an error.
#' @param lut Optional colour table (`data.frame` with `idx, label, R, G, B, A`)
#'   naming the parcels. When `NULL`, generic `region_XXXX` names and an HCL
#'   palette are generated.
#' @param replace_idx Integer `aseg` ids the parcels subdivide, blanked
#'   before the parcels are stamped in. Defaults to [aseg_subcortical_idx()].
#' @template deprecated_labels_idx
#' @param replace_labels `r lifecycle::badge("deprecated")` Renamed to
#'   `replace_idx`.
#' @param target_subject FreeSurfer subject whose `aseg` supplies the grey-brain
#'   context. Defaults to `"fsaverage5"`.
#' @param registration How the parcels reach the target's grid: `"mni152"`
#'   (the default) applies FreeSurfer's `mni152.register.dat`, `"header"`
#'   trusts the volume's own xform, or give a path to a register.dat or LTA
#'   file. The same vocabulary as [create_wholebrain_from_volume()] and
#'   [project_volume_anatomical()]. `NULL` is not accepted; name the
#'   spelling you want.
#' @param output_file Optional path for the merged volume; defaults to a
#'   tempfile.
#' @param subjects_dir FreeSurfer subjects directory.
#' @param verbose Verbosity, passed to the FreeSurfer command runner.
#'
#' @return Invisibly, `list(volume, lut)`: the merged volume path and a matching
#'   colour table, ready to pass straight to [create_subcortical_from_volume()].
#'   The table's `context` column marks the `aseg` anatomy as context and the
#'   stamped labels as regions.
#'
#' @section Everything the `aseg` segments is declared:
#' The table declares all of it -- ventricles, CSF, choroid plexus, vessels
#' and the cerebral white matter -- because the table is what decides what is
#' drawn, and deciding for you which anatomy is worth drawing is an authoring
#' judgement, not the pipeline's.
#'
#' So they are drawn, as grey backdrop. The white matter is the one that
#' changes how a slice reads: it fills the inside of the cortical ribbon, and
#' a filled ribbon is a blob rather than cortex. Punch it through after
#' building, with the silhouette as the shape and the white matter as the
#' hole:
#'
#' ```r
#' atlas <- atlas |>
#'   ggseg.formats::atlas_region_op(
#'     x = "Cerebral-Cortex$",
#'     y = "Cerebral-White-Matter$",
#'     action = "difference",
#'     into = "cortex"
#'   ) |>
#'   ggseg.formats::atlas_region_remove(
#'     paste(
#'       "Cerebral-Cortex$", "Cerebral-White-Matter", "WM-hypointensities",
#'       "-Ventricle", "-Vent$", "CSF", "choroid-plexus", "vessel", "CC_",
#'       sep = "|"
#'     ),
#'     match_on = "label"
#'   )
#' ```
#'
#' Both operands are `aseg` labels, so they are spelled out rather than
#' guessed at. The punch has to come first: removing the white matter before
#' subtracting it leaves nothing to subtract, and the ribbon stays solid.
#' `Cerebral-Cortex` itself goes with the second step, since the hollowed
#' `cortex` replaces it; drop that step entirely to keep the ventricles and
#' the rest as backdrop -- some atlases read better with them. Only the
#' *cerebral* white matter is punched and dropped: take the cerebellar white
#' matter with it and the cerebellum thins to a sliver in axial slabs,
#' because its ribbon alone is most of what a slab through it catches.
#' @seealso [atlas_region_op()] for the punch;
#'   [prepare_subcortical_anatomical()] for the computed-registration
#'   (`cvs_avg35_inMNI152`, `mri_coreg`) counterpart;
#'   [create_subcortical_from_volume()] which consumes the result.
#' @export
#' @examples
#' \dontrun{
#' merged <- prepare_subcortical_mni152(
#'   input_volume = "BN_Atlas_subcortical_1mm.nii.gz",
#'   idx = 211:246
#' )
#' # The parcels are the atlas's regions; the aseg around them is context
#' atlas <- create_subcortical_from_volume(input_volume = merged)
#' }
prepare_subcortical_mni152 <- function(
  input_volume,
  replace_idx = aseg_subcortical_idx(),
  target_subject = "fsaverage5",
  registration = "mni152",
  subjects_dir = freesurfer::fs_subj_dir(),
  verbose = get_verbose(), # nolint: object_usage_linter.
  idx = NULL,
  lut = NULL,
  output_file = NULL,
  labels = lifecycle::deprecated(),
  replace_labels = lifecycle::deprecated()
) {
  idx <- resolve_renamed_arg(
    idx,
    labels,
    "prepare_subcortical_mni152",
    "labels",
    "idx",
    "1.9.9.9174"
  )
  if (lifecycle::is_present(replace_labels)) {
    lifecycle::deprecate_warn(
      "1.9.9.9174",
      "prepare_subcortical_mni152(replace_labels)",
      "prepare_subcortical_mni152(replace_idx)"
    )
    replace_idx <- replace_labels
  }
  check_fs(abort = TRUE)
  rlang::check_installed("RNifti", reason = "to read NIfTI volumes")

  in_path <- resolve_volume_path(input_volume)
  if (identical(registration, "mni152")) {
    in_path <- check_mni152_grid(in_path)
  }
  resolve_registration(registration)
  aseg_mgz <- as.character(
    fs::path(subjects_dir, target_subject, "mri", "aseg.mgz")
  )
  if (!file.exists(aseg_mgz)) {
    cli::cli_abort(c(
      "aseg not found: {.path {aseg_mgz}}",
      "i" = "Provide a {.arg target_subject} with an {.file aseg.mgz}."
    ))
  }

  vol <- RNifti::readNifti(in_path)
  arr <- as.array(vol)
  if (is.null(idx)) {
    idx <- setdiff(unique(as.integer(arr)), 0L)
  }
  idx <- sort(as.integer(idx))

  fs_verbose <- isTRUE(verbose) || (is.numeric(verbose) && verbose >= 2L)

  aseg_nii <- tempfile(fileext = ".nii.gz")
  on.exit(unlink(aseg_nii), add = TRUE)
  freesurfer::mri_convert(file = aseg_mgz, outfile = aseg_nii)
  check_fs_output(aseg_nii, "mri_convert", aseg_mgz)
  aseg_img <- RNifti::readNifti(aseg_nii)
  aseg <- as.array(aseg_img)
  validate_labels_clear_of_aseg(idx, aseg, replace_idx)

  parcels_mni <- tempfile(fileext = ".nii.gz")
  on.exit(unlink(parcels_mni), add = TRUE)
  keep <- array(0L, dim = dim(arr))
  sel <- arr %in% idx
  keep[sel] <- as.integer(arr[sel])
  RNifti::writeNifti(RNifti::asNifti(keep, reference = vol), parcels_mni)

  registered <- tempfile(fileext = ".nii.gz")
  on.exit(unlink(registered), add = TRUE)
  # A tkregister matrix becomes an LTA against these two volumes.
  reg <- vol2vol_registration(
    registration,
    mov = parcels_mni,
    targ = aseg_mgz
  )
  freesurfer::mri_vol2vol(
    mov = parcels_mni,
    targ = aseg_mgz,
    reg = reg,
    interp = "nearest",
    outfile = registered,
    verbose = fs_verbose
  )
  check_fs_output(registered, "mri_vol2vol", parcels_mni)

  merged <- embed_labels_in_aseg(
    aseg,
    as.array(RNifti::readNifti(registered)),
    replace_idx
  )

  if (is.null(output_file)) {
    output_file <- tempfile(fileext = ".nii.gz")
  }
  RNifti::writeNifti(
    RNifti::asNifti(
      array(merged, dim = dim(aseg_img)),
      reference = aseg_img
    ),
    output_file,
    datatype = "int32"
  )

  combined <- build_anatomical_lut(merged, idx, id_offset = 0L, lut = lut)

  if (isTRUE(verbose) || (is.numeric(verbose) && verbose > 0)) {
    cli::cli_alert_success(
      "Embedded {length(idx)} parcel{?s} in {.val {target_subject}} aseg."
    )
  }
  invisible(list(volume = output_file, lut = combined))
}

#' Zero the replaced aseg structures and stamp non-zero parcels on top
#'
#' Pure array step of [prepare_subcortical_mni152()]: blanks the lumped aseg
#' structures the parcels subdivide, then writes the parcels wherever they are
#' non-zero, leaving the remaining aseg (cortex, white matter, cerebellum,
#' brain-stem, ventricles) as grey context.
#'
#' @param aseg Integer array of aseg labels.
#' @param parcels Integer array of parcel labels on the same grid.
#' @param replace_idx Integer aseg ids to blank before stamping.
#' @return An integer array of the merged volume.
#' @noRd
embed_labels_in_aseg <- function(aseg, parcels, replace_idx) {
  out <- as.integer(round(aseg))
  dim(out) <- dim(aseg)
  out[out %in% as.integer(replace_idx)] <- 0L
  p <- as.integer(round(parcels))
  hit <- p > 0L
  out[hit] <- p[hit]
  out
}

#' Abort when parcel ids reuse aseg ids that stay as context
#'
#' The parcels are stamped into the aseg unshifted, so a parcel id is already
#' the id it will carry in the merged volume.
#'
#' @param idx Integer parcel ids to embed.
#' @param aseg Integer array of aseg labels.
#' @param replace_idx Integer aseg ids blanked before stamping.
#' @noRd
validate_labels_clear_of_aseg <- function(idx, aseg, replace_idx) {
  validate_ids_clear_of_context(
    parcel_ids = idx,
    shifted_ids = idx,
    context_array = aseg,
    blanked_ids = replace_idx,
    remedy = "Shift the parcel ids (in the volume and {.arg lut}) clear of \\
              the aseg ids, or add them to {.arg replace_idx}."
  )
}


#' Abort when a FreeSurfer command left no output behind
#'
#' The wrappers used here raise only when the command both exits non-zero and
#' wrote nothing. A command that exits zero without writing merely warns, and
#' one that writes an empty file is not reported at all -- which is why this
#' tests the output's size rather than its existence.
#' @noRd
check_fs_output <- function(output, command, input) {
  if (file.exists(output) && file.size(output) > 0) {
    return(invisible(output))
  }
  cli::cli_abort(c(
    "FreeSurfer's {.code {command}} produced no output.",
    "x" = "Input: {.path {input}}",
    "i" = "Rerun with {.code verbose = 2} to see FreeSurfer's own messages."
  ))
}
