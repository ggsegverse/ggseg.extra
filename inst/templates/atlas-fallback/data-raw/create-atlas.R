# Create the ATLASNAME atlas for the ggsegverse
#
# This script scaffolds the atlas creation pipeline.
# Uncomment the section matching your atlas type and follow the steps.

library(ggseg.extra)
library(dplyr)

progressr::handlers("cli")
progressr::handlers(global = TRUE)

# =============================================================================
# CORTICAL ATLAS (from FreeSurfer annotation files)
# =============================================================================
# Uncomment this section for cortical surface parcellations.

# annot_files <- c(
#   file.path(
#     freesurfer::fs_subj_dir(), "fsaverage5", "label",
#     "lh.ATLASNAME.annot"
#   ),
#   file.path(
#     freesurfer::fs_subj_dir(), "fsaverage5", "label",
#     "rh.ATLASNAME.annot"
#   )
# )
#
# ATLASNAME <- create_cortical_from_annotation(
#   input_annot = annot_files,
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   verbose = TRUE
# )

# =============================================================================
# CORTICAL ATLAS (from label files)
# =============================================================================
# Uncomment this section if you have individual .label files.

# label_files <- list.files(
#   here::here("data-raw"), pattern = "\\.label$", full.names = TRUE
# )
#
# ATLASNAME <- create_cortical_from_labels(
#   label_files = label_files,
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   verbose = TRUE
# )

# =============================================================================
# CORTICAL ATLAS (from GIFTI surfaces)
# =============================================================================
# Uncomment this section for GIFTI-format parcellations (.gii / .func.gii).

# ATLASNAME <- create_cortical_from_gifti(
#   gifti_files = c(
#     here::here("data-raw", "lh.ATLASNAME.gii"),
#     here::here("data-raw", "rh.ATLASNAME.gii")
#   ),
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   verbose = TRUE
# )

# =============================================================================
# CORTICAL ATLAS (from CIFTI)
# =============================================================================
# Uncomment this section for CIFTI-format parcellations (.dlabel.nii).

# ATLASNAME <- create_cortical_from_cifti(
#   cifti_file = here::here("data-raw", "ATLASNAME.dlabel.nii"),
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   verbose = TRUE
# )

# =============================================================================
# CORTICAL ATLAS (from neuromaps)
# =============================================================================
# Uncomment this section for parcellations available via neuromaps.
# `source` and `desc` identify the annotation; see the neuromapr package for
# the available combinations. Continuous brain maps are discretised into
# quantile bins, each becoming a plottable region; `breaks` takes a bin
# count, the bin edges, or a function returning them.

# ATLASNAME <- create_cortical_from_neuromaps(
#   source = "ATLASNAME",
#   desc = "TODO-descriptor",
#   space = "fsaverage",
#   density = "10k",
#   breaks = 10,
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   verbose = TRUE
# )

# =============================================================================
# SUBCORTICAL ATLAS (from NIfTI volume + lookup table)
# =============================================================================
# Uncomment this section for subcortical parcellations.
# `input_lut` takes a FreeSurfer-style colour lookup table path, or a
# data.frame with columns `idx`, `label`, `R`, `G`, `B` and `A`. Use
# `read_lut()` if you want to inspect or edit the table before passing it in.

# ATLASNAME <- create_subcortical_from_volume(
#   input_volume = here::here("data-raw", "ATLASNAME.nii.gz"),
#   input_lut = here::here("data-raw", "ATLASNAME_LUT.txt"),
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   decimate = 0.5,
#   verbose = TRUE
# )

# =============================================================================
# CEREBELLAR ATLAS (from NIfTI volume in SUIT space)
# =============================================================================
# Uncomment this section for cerebellar parcellations.
# The volume must be in SUIT template space. Use transform_mni_to_suit() first
# if yours is in MNI space.

# ATLASNAME <- create_cerebellar_from_volume(
#   input_volume = here::here("data-raw", "ATLASNAME.nii.gz"),
#   input_lut = here::here("data-raw", "ATLASNAME_LUT.txt"),
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   verbose = TRUE
# )

# =============================================================================
# TRACT ATLAS (from tractography files)
# =============================================================================
# Uncomment this section for white-matter tract parcellations.
# `input_tracts` takes .trk/.tck paths (or a named list of Nx3 coordinate
# matrices). `input_aseg` supplies the cortex outline for the 2D views.

# ATLASNAME <- create_tract_from_tractography(
#   input_tracts = list.files(
#     here::here("data-raw", "tracts"),
#     pattern = "\\.(trk|tck)$", full.names = TRUE
#   ),
#   input_aseg = here::here("data-raw", "aseg.mgz"),
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   tube_opts = list(tube_radius = 5),
#   verbose = TRUE
# )

# =============================================================================
# TRACT ATLAS (from a label volume)
# =============================================================================
# Uncomment this section when the tracts come as a labelled NIfTI volume
# rather than streamlines. Each label is reduced to a centerline.

# ATLASNAME <- create_tract_from_volume(
#   input_volume = here::here("data-raw", "ATLASNAME.nii.gz"),
#   input_lut = here::here("data-raw", "ATLASNAME_LUT.txt"),
#   input_aseg = here::here("data-raw", "aseg.mgz"),
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   verbose = TRUE
# )

# =============================================================================
# WHOLEBRAIN ATLAS (cortical + subcortical from a single volume)
# =============================================================================
# Uncomment this section for whole-brain volumetric parcellations that
# contain both cortical and subcortical regions.
#
# The lookup table needs a `type` column saying which labels are cortical,
# subcortical and cerebellar; without one the pipeline guesses from how much
# surface each label covers, and warns that it did. `lut_classify_anatomy()`
# works the column out from FreeSurfer's `aparc+aseg`. Run it once and commit
# the table it returns.

# lut <- lut_classify_anatomy(
#   here::here("data-raw", "ATLASNAME.nii.gz"),
#   here::here("data-raw", "ATLASNAME_LUT.txt")
# )
# write_lut(lut, here::here("data-raw", "ATLASNAME_LUT.txt"))

# `silhouette = "aseg"` draws the subcortical backdrop from FreeSurfer's aseg
# rather than from the atlas's own labels, which come out blocky. `steps` and
# `skip_existing` let an interrupted build resume from its cached steps.

# ATLASNAME <- create_wholebrain_from_volume(
#   input_volume = here::here("data-raw", "ATLASNAME.nii.gz"),
#   input_lut = here::here("data-raw", "ATLASNAME_LUT.txt"),
#   atlas_name = "ATLASNAME",
#   output_dir = here::here("data-raw"),
#   context_opts = list(silhouette = "aseg"),
#   projection_opts = list(registration = "header"),
#   steps = NULL,
#   skip_existing = FALSE,
#   verbose = TRUE
# )

# =============================================================================
# SMOOTH AND SIMPLIFY
# =============================================================================
# The pipelines return raw, unsmoothed polygons. Skipping this step ships an
# atlas several times over its vertex budget, so it is a step with a tunable
# `keep`, not one to leave out.
#
# atlas_polish() simplifies and rounds in one call, and owns the order the two
# belong in. The context silhouette and the structures want different budgets,
# so each gets its own call: loose on the backdrop, tight on the structures.
#
# Pass context_pattern without calling it. Each atlas type spells its backdrop
# differently -- `lh_cortex`/`rh_cortex`, `cortex`, `cortex_`, `cerebellum` --
# and a literal that matches nothing is simplified away in silence.
#
# `keep` is a dial, not a guarantee: simplification will not take a ring below
# the vertices that hold its shape, so an atlas of many small rings lands above
# what was asked. Ask for what you want, then check what you got with
# count_vertices().

# ATLASNAME <- ATLASNAME |>
#   atlas_polish(keep = 0.4, pattern = context_pattern) |>
#   atlas_polish(keep = 0.1, exclude = context_pattern)

# Use the separate steps when a build needs to interleave them differently.
#
# ATLASNAME <- ATLASNAME |>
#   atlas_simplify(keep = 0.2, exclude = context_pattern) |>
#   atlas_smooth(exclude = context_pattern)

# =============================================================================
# CLEAN UP REGION NAMES (optional)
# =============================================================================

# ATLASNAME <- set_atlas_core(
#   ATLASNAME,
#   ggseg.formats::atlas_core(ATLASNAME) |>
#     mutate(
#       region = gsub("_L$|_R$|_lh$|_rh$", "", region),
#       region = if_else(
#         grepl("unknown|wall|\\?|corpus.callosum", region, ignore.case = TRUE),
#         NA_character_,
#         region
#       )
#     )
# )

# =============================================================================
# VERIFY
# =============================================================================

# print(ATLASNAME)
# plot(ATLASNAME)
#
# if (interactive()) {
#   ggseg3d::ggseg3d(atlas = ATLASNAME, hemisphere = "left")
# }

# =============================================================================
# SAVE AS INTERNAL DATA
# =============================================================================

# .ATLASNAME <- ATLASNAME
# usethis::use_data(
#   .ATLASNAME,
#   internal = TRUE,
#   overwrite = TRUE,
#   compress = "xz"
# )
