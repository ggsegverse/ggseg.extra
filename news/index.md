# Changelog

## ggseg.extra 1.9.9.9214

- The test covering a curated `display` no longer pins ggseg.formats’
  spelling of one. It asserts that the migration left the value where it
  found it, which is the property it was written for, so it holds
  whatever the bundled atlases publish

## ggseg.extra 1.9.9.9213

- A `region` declared in the lookup table is now used verbatim by every
  pipeline, as a declared `display` already was. Only the cortical
  pipeline honoured it before; the subcortical, whole-brain and
  hippocampal ones derived their own and discarded what the author wrote

- New
  [`derive_display()`](https://ggsegverse.github.io/ggseg.extra/reference/derive_display.md)
  fills `display` when the lookup table offers none: separators become
  spaces and the result is title-cased, so `7Networks_LH_Vis_1` reads
  `7Networks LH Vis 1`. A token already carrying a capital or a digit is
  left as the source wrote it, because title-casing `ROI` and `CA1`
  gives `Roi` and `Ca1`. A `display` given in the lookup table is still
  used verbatim, so an author’s own name always wins

- New
  [`migrate_atlas_names()`](https://ggsegverse.github.io/ggseg.extra/reference/migrate_atlas_names.md)
  rewrites `region` and an auto-derived `display` with the current
  derivations, for atlases built before them. `label` is never touched
  and the geometry is renamed in step, so `core` and the `sf` table
  cannot disagree. A curated `display` is left alone – `dk` keeps
  `banks of superior temporal sulcus`, which no derivation would produce

- [`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md)
  now drops tokens that say nothing about which structure a region is: a
  hemisphere left inside the name, and generic filler from a fixed list
  (`region`, `parcel`, `network`, `7networks`, `17networks`, `roi`).
  `7Networks_LH_Vis_1` gives `vis 1` rather than `7networks lh vis 1`,
  and `Region_134` gives `134`. Anatomy and nomenclature are untouched,
  so Mars keeps `ba` and CIT168 keeps `amy`. This restores `region`’s
  one job on the atlases whose names carried the hemisphere twice – it
  was grouping nothing there, because the two sides had different
  `region` values

## ggseg.extra 1.9.9.9212

- New
  [`atlas_view_remove_redundant()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_redundant.md)
  keeps a view only when it is the largest drawing of some region, so
  every region survives somewhere and no panel is kept for being busy.
  [`atlas_view_best_regions()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_best_regions.md)
  reports what each view wins without changing anything. The
  region-count rule it replaces drops the only legible view of a
  structure, and on a tract atlas, where no single view holds half the
  tracts, it drops every view.

## ggseg.extra 1.9.9.9211

- The scaffolded `render-readme` caller also watches `data/`, `R/` and
  `DESCRIPTION`, not just the README source. A README draws its figures
  from the atlas, so rebuilding the atlas changed the picture without
  touching the source and the workflow never fired.

## ggseg.extra 1.9.9.9209

- [`atlas_hex_logo()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_hex_logo.md)
  no longer scales the brain down to fit context from another
  hemisphere. A view selects one hemisphere’s regions, but context
  carries no hemisphere of its own, so a backdrop a whole view away was
  entering the bounding box.

## ggseg.extra 1.9.9.9208

- [`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md)
  no longer grows a sampled label into the vertices around it, so a
  vertex the volume says nothing about stays unclaimed and the backdrop
  reports where the source atlas stops. The growth is still on for the
  cerebellar pipeline, which it was written for.
- It skips labels the lookup table declares as context instead of
  renaming them, which had let a backdrop take the whole sheet
  anonymously.
- [`create_hippocampal_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_gifti.md)
  refuses a label file that is not at the unfolded sheet’s density;
  before, a coarser file built an atlas whose parcels were placed by raw
  index correspondence between two meshes.
- The hippocampal sheet is no longer a seventh pipeline step, so an
  existing `steps = 1:6` means what it always did; it is drawn when
  `hippocampal_opts` names a template.

## ggseg.extra 1.9.9.9207

- A hippocampal atlas tutorial, covering both creators, the template
  argument and why no transform is performed, the whole-brain step, and
  why fsaverage-space volumes are not supported.

## ggseg.extra 1.9.9.9206

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  gains `hippocampal_opts`: naming a `template` there draws the volume’s
  hippocampus on the HippUnfold unfolded sheet and returns it as the
  `hippocampal` element. It is not a fifth share of the label split –
  the hippocampus keeps the type the classifier gave it and is drawn a
  second way – so the step reads the whole volume and runs only when
  asked.

## ggseg.extra 1.9.9.9205

- [`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md)
  builds a `hippocampal` atlas by sampling a labelled volume at the
  HippUnfold surface, so a parcellation never drawn on the hippocampus
  can be put on the unfolded sheet.
  [`hippunfold_templates()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_templates.md)
  names the template spaces it accepts and
  [`hippunfold_surface_path()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_surface_path.md)
  gives their surfaces; because HippUnfold publishes every template in
  one vertex order, a volume is sampled in its own space and no
  registration is performed.
- [`create_hippocampal_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_gifti.md)
  builds a `hippocampal` atlas from HippUnfold `.label.gii` files,
  projected onto the bundled HippUnfold unfolded surface
  ([`hippunfold_flatmap_path()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_flatmap_path.md));
  needs ggseg.formats 0.0.4.9076.
- The flatmap projection no longer errors on a sheet that fills its own
  convex hull.

## ggseg.extra 1.9.9.9204

- [`use_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/use_atlas_github_actions.md)
  also writes an `export-python-atlas` caller, which exports the
  package’s atlases to the parquet tables ggsegpy reads and attaches
  them to every release, so the Python data is built from exactly the R
  version it is tagged with.

## ggseg.extra 1.9.9.9203

- [`use_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/use_atlas_github_actions.md)
  also writes a `bootstrap` caller, which turns on GitHub Pages and
  fills in the repository’s About box. Settings do not copy when a
  repository is created from a template, so these were being set by
  hand.

## ggseg.extra 1.9.9.9202

- New
  [`atlas_hex_logo()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_hex_logo.md)
  renders an atlas package’s hex logo: the atlas in its own palette
  inside the ggsegverse brand hex, its contextual geometry drawn faintly
  behind so that sparse atlases still read as a brain, and the package
  name in Nelphim. New scaffolds get a `data-raw/create-hex-logo.R`
  calling it.

## ggseg.extra 1.9.9.9201

- [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  accepts a 4D probabilistic stack (one tract per slice along the fourth
  dimension); the new `prob_threshold` selects each tract’s voxels
  relative to its own peak, so overlapping tracts are no longer lost to
  a winner-takes-all label map. A 3D label map behaves as before.

## ggseg.extra 1.9.9.9200

- [`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
  scaffolds say “ggsegverse” with a title-cased atlas name, start at
  `0.0.0.9000` with a development-version NEWS entry, floor
  `ggseg.formats`, `ggseg` and `ggseg3d` at the versions on main, name
  the first `usethis.description` author as the LICENSE copyright
  holder, and offer
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  and a tuned whole-brain recipe in `data-raw/create-atlas.R`.

## ggseg.extra 1.9.9.9199

- A cortical parcel whose triangles face none of the four cameras (the
  frontal-pole parcel of the 900-parcel Kong 2022 atlas) is no longer
  dropped: for the 2D polygons only it grows over neighbouring vertices,
  up to four rings, until a camera sees it. The vertex data and 3D
  rendering stay exact.

## ggseg.extra 1.9.9.9198

- With `context_opts = list(silhouette = "aseg")`, a volume on a grid
  coarser than 2 mm is resampled onto the `aseg` grid and takes its
  cortical ribbon outright; the mantle and ribbon-thickness tests no
  longer get a say on a grid that cannot carry a ribbon.

## ggseg.extra 1.9.9.9197

- Building a volumetric atlas warns when a parcel piece spans more than
  35% of the view’s backdrop outline, which is how an undeclared
  cortical-mask index reaches the atlas as a region.

## ggseg.extra 1.9.9.9196

- [`suit_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_deformation_field.md)
  no longer downloads anything; it errors naming the new
  [`suit_fetch_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_fetch_deformation_field.md)
  when the asset is not cached.

- [`suit_fetch_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_fetch_deformation_field.md)
  fetches the SUIT deformation field from a pinned upstream commit and
  verifies it against a recorded checksum.

## ggseg.extra 1.9.9.9192

- Deprecation warnings for renamed arguments no longer ask users to
  report a bug, and an explicit `labels = NULL` counts as not supplied.

## ggseg.extra 1.9.9.9188

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  gains a `cerebellar_space` argument.

- Passing `cerebellar_space` inside `cerebellar_opts` is deprecated.

## ggseg.extra 1.9.9.9187

First CRAN release, renamed and restructured from ‘ggsegExtra’. Every
pipeline now returns a single `ggseg_atlas` holding 2D polygons and 3D
meshes together, and geometry shaping has moved out of atlas creation
into post-creation verbs. Thirteen `create_*()` entry points cover
cortical, subcortical, cerebellar, whole-brain and white-matter tract
atlases.

### Breaking changes

- The package is `ggseg.extra`; the `ggsegExtra` name is gone.

- `ggseg.formats` moves from `Imports` to `Depends`. The re-exports are
  gone, so call
  [`atlas_view_keep()`](https://ggsegverse.github.io/ggseg.formats/reference/view_manipulation.html)
  and the like unqualified or via `ggseg.formats::`.

- Geometry shaping is no longer part of atlas creation. `dilate`,
  `smoothness`, `tolerance` and `smooth_refinements` are rejected by
  every `create_*()`; use
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md).

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  do one thing each; `keep` belongs to
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md).

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
  default to `method = "chaikin"`, which preserves sulci. Atlases
  smoothed with the old default want rebuilding; pass `method = "close"`
  for the previous behaviour.

- The `ggseg.extra.tolerance` and `ggseg.extra.smoothness` options and
  their `GGSEG_EXTRA_*` environment variables are removed.

- The lookup table decides what is drawn: an unlisted label is not
  drawn, a `context` value other than yes or no names a silhouette
  group, and in
  [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  nothing is recognised by id or name.

- The colour-table functions are named after lookup tables:
  [`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md),
  [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md),
  [`is_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/is_lut.md)
  and
  [`get_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/get_lut.md).
  The `*_ctab()` spellings are gone.

- [`sitrep()`](https://ggsegverse.github.io/ggseg.extra/reference/sitrep.md)
  replaces `setup_sitrep()`, and
  [`ggseg_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/ggseg_atlas_github_actions.md)
  replaces `atlas_github_actions()`.

- `labels` means atlas labels only. The regex selector of
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md),
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  and
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  is `pattern`.

- The integer-id arguments of
  [`subcortical_views()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_views.md)
  and
  [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  are `idx` and `replace_idx`;
  [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  routes labels through `force_type`, and
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  takes `exclude_idx`.

- [`aseg_subcortical_labels()`](https://ggsegverse.github.io/ggseg.extra/reference/aseg_subcortical_labels.md)
  is deprecated in favour of
  [`aseg_subcortical_idx()`](https://ggsegverse.github.io/ggseg.extra/reference/aseg_subcortical_idx.md),
  which returns integer `aseg` ids.

- The atlas type `wm` is renamed `white_matter`, following
  `ggseg.formats`.
  [`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  replaces the deprecated
  [`create_wm_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md);
  `type = "wm"` still works with a warning.

- The volumetric creators take `views`, built by
  [`subcortical_views()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_views.md).
  The `slabs` argument and
  [`subcortical_slabs()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_slabs.md)
  are deprecated.

- Related arguments are grouped into lists: `tube_opts`, and `labels`,
  `projection_opts`, `cortical_opts`, `subcortical_opts`,
  `cerebellar_opts` and `white_matter_opts` in
  [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md).

- [`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md)
  takes `input_volume` first, and
  [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  takes `breaks` second and `output_dir` last.

- [`mri_surf2surf_rereg()`](https://ggsegverse.github.io/ggseg.extra/reference/mri_surf2surf_rereg.md)
  takes `hemisphere` rather than `hemi`.

- `registration` means one thing across the package: `"mni152"`,
  `"header"`, or a path to a register.dat or LTA file.
  `registration = NULL` and `regheader` are gone.

- `breaks` replaces `n_bins` in
  [`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md),
  [`read_neuromaps_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_annotation.md)
  and
  [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md).

- [`read_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/read_tractography.md)
  returns `.trk` streamlines in RAS world millimetres, and
  [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  no longer accepts `coord_space = "voxel"` for tractography files.

- Cortical atlases built from MNI152 volumes must be rebuilt:
  [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  registers them with FreeSurfer’s `average/mni152.register.dat`.

- Subcortical and tract contours are traced from the projection matrix
  rather than a PNG of it
  ([\#139](https://github.com/ggsegverse/ggseg.extra/issues/139)).
  Earlier atlases need rebuilding, and `atlas_dilate(amount = )` and
  `atlas_smooth(smoothness = )` mean voxels.

- 2D geometry keeps its holes; every atlas built through
  `get_contours()` differs from one built before.

- The cortical `superior` view is taken from
  [`ggseg3d::camera_preset_to_position()`](https://ggsegverse.github.io/ggseg3d/reference/camera_preset_to_position.html),
  so a rebuilt cortical atlas carries different 2D geometry for that
  view.

- A sagittal context silhouette is projected across its slab rather than
  cut at one plane, at a coverage share set by
  `getOption("ggseg.extra.context_projection_fraction", 0.35)`.

- A tract atlas keeps the source volume’s world coordinates instead of
  being translated onto the tracts’ collective centroid.

- The subcortical pipeline has six steps and the tract pipeline four,
  and `steps` is bounds-checked.

- `skip_existing` defaults to `FALSE`, and every reuse is reported by
  step.

- Cerebellar region names come from
  [`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md),
  which strips `vermis` and `midline` alongside `left` and `right`.
  `label` is unchanged.

- The cerebellar flatmap gets a `cerebellum` backdrop and perimeter
  regions are no longer inflated to the flatmap edge, so rebuilding
  changes geometry.

- Every cortical atlas keeps its `unknown` medial wall as grey context:
  no `core` row, no palette entry, no 3D vertices.

- The cortical creators have no `method`, `snapshot_dim` or `steps`
  arguments.

- `ggseg_atlas_repos()`, `install_ggseg_atlas()` and
  `install_ggseg_atlas_all()` are removed; installing atlases is
  ‘ggsegverse’s job.
  [`convert_legacy_brain_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/convert_legacy_brain_atlas.html)
  moves to ’ggseg.formats’ and is re-exported.

- The dependency footprint is much lighter: `chromote`, `magick`,
  `htmlwidgets`, `rgdal`, `purrr`, `reticulate` and `tidyr` are gone,
  and `freesurfer`, `freesurferformats`, `ciftiTools`, `gifti`,
  `RNifti`, `Rvcg`, `terra`, `smoothr`, `princurve`, `rgl`, `neuromapr`,
  `ggseg` and `future` are Suggests.

- `region` is derived from the region’s identifier rather than copied
  from it; a lookup table declaring a `region` column is used as given.

- The core display column is `display`, following `ggseg.formats`.

- `hemi` is `"left"`, `"right"` or `"midline"` only. The vermis is
  `"midline"`; `"vermis"` and `"middle"` are still read as input.

### New features

- Cerebellar atlases are a first-class type, with SUIT flatmap polygons
  for 2D and per-region meshes for 3D.
  [`create_cerebellar_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_gifti.md),
  [`create_cerebellar_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_annotation.md)
  and
  [`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md)
  build them, and
  [`read_suit_parcellation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_suit_parcellation.md)
  reads SUIT-format GIFTI labels. Deep nuclei with no SUIT vertices get
  their own meshes and a coronal `nuclei` view.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  builds cortical, subcortical, cerebellar and white-matter sub-atlases
  from a single volumetric parcellation, classifying each label from the
  lookup table and reporting what it had to infer. `steps` selects which
  to build.

- [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  builds a tract atlas from `.trk`/`.tck` files or coordinate matrices,
  and
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  from a volumetric tract label map via principal-curve centerlines.
  Both produce 3D tubes and 2D slice projections, and take
  `coord_space`.

- [`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  builds a white-matter atlas from a label volume.

- [`create_cortical_from_cifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_cifti.md)
  and
  [`read_cifti_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_annotation.md)
  read CIFTI dense label files, and
  [`read_cifti_subcortical()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_subcortical.md)
  extracts a CIFTI file’s subcortical voxels into a NIfTI volume plus
  colour table
  ([\#85](https://github.com/ggsegverse/ggseg.extra/issues/85)).

- [`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md),
  [`read_neuromaps_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_annotation.md)
  and
  [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  build atlases from neuromaps surface and volume annotations, binning
  continuous maps into regions.

- The cortical pipeline projects inflated mesh triangles straight to 2D
  polygons: creation takes about five seconds rather than minutes,
  boundary triangles are split along edge midpoints, and the geometry
  carries no rasterisation staircase.

- A cortical parcellation covering only part of the mantle gets the rest
  as an `lh_cortex`/`rh_cortex` silhouette to sit on
  ([\#285](https://github.com/ggsegverse/ggseg.extra/issues/285)); a
  sparse cerebellar parcellation gets a single `cerebellum` backdrop.

- [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
  simplifies and smooths in one call against a stated vertex budget
  ([\#186](https://github.com/ggsegverse/ggseg.extra/issues/186)), and
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  grows or shrinks region geometry on a finished atlas.

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  gains `method` – `"close"`, `"chaikin"`, `"ksmooth"`, `"spline"` and
  `"arc"` – a `smoothness` strength on one 0-1 scale, and
  `vertex_budget`. `"arc"` windows by distance along the outline in the
  atlas’s own units, and is the only method that reaches a small, finely
  traced structure.

- [`atlas_view_remove_empty()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_empty.md)
  drops views that draw no region at all, and
  [`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md)
  drops the views a build left nearly empty;
  [`atlas_view_region_counts()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_region_counts.md)
  reports the counts.

- [`upgrade_atlas_package()`](https://ggsegverse.github.io/ggseg.extra/reference/upgrade_atlas_package.md)
  rewrites the atlases a package ships through the current
  `ggseg.formats` object and schema, recomputing nothing.
  `repair = TRUE` additionally runs the migration verbs on an atlas the
  constructor refuses.

- [`read_surface_mesh()`](https://ggsegverse.github.io/ggseg.extra/reference/read_surface_mesh.md)
  reads a FreeSurfer binary surface or a surface GIFTI into a mesh
  carrying a
  [`ggseg.formats::mesh_space()`](https://ggsegverse.github.io/ggseg.formats/reference/mesh_space.html),
  converting the face index base rather than assuming it.

- [`read_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_volume.md)
  is exported, so a build script can see a volume in the same
  orientation the pipelines do.

- The readers are exported:
  [`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md),
  [`read_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/read_tractography.md),
  [`read_annotation_data()`](https://ggsegverse.github.io/ggseg.extra/reference/read_annotation_data.md),
  [`read_cifti_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_annotation.md),
  [`read_cifti_subcortical()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_subcortical.md),
  [`read_gifti_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_gifti_annotation.md),
  [`read_neuromaps_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_annotation.md),
  [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  and
  [`read_suit_parcellation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_suit_parcellation.md).

- A lookup table can declare `type`, `hemi` and `context` columns, which
  the creators honour rather than guessing, and
  [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md)/[`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md)
  carry them through a FreeSurfer-readable round trip.
  [`lut_types()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_types.md)
  lists the values `type` takes.

- [`lut_classify_anatomy()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_classify_anatomy.md)
  fills a lookup table’s `type` column by resampling FreeSurfer’s
  `aparc+aseg` onto the volume’s grid,
  [`lut_generate_colors()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_generate_colors.md)
  builds a palette for a names-only table, and
  [`lut_add()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_add.md)
  and
  [`lut_combine()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_combine.md)
  append and merge tables.

- [`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md)
  is exported: the rule the pipelines use to fill an atlas’s `region`
  column from its labels.

- [`context_pattern()`](https://ggsegverse.github.io/ggseg.extra/reference/context_pattern.md)
  gives the label pattern matching an atlas’s context, and the geometry
  verbs accept a function as `pattern` or `exclude`, so
  `exclude = context_pattern` works mid-pipe.

- [`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)
  reports how many polygon vertices each region carries, and
  `vertex_size_limits` filters finished 2D polygons by vertex count.

- [`subcortical_views()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_views.md)
  builds a view table from the bounding box of a set of labels, and
  `create_subcortical_from_volume(views = )` accepts it directly. The
  defaults tile the atlas’s own labels rather than a 256-cube.

- [`coregister_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/coregister_volume.md)
  aligns an atlas volume to a FreeSurfer subject’s T1 grid,
  [`project_volume_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/project_volume_anatomical.md)
  resamples labels onto the target `aparc+aseg` grid, and
  [`prepare_subcortical_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_anatomical.md)
  chains both.

- [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  embeds an FSL-MNI152 parcellation into a subject’s `aseg`, and
  [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  accepts its output directly as `input_volume`.

- [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md),
  [`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  and
  [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  take `anatomical_space`, recording the coordinate space an atlas lands
  in so
  [`ggseg3d::add_atlas()`](https://ggsegverse.github.io/ggseg3d/reference/add_atlas.html)
  can check two atlases against each other.

- `create_wholebrain_from_volume(cerebellar_opts = list(cerebellar_space = ))`
  transforms an MNI cerebellar volume with the matching SUIT deformation
  field, and `context_opts = list(silhouette = "aseg")` substitutes
  FreeSurfer’s gyrified ribbon for the parcellation’s own cortical
  labels.

- [`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
  scaffolds an atlas package from the ggseg-atlas-template repository,
  falling back to a bundled template when offline.
  [`use_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/use_atlas_github_actions.md)
  adds the shared workflows as caller stubs, and
  [`ggseg_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/ggseg_atlas_github_actions.md)
  lists what is available.

- [`sitrep()`](https://ggsegverse.github.io/ggseg.extra/reference/sitrep.md)
  reports whether each pipeline is ready to run, and
  [`clear_atlas_cache()`](https://ggsegverse.github.io/ggseg.extra/reference/clear_atlas_cache.md)
  removes build intermediates, refusing a directory holding files this
  package did not write.

- Verbosity has three levels, resolved from an argument, the
  `ggseg.extra.verbose` option or `GGSEG_EXTRA_VERBOSE`, with
  [`get_verbose()`](https://ggsegverse.github.io/ggseg.extra/reference/get_verbose.md)
  and
  [`as_verbosity()`](https://ggsegverse.github.io/ggseg.extra/reference/as_verbosity.md)
  as accessors. `cleanup` and `output_dir` resolve the same way.

- Pipeline intermediates are cached per step against a signature of the
  package version, cache format and the step’s own resolved inputs, so a
  changed volume, lookup table or parameter recomputes instead of
  reusing the previous run.

- Volumetric and tract builds parallelise through `furrr`: on eight
  cores
  [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  goes from 337s to 171s with four workers.

- `decimate` reduces per-region 3D mesh vertex counts across all
  creators.

- The `atlas_*` verbs from ggseg.formats are re-exported, along with
  [`ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/ggseg_atlas.html)
  and
  [`is_ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/is_ggseg_atlas.html)
  ([\#186](https://github.com/ggsegverse/ggseg.extra/issues/186)).

- Every `create_*()` takes `min_coverage`: an atlas whose 2D geometry
  covers less than 80% of its `core` labels warns and names the labels
  with no shape.

- The flatmap projection is no longer cerebellum-specific: the surface
  path, backdrop label and small-area thresholds are supplied by the
  caller.

- Data loss is reported whatever the verbosity – a structure that fails
  to tessellate, a degenerate centerline, a label dropped for too few
  voxels, a dropped cerebellar nucleus. `verbose` silences progress
  chatter only.

- Arguments are validated before the expensive work starts, with an
  invalid grouped list reported against the argument the caller passed,
  and
  [`rlang::check_dots_empty()`](https://rlang.r-lib.org/reference/check_dots_empty.html)
  catching misplaced arguments.

- Pipelines report their total run time, and the label-stamping loops
  make one pass over the volume rather than one per label (about 44x on
  a 400-parcel atlas, byte-identical output).

- [`?ggseg.extra`](https://ggsegverse.github.io/ggseg.extra/reference/ggseg.extra-package.md)
  states what these atlases are for: general anatomical guidance, not
  precision geometry for analysis. Six vignettes and nine tutorials
  cover every pipeline, including
  [`vignette("coordinate-frames")`](https://ggsegverse.github.io/ggseg.extra/articles/coordinate-frames.md)
  on which frame an atlas, its vertex indices and its mesh are each in.

### Bug fixes

- Subcortical 3D meshes are placed in the volume’s own world
  coordinates. Tessellation emits tkRAS, which permutes the axes for a
  volume in its own space and swaps left and right where the handedness
  differs.

- Volumes derived from a source that is not 1 mm keep their world
  coordinates; setting `pixdim<-` after the matrices displaced every
  structure by `(dim - 1) * voxel_size`.

- Atlases built from an MGZ volume are no longer mirrored or displaced:
  derived volumes carry the source affine rather than a default one, and
  the cortical silhouette splits at the volume’s own midline.

- [`read_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_volume.md)
  and `read_vox2ras()` treat a NIfTI header whose xform codes are both
  zero as carrying no affine, warning rather than mirroring an LAS
  volume.

- `read_vox2ras()` screens a singular affine on the `.mgz` branch, as it
  already did for `.nii`.

- `registration = "mni152"` refuses a right-handed volume, which that
  transform mirrors, in
  [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  and
  [`project_volume_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/project_volume_anatomical.md)
  as well as the whole-brain pipeline.

- `check_mni152_grid()` tests the tkregister frame `mni152.register.dat`
  was built for rather than voxel size, refuses a header declaring no
  affine, and catches the `LIA` order `mri_convert --conform` produces.
  The FSL 2 mm grayordinate grid is exact and no longer warns.

- The hemisphere contract is checked where atlases are built rather than
  where meshes happen to carry a `hemi` column, so a mirrored atlas
  aborts at creation.

- `tessellate_remap_label()` writes its isolated label back carrying the
  original affine, so an `.mgz` no longer loses every structure with a
  label id above 255.

- Every verb that takes an atlas from the user upgrades it at the
  boundary through
  [`ggseg.formats::as_ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/as_ggseg_atlas.html).

- `pattern` and `exclude` are honoured exactly: geometry an operation
  was not asked to touch comes back byte-identical, and slivers reopened
  by smoothing or simplifying go to a label the operation was asked to
  touch.

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  no longer multiplies an atlas’s vertex count, it and
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  close hairline gaps along shared boundaries while leaving genuine
  anatomical gaps open via `close_gaps`, and
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  preserves row order, which is draw order.

- [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  with a negative `amount` large enough to erode a region away warns
  naming the regions lost and removes them, so the result still
  validates.

- A view whose camera sits exactly on an axis is no longer turned ninety
  degrees from the others.

- Subcortical and tract 2D views are no longer upside down, mirrored or
  drawn in the wrong plane, and contours record that their y-axis points
  up.

- The grey outline behind a subcortical atlas sorts to the bottom layer
  in every view, and is no longer built from the atlas’s own parcels
  when their ids land between 1000 and 2999. Label ids colliding with
  the FreeSurfer indices the silhouette uses are moved onto free values.

- The default subcortical sagittal view is named for the hemisphere its
  structures are in, so a right-hemisphere-only atlas no longer gets a
  `sagittal_left` panel.

- A parcellation on a grid too coarse to carry a cortical ribbon is
  resampled onto the `aseg`’s grid rather than the `aseg` down to it.

- `mri_vol2vol` is given a transform FreeSurfer 8 accepts: the
  `mni152.register.dat` matrix is converted to an LTA against the
  volumes being registered.

- [`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md)
  keeps a `context` group name instead of flattening it to `TRUE`, reads
  a label containing a space as a single token, and no longer truncates
  label names to 29 characters.
  [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md)
  keeps the round trip lossless.

- A lookup table whose labels collide once made safe for filenames is
  rejected at validation, naming the clashing rows, rather than after
  the meshes are built.

- `display` holds the source’s own name for a region rather than a copy
  of the derived `region`, and survives the hand-off inside a
  whole-brain build.

- An atlas whose lookup table carries no colours ships no palette, and
  says so, instead of one the pipeline invented.

- A region named in `core` but absent from the geometry is dropped from
  `core`, `palette`, `meshes_df`, `vertices_df` and `vol_idx`, with the
  dropped labels named; a build left with nothing to draw aborts.

- Building an atlas warns when its vertex indices do not fit the vertex
  space its type implies.

- `lh` and `rh` are read as a hemisphere only as a prefix, a suffix, or
  a token between separators, so `Entorhinal` is no longer
  right-hemisphere.

- A lookup table declaring `hemi` as `mid` is read as midline rather
  than as undeclared.

- [`context_pattern()`](https://ggsegverse.github.io/ggseg.extra/reference/context_pattern.md)
  escapes its labels, and returns a pattern matching nothing rather than
  `"^$"` for an atlas with no context.

- Annotation files whose colour table already defines `unknown` no
  longer produce a duplicate label, and parcellations naming their
  medial wall are treated as context while parcels such as
  `medialorbitofrontal` stay regions.

- Contour extraction no longer crashes on empty or all-`NA` rasters,
  keeps the valid contours when only some are empty, and aborts naming
  `vertex_size_limits` when none yields a contour.

- [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  samples a volume of whole-number labels with nearest-neighbour
  interpolation instead of blending and binning it, and
  [`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md)
  honours `label_table` on the volume path and no longer aborts on tied
  values.

- [`create_cortical_from_labels()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_labels.md)
  and
  [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  keep region names when `input_lut` is a file path.

- [`read_cifti_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_annotation.md)
  and
  [`create_cortical_from_cifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_cifti.md)
  work on real CIFTI files, warn when a file carries subcortical voxels
  the cortical pipeline ignores
  ([\#85](https://github.com/ggsegverse/ggseg.extra/issues/85)), and
  warn on more than one label map.

- An atlas built from a `.nii.gz` without an `atlas_name` is named after
  the file, not `<name>_nii`.

- [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  converts the aseg through
  [`freesurfer::mri_convert()`](https://rdrr.io/pkg/freesurfer/man/mri_convert.html)
  ([\#118](https://github.com/ggsegverse/ggseg.extra/issues/118)) and
  reports a FreeSurfer step that produced nothing; paths containing
  spaces and region names containing `()` or `/` work throughout.

- [`project_volume_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/project_volume_anatomical.md)
  warns when `protect_cortex` removes a label entirely, naming the lost
  labels.

- FreeSurfer subprocesses run through processx: stderr and stdout both
  travel with a failure, chained as `Caused by error:` and classed
  `ggseg_extra_fs_command_error`, a command killed by a signal reports
  `128 + signal`, and `mri_info` geometry is parsed from stdout alone.

- A build with `cleanup = TRUE` cannot delete files an earlier build
  wrote, and `cleanup` no longer deletes a cache the next run needs.

- [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md),
  [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  and
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  return the atlas they built rather than `NULL`.

- [`sitrep()`](https://ggsegverse.github.io/ggseg.extra/reference/sitrep.md)
  no longer reports
  [`create_cortical_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_annotation.md)
  as needing FreeSurfer, and suggests installing neuromapr from CRAN.

- Suggested packages are checked before use in every path that needs
  them, and `ensure_fs_compatible_nifti()` falls through gracefully when
  a NIfTI header cannot be read.

- Boolean and verbosity options parse spelled-out strings consistently
  across the argument, option and environment-variable channels.

- The bundled atlas template generates a package that passes
  `R CMD check`, its workflow templates resolve dependencies against the
  ggsegverse r-universe, and
  [`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
  no longer copies the template’s own `.github/` directory or rewrites
  files under `.git`.

## ggseg.extra 1.6

### 1.6.0

- Removed rgdal dependency, replaced with sf/terra
  ([\#49](https://github.com/ggsegverse/ggseg.extra/issues/49),
  [\#59](https://github.com/ggsegverse/ggseg.extra/issues/59))
- Fixed r-universe API calls (JSON array format change)
- Fixed vignette build issues with conditional evaluation for suggested
  packages
- Replaced reticulate/kaleido with webshot2 for plotly screenshots
- Updated system setup vignette with new requirements
- Added documentation for parallel processing and progress bars
- Added note about freesurfer dev version requirement
- Updated CITATION to use bibentry()
- Updated pkgdown site with ggseg brand styling
- Fixed mris_label2annot example documentation

## ggseg.extra 1.5

### 1.5.33.003

- small bug fix that prevented calls to FreeSurfer
- Possibility to initiate new atlas project from the RStudio Project GUI

### ggseg.extra 1.5.33

- removes purrr dependency
- used ggseg [r-universe](https://ggsegverse.r-universe.dev/#builds) as
  install repo for install functions

### ggseg.extra 1.5.32

- non-standard columns in 3d atlas are retained in 2d atlas
- Freesurfer annotation file custom S3 class implemented
- progressbar for region snapshots

### ggseg.extra 1.5.3

- Added pipeline functions for:
  - creating ggseg3d-atlas from annotation files
  - creating ggseg3d-atlas from volumetric files
  - creating ggseg-atlas from cortical ggseg3d-atlas
  - creating ggseg-atlas from volumetric files
- Added a `NEWS.md` file to track changes to the package.
