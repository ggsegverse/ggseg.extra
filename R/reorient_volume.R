#' Reorder a volume's voxel axes to a named orientation
#'
#' `mni152.register.dat` is exact only for a left-handed (LAS) voxel order,
#' so [prepare_subcortical_mni152()] refuses a right-handed volume rather
#' than mirror it. Several published MNI152 atlases are right-handed (RAS).
#' This reorders their voxels with FreeSurfer's `mri_convert` so the grid is
#' LAS while every voxel keeps its world position and label, which is what
#' the registration needs and what a build script otherwise hand-rolls.
#'
#' @param input_volume Path to a NIfTI or MGZ volume.
#' @param output_file Path to write the reoriented volume to.
#' @param orientation Three-letter voxel order to produce, as `mri_convert`
#'   spells it. Default `"LAS"`, the order `mni152.register.dat` assumes.
#' @return `output_file`, invisibly.
#' @family FreeSurfer helpers
#' @export
#' @examples
#' \dontrun{
#' las <- reorient_volume("atlas_ras.nii.gz", "atlas_las.nii.gz")
#' prepare_subcortical_mni152(las, ...)
#' }
reorient_volume <- function(input_volume, output_file, orientation = "LAS") {
  check_fs(abort = TRUE)
  if (!is.character(orientation) || !grepl("^[LRAPSI]{3}$", orientation)) {
    cli::cli_abort(c(
      "{.arg orientation} must be three axis letters such as {.val LAS}.",
      "x" = "Got {.val {orientation}}."
    ))
  }
  in_path <- resolve_volume_path(input_volume)
  mkdir(dirname(output_file))
  freesurfer::mri_convert(
    file = in_path,
    outfile = output_file,
    opts = paste("--out_orientation", orientation)
  )
  check_fs_output(output_file, "mri_convert", in_path)
  invisible(output_file)
}
