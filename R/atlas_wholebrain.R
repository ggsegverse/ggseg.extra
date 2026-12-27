#' Create atlas from whole-brain volumetric parcellation
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Build a brain atlas from a single volumetric parcellation (NIfTI/MGZ) that
#' contains both cortical and subcortical regions. Cortical regions are
#' projected onto the fsaverage5 surface via FreeSurfer's `mri_vol2surf`
#' and rendered as surface views, while subcortical regions go through
#' the mesh-based subcortical pipeline.
#'
#' Requires FreeSurfer.
#'
#' @section Label classification:
#' The pipeline must know which labels are cortical (rendered on the surface)
#' and which are subcortical (rendered as 3D meshes / 2D slices). Three
#' mechanisms are available, applied in priority order:
#'
#' 1. **The `force_type` argument** (highest priority): `force_type =
#'    list(cortical = ..., subcortical = ..., cerebellar = ...,
#'    white_matter = ...)` overrides everything for the labels it names.
#' 2. **LUT `type` column**: If the colour lookup table has a `type` column
#'    with values `"cortical"`, `"subcortical"`, `"cerebellar"` or
#'    `"white_matter"`, that classification is used for any labels
#'    `force_type` does not name. This is
#'    the recommended approach for reproducible atlas creation. Any other
#'    value is an error, raised before the projection starts; `NA` leaves a
#'    label to the next step.
#' 3. **Vertex-count heuristic** (fallback): Labels with at least
#'    `projection_opts$min_vertices` vertices on the surface projection are
#'    classified as cortical; the rest as subcortical. It measures how much
#'    surface a label covers rather than where the label sits, so a small
#'    cortical parcel and a deep structure look the same to it. It warns
#'    whenever it runs; treat that warning as a request to declare the
#'    labels instead.
#'
#' [lut_classify_anatomy()] writes the `type` column for a lookup table that
#' has none, by reading each label's position in FreeSurfer's `aparc+aseg`.
#' Run it once while authoring the atlas and commit the column it returns:
#' a declared classification is reviewable in a diff, where an inferred one
#' is not.
#'
#' @section Volume pre-processing:
#' Before surface projection, the volume is filtered so that only voxel IDs
#' listed in the LUT are kept; all other non-zero voxels are zeroed out.
#' This prevents unlisted structures (e.g. white matter, ventricle masks)
#' from bleeding onto the cortical surface during label dilation.
#'
#' The subcortical pipeline also gets a brain-outline reference to draw as
#' grey context behind its structures, under FreeSurfer's cortex labels 3
#' (left) and 42 (right). By default that is the atlas's own cortical voxels,
#' split by hemisphere at the volume's midline: left-hemisphere voxels map to
#' label 3, right-hemisphere to label 42.
#'
#' A parcellation that covers both banks of every sulcus makes a solid mantle
#' that way, and no amount of polishing can put sulci into a silhouette that
#' never had any. When the cortical labels hold more than 1.5 times the voxels
#' of a cortical ribbon, the context is taken from FreeSurfer's `aseg`
#' instead, where sulcal CSF is unlabelled: its ribbon is resampled onto this
#' volume's own grid through the two headers
#' (`mri_vol2vol --regheader --nearest`) and written wherever no structure
#' claims the voxel. An atlas whose cortical labels are already a ribbon, such
#' as one derived from a surface, keeps its own.
#'
#' A ribbon is 2.5-3 mm thick, so a volume sampled more coarsely than that
#' cannot hold one: the resampled ribbon breaks into islands and the
#' silhouette with it. The substitution is declined when the resampled
#' ribbon is not at least a voxel thick through most of itself, and the
#' atlas's own cortical labels are used, as they were before.
#'
#' Either way, the `aseg` cerebellar cortex and brain stem are added to the
#' context, so the posterior fossa is not drawn as empty space behind an
#' atlas that reaches below the tentorium or one whose cerebellum lives in a
#' separate atlas. Cerebellar white matter is left out: without it the
#' cerebellum stays a foliated shell rather than a solid lump that merges
#' with the occipital lobe.
#'
#' When no usable `aseg` is available - no FreeSurfer, no `aseg.mgz` for the
#' subject, a failed resampling, or a ribbon that does not land inside this
#' volume, which is what a volume in some other space looks like - the
#' midline split is used and the pipeline warns.
#'
#' @section Human oversight:
#' This is the most complex pipeline in ggseg.extra and the one most likely
#' to need manual correction. Recommended workflow:
#'
#' 1. Run `steps = 1:2` first to project the volume and classify labels.
#' 2. Inspect `result$cortical_labels` and `result$subcortical_labels`.
#'    If the automatic split is wrong, either add a `type` column to the
#'    LUT or name the labels in `force_type`.
#' 3. Run the full pipeline once you are satisfied with the split.
#' 4. Visually inspect the resulting atlas with `plot()` for a quick
#'    overview, or `ggplot() + geom_brain()` and `ggseg3d()` for a figure.
#'
#' The cortical surface projection uses FreeSurfer's cortex label
#' (`{hemi}.cortex.label`) to prevent label dilation into the medial wall.
#' This file ships with fsaverage5 and is always required. Cortex vertices
#' left without a listed label take the most common label of their
#' neighbours. Everything outside the cortex label becomes the `unknown`
#' medial wall, which the cortical atlas keeps as grey context geometry
#' rather than as a region.
#'
#' @section Declared hemisphere:
#'
#' A cortical label carries no hemisphere of its own. The `lh_`/`rh_` prefix on
#' a finished region comes from whichever surface its vertices landed on, so a
#' parcel whose voxels cross the midline is sampled onto *both* surfaces and
#' becomes two regions the parcellation never had -- the larger one real, the
#' smaller one built from the spill.
#'
#' Give the lookup table a `hemi` column (`"left"` or `"right"`, or `lh`/`rh`)
#' and the parcel is kept only on the surface it belongs to. Where there is no
#' column the label's own name is read, which covers `Left-Thalamus`,
#' `lh.something`, `region_L` and FreeSurfer's `ctx-lh-superiorfrontal`. A
#' value the column cannot mean -- a misspelling, say -- is an error rather
#' than a row quietly treated as undeclared.
#'
#' A label that declares nothing is left alone, on purpose: a lookup table that
#' names each structure once for both hemispheres is *meant* to produce `lh_`
#' and `rh_`. So this is opt-in, and a table without the column behaves exactly
#' as before.
#'
#' The column is passed on to the subcortical and cerebellar pipelines, where
#' it sets the region's hemisphere instead of the label's name doing so. There
#' it may also say `"midline"`. `"vermis"` and `"middle"` are accepted there
#' and recorded as `"midline"`, since `hemi` carries only left/right/midline.
#'
#' The column can arrive in a data.frame or in a lookup table file:
#' [write_lut()] stores it and [read_lut()] brings it back.
#'
#' Hemisphere is never inferred from the voxels. The volume does know which side
#' a parcel sits on, but a majority vote is a guess made silently on every
#' build, whereas a column is a fact you can see and correct -- the same
#' reasoning as the `type` column and [lut_classify_anatomy()].
#'
#' @param input_volume Path to volumetric parcellation in MNI152 space
#'   (.mgz, .nii, .nii.gz).
#' @param input_lut Path to FreeSurfer-style colour lookup table, or a
#'   data.frame with columns `idx`, `label`, `R`, `G`, `B`, `A`.
#'   An optional `type` column with values `"cortical"`, `"subcortical"` or
#'   `"cerebellar"` controls label classification (see **Label
#'   classification**); any other value is an error, and `NA` leaves the
#'   label to the other classification steps. An optional
#'   `hemi` column with values `"left"` or `"right"` says which hemisphere a
#'   parcel belongs to (see **Declared hemisphere**). Voxel IDs
#'   not listed in the LUT are automatically zeroed out before surface
#'   projection (see **Volume pre-processing**).
#'   If NULL, generic names and no palette.
#' @template atlas_name
#' @template output_dir
#' @param ... Not used. Present so a mistyped or misplaced argument is
#'   reported against this function, naming the list that should hold it,
#'   rather than silently ignored; anything passed here is an error.
#' @param force_type Named list routing labels to a sub-pipeline, overriding
#'   the lookup table's `type` column and the vertex-count heuristic. Entries:
#'   \itemize{
#'     \item `cortical`: label names to force as cortical.
#'     \item `subcortical`: label names to force as subcortical.
#'     \item `cerebellar`: label names to send through the cerebellar SUIT
#'       flatmap pipeline, using the bundled surfaces from
#'       [suit_flatmap_path()] and [suit_3d_path()].
#'     \item `white_matter`: label names to build as a white matter atlas of
#'       their own, kept out of the surface projection.
#'   }
#'   Unnamed or unknown entries error.
#' @param labels `r lifecycle::badge("deprecated")` Renamed to `force_type`.
#' @param projection_opts Named list of volume-to-surface projection
#'   settings, with these entries and defaults:
#'   \itemize{
#'     \item `subject` (`"fsaverage5"`) and `registration` (`"header"`): the
#'       target surface subject and how the volume is aligned to it. Read
#'       **Registration** below before relying on the default.
#'     \item `projfrac` (`0.5`) and `projfrac_range` (`c(0, 1, 0.1)`): how
#'       deep through the cortical ribbon to sample, passed on to
#'       `mri_vol2surf`. Set `projfrac_range` to `NULL` to sample the single
#'       depth `projfrac` instead.
#'     \item `min_vertices` (`50`): how much surface a label needs before
#'       the vertex-count heuristic calls it cortical. Only reached for
#'       labels that `force_type` and a `type` column leave unclassified; see
#'       **Label classification**.
#'   }
#'   Unknown entries error.
#' @param white_matter_opts Named list of extra arguments forwarded to
#'   [create_white_matter_atlas()]. Any argument of that function may be set
#'   here except those managed by the wholebrain pipeline (`input_volume`,
#'   `input_lut`, `atlas_name`, `output_dir`, `verbose`, `cleanup`,
#'   `skip_existing`, `min_coverage`, `anatomical_space`).
#' @param hippocampal_opts Named list of extra arguments forwarded to
#'   [create_hippocampal_from_volume()], which draws the hippocampus of this
#'   volume on the HippUnfold unfolded sheet. It runs only when this list
#'   names a `template`, because no header says which space a volume is in
#'   and sampling in the wrong one slides the sheet off a structure about
#'   ten millimetres thick. `pattern` may be set here too, and the managed
#'   arguments listed above may not.
#'
#'   This is not a fifth share of the label split. The hippocampus keeps the
#'   type the classifier gave it and still appears in that atlas; this draws
#'   the same labels a second way, asking the geometry rather than the names
#'   which of them reach the hippocampus. A whole-brain volume therefore
#'   contributes whatever it happens to put there, commonly amygdala at the
#'   hippocampal head, which `pattern` is for.
#' @param anatomical_space Which anatomical space `input_volume` is in,
#'   recorded on the subcortical and white matter atlases so `ggseg3d` can
#'   tell whether two atlases may be drawn together. One volume is in one
#'   space, so it is declared here rather than per sub-pipeline, and setting
#'   it inside `subcortical_opts` or `white_matter_opts` is an error.
#' @param context_opts Named list controlling the grey backdrop the
#'   subcortical structures are drawn against, with these entries and
#'   defaults:
#'   \itemize{
#'     \item `silhouette` (`"atlas"`): where the cerebral backdrop's shape
#'       comes from. `"atlas"` uses this parcellation's own cortical
#'       mantle, split at the midline. `"aseg"` substitutes a FreeSurfer
#'       cortical ribbon instead. See **Cortical backdrop**.
#'     \item `subject` (`"fsaverage5"`): the FreeSurfer subject the `aseg`
#'       is taken from. Only read when `silhouette = "aseg"`. `fsaverage5`
#'       ships with FreeSurfer, so the opt-in works without downloading
#'       anything; a volume in MNI152 space may prefer
#'       `"cvs_avg35_inMNI152"`, which is in that space rather than a few
#'       millimetres off it.
#'   }
#'   Unknown entries error.
#' @param cortical_opts Named list of extra arguments forwarded to the
#'   cortical sub-pipeline. Allowed entry: `views`. Unknown entries error.
#'   Leave empty to use defaults.
#' @param subcortical_opts Named list of extra arguments forwarded to
#'   [create_subcortical_from_volume()]. Any argument of that function may
#'   be set here except those managed by the wholebrain pipeline
#'   (`input_volume`, `input_lut`, `atlas_name`, `output_dir`, `verbose`,
#'   `cleanup`, `skip_existing`, `min_coverage`, `anatomical_space`). Use
#'   this to tune `vertex_size_limits`,
#'   `decimate`, `slabs`.
#' @param cerebellar_opts Named list of extra arguments forwarded to
#'   [create_cerebellar_from_volume()]. Any argument of that function may be
#'   set here except those managed by the wholebrain pipeline
#'   (`input_volume`, `input_lut`, `atlas_name`, `output_dir`, `verbose`,
#'   `cleanup`, `skip_existing`, `min_coverage`, `anatomical_space`).
#'
#'   `r lifecycle::badge("deprecated")` A `cerebellar_space` entry here is
#'   still honoured, with a warning. Pass the `cerebellar_space` argument
#'   instead; supplying both is an error.
#' @param cerebellar_space Which space `input_volume`'s cerebellar labels are
#'   in. The flatmap they are drawn on is in SUIT space, so anything else is
#'   transformed with the matching [suit_deformation_field()] first. Nothing
#'   in a NIfTI header records a volume's space, so `"suit"` is an assumption
#'   rather than a detection: set it if your volume is in an MNI space. See
#'   [suit_deformation_field()] for the spaces available.
#' @template min_coverage
#' @template cleanup
#' @template verbose
#' @template skip_existing
#' @param steps Which pipeline steps to run. Default NULL runs all steps.
#'   Steps are:
#'   \itemize{
#'     \item 1: Project volume onto surface
#'     \item 2: Split labels into cortical/subcortical/cerebellar/white matter
#'     \item 3: Run cortical pipeline
#'     \item 4: Run subcortical pipeline
#'     \item 5: Run cerebellar pipeline
#'     \item 6: Run white matter pipeline
#'     \item 7: Draw the hippocampus on the unfolded sheet, when
#'       `hippocampal_opts$template` names the space the volume is in
#'   }
#'   Use `steps = 1:2` to run projection and split only, and `steps = 1:5`
#'   to build everything except the white matter, though a run that stops
#'   before the last step keeps its working directory whatever `cleanup`
#'   says, so the step it stopped before can reuse it. The cost-free way to
#'   skip the white matter is to declare no label as `white_matter`: step 6
#'   then finds nothing to build and cleanup still runs. Step 7 runs only
#'   when asked, so leaving `hippocampal_opts` empty skips it at no cost.
#'
#' @section Registration:
#' `fsaverage` lives in MNI305, so an MNI152 volume projected with
#' `"header"` samples roughly 2 mm off, uniformly, anteriorly and
#' inferiorly. Every atlas in the ggsegverse was built that way. For
#' reference maps meant for visualisation that error is usually acceptable,
#' which is why it remains the default.
#'
#' `"mni152"` removes it, but only for volumes on the grid
#' `mni152.register.dat` was built for: the 1 mm, left-handed (LAS),
#' 182x218x182 MNI152 grid. tkregister coordinates are derived from the
#' volume's own voxel order, size and field of view, so the same matrix
#' applied to a right-handed volume mirrors left and right. That is a
#' categorical error -- a label drawn on the wrong hemisphere -- and it is
#' **refused**.
#'
#' A volume whose voxel axes run in a different order is refused for the same
#' reason. That includes the `LIA` order `mri_convert --conform` produces,
#' which is left-handed and so cannot be told from `LAS` by a determinant
#' test.
#'
#' A volume whose field-of-view centre falls elsewhere only shifts regions
#' along the correct axes. That **warns and continues**, naming the measured
#' shift in millimetres, with a condition of class
#' `ggseg_extra_mni152_displacement_warning` -- unless the shift exceeds
#' about the width of a gyrus, at which point the region lands on a
#' different structure and is refused too. A shift below one voxel is
#' indistinguishable from resampling and passes silently.
#'
#' Neither the voxel size nor the extent is checked, because neither enters
#' the transform: what matters is the axis order and where the field-of-view
#' centre falls. The FSL 2 mm CIFTI grayordinate grid is therefore exact,
#' and the 1.6 mm grid is within one voxel; both pass in silence.
#'
#' No header identifies the space an arbitrary volume is in, so the
#' registration you name is applied to whatever you pass. A volume sitting
#' on the target subject's exact voxel grid warns, that being a claim a
#' header does support, but a volume in some other non-MNI152 space cannot
#' be detected.
#'
#' `mni152.register.dat` targets the FSL/SPM MNI152 (NLin6) 1 mm template.
#' Volumes in other MNI152 variants, such as the NLin2009cAsym template
#' `ggsegJulich` uses, keep a sub-millimetre residual rather than the
#' roughly 2 mm the transform corrects. It is registered against
#' `fsaverage`, so `subject` must share fsaverage's conformed geometry,
#' which the `fsaverageN` subjects do; for any other subject, supply your
#' own register.dat or LTA file.
#'
#' FreeSurfer's own `INFO` and `WARNING` lines about the registration are
#' only visible with `verbose = TRUE`.
#'
#' @section Cortical backdrop:
#' The subcortical atlas draws its structures against a grey silhouette, and
#' by default that silhouette is this parcellation's own cortical labels,
#' split at the midline. It is the atlas's geometry, in the atlas's space, on
#' the atlas's grid: whatever it shows, the parcellation put there.
#'
#' A parcellation covering both banks of every sulcus has no sulci left in
#' it, so that silhouette is a solid mantle rather than a recognisable brain.
#' `context_opts = list(silhouette = "aseg")` replaces it with the cortical
#' ribbon from FreeSurfer's `aseg`, resampled onto this volume's grid, which
#' has sulci. The cost is that they are another brain's sulci: the backdrop
#' then describes `context_opts$subject`'s anatomy, not the atlas's. It also
#' adds the posterior fossa - cerebellum and brain stem - behind the
#' structures, which the atlas's own cortical labels cannot supply.
#'
#' Ask for it deliberately, in the build script, where a reader can see it.
#' It needs FreeSurfer, and it declines rather than substitutes a backdrop it
#' cannot trust: no `aseg`, a ribbon landing off this volume's brain, a mask
#' already thin enough to be a ribbon of its own, or a grid too coarse to
#' carry one all fall back to the atlas's own mantle. Each of those decisions
#' is reported with `verbose = TRUE`.
#'
#' @return For a full run, a named list with elements `cortical`,
#'   `subcortical`, `cerebellar`, `white_matter` and `hippocampal`, each a
#'   `ggseg_atlas` object (or `NULL` if no regions of that type exist, and
#'   `hippocampal` unless step 7 was asked for). A run that stops at
#'   or before step 2 instead returns, invisibly, the label split to inspect:
#'   `cortical_labels`, `subcortical_labels`, `cerebellar_labels`,
#'   `white_matter_labels` and `vertex_counts`.
#' @family atlas creation
#' @seealso [atlas_polish()] to simplify and round off the result, which
#'   most builds want next.
#' @export
#' @importFrom dplyr tibble bind_rows filter slice
#' @importFrom grDevices rgb
#' @importFrom tools file_path_sans_ext
#'
#' @examples
#' \dontrun{
#' # --- Recommended: LUT with type column ---
#' lut <- data.frame(
#'   idx   = c(10, 11, 49, 50, 101:148),
#'   label = c("Left-Thalamus", "Left-Caudate",
#'             "Right-Thalamus", "Right-Caudate",
#'             paste0("cortical_region_", 1:48)),
#'   type  = c(rep("subcortical", 4), rep("cortical", 48)),
#'   R = sample(50:220, 52, TRUE),
#'   G = sample(50:220, 52, TRUE),
#'   B = sample(50:220, 52, TRUE),
#'   A = 255L
#' )
#'
#' result <- create_wholebrain_from_volume(
#'   input_volume = "my_atlas.nii.gz",
#'   input_lut = lut,
#'   atlas_name = "my_atlas",
#'   subcortical_opts = list(vertex_size_limits = c(10, NA))
#' )
#' result$cortical   # surface-based cortical atlas
#' result$subcortical # mesh-based subcortical atlas
#'
#' # --- Without type column: automatic classification ---
#' result <- create_wholebrain_from_volume(
#'   input_volume = "atlas.nii.gz",
#'   input_lut = "atlas_LUT.txt",
#'   atlas_name = "auto_atlas"
#' )
#'
#' # --- Inspect classification before full run ---
#' result <- create_wholebrain_from_volume(
#'   input_volume = "atlas.nii.gz",
#'   input_lut = "atlas_LUT.txt",
#'   steps = 1:2
#' )
#' result$cortical_labels
#' result$subcortical_labels
#'
#' # --- Overriding classification and projection ---
#' # `force_type` forces a label down a particular pipeline; `projection_opts`
#' # holds everything about getting the volume onto the surface.
#' result <- create_wholebrain_from_volume(
#'   input_volume = "atlas.nii.gz",
#'   input_lut = "atlas_LUT.txt",
#'   force_type = list(
#'     cerebellar = c("Left-Cerebellum-Cortex", "Right-Cerebellum-Cortex")
#'   ),
#'   projection_opts = list(registration = "mni152", subject = "fsaverage6"),
#'   cerebellar_space = "MNI152NLin6AsymC"
#' )
#' }
create_wholebrain_from_volume <- function(
  input_volume,
  verbose = get_verbose(), # nolint: object_usage_linter.
  ...,
  input_lut = NULL,
  atlas_name = NULL,
  output_dir = NULL,
  force_type = list(),
  projection_opts = list(),
  cortical_opts = list(),
  subcortical_opts = list(),
  cerebellar_opts = list(),
  white_matter_opts = list(),
  hippocampal_opts = list(),
  context_opts = list(),
  anatomical_space = NULL,
  cerebellar_space = NULL,
  steps = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL,
  labels = lifecycle::deprecated()
) {
  redirect_sub_pipeline_args(...names())
  rlang::check_dots_empty()
  force_type <- resolve_renamed_arg(
    if (length(force_type)) force_type else NULL,
    labels,
    "create_wholebrain_from_volume",
    "labels",
    "force_type",
    "1.9.9.9174"
  ) %||%
    list()
  force_type <- resolve_opts(
    force_type,
    "force_type",
    WHOLEBRAIN_LABEL_DEFAULTS
  )
  projection <- resolve_opts(
    projection_opts,
    "projection_opts",
    WHOLEBRAIN_PROJECTION_DEFAULTS
  )
  context <- resolve_opts(
    context_opts,
    "context_opts",
    WHOLEBRAIN_CONTEXT_DEFAULTS
  )
  cerebellar <- take_cerebellar_space(cerebellar_opts, cerebellar_space)

  start_time <- Sys.time()
  opts <- validate_wholebrain_opts(
    cortical_opts = cortical_opts,
    subcortical_opts = subcortical_opts,
    cerebellar_opts = cerebellar$opts,
    white_matter_opts = white_matter_opts,
    hippocampal_opts = hippocampal_opts
  )
  setup <- wholebrain_setup(
    input_volume = input_volume,
    input_lut = input_lut,
    atlas_name = atlas_name,
    output_dir = output_dir,
    projfrac = projection$projfrac,
    projfrac_range = projection$projfrac_range,
    subject = projection$subject,
    registration = projection$registration,
    min_vertices = projection$min_vertices,
    verbose = verbose,
    cleanup = cleanup,
    skip_existing = skip_existing,
    steps = steps,
    cerebellar_space = cerebellar$space,
    context = context,
    anatomical_space = anatomical_space,
    min_coverage = min_coverage
  )
  wholebrain_run_pipeline(setup, opts, force_type, start_time)
}

# nolint start: object_name_linter.
#' Defaults for the grouped `projection_opts` argument
#' @noRd
WHOLEBRAIN_PROJECTION_DEFAULTS <- list(
  projfrac = 0.5,
  projfrac_range = c(0, 1, 0.1),
  subject = "fsaverage5",
  registration = "header",
  min_vertices = 50L
)

#' Defaults for the grouped `context_opts` argument
#' @noRd
WHOLEBRAIN_CONTEXT_DEFAULTS <- list(
  silhouette = "atlas",
  subject = "fsaverage5"
)

#' Silhouette sources `context_opts$silhouette` accepts
#' @noRd
WHOLEBRAIN_SILHOUETTES <- c("atlas", "aseg")

#' Entries the grouped `force_type` argument accepts
#' @noRd
WHOLEBRAIN_LABEL_DEFAULTS <- list(
  cortical = NULL,
  subcortical = NULL,
  cerebellar = NULL,
  white_matter = NULL
)
# nolint end

#' Point a sub-pipeline option passed at the top level at the list it belongs in
#'
#' `decimate` and friends were never arguments of this function, so R used to
#' answer them with `unused argument`, which does not say where they should
#' have gone. They are real options of the builders the wholebrain pipeline
#' drives, so name the list that forwards them.
#' @noRd
redirect_sub_pipeline_args <- function(nms) {
  if (is.null(nms) || !length(nms)) {
    return(invisible(NULL))
  }
  owners <- list(
    subcortical_opts = setdiff(
      names(formals(create_subcortical_from_volume)),
      c(SUB_PIPELINE_MANAGED_ARGS, "...")
    ),
    cerebellar_opts = setdiff(
      names(formals(create_cerebellar_from_volume)),
      c(SUB_PIPELINE_MANAGED_ARGS, "...")
    ),
    white_matter_opts = setdiff(
      names(formals(create_white_matter_atlas)),
      c(SUB_PIPELINE_MANAGED_ARGS, "...")
    ),
    hippocampal_opts = setdiff(
      names(formals(create_hippocampal_from_volume)),
      c(SUB_PIPELINE_MANAGED_ARGS, "...")
    )
  )
  for (nm in nms) {
    for (list_name in names(owners)) {
      if (nm %in% owners[[list_name]]) {
        cli::cli_abort(c(
          "{.arg {nm}} is not an argument of
           {.fn create_wholebrain_from_volume}.",
          "i" = "It is an option of the sub-pipeline: pass
                 {.code {list_name} = list({nm} = ...)}."
        ))
      }
    }
  }
  invisible(NULL)
}

#' Take the cerebellar space from the argument or the deprecated opts entry
#'
#' It is not a formal of `create_cerebellar_from_volume()`, so it was never
#' forwarded with the rest of the list: it tells the wholebrain pipeline
#' whether to transform the volume before the cerebellar builder ever runs.
#' That makes it a pipeline argument, and it is now spelled as one.
#'
#' Aborts before warning when both routes are used, so the user is not told
#' to do the thing they are about to be refused for.
#'
#' @param cerebellar_opts The sub-pipeline list, possibly carrying the
#'   deprecated entry; it is returned with the entry removed.
#' @param cerebellar_space The argument's value, or `NULL` when unsupplied.
#' @noRd
take_cerebellar_space <- function(
  cerebellar_opts,
  cerebellar_space,
  call = rlang::caller_env()
) {
  from_opts <- cerebellar_opts$cerebellar_space
  cerebellar_opts$cerebellar_space <- NULL
  if (!is.null(from_opts)) {
    if (!is.null(cerebellar_space)) {
      cli::cli_abort(
        c(
          "Pass either {.arg cerebellar_space} or the deprecated
           {.code cerebellar_opts$cerebellar_space}, not both.",
          "i" = "{.code cerebellar_opts$cerebellar_space} was promoted to the
                 argument {.arg cerebellar_space}."
        ),
        call = call
      )
    }
    lifecycle::deprecate_warn(
      "1.9.9.9188",
      "create_wholebrain_from_volume(cerebellar_opts)",
      "create_wholebrain_from_volume(cerebellar_space)",
      details = "Only its `cerebellar_space` entry has moved."
    )
    cerebellar_space <- from_opts
  }
  list(
    space = cerebellar_space %||% WHOLEBRAIN_CEREBELLAR_SPACES,
    opts = cerebellar_opts
  )
}

#' Validate the wholebrain config, create the output dirs and log the header
#' @noRd
wholebrain_setup <- function(
  input_volume,
  input_lut,
  atlas_name,
  output_dir,
  projfrac,
  projfrac_range,
  subject,
  registration,
  min_vertices,
  verbose,
  cleanup,
  skip_existing,
  steps,
  cerebellar_space,
  context,
  anatomical_space = NULL,
  min_coverage = NULL
) {
  config <- validate_wholebrain_config(
    input_volume = input_volume,
    input_lut = input_lut,
    atlas_name = atlas_name,
    output_dir = output_dir,
    projfrac = projfrac,
    projfrac_range = projfrac_range,
    subject = subject,
    registration = registration,
    min_vertices = min_vertices,
    verbose = verbose,
    cleanup = cleanup,
    skip_existing = skip_existing,
    steps = steps,
    cerebellar_space = cerebellar_space,
    context = context,
    anatomical_space = anatomical_space,
    min_coverage = min_coverage
  )

  dirs <- setup_atlas_dirs(
    config$output_dir,
    atlas_name = config$atlas_name,
    type = "cortical",
    cleanup = config$cleanup
  )

  if (config$verbose) {
    wholebrain_log_header(config)
  }

  list(config = config, dirs = dirs)
}

#' Run the wholebrain pipeline steps and return the atlases (or the split)
#' @noRd
wholebrain_run_pipeline <- function(setup, opts, force_type, start_time) {
  config <- setup$config
  dirs <- setup$dirs

  projection <- wholebrain_resolve_projection(config, dirs)

  split <- wholebrain_resolve_split(
    config,
    dirs,
    projection,
    cortical_labels = force_type$cortical,
    subcortical_labels = force_type$subcortical,
    cerebellar_labels = force_type$cerebellar,
    white_matter_labels = force_type$white_matter
  )

  if (max(config$steps) <= 2L) {
    if (config$verbose) {
      wholebrain_log_split_inspect(start_time)
    }
    return(invisible(split))
  }

  result <- wholebrain_build_atlases(
    config,
    dirs,
    projection,
    split,
    cortical_opts = opts$cortical,
    subcortical_opts = opts$subcortical,
    cerebellar_opts = opts$cerebellar,
    white_matter_opts = opts$white_matter,
    hippocampal_opts = opts$hippocampal
  )

  wholebrain_finalize(config, dirs, result, start_time)

  result
}

#' Remove temporary files and log the final wholebrain summary
#' @noRd
wholebrain_finalize <- function(config, dirs, result, start_time) {
  if (config$cleanup && remove_working_dir(dirs$base) && config$verbose) {
    cli::cli_alert_success("Temporary files removed")
  }

  if (config$verbose) {
    wholebrain_log_summary(
      result$cortical,
      result$subcortical,
      result$cerebellar,
      result$white_matter,
      result$hippocampal,
      start_time
    )
  }

  invisible(NULL)
}

#' Run pipeline steps 3-6 and assemble the result list
#' @noRd
wholebrain_build_atlases <- function(
  config,
  dirs,
  projection,
  split,
  cortical_opts,
  subcortical_opts,
  cerebellar_opts,
  white_matter_opts,
  hippocampal_opts = list()
) {
  cortical_atlas <- NULL
  subcortical_atlas <- NULL

  if (3L %in% config$steps && length(split$cortical_labels) > 0) {
    refined <- wholebrain_refine_cortical_projection(
      config,
      dirs,
      projection,
      split
    )
    cortical_atlas <- wholebrain_run_cortical(
      config,
      dirs,
      refined,
      split,
      cortical_opts
    )
  }

  if (4L %in% config$steps && length(split$subcortical_labels) > 0) {
    subcortical_atlas <- wholebrain_run_subcortical(
      config,
      dirs,
      split,
      colortable = projection$colortable,
      opts = subcortical_opts
    )
  }

  cerebellar_atlas <- NULL
  if (5L %in% config$steps && length(split$cerebellar_labels) > 0) {
    cerebellar_atlas <- wholebrain_run_cerebellar(
      config,
      dirs,
      split,
      colortable = projection$colortable,
      opts = cerebellar_opts
    )
  }

  white_matter_atlas <- NULL
  if (6L %in% config$steps && length(split$white_matter_labels) > 0) {
    white_matter_atlas <- wholebrain_run_white_matter(
      config,
      dirs,
      split,
      colortable = projection$colortable,
      opts = white_matter_opts
    )
  }

  # Not a fifth bucket in the split: the hippocampus keeps whatever type it
  # was classified as, and this draws the same labels a second way. So it
  # reads the whole volume rather than a subset, and runs only when the
  # caller names the template -- no header says which one a volume is in.
  hippocampal_atlas <- NULL
  if (7L %in% config$steps && !is.null(hippocampal_opts$template)) {
    hippocampal_atlas <- wholebrain_run_hippocampal(
      config,
      dirs,
      colortable = projection$colortable,
      opts = hippocampal_opts
    )
  }

  list(
    cortical = cortical_atlas,
    subcortical = subcortical_atlas,
    cerebellar = cerebellar_atlas,
    white_matter = white_matter_atlas,
    hippocampal = hippocampal_atlas
  )
}

#' Print the inspect-the-split guidance for a steps = 1:2 run
#' @noRd
wholebrain_log_split_inspect <- function(start_time) {
  cli::cli_alert_info(
    "Inspect {.code split$cortical_labels}, {.code split$subcortical_labels},
    {.code split$cerebellar_labels} and {.code split$white_matter_labels}.
    Override with {.code force_type = list(cortical = , subcortical = ,
    cerebellar = , white_matter = )} if needed, then re-run with all steps.",
    wrap = TRUE
  )
  log_elapsed(start_time)
  invisible(NULL)
}

#' Print the wholebrain pipeline header and input summary
#' @noRd
wholebrain_log_header <- function(config) {
  cli::cli_h1("Creating whole-brain atlas {.val {config$atlas_name}}")
  cli::cli_alert_warning(
    "This pipeline combines volume-to-surface projection with automatic
    cortical/subcortical classification. Both steps are heuristic and
    require manual validation. Run with {.code steps = 1:2} first to
    inspect the label split before committing to the full pipeline.",
    wrap = TRUE
  )
  cli::cli_alert_info("Volume: {.path {config$input_volume}}")
  if (!is.null(config$input_lut) && is.character(config$input_lut)) {
    cli::cli_alert_info("Color LUT: {.path {config$input_lut}}")
  }
  cli::cli_alert_info(
    "Setting output directory to {.path {config$output_dir}}"
  )
  invisible(NULL)
}

#' Print the final region-count summary for the wholebrain pipeline
#' @noRd
wholebrain_log_summary <- function(
  cortical_atlas,
  subcortical_atlas,
  cerebellar_atlas,
  white_matter_atlas,
  hippocampal_atlas = NULL,
  start_time
) {
  # nolint start: object_usage_linter.
  n_cort <- n_atlas_regions(cortical_atlas)
  n_sub <- n_atlas_regions(subcortical_atlas)
  n_cer <- n_atlas_regions(cerebellar_atlas)
  n_wm <- n_atlas_regions(white_matter_atlas)
  # The hippocampal sheet is optional, so it is named only when it was built:
  # a trailing "0 hippocampal" on every run reads as a failure.
  hipp <- if (is.null(hippocampal_atlas)) {
    ""
  } else {
    paste0(", ", n_atlas_regions(hippocampal_atlas), " hippocampal")
  }
  # nolint end
  cli::cli_alert_success(
    "Whole-brain atlas created: {n_cort} cortical, {n_sub} subcortical,
    {n_cer} cerebellar, {n_wm} white matter{hipp}",
    wrap = TRUE
  )
  log_elapsed(start_time)
  invisible(NULL)
}
