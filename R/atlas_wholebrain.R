# Whole-brain atlas creation ----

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
#'   }
#'   Use `steps = 1:2` to run projection and split only, and `steps = 1:5`
#'   to build everything except the white matter, though a run that stops
#'   before the last step keeps its working directory whatever `cleanup`
#'   says, so the step it stopped before can reuse it. The cost-free way to
#'   skip the white matter is to declare no label as `white_matter`: step 6
#'   then finds nothing to build and cleanup still runs.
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
#'   `subcortical`, `cerebellar` and `white_matter`, each a `ggseg_atlas`
#'   object (or `NULL` if no regions of that type exist). A run that stops at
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
  context_opts = list(),
  anatomical_space = NULL,
  cerebellar_space = WHOLEBRAIN_CEREBELLAR_SPACES,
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
  cerebellar <- take_cerebellar_space(
    cerebellar_opts,
    if (missing(cerebellar_space)) NULL else cerebellar_space
  )

  start_time <- Sys.time()
  opts <- validate_wholebrain_opts(
    cortical_opts = cortical_opts,
    subcortical_opts = subcortical_opts,
    cerebellar_opts = cerebellar$opts,
    white_matter_opts = white_matter_opts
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


# Argument grouping ----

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
    white_matter_opts = opts$white_matter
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
  white_matter_opts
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

  list(
    cortical = cortical_atlas,
    subcortical = subcortical_atlas,
    cerebellar = cerebellar_atlas,
    white_matter = white_matter_atlas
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


#' Validate every sub-pipeline opts list for the wholebrain pipeline
#' @noRd
validate_wholebrain_opts <- function(
  cortical_opts,
  subcortical_opts,
  cerebellar_opts,
  white_matter_opts
) {
  allowed <- function(fn) {
    setdiff(names(formals(fn)), c(SUB_PIPELINE_MANAGED_ARGS, "..."))
  }

  list(
    cortical = validate_pipeline_opts(
      cortical_opts,
      "cortical_opts",
      CORTICAL_ALLOWED_ARGS
    ),
    subcortical = validate_pipeline_opts(
      subcortical_opts,
      "subcortical_opts",
      allowed(create_subcortical_from_volume)
    ),
    cerebellar = validate_pipeline_opts(
      cerebellar_opts,
      "cerebellar_opts",
      allowed(create_cerebellar_from_volume)
    ),
    white_matter = validate_pipeline_opts(
      white_matter_opts,
      "white_matter_opts",
      allowed(create_white_matter_atlas)
    )
  )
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
  start_time
) {
  # nolint start: object_usage_linter.
  n_cort <- n_atlas_regions(cortical_atlas)
  n_sub <- n_atlas_regions(subcortical_atlas)
  n_cer <- n_atlas_regions(cerebellar_atlas)
  n_wm <- n_atlas_regions(white_matter_atlas)
  # nolint end
  cli::cli_alert_success(
    "Whole-brain atlas created: {n_cort} cortical, {n_sub} subcortical,
    {n_cer} cerebellar, {n_wm} white matter",
    wrap = TRUE
  )
  log_elapsed(start_time)
  invisible(NULL)
}


# Validation ----

# nolint start: object_name_linter.
# 3/42 cortex, 7/8/46/47 cerebellum, 16 brainstem.
SUBCORT_RESERVED_IDX <- c(3L, 7L, 8L, 16L, 42L, 46L, 47L)


SUB_PIPELINE_MANAGED_ARGS <- c(
  "anatomical_space",
  "input_volume",
  "input_lut",
  "atlas_name",
  "output_dir",
  "verbose",
  "cleanup",
  "skip_existing",
  "min_coverage"
)
CORTICAL_ALLOWED_ARGS <- "views"
WHOLEBRAIN_CEREBELLAR_SPACES <- c(
  "suit",
  "MNI152NLin6AsymC",
  "MNI152NLin2009cSymC"
)
# nolint end

#' Validate a named-list of extra arguments for a sub-pipeline
#'
#' @param opts User-supplied list.
#' @param pipeline One of "cortical", "subcortical", "cerebellar"; used in
#'   error messages.
#' @param allowed Character vector of permitted entry names.
#' @return Validated list (empty list if `opts` was NULL or empty).
#' @noRd
validate_pipeline_opts <- function(opts, arg_name, allowed) {
  if (is.null(opts)) {
    return(list())
  }
  if (!is.list(opts)) {
    cli::cli_abort(
      "{.arg {arg_name}} must be a named list, not {.cls {class(opts)}}"
    )
  }
  if (length(opts) == 0L) {
    return(list())
  }
  if (is.null(names(opts)) || !all(nzchar(names(opts)))) {
    cli::cli_abort("All entries in {.arg {arg_name}} must be named")
  }
  dupes <- names(opts)[duplicated(names(opts))]
  if (length(dupes)) {
    cli::cli_abort(
      "Duplicate {.arg {arg_name}} name{?s}: {.val {dupes}}"
    )
  }
  invalid <- setdiff(names(opts), allowed)
  if (length(invalid)) {
    cli::cli_abort(c(
      "Unknown {.arg {arg_name}} entr{?y/ies}: {.val {invalid}}",
      "i" = "Allowed: {.val {allowed}}"
    ))
  }
  opts
}


#' @noRd
validate_wholebrain_config <- function(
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
  cerebellar_space = "suit",
  context = WHOLEBRAIN_CONTEXT_DEFAULTS,
  anatomical_space = NULL,
  min_coverage = NULL
) {
  config <- resolve_common_config(
    output_dir,
    verbose,
    cleanup,
    skip_existing,
    steps,
    max_step = 6L,
    min_coverage = min_coverage
  )

  check_fs(abort = TRUE)

  if (!file.exists(input_volume)) {
    cli::cli_abort("Volume file not found: {.path {input_volume}}")
  }
  if (
    !is.null(input_lut) && is.character(input_lut) && !file.exists(input_lut)
  ) {
    cli::cli_abort("Color lookup table not found: {.path {input_lut}}")
  }
  lut <- if (is.character(input_lut)) read_lut(input_lut) else input_lut
  check_lut_type(lut)
  check_lut_hemi(lut)
  check_lut_label_collisions(lut)

  validate_registration(registration, subject, input_volume)

  config$output_dir <- absolute_path(config$output_dir)

  if (is.null(atlas_name)) {
    atlas_name <- basename(input_volume)
    atlas_name <- sub(
      "\\.(nii\\.gz|nii|mgz)$",
      "",
      atlas_name,
      ignore.case = TRUE
    )
  }

  config$input_volume <- input_volume
  config$input_lut <- input_lut
  config$lut <- lut
  config$atlas_name <- atlas_name
  config$projfrac <- projfrac
  config$projfrac_range <- projfrac_range
  config$subject <- subject
  config$registration <- registration
  config$min_vertices <- as.integer(min_vertices)
  config$cerebellar_space <- match.arg(
    cerebellar_space,
    WHOLEBRAIN_CEREBELLAR_SPACES
  )
  config$context <- validate_context_opts(context)
  config$anatomical_space <- anatomical_space
  config
}


#' Check the resolved `context_opts` entries
#' @noRd
validate_context_opts <- function(context) {
  context$silhouette <- rlang::arg_match0(
    context$silhouette,
    WHOLEBRAIN_SILHOUETTES,
    arg_nm = "context_opts$silhouette"
  )
  if (!rlang::is_string(context$subject)) {
    cli::cli_abort(
      "{.code context_opts$subject} must be a single FreeSurfer subject name."
    )
  }
  context
}


# Step 1: Project volume onto surface ----

#' @noRd
wholebrain_resolve_projection <- function(config, dirs) {
  files <- c(
    as.character(fs::path(dirs$base, "atlas_data.rds")),
    as.character(fs::path(dirs$base, "colortable.rds"))
  )
  cached <- load_or_run_step(
    1L,
    config$steps,
    files,
    config$skip_existing,
    "Step 1 (Project to surface)",
    signature = step_signature(
      config$input_volume,
      config$input_lut,
      config$projfrac,
      config$projfrac_range,
      config$subject,
      config$registration,
      config$min_vertices
    )
  )

  if (!cached$run) {
    if (config$verbose) {
      cli::cli_h2("Surface projection")
      cli::cli_alert_success("Loaded existing surface projection")
    }
    return(list(
      atlas_data = cached$data[["atlas_data.rds"]],
      colortable = cached$data[["colortable.rds"]]
    ))
  }

  wholebrain_compute_projection(config, dirs)
}


#' Project the volume onto the surface and cache the result
#' @noRd
wholebrain_compute_projection <- function(config, dirs) {
  if (config$verbose) {
    cli::cli_h2("Surface projection")
    cli::cli_progress_step("Projecting volume onto surface")
  }

  colortable <- load_volume_colortable(
    config$lut,
    config$input_volume,
    config$verbose
  )$colortable

  atlas_data <- wholebrain_project_to_surface(
    input_volume = config$input_volume,
    colortable = colortable,
    subject = config$subject,
    projfrac = config$projfrac,
    projfrac_range = config$projfrac_range,
    registration = config$registration,
    output_dir = dirs$base,
    verbose = config$verbose
  )

  save_cache_rds(
    dirs$base,
    atlas_data.rds = atlas_data,
    colortable.rds = colortable
  )
  if (config$verbose) {
    cli::cli_progress_done()
  }

  list(atlas_data = atlas_data, colortable = colortable)
}


#' Convert a filled overlay vector to atlas_data rows for one hemisphere
#'
#' @param include_unknown If TRUE, unlabeled vertices (value 0) are included
#'   as an "unknown" region. This provides the brain outline context geometry
#'   needed for medial wall rendering.
#' @noRd
overlay_to_atlas_data <- function(
  overlay,
  hemi_short,
  colortable,
  include_unknown = FALSE
) {
  hemi <- normalise_hemi(hemi_short)
  unique_labels <- sort(unique(overlay[overlay != 0L]))

  rows <- lapply(
    unique_labels,
    overlay_label_row,
    overlay = overlay,
    hemi = hemi,
    hemi_short = hemi_short,
    colortable = colortable
  )

  result <- bind_rows(Filter(Negate(is.null), rows))

  if (include_unknown) {
    unknown_verts <- which(overlay == 0L) - 1L
    if (length(unknown_verts) > 0) {
      result <- bind_rows(
        result,
        tibble(
          hemi = hemi,
          region = "unknown",
          label = paste0(hemi_short, "_unknown"),
          colour = "#BEBEBE",
          vertices = list(unknown_verts),
          source_label = "unknown",
          source_idx = 0L
        )
      )
    }
  }

  result
}


#' Build the atlas_data row for a single label value of an overlay
#' @noRd
overlay_label_row <- function(
  label_val,
  overlay,
  hemi,
  hemi_short,
  colortable
) {
  ct_row <- colortable[colortable$idx == label_val, ]
  if (nrow(ct_row) == 0) {
    return(NULL)
  }

  label_name <- ct_row$label[1]
  if (!label_belongs_to_hemi(ct_row, label_name, hemi)) {
    return(NULL)
  }

  safe_name <- sanitize_label(label_name)
  colour <- if ("color" %in% names(ct_row)) {
    ct_row$color[1]
  } else if (all(c("R", "G", "B") %in% names(ct_row))) {
    hex_from_rgb(ct_row$R[1], ct_row$G[1], ct_row$B[1])
  } else {
    NA_character_
  }

  region <- label_to_region(label_name)
  tibble(
    hemi = hemi,
    region = region,
    label = paste(hemi_short, safe_name, sep = "_"),
    display = lut_display(ct_row, source_name(label_name)),
    colour = colour,
    vertices = list(which(overlay == label_val) - 1L),
    source_label = label_name,
    source_idx = label_val
  )
}


#' Does a parcel belong to the surface it has just been found on?
#'
#' Nothing else in the package can answer this. A cortical label carries no
#' hemisphere in its own right -- the prefix in `lh_bankssts` comes from
#' whichever surface the vertices landed on, not from the lookup table -- so a
#' parcel whose voxels cross the midline is sampled onto *both* surfaces and
#' becomes two regions the parcellation never had. ggsegShen has one: 96.5% of
#' `Region_174`'s 826 voxels are left of the midline, and the right-hemisphere
#' region was built from the 3.5% that spill across.
#'
#' The answer is taken from what the lookup table *declares*, never inferred
#' from the voxels. A `hemi` column says it outright, as `type` does for
#' cortical/subcortical/cerebellar; failing that, the label's own name is read
#' with [detect_hemi()], which covers the `Left-`/`lh.`/`_L` spellings
#' parcellations already use. A label that declares nothing is left alone, so a
#' lookup table naming each structure once for both hemispheres keeps
#' producing `lh_` and `rh_` as it should.
#'
#' Declaring beats measuring here even though the volume knows: a voxel
#' majority is a guess made silently on every build, and a column is a fact the
#' atlas author can see and correct. [lut_classify_anatomy()] already sets this
#' precedent for `type`.
#'
#' @inheritParams lut_hemi
#' @param ct_row The label's lookup table row.
#' @param hemi Long hemisphere name of the surface being read.
#' @return `TRUE` to keep the parcel on this surface.
#' @noRd
label_belongs_to_hemi <- function(ct_row, label_name, hemi) {
  declared <- declared_hemi(ct_row, label_name)
  !declared %in% c("left", "right") || identical(declared, hemi)
}


#' The hemisphere a lookup table row declares, or `NA` if it declares none
#'
#' The name is read strictly here: a parcel is dropped from the surface it
#' does not belong to, so a loose match on the word "left" inside a bilateral
#' label would delete half of it.
#' @noRd
declared_hemi <- function(ct_row, label_name) {
  lut_hemi(ct_row, label_name, from_name = function(label_name) {
    embedded <- embedded_hemi_token(label_name)
    if (!is.na(embedded)) {
      return(embedded)
    }
    detect_hemi(label_name, strict = TRUE)
  })
}


#' Hemisphere from an `lh`/`rh` token in the middle of a label
#'
#' FreeSurfer's own cortical labels put it there -- `ctx-lh-superiorfrontal` --
#' and a wholebrain build from `aparc+aseg` is full of them, so
#' [detect_hemi()]'s prefix and suffix patterns miss the commonest declared
#' form the volume path sees.
#'
#' Separators are required on both sides. A bare substring search for `lh` or
#' `rh` assigns a hemisphere to any label that happens to contain those
#' letters -- `Entorhinal` reads as right -- and a bounded token cannot do
#' that.
#' @noRd
embedded_hemi_token <- function(label_name) {
  if (grepl("[-_. ]lh[-_. ]", label_name, ignore.case = TRUE)) {
    return("left")
  }
  if (grepl("[-_. ]rh[-_. ]", label_name, ignore.case = TRUE)) {
    return("right")
  }
  NA_character_
}


#' @noRd
wholebrain_project_to_surface <- function(
  input_volume,
  colortable,
  subject,
  projfrac,
  projfrac_range,
  registration,
  output_dir,
  verbose
) {
  surf_dir <- as.character(fs::path(output_dir, "surface_overlays"))
  mkdir(surf_dir)

  registration_args <- resolve_vol2surf_registration(registration, subject)
  write_registration_record(
    output_dir,
    registration,
    subject,
    registration_args
  )

  projection_volume <- write_projection_volume(
    input_volume,
    colortable$idx,
    surf_dir
  )

  all_data <- list()

  for (hemi_short in c("lh", "rh")) {
    hemi <- normalise_hemi(hemi_short) # nolint: object_usage_linter.
    overlay <- wholebrain_vol2surf_overlay(
      input_volume = projection_volume,
      hemi_short = hemi_short,
      subject = subject,
      projfrac = projfrac,
      projfrac_range = projfrac_range,
      registration_args = registration_args,
      surf_dir = surf_dir,
      verbose = verbose
    )
    overlay <- zero_unlisted_labels(overlay, colortable$idx)
    overlay <- mask_to_cortex(overlay, hemi_short, subject)

    n_before <- sum(overlay != 0L)
    overlay <- fill_surface_labels(overlay, hemi_short, subject)
    if (verbose) {
      wholebrain_log_hemi_coverage(hemi_short, n_before, overlay)
    }

    all_data[[hemi_short]] <- overlay_to_atlas_data(
      overlay,
      hemi_short,
      colortable,
      include_unknown = TRUE
    )
  }

  bind_rows(all_data)
}


#' Record which registration produced the surface overlays
#'
#' The projection is the step whose output cannot be judged by looking at
#' it: a volume registered the wrong way yields a displaced atlas that still
#' looks plausible. A plain-text sidecar beside the overlays keeps that
#' decision answerable later. It is deliberately not a cache entry, so it is
#' never stamped, reused as pipeline state, or read back by the pipeline.
#' @noRd
write_registration_record <- function(dir, registration, subject, args) {
  writeLines(
    c(
      paste("registration:", registration),
      paste("subject:", subject),
      if (!is.null(args$reg)) paste("reg:", args$reg),
      if (!is.null(args$srcsubject)) paste("srcsubject:", args$srcsubject),
      if (!is.null(args$regheader)) paste("regheader:", args$regheader),
      paste("ggseg.extra:", as.character(utils::packageVersion("ggseg.extra")))
    ),
    as.character(fs::path(dir, "registration.txt"))
  )
}


#' Set label ids that are missing from the lookup table to zero
#' @noRd
zero_unlisted_labels <- function(labels, keep_idx) {
  labels[!labels %in% keep_idx] <- 0L
  labels
}


#' Write the lookup-table-only copy of the volume, or return the input as is
#'
#' An MGZ without valid RAS information is written without it, so FreeSurfer
#' applies the same default geometry to the copy.
#' @noRd
write_projection_volume <- function(input_volume, keep_idx, output_dir) {
  if (grepl("\\.mgz$", input_volume, ignore.case = TRUE)) {
    rlang::check_installed(
      "freesurferformats",
      reason = "to rewrite FreeSurfer MGZ volumes"
    )
    mgh <- freesurferformats::read.fs.mgh(input_volume, with_header = TRUE)
    if (all(mgh$data %in% c(0L, keep_idx))) {
      return(input_volume)
    }
    vox2ras <- if (freesurferformats::mghheader.is.ras.valid(mgh$header)) {
      freesurferformats::mghheader.vox2ras(mgh$header)
    }
    output_file <- file.path(output_dir, "projection_volume.mgh")
    freesurferformats::write.fs.mgh(
      output_file,
      zero_unlisted_labels(mgh$data, keep_idx),
      vox2ras_matrix = vox2ras
    )
    return(output_file)
  }

  vol <- read_volume(input_volume, reorient = FALSE)
  label_array <- as.array(vol)
  if (all(label_array %in% c(0L, keep_idx))) {
    return(input_volume)
  }
  output_file <- file.path(output_dir, "projection_volume.nii")
  label_array <- zero_unlisted_labels(label_array, keep_idx)
  RNifti::writeNifti(
    nifti_with_source_geometry(label_array, input_volume, vol),
    output_file
  )
  output_file
}


#' Run mri_vol2surf for one hemisphere and read the resulting overlay
#' @noRd
wholebrain_vol2surf_overlay <- function(
  input_volume,
  hemi_short,
  subject,
  projfrac,
  projfrac_range,
  registration_args,
  surf_dir,
  verbose
) {
  output_mgz <- as.character(fs::path(
    surf_dir,
    paste0(hemi_short, "_overlay.nii.gz")
  ))

  mri_vol2surf(
    input_file = input_volume,
    output_file = output_mgz,
    hemisphere = hemi_short,
    projfrac = projfrac,
    projfrac_range = projfrac_range,
    reg = registration_args$reg,
    srcsubject = registration_args$srcsubject,
    regheader = registration_args$regheader,
    opts = paste("--interp nearest --trgsubject", shQuote(subject)),
    verbose = verbose
  )

  if (!file.exists(output_mgz)) {
    cli::cli_abort(c(
      "mri_vol2surf failed to produce output for {hemi_short}",
      "i" = "Expected: {.path {output_mgz}}",
      "i" = "Check that the volume is in the correct space (MNI152 or native)" # nolint
    ))
  }

  as.integer(c(RNifti::readNifti(output_mgz)))
}


#' Report labeled-vertex coverage for one hemisphere after label dilation
#' @noRd
wholebrain_log_hemi_coverage <- function(hemi_short, n_before, overlay) {
  # nolint start: object_usage_linter.
  n_after <- sum(overlay != 0L)
  n_total <- length(overlay)
  n_medial <- n_total - n_after
  pct <- sprintf(
    "%.0f%%",
    100 * n_after / n_total
  )
  # nolint end
  cli::cli_alert(
    "{hemi_short}: {n_before} -> {n_after} labeled vertices ({pct} cortex,
    {n_medial} medial wall)",
    wrap = TRUE
  )
  invisible(NULL)
}


# Step 2: Split labels ----

#' @noRd
wholebrain_resolve_split <- function(
  config,
  dirs,
  projection,
  cortical_labels = NULL,
  subcortical_labels = NULL,
  cerebellar_labels = NULL,
  white_matter_labels = NULL
) {
  files <- as.character(fs::path(dirs$base, "label_split.rds"))
  cached <- load_or_run_step(
    2L,
    config$steps,
    files,
    config$skip_existing,
    "Step 2 (Split labels)",
    signature = step_signature(config$input_volume, config$input_lut)
  )

  if (!cached$run) {
    if (config$verbose) {
      cli::cli_h2("Label classification")
      cli::cli_alert_success("Loaded existing label classification")
    }
    return(cached$data[["label_split.rds"]])
  }

  if (config$verbose) {
    cli::cli_h2("Label classification")
    cli::cli_progress_step(
      "Classifying cortical/subcortical/cerebellar labels"
    )
  }

  split <- wholebrain_classify_labels(
    atlas_data = projection$atlas_data,
    colortable = projection$colortable,
    min_vertices = config$min_vertices,
    cortical_labels = cortical_labels,
    subcortical_labels = subcortical_labels,
    cerebellar_labels = cerebellar_labels,
    white_matter_labels = white_matter_labels,
    verbose = config$verbose
  )

  save_cache_rds(dirs$base, label_split.rds = split)
  if (config$verbose) {
    cli::cli_progress_done()
  }

  split
}


#' Classify volume labels as cortical, subcortical, or cerebellar
#'
#' Classification priority:
#' 1. `cortical_labels`/`subcortical_labels`/`cerebellar_labels`/
#'    `white_matter_labels` function arguments (highest)
#' 2. `type` column on the colortable (`"cortical"`, `"subcortical"`,
#'    `"cerebellar"` or `"white_matter"`)
#' 3. Vertex-count heuristic: labels with >= `min_vertices` on the surface
#'    projection are cortical, the rest subcortical (lowest). It warns
#'    whenever it runs, because it measures a label's surface area rather
#'    than its depth.
#'
#' @param atlas_data Tibble from `wholebrain_project_to_surface()` with
#'   `source_label` and `vertices` columns.
#' @param colortable Colortable data.frame. If it has a `type` column with
#'   values `"cortical"` / `"subcortical"` / `"cerebellar"` /
#'   `"white_matter"`, that is used.
#' @param min_vertices Minimum vertex count on the surface projection for
#'   cortical classification, summed over every region sharing a label name.
#' @param cortical_labels Manual override: force these labels as cortical.
#' @param subcortical_labels Manual override: force these labels as subcortical.
#' @param cerebellar_labels Manual override: force these labels as cerebellar.
#' @param white_matter_labels Manual override: force these labels as white
#'   matter.
#' @param verbose Print classification summary.
#'
#' @return Named list with `cortical_labels`, `subcortical_labels`,
#'   `cerebellar_labels` and `white_matter_labels` (character vectors of
#'   source label names). White matter is kept apart from the three grey
#'   classes because it is the interior the mantle encloses: projected onto
#'   the surface alongside them it would fill the sulci the ribbon exists to
#'   show. Step 6 builds it as its own atlas instead, where nothing it
#'   encloses is being drawn.
#' @noRd
wholebrain_classify_labels <- function(
  atlas_data,
  min_vertices = 50L,
  verbose = FALSE,
  colortable = NULL,
  cortical_labels = NULL,
  subcortical_labels = NULL,
  cerebellar_labels = NULL,
  white_matter_labels = NULL
) {
  declared <- declared_context_labels(colortable)
  if (length(declared)) {
    colortable <- slice(colortable, which(!colortable$label %in% declared))
    # Keys on `source_label`: `label` already carries its hemisphere prefix.
    if (!is.null(atlas_data) && "source_label" %in% names(atlas_data)) {
      keep <- which(!atlas_data$source_label %in% declared)
      atlas_data <- slice(atlas_data, keep)
    }
  }

  prep <- classify_labels_inputs(atlas_data, colortable)
  vertex_counts <- prep$vertex_counts

  assigned <- classify_labels_assign(
    prep,
    colortable,
    cortical_labels,
    subcortical_labels,
    cerebellar_labels,
    white_matter_labels
  )
  classified_cortical <- assigned$cortical
  classified_subcortical <- assigned$subcortical
  classified_cerebellar <- assigned$cerebellar
  classified_white <- assigned$white_matter

  if (length(assigned$remaining) > 0) {
    auto <- classify_labels_auto(assigned, prep, min_vertices)
    classified_cortical <- c(classified_cortical, auto$cortical)
    classified_subcortical <- c(classified_subcortical, auto$subcortical)
  }

  if (verbose) {
    classify_labels_log_summary(
      classified_cortical,
      classified_subcortical,
      classified_cerebellar,
      classified_white,
      vertex_counts
    )
  }

  list(
    cortical_labels = classified_cortical,
    subcortical_labels = classified_subcortical,
    cerebellar_labels = classified_cerebellar,
    white_matter_labels = classified_white,
    context_labels = declared,
    vertex_counts = vertex_counts
  )
}


#' The labels a whole-brain lookup table declares as backdrop
#'
#' A row the author marked as context is not a region, so it is withheld
#' from classification rather than being sorted into one of the three
#' outputs. The declaration is the author's; the pipeline does not infer it
#' from the label's name.
#' @param colortable The loaded lookup table, or `NULL`.
#' @return Character vector of labels, empty when nothing is declared.
#' @noRd
declared_context_labels <- function(colortable) {
  if (is.null(colortable) || !nrow(colortable)) {
    return(character(0))
  }
  as.character(colortable$label[lut_is_context(colortable)])
}


#' Vertex counts and the full label universe used for classification
#' @noRd
classify_labels_inputs <- function(atlas_data, colortable) {
  parcels <- atlas_data[!is_context_region(atlas_data$source_label), ]
  vertex_counts <- tapply(
    vapply(parcels$vertices, length, integer(1)),
    parcels$source_label,
    sum
  )

  projected_labels <- names(vertex_counts)

  volume_labels <- if (!is.null(colortable)) colortable$label else character(0)
  all_labels <- union(projected_labels, volume_labels)

  list(
    vertex_counts = vertex_counts,
    projected_labels = projected_labels,
    all_labels = all_labels
  )
}


#' Assign labels from the manual overrides and the LUT `type` column
#'
#' @return List with the labels classified so far plus the still-unassigned
#'   `remaining` labels.
#' @noRd
classify_labels_assign <- function(
  prep,
  colortable,
  cortical_labels,
  subcortical_labels,
  cerebellar_labels,
  white_matter_labels = NULL
) {
  manual <- classify_labels_manual(
    prep$all_labels,
    cortical_labels,
    subcortical_labels,
    cerebellar_labels,
    white_matter_labels
  )
  classified_cortical <- manual$cortical
  classified_subcortical <- manual$subcortical
  classified_cerebellar <- manual$cerebellar

  remaining <- setdiff(
    prep$all_labels,
    c(
      classified_cortical,
      classified_subcortical,
      classified_cerebellar,
      manual$white_matter
    )
  )

  check_lut_type(colortable)
  classified_white <- manual$white_matter
  has_type <- !is.null(colortable) && "type" %in% names(colortable)
  if (has_type && length(remaining) > 0) {
    by_type <- classify_labels_by_type(colortable, remaining)
    classified_cortical <- c(classified_cortical, by_type$cortical)
    classified_subcortical <- c(classified_subcortical, by_type$subcortical)
    classified_cerebellar <- c(classified_cerebellar, by_type$cerebellar)
    classified_white <- c(classified_white, by_type$white_matter)
    remaining <- setdiff(
      remaining,
      c(
        classified_cortical,
        classified_subcortical,
        classified_cerebellar,
        classified_white
      )
    )
  }

  list(
    cortical = classified_cortical,
    subcortical = classified_subcortical,
    cerebellar = classified_cerebellar,
    white_matter = classified_white,
    remaining = remaining
  )
}


#' Classify the still-unassigned labels with the vertex-count heuristic
#'
#' The last resort: it measures how much surface a label covers, not where
#' the label sits, so a small cortical parcel is indistinguishable from a
#' deep structure. Warns unconditionally, because silently guessing this is
#' how atlases have shipped with half their parcels in the wrong table.
#' @noRd
classify_labels_auto <- function(assigned, prep, min_vertices) {
  vertex_counts <- prep$vertex_counts
  projected_remaining <- intersect(assigned$remaining, prep$projected_labels)
  volume_only <- setdiff(assigned$remaining, prep$projected_labels)

  warn_vertex_count_fallback(length(projected_remaining))
  warn_volume_only_subcortical(volume_only)

  auto_cortical <- projected_remaining[
    vertex_counts[projected_remaining] >= min_vertices
  ]
  auto_subcortical <- c(
    projected_remaining[vertex_counts[projected_remaining] < min_vertices],
    volume_only
  )

  list(cortical = auto_cortical, subcortical = auto_subcortical)
}


#' Say that labels absent from the surface were taken to be subcortical
#'
#' A label in the volume that reached no cortical vertex is put in the
#' subcortical bucket. That is a reasonable default -- a structure the
#' cortical surface does not see is usually deep -- but it is a default, not a
#' measurement, and it was applied in silence.
#'
#' Reported separately from the vertex-count fallback because the two are
#' different claims. That one says a label was sized and found small; this one
#' says a label was never measured at all. They were easy to confuse when only
#' the first was reported: a run that put nineteen labels in the subcortical
#' bucket while announcing fourteen vertex-count guesses left the other five
#' unaccounted for.
#' @noRd
warn_volume_only_subcortical <- function(volume_only) {
  if (length(volume_only) == 0L) {
    return(invisible(NULL))
  }
  cli::cli_warn(
    c(
      "{length(volume_only)} label{?s} {?is/are} in the volume but not on the
      cortical surface, and {?was/were} taken to be subcortical.",
      "x" = "Assumed subcortical: {.val {volume_only}}",
      "i" = "Nothing measured these; a structure the cortical surface does
      not reach is usually deep, but declare them with a {.field type} column
      if any is not."
    ),
    wrap = TRUE
  )
  invisible(NULL)
}


#' Warn that labels were classified by size rather than by anatomy
#' @noRd
warn_vertex_count_fallback <- function(n) {
  if (n == 0L) {
    return(invisible(NULL))
  }
  cli::cli_warn(
    c(
      "Classified {n} label{?s} by surface vertex count, not by anatomy.",
      "!" = "The vertex count measures how much surface a label covers, so a
      small cortical parcel and a deep structure look the same to it.",
      "i" = "Declare the labels instead: {.fn lut_classify_anatomy} fills in
      a {.field type} column from FreeSurfer's {.field aparc+aseg}, or pass
      {.code force_type = list(cortical = , subcortical = , cerebellar = )}."
    ),
    wrap = TRUE
  )
  invisible(NULL)
}


#' Apply explicit cortical/subcortical/cerebellar/white-matter overrides
#'
#' Returns the labels matched by the manual override vectors. Warns about
#' subcortical labels that are not present in the data.
#' @noRd
classify_labels_manual <- function(
  all_labels,
  cortical_labels,
  subcortical_labels,
  cerebellar_labels,
  white_matter_labels = NULL
) {
  requested <- list(
    cortical = cortical_labels,
    subcortical = subcortical_labels,
    cerebellar = cerebellar_labels,
    white_matter = white_matter_labels
  )

  warn_unmatched_overrides(requested, all_labels)

  lapply(requested, function(labels) {
    if (is.null(labels)) character(0) else intersect(labels, all_labels)
  })
}


#' Say which manually classified labels the atlas does not have
#'
#' An override names labels the caller knows better than the pipeline does.
#' One that matches nothing is almost always a typo or a spelling from another
#' parcellation, and `intersect()` drops it without a word -- so the label the
#' caller meant is never overridden and goes to automatic classification
#' instead. The override does not fail; it is quietly replaced by a guess,
#' which is worse than being refused.
#'
#' Every override argument is checked through one path. Near-identical
#' branches are how only `subcortical_labels` came to be checked: the other
#' two were written by copying the branch that did the work and dropping the
#' part that validates.
#'
#' @param requested Named list of the override arguments, `NULL` where not
#'   supplied.
#' @param all_labels Every label the volume and the projection have between
#'   them.
#' @noRd
warn_unmatched_overrides <- function(requested, all_labels) {
  unmatched <- lapply(requested, setdiff, y = all_labels)
  unmatched <- unmatched[lengths(unmatched) > 0L]
  if (length(unmatched) == 0L) {
    return(invisible(NULL))
  }

  bullets <- vapply(
    names(unmatched),
    function(group) {
      cli::format_inline(
        "{.arg {paste0(group, '_labels')}}: {.val {unmatched[[group]]}}"
      )
    },
    character(1),
    USE.NAMES = FALSE
  )
  total <- sum(lengths(unmatched)) # nolint: object_usage_linter.

  cli::cli_warn(
    c(
      "{total} manually classified label{?s} {?is/are} not in this atlas, so
      {?that override/those overrides} had no effect.",
      stats::setNames(bullets, rep("x", length(bullets))),
      "i" = "Check the spelling against the lookup table. A label named here
      that the atlas does not have leaves the one you meant to be classified
      automatically instead."
    ),
    wrap = TRUE
  )
  invisible(NULL)
}


#' Classify the still-unassigned labels using the LUT `type` column
#' @noRd
classify_labels_by_type <- function(colortable, remaining) {
  of_type <- function(type) {
    intersect(remaining, colortable$label[colortable$type == type])
  }
  list(
    cortical = of_type("cortical"),
    subcortical = of_type("subcortical"),
    cerebellar = of_type("cerebellar"),
    white_matter = of_type("white_matter")
  )
}


#' Print the cortical/subcortical/cerebellar classification summary
#' @noRd
classify_labels_log_summary <- function(
  classified_cortical,
  classified_subcortical,
  classified_cerebellar,
  classified_white,
  vertex_counts
) {
  cli::cli_alert_info(
    "{length(classified_cortical)} cortical,
    {length(classified_subcortical)} subcortical,
    {length(classified_cerebellar)} cerebellar labels",
    wrap = TRUE
  )
  if (length(classified_white) > 0) {
    cli::cli_alert_info(
      "{length(classified_white)} white matter label{?s}:
      {.val {classified_white}}",
      wrap = TRUE
    )
  }
  if (length(classified_subcortical) > 0) {
    # nolint start: object_usage_linter.
    sub_info <- paste(
      classified_subcortical,
      paste0("(", vertex_counts[classified_subcortical], "v)"),
      collapse = ", "
    )
    # nolint end
    cli::cli_alert("Subcortical: {sub_info}")
  }
  if (length(classified_cerebellar) > 0) {
    # nolint start: object_usage_linter.
    cer_info <- paste(
      classified_cerebellar,
      paste0("(", vertex_counts[classified_cerebellar], "v)"),
      collapse = ", "
    )
    # nolint end
    cli::cli_alert("Cerebellar: {cer_info}")
  }
  invisible(NULL)
}


# Step 2.5: Refine cortical projection ----

#' Keep only cortical labels in the surface projection and re-fill
#'
#' When projecting a combined volume, subcortical voxels near the cortical
#' surface can "steal" vertices that should be cortical. This function reloads
#' the raw vol2surf overlays, zeros every label that is not in the cortical
#' lookup table (subcortical, cerebellar, and unlisted ids), and re-runs
#' fill_surface_labels so dilation only spreads cortical labels.
#'
#' @param config Pipeline config.
#' @param dirs Pipeline directory structure.
#' @param projection Original projection from step 1 (needs `colortable`).
#' @param split Classification result from step 2 (needs `subcortical_labels`).
#' @return A list with `atlas_data` (refined) and `colortable` (unchanged).
#' @noRd
# nolint next: object_length_linter.
wholebrain_refine_cortical_projection <- function(
  config,
  dirs,
  projection,
  split
) {
  colortable <- projection$colortable[
    projection$colortable$label %in% split$cortical_labels,
  ]
  if (nrow(colortable) == nrow(projection$colortable)) {
    report_projection_losses(colortable, projection$atlas_data)
    return(projection)
  }

  surf_dir <- as.character(fs::path(dirs$base, "surface_overlays"))
  atlas_data <- refine_cortical_overlays(config, surf_dir, colortable)
  report_projection_losses(colortable, atlas_data)

  list(
    atlas_data = atlas_data,
    colortable = colortable
  )
}


#' Say which declared cortical labels the surface projection did not deliver
#'
#' Projecting a volume onto a surface is lossy in two ways that both read as
#' success. A parcel can land on no vertex at all, and it then has no row in
#' `atlas_data` and no row in the finished atlas -- the region count is simply
#' lower than the lookup table, with nothing saying which parcels went or
#' that any did. And a parcel whose voxels cross the midline can land on both
#' surfaces, and each fragment becomes a region of its own, so one entry in
#' the lookup table turns into `lh_` and `rh_` parcels that the parcellation
#' never had.
#'
#' Neither is reported anywhere else, and neither is necessarily wrong:
#' a lookup table that names a structure once for both hemispheres is
#' *supposed* to produce `lh_` and `rh_`, and a label the parcellation put
#' outside the cortical ribbon has nowhere on the surface to go. So this
#' reports rather than aborts, and names what it found so the numbers can be
#' checked against the parcellation.
#'
#' The both-hemispheres report is only worth making for a parcellation that
#' gives each hemisphere its own entry, where a label on both surfaces is a
#' label in the wrong place. Whether this is such a parcellation is read off
#' the labels themselves -- whether most of them came back on one surface
#' only -- rather than configured, so a bilateral lookup table stays quiet
#' instead of listing every label it has.
#'
#' @param colortable The cortical rows of the lookup table: what was asked
#'   for.
#' @param atlas_data The projected surface data: what arrived.
#' @noRd
report_projection_losses <- function(colortable, atlas_data) {
  arrived <- atlas_data[atlas_data$source_label %in% colortable$label, ]

  warn_unprojected_labels(
    setdiff(colortable$label, arrived$source_label)
  )
  warn_split_labels(arrived)
  invisible(NULL)
}


#' Warn that a declared cortical label reached no vertex on either surface
#' @noRd
warn_unprojected_labels <- function(missing) {
  if (length(missing) == 0L) {
    return(invisible(NULL))
  }
  cli::cli_warn(
    c(
      "{length(missing)} cortical label{?s} reached no surface vertex and
      {?is/are} not in the atlas.",
      "x" = "Dropped: {.val {missing}}",
      "i" = "A label the parcellation placed off the cortical ribbon -
      in white matter or a subcortical structure - has nowhere on the
      surface to land. Check these are meant to be cortical."
    ),
    wrap = TRUE
  )
}


#' Warn that a cortical label landed on both surfaces in a one-sided atlas
#' @noRd
warn_split_labels <- function(arrived) {
  sides <- split(arrived, arrived$source_label)
  hemis <- vapply(sides, function(rows) length(unique(rows$hemi)), integer(1))
  if (length(hemis) == 0L || mean(hemis == 1L) <= 0.5) {
    return(invisible(NULL))
  }

  both <- names(hemis)[hemis > 1L]
  if (length(both) == 0L) {
    return(invisible(NULL))
  }

  # nolint next: object_usage_linter.
  splits <- describe_hemi_split(sides[both])
  cli::cli_warn(
    c(
      "{length(both)} cortical label{?s} landed on both surfaces, in an atlas
      whose labels are otherwise one hemisphere each.",
      "x" = "Split in two: {.val {both}}",
      "i" = "Each became a separate {.field lh_} and {.field rh_} region.
      Voxels crossing the midline project onto the far surface, so the
      smaller side is usually spill rather than anatomy: {.val {splits}}"
    ),
    wrap = TRUE
  )
}


#' Vertex counts per hemisphere, for a label that landed on both
#' @noRd
describe_hemi_split <- function(sides) {
  vapply(
    names(sides),
    function(label) {
      rows <- sides[[label]]
      counts <- vapply(rows$vertices, length, integer(1))
      short <- vapply(rows$hemi, hemi_to_short, character(1), USE.NAMES = FALSE)
      paste0(label, " ", paste0(short, " ", counts, collapse = " / "))
    },
    character(1),
    USE.NAMES = FALSE
  )
}


#' Re-fill both hemisphere overlays keeping only the cortical labels
#' @noRd
refine_cortical_overlays <- function(config, surf_dir, colortable) {
  if (config$verbose) {
    cli::cli_progress_step(
      "Refining cortical projection (keeping {nrow(colortable)} cortical
      labels on the surface)"
    )
  }

  all_data <- lapply(c("lh", "rh"), function(hemi_short) {
    overlay_file <- as.character(fs::path(
      surf_dir,
      paste0(hemi_short, "_overlay.nii.gz")
    ))
    if (!file.exists(overlay_file)) {
      cli::cli_abort(
        "Overlay file missing: {.path {overlay_file}}. Re-run step 1."
      )
    }
    overlay <- zero_unlisted_labels(
      as.integer(c(RNifti::readNifti(overlay_file))),
      colortable$idx
    )
    overlay <- mask_to_cortex(overlay, hemi_short, config$subject)
    overlay <- fill_surface_labels(overlay, hemi_short, config$subject)
    overlay_to_atlas_data(
      overlay,
      hemi_short,
      colortable,
      include_unknown = TRUE
    )
  })

  if (config$verbose) {
    cli::cli_progress_done()
  }

  bind_rows(all_data)
}


# Step 3: Run cortical pipeline ----

#' @noRd
wholebrain_run_cortical <- function(
  config,
  dirs,
  projection,
  split,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "Cortical pipeline ({length(split$cortical_labels)} regions)"
    )
  }

  prep <- wholebrain_cortical_inputs(config, dirs, projection, split, opts)

  step1 <- cortical_read_data(
    prep$config,
    prep$dirs,
    prep$name,
    read_fn = function() prep$data,
    step_label = "Reading projected cortical data",
    cache_label = "Cortical step 1",
    # The data is the input here; the atlas name alone made the key constant.
    inputs = prep$data
  )

  hemisphere <- unique(prep$data$hemi)
  hemi_short <- vapply(
    hemisphere,
    hemi_to_short,
    character(1),
    USE.NAMES = FALSE
  )

  atlas <- cortical_project_and_build(
    components = step1$components,
    atlas_name = prep$name,
    hemisphere = hemi_short,
    views = prep$views,
    config = prep$config,
    dirs = prep$dirs,
    start_time = Sys.time()
  )

  atlas
}


#' Assemble the cortical sub-pipeline inputs (data, dirs, config, views)
#' @noRd
wholebrain_cortical_inputs <- function(config, dirs, projection, split, opts) {
  views <- opts$views
  if (is.null(views)) {
    views <- cortical_views()
  }
  check_cortical_views(views)

  source_label <- projection$atlas_data$source_label
  cortical_data <- projection$atlas_data[
    source_label %in% split$cortical_labels | is_context_region(source_label),
  ]
  cortical_data <- cortical_data[,
    c("hemi", "region", "label", "colour", "vertices")
  ]

  cortical_name <- paste0(config$atlas_name, "_cortical")
  cortical_dirs <- setup_atlas_dirs(
    dirs$base,
    atlas_name = "cortical",
    type = "cortical"
  )

  cortical_config <- validate_surface_config(
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage
  )

  list(
    data = cortical_data,
    name = cortical_name,
    dirs = cortical_dirs,
    config = cortical_config,
    views = views
  )
}


# Step 4: Run subcortical pipeline ----

#' The lookup table a sub-pipeline is handed
#'
#' Passed as a data frame rather than written to a LUT file. This table is the
#' pipeline handing itself its own input, and a file would refuse what a data
#' frame carries without complaint -- a label with a space in it, as the
#' Neuromorphometrics tables have.
#' @noRd
sub_pipeline_lut <- function(colortable) {
  columns <- c(
    "idx",
    "label",
    "R",
    "G",
    "B",
    "A",
    intersect("hemi", names(colortable)),
    # Dropping `context`/`display` here is what made the pipeline ignore
    # columns it was handed.
    intersect("context", names(colortable)),
    intersect("display", names(colortable))
  )
  lut <- as.data.frame(colortable[, columns, drop = FALSE])
  rownames(lut) <- NULL
  lut
}


#' @noRd
wholebrain_run_subcortical <- function(
  config,
  dirs,
  split,
  colortable,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "Subcortical pipeline ({length(split$subcortical_labels)} regions)"
    )
  }

  subcort_ct <- colortable[
    colortable$label %in% c(split$subcortical_labels, split$context_labels),
  ]

  subcort_ct <- fill_missing_rgb(subcort_ct, "subcort")
  subcort_ct <- reindex_reserved_subcort_idx(subcort_ct, config$verbose)
  subcort_lut <- sub_pipeline_lut(subcort_ct)

  cortical_idx <- colortable$idx[
    colortable$label %in% split$cortical_labels
  ]

  filtered_vol <- as.character(fs::path(dirs$base, "subcort_volume.nii.gz"))
  prepared <- wholebrain_prepare_subcortical_volume(
    input_volume = config$input_volume,
    subcortical_idx = subcort_ct$source_idx,
    cortical_idx = cortical_idx,
    output_file = filtered_vol,
    target_idx = subcort_ct$idx,
    silhouette = config$context$silhouette,
    cortex_subject = config$context$subject,
    verbose = config$verbose
  )
  subcort_lut <- declare_wholebrain_context(
    subcort_lut,
    prepared$context_idx
  )

  subcort_name <- paste0(config$atlas_name, "_subcortical")

  managed <- list(
    input_volume = filtered_vol,
    input_lut = subcort_lut,
    atlas_name = "subcortical",
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage,
    anatomical_space = config$anatomical_space
  )
  atlas <- do.call(
    create_subcortical_from_volume,
    c(managed, opts)
  )

  # ggseg.formats exports no set_atlas_name(); the property validates.
  atlas <- ggseg.formats::set_atlas_name(atlas, subcort_name)
  atlas
}


# Step 5: Run cerebellar pipeline ----

#' @noRd
wholebrain_run_cerebellar <- function(
  config,
  dirs,
  split,
  colortable,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "Cerebellar pipeline ({length(split$cerebellar_labels)} regions)"
    )
  }

  cer_ct <- colortable[
    colortable$label %in% split$cerebellar_labels,
  ]
  cer_ct <- fill_missing_rgb(cer_ct, "cerebellar")

  cer_lut <- sub_pipeline_lut(cer_ct)

  filtered_vol <- as.character(fs::path(dirs$base, "cerebellar_volume.nii.gz"))
  wholebrain_filter_volume(
    input_volume = config$input_volume,
    keep_idx = cer_ct$idx,
    output_file = filtered_vol
  )
  filtered_vol <- wholebrain_cerebellar_to_suit(filtered_vol, config, dirs)

  cer_name <- paste0(config$atlas_name, "_cerebellar")

  managed <- list(
    input_volume = filtered_vol,
    input_lut = cer_lut,
    atlas_name = cer_name,
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage
  )
  args <- c(managed, opts)
  do.call(create_cerebellar_from_volume, args)
}


# Step 6: Run white matter pipeline ----

#' Build the white matter labels into their own atlas
#'
#' White matter is kept out of the surface projection on purpose -- it is the
#' interior the cortical mantle encloses, so projecting it would fill the
#' sulci the ribbon exists to show. That argument is about drawing it
#' *alongside* the cortex, not about whether it can be drawn at all, and the
#' same volume already carries the labels. This runs them through the
#' subcortical machinery, which is what `create_white_matter_atlas()` wraps.
#' @noRd
wholebrain_run_white_matter <- function(
  config,
  dirs,
  split,
  colortable,
  opts = list()
) {
  if (config$verbose) {
    cli::cli_h2(
      "White matter pipeline ({length(split$white_matter_labels)} regions)"
    )
  }

  wm_ct <- colortable[
    colortable$label %in% c(split$white_matter_labels, split$context_labels),
  ]
  wm_ct <- fill_missing_rgb(wm_ct, "white matter")
  wm_ct <- reindex_reserved_subcort_idx(
    wm_ct,
    config$verbose,
    what = "white matter"
  )
  wm_lut <- sub_pipeline_lut(wm_ct)

  cortical_idx <- colortable$idx[
    colortable$label %in% split$cortical_labels
  ]

  # White matter floats worse than a nucleus does: it has no neighbours in
  # its own atlas to place it against, so it gets the same brain outline
  # step 4 draws behind the subcortical structures.
  filtered_vol <- as.character(
    fs::path(dirs$base, "white_matter_volume.nii.gz")
  )
  prepared <- wholebrain_prepare_subcortical_volume(
    input_volume = config$input_volume,
    subcortical_idx = wm_ct$source_idx,
    cortical_idx = cortical_idx,
    output_file = filtered_vol,
    target_idx = wm_ct$idx,
    silhouette = config$context$silhouette,
    cortex_subject = config$context$subject,
    verbose = config$verbose
  )
  wm_lut <- declare_wholebrain_context(wm_lut, prepared$context_idx)

  wm_name <- paste0(config$atlas_name, "_white_matter")

  managed <- list(
    input_volume = filtered_vol,
    input_lut = wm_lut,
    atlas_name = wm_name,
    output_dir = dirs$base,
    verbose = config$verbose,
    cleanup = FALSE,
    skip_existing = config$skip_existing,
    min_coverage = config$min_coverage,
    anatomical_space = config$anatomical_space
  )
  do.call(create_white_matter_atlas, c(managed, opts))
}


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
  carries <- !wants_aseg ||
    grid_carries_a_ribbon(
      input_volume,
      arr,
      cortical_idx,
      cortex_subject,
      verbose = verbose
    )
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
  verbose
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
    verbose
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
  verbose
) {
  solid <- cortex_mask_is_solid(cortical_mask, aseg, verbose)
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
