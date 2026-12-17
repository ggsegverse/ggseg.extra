# Changelog

## ggseg.extra 1.9.9.9185

- The cortical pipelines no longer advise moving backdrop out of `core`.
  They construct an atlas that still holds it and call
  `mark_unknown_as_context()` a few lines later, so the advice was about
  an intermediate the caller never sees.

- New
  [`lut_types()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_types.md):
  the values a lookup table’s `type` column takes, derived from
  `ggseg.formats::atlas_types(from_volume = TRUE)` rather than listed.
  The lookup-tables tutorial prints it rather than spelling them out,
  having gone stale when `white_matter` was added. \# ggseg.extra
  1.9.9.9186

- `setup_atlas_dirs()` now creates only the working directories the
  pipeline for that type actually reads. A tract build made an empty
  `volumes/` that nothing has ever written to, and a cerebellar build
  made an empty `meshes/` while its deep nuclei went to `deep_meshes/`.

## ggseg.extra 1.9.9.9184

- The rename example in
  [`vignette("post-processing")`](https://ggsegverse.github.io/ggseg.extra/articles/post-processing.md)
  passes `match_on = "region"`. Without it the default matches `label`,
  and both calls did nothing.

## ggseg.extra 1.9.9.9183

- The whole-brain cortical step’s cache key no longer ignores its input.
  It was computed from the atlas name alone, so a changed volume or
  `min_vertices` reran the projection and then loaded the previous run’s
  cortical geometry. \# ggseg.extra 1.9.9.9182

- A tract rerun with `skip_existing = TRUE` and a different
  `coord_space` no longer returns the cache it was run to replace, and
  its projection snapshots are redrawn rather than kept from the old
  space.

## ggseg.extra 1.9.9.9181

- New tutorial, *Creating a brain mesh*: an atlas is regions, a mesh is
  the surface they are drawn on, and
  [`read_surface_mesh()`](https://ggsegverse.github.io/ggseg.extra/reference/read_surface_mesh.md)
  was the only function in its family with no narrative anywhere. Covers
  [`mesh_space()`](https://ggsegverse.github.io/ggseg.formats/reference/mesh_space.html),
  why `anatomical` and `vertex_space` decide whether a mesh is usable,
  and the `face_index_base` convention the ecosystem genuinely holds
  both sides of.

- [`read_surface_mesh()`](https://ggsegverse.github.io/ggseg.extra/reference/read_surface_mesh.md)’s
  documentation had the reader order backwards. It said FreeSurfer
  surfaces are read through `mris_convert` falling back to
  `freesurferformats`; the code does the reverse, and a FreeSurfer
  installation is not needed to read an ordinary surface.

- New vignette
  [`vignette("coordinate-frames")`](https://ggsegverse.github.io/ggseg.extra/articles/coordinate-frames.md):
  which surface an atlas’s vertex indices point into, what frame its own
  coordinates are in, and what frame a mesh is in are three different
  questions with three accessors. They share vocabulary – `suit` is a
  surface, never a space – and confusing them produces an atlas that
  looks right and is not.

## ggseg.extra 1.9.9.9180

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  gains step 6, which builds the white matter labels into their own
  atlas and returns it in `$white_matter`. The labels were already
  classified and then discarded. `force_type` and the lookup table’s
  `type` column both accept `white_matter`, `white_matter_opts` forwards
  to
  [`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md),
  and `steps = 1:5` skips the white matter.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  gains `anatomical_space`, and records it on both the subcortical and
  white matter atlases. One volume is in one space, so declaring it per
  sub-pipeline let the two halves of a single build disagree, and
  ggseg3d then refused to draw them together; setting it inside
  `subcortical_opts` or `white_matter_opts` is now an error.
  [`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  gains the same argument for standalone use.

- The whole-brain tutorial now runs. Every chunk was `eval: false`, so
  the page carried no computed output and an undefined variable had gone
  unnoticed; the Harvard-Oxford volume it needs is a public download
  rather than an FSL-only file, and CI builds the tutorial for real.

- `post-processing.Rmd` rebuilds atlases with
  [`set_atlas_core()`](https://ggsegverse.github.io/ggseg.formats/reference/set_atlas_core.html)
  and the `atlas_*()` verbs instead of
  [`ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/ggseg_atlas.html),
  which silently dropped `space` and `provenance`.

## ggseg.extra 1.9.9.9179

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)’s
  default has been `chaikin` since 1.9.9.9142. Its example and the
  vignettes still described `close` as the default and built advice on
  it; corrected, and the pre-compiled tutorials are re-knitted so their
  output is what the current code produces.

## ggseg.extra 1.9.9.9178

- Spelling failures fail `R CMD check`. `tests/spelling.R` ran with
  `error = FALSE` and this package has no `spelling.Rout.save`, so a
  misspelling was printed and the test passed.

## ggseg.extra 1.9.9.9177

- An interrupted rebuild no longer ships the previous run’s atlas. A
  step’s signature was written before the step ran, so output
  half-written over a previous successful run looked complete and
  current to the next run. The signature is now recorded when the output
  is written.
- [`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md)
  signs `input_lut`, so editing a region name or a colour rebuilds
  instead of shipping the previous labels.
- A cerebellar rebuild that finds no deep nuclei removes the previous
  run’s `deep_data.rds` instead of leaving it to be merged back in.

## ggseg.extra 1.9.9.9176

- Two tests passed `hemisphere` to
  [`ggseg3d::ggseg3d()`](https://ggsegverse.github.io/ggseg3d/reference/ggseg3d.html)
  for a tract and a subcortical atlas, where it is a formal of the
  cortical method only. ggseg3d 2.1.2.9029 made an argument the atlas
  type does not take an error instead of dropping it silently, so both
  now fail.

## ggseg.extra 1.9.9.9174

- `labels` now means atlas labels and nothing else. The regex selector
  of
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md),
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  and
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  is `pattern`; the integer ids of
  [`subcortical_views()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_views.md)
  and
  [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  are `idx`, and its `replace_labels` is `replace_idx`; the routing list
  of
  [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  is `force_type`;
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  takes `exclude_idx`. The old spellings still work with a deprecation
  warning, except `create_tract_from_volume(exclude)`, which had no
  callers.

- [`aseg_subcortical_labels()`](https://ggsegverse.github.io/ggseg.extra/reference/aseg_subcortical_labels.md)
  is
  [`aseg_subcortical_idx()`](https://ggsegverse.github.io/ggseg.extra/reference/aseg_subcortical_idx.md):
  it returns integer `aseg` ids. The old name is deprecated.

## ggseg.extra 1.9.9.9173

- [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  takes `anatomical_space`, so a subcortical atlas records the
  coordinate space it lands in and
  [`ggseg3d::add_atlas()`](https://ggsegverse.github.io/ggseg3d/reference/add_atlas.html)
  can check it against another atlas. `"mni152"` earns the conversion to
  MNI305 and `"mni305"` is recorded without touching coordinates, as in
  the tract pipeline; the default `NULL` leaves it unrecorded, so
  existing callers are unaffected. The transform is applied at assembly,
  downstream of the cached meshes, so a rebuild cannot double-apply it.

## ggseg.extra 1.9.9.9171

- A view whose camera sits exactly on an axis is no longer turned ninety
  degrees from the others. `compute_view_basis()` falls back to a
  substitute up vector when the camera is parallel to it, which happens
  only looking straight down, and the substitute put anterior-posterior
  up the screen while every other view ran it across. The superior panel
  of a rebuilt cortical atlas read as a different view entirely.

- A sagittal context silhouette is projected across its slab rather than
  cut at one plane, the way the structures drawn on it already were. One
  plane through a slab half a hemisphere thick crosses the cortical
  ribbon at a glancing angle and returns disconnected patches, which
  pruning then removes, leaving a view with structures and no brain
  behind them.

- That projection is a share, not a maximum: a voxel is drawn where
  cortex fills more than
  `getOption("ggseg.extra.context_projection_fraction", 0.35)` of the
  slab’s slices. A maximum fills every sulcus the slab passes through.
  Axial and coronal still draw one plane, which is already a closed
  outline.

- Cache format version 5: sagittal context snapshots built before this
  are wrong rather than old.

## ggseg.extra 1.9.9.9170

- A tract atlas keeps the source volume’s world coordinates. The
  pipeline used to translate every tract onto their collective centroid
  and discard the offset, which left each tract atlas in a frame of its
  own.
- Cache format version 4: cached tract intermediates hold centred
  centerlines, which this pipeline no longer translates back, so they
  must be rebuilt rather than reused.

## ggseg.extra 1.9.9.9169

- The cortical snapshot pipeline reads its viewpoints from
  [`ggseg3d::camera_preset_to_position()`](https://ggsegverse.github.io/ggseg3d/reference/camera_preset_to_position.html)
  instead of a local copy of the table. The `superior` viewpoint moves
  with it: ggseg3d stopped leaning it 20 degrees toward the hemisphere
  being shown, so an atlas rebuilt with a superior view will carry
  different 2D geometry.

## ggseg.extra 1.9.9.9168

- FreeSurfer subprocesses run through processx rather than
  [`system()`](https://rdrr.io/r/base/system.html) and
  [`system2()`](https://rdrr.io/r/base/system2.html). Quoting is
  unchanged; the extra `/bin/sh` and the stderr temporary file are gone.
- `mri_info` output is read from stdout alone. The two streams used to
  be interleaved before the matrix parser took the last four lines, so a
  warning printed after the matrix was read as geometry.
- A failing command reports its stdout as well as its stderr, and a tool
  that cannot be started names the command or volume instead of raising
  a C-level process error.
- A command killed by a signal still reports `128 + signal`.

## ggseg.extra 1.9.9.9167

- [`read_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_volume.md)
  is exported. The atlas pipelines compare voxel coordinates against
  what it returns, so a build script computing a bounding box has to see
  the volume in the same orientation; reading the file another way puts
  the box in a different frame and the geometry lands in the wrong
  place.

## ggseg.extra 1.9.9.9166

- The cortical view vocabulary has one owner instead of eight copies,
  and a test pins every exported `views` default to it. \# ggseg.extra
  1.9.9.9165

- [`context_pattern()`](https://ggsegverse.github.io/ggseg.extra/reference/context_pattern.md)
  builds its pattern with
  [`ggseg.formats::labels_to_pattern()`](https://ggsegverse.github.io/ggseg.formats/reference/labels_to_pattern.html)
  rather than escaping the labels itself. The local version did not
  escape a backslash, and for an atlas with no context it returned
  `"^$"`, which matches the empty string rather than nothing. \#
  ggseg.extra 1.9.9.9164

- A whole-brain build keeps the lookup table’s `display` names. The
  hand-off to the subcortical and cerebellar pipelines passed a fixed
  set of columns and `display` was not among them, so `lut_display()`
  fell back to a mechanical name and every curated name was lost without
  a word.

## ggseg.extra 1.9.9.9163

- A lookup table whose labels collide once they are made safe for
  filenames is rejected when the pipeline validates it, naming the rows
  that clash. The build used to finish the meshes and snapshots first
  and only then fail on duplicate labels.

## ggseg.extra 1.9.9.9162

- A missing RNifti is reported as a missing package.
  [`suit_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_deformation_field.md)
  read the downloaded header inside a
  [`tryCatch()`](https://rdrr.io/r/base/conditions.html) that could not
  tell an uninstalled RNifti from a malformed file, so it told the user
  to download again.
- An extraction that yields no valid contours aborts instead of warning
  and saving an empty cache, which a later step read back as an infinite
  bounding box. The message names `vertex_size_limits` as the usual
  cause.
- The
  [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  example asked for `vertex_size_limits = c(3e6, 3e7)`. Those count
  vertices per polygon, so it excluded every real region; it now shows
  `c(10, NA)`.

## ggseg.extra 1.9.9.9161

- A subcortical build converts a FreeSurfer-incompatible volume once,
  before the parallel fan-out. Each worker used to convert it to the
  same path, so they raced to write one file and a worker could read a
  half-written volume.
- A subcortical build that reruns step 2 because its inputs changed
  clears the per-label meshes first. `tessellate_label()` reuses those
  by filename when `skip_existing` is set, so a changed `decimate` or
  volume reran the step and handed back the previous run’s geometry. A
  step that reruns because nothing was cached keeps them, so an
  interrupted build still resumes.
- Cache signatures hash the projection and tube parameters that were
  actually resolved. They named `projection_opts` and `tube_opts`, which
  are argument names rather than config fields, so they hashed `NULL`:
  changing `projfrac`, `tube_radius` or any of their siblings reused the
  earlier step and returned an atlas built with the old value.

## ggseg.extra 1.9.9.9160

- The `wm` deprecation warnings name the version that deprecated them,
  1.9.9.9156, rather than ggseg.formats’ 0.1.0. They told users the
  change landed in a version this package never had.

## ggseg.extra 1.9.9.9159

- Drops 315 `skip_if_not_installed()` guards on packages `R CMD check`
  installs, and the versioned `freesurfer` guard the DESCRIPTION floor
  already names. The FreeSurfer CLI gate in `helper-fs.R` is untouched.

## ggseg.extra 1.9.9.9158

- `withr` moves from Suggests to Imports: `lta_from_register_dat()`
  calls [`withr::defer()`](https://withr.r-lib.org/reference/defer.html)
  at runtime, so a depends-only install could not convert a
  `register.dat`.
- Drops `vignettes/data-raw/`, 163 KB of `.annot` files that nothing
  reads, from the repository and the tarball.
- The bundled scaffold fallback follows ggseg-atlas-template#10: R \>=
  4.2.0, a `ggseg.formats` floor, and the sibling remotes the scaffold
  needs. Its 3D render test drops
  `skip_if_not_installed("ggseg.meshes")`, which guarded a call that
  never touches ggseg.meshes and so skipped in every generated package.

## ggseg.extra 1.9.9.9155

- Follows ggseg.formats in renaming the atlas type `wm` to
  `white_matter`.
  [`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  replaces
  [`create_wm_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md),
  which is deprecated, and `type = "wm"` is still accepted with a
  deprecation warning rather than aborting a build script.
- A LUT declaring `hemi` as `mid` is read as midline rather than as
  undeclared. `NA` is a legal `hemi`, so the value was dropped in
  silence where `ggseg.formats` would have repaired it.

### Bug fixes

- `check_mni152_grid()` now tests the tkregister frame
  `mni152.register.dat` was actually built for, instead of voxel size.
  It compares the composed scanner-to-tkreg transform and splits the
  difference into axis order (categorical, so refused – this now catches
  the `LIA` order `mri_convert --conform` produces, which was displaced
  by hundreds of millimetres in silence) and displacement in millimetres
  (silent below one voxel, warned about with the measured figure via
  `ggseg_extra_mni152_displacement_warning`, refused past about the
  width of a gyrus). Neither voxel size nor extent enters the transform,
  so the FSL 2 mm CIFTI grayordinate grid is exact and no longer warns
  at all, and the 1.6 mm grid is within one voxel.
- `read_vox2ras()` now screens a singular affine on the `.mgz` branch,
  as it already did for `.nii`. `load_tract_grid()` reads it directly,
  so an unreadable mgz header skipped the documented voxel-size fallback
  and reached [`solve()`](https://rdrr.io/r/base/solve.html) as a Lapack
  “system is exactly singular” error.

### Internal

- The “can this affine place anything” test is written once
  (`affine_is_invertible()`) rather than copied into both affine readers
  and kept in agreement by a comment.

## ggseg.extra 1.9.9.9151

### Bug fixes

- [`read_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_volume.md)
  and `read_vox2ras()` now treat a NIfTI header whose xform codes are
  both zero as carrying no affine: it warns and returns the native order
  rather than taking `RNifti`’s default “RAS” at face value, which
  mirrored an LAS volume stored that way.
- A whole-brain atlas built from an `.mgz` now splits its cortical
  silhouette at the volume’s own midline. The midline landed at voxel 1,
  so the atlas had no left-hemisphere backdrop.
- `check_mni152_grid()` refuses a volume whose header declares no affine
  at all, instead of passing it silently. Handedness is exactly what it
  needs and exactly what such a header does not state.
- [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  and
  [`project_volume_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/project_volume_anatomical.md)
  now refuse `registration = "mni152"` on a right-handed volume, which
  that transform mirrors. Only the whole-brain pipeline checked.
- The same refusal means `ggsegAicha/data-raw/make_subcortical.R`,
  `ggsegCIT168/data-raw/make_cit168.R` and
  `ggsegThalamus/data-raw/make_thalamus.R` now abort: their source
  volumes are right-handed, which is why `aicha_sub`, `cit168`,
  `thalamus_hcp` and `thalamus_thomas` shipped mirrored. They need a
  reorient onto the 1 mm LAS grid, not `registration = "header"`.
- The cerebellar `nuclei` view is projected from the reoriented volume;
  on an LAS or LPI volume the left and right nuclei were drawn on the
  wrong sides.
- The default subcortical sagittal slab is named for the hemisphere its
  structures are in. A right-hemisphere-only atlas got a `sagittal_left`
  panel.

## ggseg.extra 1.9.9.9150

### New features

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  gains `method = "arc"`, which windows by distance along the outline
  rather than between neighbouring vertices, and takes `span` in the
  atlas’s own units. The existing methods work at the scale of a voxel
  staircase and cannot touch a small structure traced at high fidelity:
  on `suit`’s deep nuclei, chaikin, ksmooth and spline were each
  visually identical to no smoothing at all, at every strength, and
  `vertex_budget = "free"` added sixteen times the vertices without
  changing the shape. `"arc"` moves vertices without adding any, and
  keeps a boundary two structures share.
- [`upgrade_atlas_package()`](https://ggsegverse.github.io/ggseg.extra/reference/upgrade_atlas_package.md)
  rewrites the atlases a package ships through the current
  `ggseg.formats` object and schema. Nothing is recomputed: no source
  volume is read and no geometry is touched, so it is not a rebuild.
  `repair = TRUE` additionally runs the migration verbs on an atlas the
  constructor refuses, which does change stored data and says so.
  Whether an atlas counts as repaired is decided by whether its contents
  changed, not by whether the constructor refused it, because
  `ggseg.formats` now repairs a legacy `hemi` spelling at the boundary.
  Without `repair = TRUE`, an atlas whose stored data would be rewritten
  is reported as failed, nothing is written, and the note names what
  would change.

### Bug fixes

- Every verb that takes an atlas from the user now upgrades it at the
  boundary through
  [`ggseg.formats::as_ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/as_ggseg_atlas.html).
  An atlas from a package built before ggseg.formats 3.0.0, or stamped
  with an older schema, was carried through the verbs as-is and handed
  back in the same stale representation.

- Volumes derived from a source that is not 1 mm keep their world
  coordinates. `pixdim<-` rescales the xforms already on an image rather
  than filling in missing voxel sizes, so setting it after the matrices
  multiplied a 2 mm affine by its voxel size twice and displaced every
  structure by `(dim - 1) * voxel_size`. The 1 mm test fixture made it
  invisible.

- Whole-brain atlases built from an MGZ volume are no longer mirrored or
  displaced.
  [`read_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_volume.md)
  returns a bare array for MGZ, so the derived volumes the pipeline
  writes were given a default affine instead of the source’s, and every
  mesh tessellated from them followed. NIfTI sources were unaffected and
  keep their own orientation and header codes.

- The hemisphere contract is checked where atlases are built, not just
  where meshes happen to carry a `hemi` column.
  `check_mesh_hemispheres()` was handed a frame that carries only
  `label` and `mesh`, so it read an absent column and passed every
  atlas, mirrored or not. Tract and cerebellar pipelines are covered
  too; a mirrored atlas now aborts at creation.

This section becomes the 2.0.0 release notes at submission. It is the
first CRAN release of ggseg.extra, the atlas-building package of the
ggsegverse, renamed and restructured from ‘ggsegExtra’ for the
ggsegverse 2.0 architecture. Every pipeline now returns a single
`ggseg_atlas` object holding 2D polygons and 3D meshes together, and
geometry shaping has moved out of atlas creation into cheap
post-creation verbs you can retune without rebuilding. Twelve
`create_*()` entry points cover cortical, subcortical, cerebellar,
whole-brain and white-matter tract atlases, built from FreeSurfer
annotations and labels, GIFTI, CIFTI, neuromaps, NIfTI/MGZ parcellation
volumes and tractography files.

### Breaking changes

- The package is `ggseg.extra`; the old `ggsegExtra` name is gone.

- `ggseg.formats` moves from `Imports` to `Depends`, so
  [`library(ggseg.extra)`](https://ggsegverse.github.io/ggseg.extra/)
  attaches the whole atlas vocabulary. The re-exports are gone with it,
  so
  [`ggseg.extra::atlas_view_keep()`](https://ggsegverse.github.io/ggseg.formats/reference/view_manipulation.html)
  and the like no longer resolve – call them unqualified, or as
  [`ggseg.formats::atlas_view_keep()`](https://ggsegverse.github.io/ggseg.formats/reference/view_manipulation.html).

- A label the lookup table does not list is not drawn. Declare a label
  to draw it.

- A `context` value other than yes or no names a group, and every row
  carrying that name is traced as one silhouette called after it.

- In
  [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  the lookup table decides what is a region and what is context; nothing
  is recognised by id or name. A row whose `context` column is `TRUE` is
  context. Mark the cortex with
  `lut$context <- grepl("Cortex", lut$label)`, and drop context you do
  not want with
  [`atlas_context_remove()`](https://ggsegverse.github.io/ggseg.formats/reference/region_manipulation.html).

- Geometry shaping is no longer part of atlas creation. `dilate`,
  `smoothness`, `tolerance` and `smooth_refinements` are rejected by
  every `create_*()`; use
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
  or
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  on the finished atlas.

- The `ggseg.extra.tolerance` and `ggseg.extra.smoothness` options and
  their `GGSEG_EXTRA_*` environment variables are removed.

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
  default to `method = "chaikin"`, which preserves sulci. **Atlases
  smoothed with the default want rebuilding**; pass `method = "close"`
  for the old behaviour.

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  do one thing each; `keep` belongs to
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md).

- [`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md)
  drops the views a build left nearly empty, counting what each view
  holds rather than naming views to remove.
  [`atlas_view_region_counts()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_region_counts.md)
  reports the counts.

- The colour-table functions are named after lookup tables:
  [`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md),
  [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md),
  [`is_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/is_lut.md)
  and
  [`get_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/get_lut.md).
  The `*_ctab()` spellings are removed.

- [`sitrep()`](https://ggsegverse.github.io/ggseg.extra/reference/sitrep.md)
  replaces `setup_sitrep()`, and
  [`ggseg_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/ggseg_atlas_github_actions.md)
  replaces `atlas_github_actions()`.

- The volumetric creators take `views`, and
  [`subcortical_views()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_views.md)
  builds the table: each row is one view of the built atlas, its `name`
  becoming the `view` that
  [`ggseg.formats::atlas_views()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_views.html)
  reports. The `slabs` spelling used during the 2.0 dev cycle is
  deprecated and still works.

- Related arguments are grouped into lists: `tube_opts` in
  [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md);
  `labels`, `projection_opts`, `cortical_opts`, `subcortical_opts` and
  `cerebellar_opts` in
  [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md).

- [`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md)
  takes `input_volume` first, and
  [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  takes `breaks` second and `output_dir` last.

- [`mri_surf2surf_rereg()`](https://ggsegverse.github.io/ggseg.extra/reference/mri_surf2surf_rereg.md)
  takes `hemisphere` rather than `hemi`.

- `registration` means one thing across the package: `"mni152"`,
  `"header"`, or a path to a register.dat or LTA file.
  `registration = NULL` and `regheader` are gone; pass
  `projection_opts = list(registration = )`.

- `breaks` replaces `n_bins` in
  [`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md),
  [`read_neuromaps_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_annotation.md)
  and
  [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md):
  a bin count, the edges, or a function returning them. Both hemispheres
  share one set of edges.

- [`read_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/read_tractography.md)
  returns `.trk` streamlines in RAS world millimetres and reads
  big-endian files.
  [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  no longer accepts `coord_space = "voxel"` for tractography files.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  registers MNI152 volumes with FreeSurfer’s
  `average/mni152.register.dat`. **Cortical atlases built from MNI152
  volumes must be rebuilt.**

- Subcortical and tract contours are traced from the projection matrix
  rather than from a PNG of it
  ([\#139](https://github.com/ggsegverse/ggseg.extra/issues/139)).
  **Atlases built with earlier versions need rebuilding**, and
  `atlas_dilate(amount = )` and `atlas_smooth(smoothness = )` now mean
  voxels rather than canvas pixels.

- The subcortical pipeline has six steps and the tract pipeline four,
  and `steps` is bounds-checked.

- `skip_existing` defaults to `FALSE`, and every reuse is reported
  naming the step.

- Cerebellar region names come from
  [`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md),
  which strips `vermis` and `midline` alongside `left` and `right`.
  Names change on the next rebuild; `label` is unchanged.

- The cerebellar flatmap gets a `cerebellum` backdrop, and perimeter
  regions are no longer inflated to the flatmap edge. Rebuilding changes
  geometry slightly.

- Every cortical atlas keeps its `unknown` medial wall as grey context:
  no `core` row, no palette entry, no 3D vertices.

- 2D geometry keeps its holes; `coords2sf()` assembles rings as exterior
  plus holes. Every atlas built through `get_contours()` differs from
  one built before.

- The cortical creators have no `method`, `snapshot_dim` or `steps`
  arguments.

- `ggseg_atlas_repos()`, `install_ggseg_atlas()` and
  `install_ggseg_atlas_all()` are removed; installing atlases is
  ‘ggsegverse’s job.
  [`convert_legacy_brain_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/convert_legacy_brain_atlas.html)
  lives in ’ggseg.formats’ and is re-exported here.

- The dependency footprint is much lighter. `chromote`, `magick`,
  `htmlwidgets`, `rgdal`, `purrr`, `reticulate` and `tidyr` are gone;
  `freesurfer` (\>= 1.9.0), `freesurferformats`, `ciftiTools` (\>=
  0.17.4), `gifti`, `RNifti`, `Rvcg`, `terra`, `smoothr`, `princurve`,
  `rgl`, `neuromapr`, `ggseg` and `future` are Suggests, checked at run
  time.

- `region` is derived from the region’s identifier rather than copied
  from it. A lookup table that declares a `region` column is used as
  given. `label` is unchanged.

- The core display column is `display`, following `ggseg.formats`.

- `hemi` is `"left"`, `"right"` or `"midline"` only. The vermis is
  `"midline"`; `"vermis"` and `"middle"` are still read as input.

### New features

- [`read_surface_mesh()`](https://ggsegverse.github.io/ggseg.extra/reference/read_surface_mesh.md)
  reads a FreeSurfer binary surface or a surface GIFTI into a mesh
  carrying a
  [`ggseg.formats::mesh_space()`](https://ggsegverse.github.io/ggseg.formats/reference/mesh_space.html).
  Meshes are independent of atlases, so it returns a mesh and feeds no
  `create_*_from_*()` pipeline. The face index base is converted to
  rather than assumed, which is what let four build scripts disagree
  about it. Requires `ggseg.formats (>= 0.0.4.9028)`.

- [`atlas_view_remove_empty()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_empty.md)
  drops views that draw no region at all;
  [`ggseg.formats::atlas_views_empty()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_views_empty.html)
  reports them without removing them.

- Cerebellar atlases are a first-class type, with SUIT flatmap polygons
  for 2D and per-region meshes for 3D.
  [`create_cerebellar_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_gifti.md),
  [`create_cerebellar_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_annotation.md)
  and
  [`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md)
  build them, and
  [`read_suit_parcellation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_suit_parcellation.md)
  reads SUIT-format GIFTI labels.

- Deep cerebellar nuclei with volume voxels but no SUIT surface vertices
  are tessellated as individual meshes and drawn as a separate coronal
  `nuclei` view. Surface parcels too small for any SUIT vertex are
  rescued onto the flatmap.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  builds cortical, subcortical and cerebellar sub-atlases from a single
  volumetric parcellation, classifying each label from the lookup table
  and reporting what it had to infer.

- [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  builds a tract atlas from `.trk`/`.tck` files or coordinate matrices,
  and
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  from a volumetric tract label map via principal-curve centerlines.
  Both produce 3D tubes and 2D slice projections.

- [`create_wm_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md)
  builds a white-matter atlas from a label volume: the subcortical
  pipeline typed `"wm"`.

- [`create_cortical_from_cifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_cifti.md)
  and
  [`read_cifti_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_annotation.md)
  read CIFTI dense label files, and
  [`read_cifti_subcortical()`](https://ggsegverse.github.io/ggseg.extra/reference/read_cifti_subcortical.md)
  extracts a CIFTI file’s subcortical voxels into a NIfTI volume plus
  colour table
  ([\#85](https://github.com/ggsegverse/ggseg.extra/issues/85)). GIFTI
  `.label.gii` annotations are supported throughout.

- [`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md),
  [`read_neuromaps_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_annotation.md)
  and
  [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  build atlases from neuromaps surface and volume annotations, binning
  continuous maps into regions.

- The cortical pipeline projects inflated mesh triangles straight to 2D
  polygons. Atlas creation takes about five seconds rather than minutes,
  and the geometry carries no rasterisation staircase.

- Boundary triangles spanning regions are split along edge midpoints, so
  borders are clean rather than sawtoothed, and boundary faces go to the
  smallest neighbouring region so tiny parcels survive.

- A cortical parcellation covering only part of the mantle gets the rest
  as a silhouette to sit on
  ([\#285](https://github.com/ggsegverse/ggseg.extra/issues/285)): one
  `lh_cortex`/`rh_cortex` region per hemisphere, drawn behind the
  parcellation with no colour or legend entry. A sparse cerebellar
  parcellation gets a single `cerebellum` backdrop.

- [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
  simplifies and smooths in one call against a stated vertex budget
  ([\#186](https://github.com/ggsegverse/ggseg.extra/issues/186)).

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  gains `method` – `"close"`, `"chaikin"`, `"ksmooth"` and `"spline"`,
  the last three keeping enclosed holes open – a `smoothness` strength
  on one 0–1 scale, and `vertex_budget`.

- [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  grows or shrinks region geometry on a finished atlas.

- [`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)
  reports how many polygon vertices each region carries.

- [`context_pattern()`](https://ggsegverse.github.io/ggseg.extra/reference/context_pattern.md)
  gives the label pattern matching an atlas’s context.
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  accept a function as `labels` or `exclude`, so
  `exclude = context_pattern` works mid-pipe.

- [`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md)
  is exported: the rule the pipelines use to fill an atlas’s `region`
  column from its labels.

- A lookup table can declare `type`, `hemi` and `context` columns, which
  the creators honour rather than guessing;
  [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md)
  and
  [`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md)
  carry them through a round trip as a FreeSurfer-readable colour table.
  A declared hemisphere stops a midline-crossing parcel becoming two
  regions.
  [`aseg_subcortical_labels()`](https://ggsegverse.github.io/ggseg.extra/reference/aseg_subcortical_labels.md)
  returns the lumped structure ids a finer parcellation subdivides.

- [`lut_classify_anatomy()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_classify_anatomy.md)
  fills a lookup table’s `type` column by resampling FreeSurfer’s
  `aparc+aseg` onto the volume’s grid and judging each label on the grey
  matter it touches, rather than by matching names.

- [`lut_generate_colors()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_generate_colors.md)
  builds a palette for a names-only lookup table, assigning one colour
  per structure so its two hemispheres share it. `by` colours each group
  of a column from the whole circle.

- [`lut_add()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_add.md)
  and
  [`lut_combine()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_combine.md)
  append and merge colour tables, warning on index clashes.

- [`subcortical_slabs()`](https://ggsegverse.github.io/ggseg.extra/reference/subcortical_slabs.md)
  builds a slab table from the bounding box of a set of labels, and
  `create_subcortical_from_volume(slabs = )` accepts that spec directly.

- [`coregister_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/coregister_volume.md)
  aligns an atlas volume to a FreeSurfer subject’s T1 grid,
  [`project_volume_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/project_volume_anatomical.md)
  resamples labels onto the target `aparc+aseg` grid, and
  [`prepare_subcortical_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_anatomical.md)
  chains both. `id_offset` avoids id collisions and `protect_cortex`
  keeps the ribbon intact for the brain outline.

- [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  embeds an FSL-MNI152 parcellation into a subject’s `aseg` via
  `mni152.register.dat`.
  [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  accepts its `list(volume, lut, id_offset)` directly as `input_volume`.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  gains `cerebellar_opts = list(cerebellar_space = )`, so an MNI
  cerebellar volume is transformed with the matching SUIT deformation
  field before being sampled onto the flatmap.

- The tract creators gain `coord_space`, to declare whether streamline
  coordinates are `"voxel"` indices or RAS world `"mm"`.

- `create_wholebrain_from_volume(context_opts = list(silhouette = "aseg"))`
  substitutes FreeSurfer’s gyrified `aseg` ribbon for the parcellation’s
  own cortical labels. It is another subject’s anatomy, so it is asked
  for rather than inferred, and the pipeline reports which silhouette it
  drew.

- [`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
  scaffolds an atlas package from the ggseg-atlas-template repository,
  falling back to a bundled template when offline.
  [`use_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/use_atlas_github_actions.md)
  adds the shared workflows as caller stubs, and
  [`ggseg_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/ggseg_atlas_github_actions.md)
  lists what is available.

- [`sitrep()`](https://ggsegverse.github.io/ggseg.extra/reference/sitrep.md)
  reports whether each of the 13 pipelines is ready to run.

- [`clear_atlas_cache()`](https://ggsegverse.github.io/ggseg.extra/reference/clear_atlas_cache.md)
  removes build intermediates, refusing a directory holding files this
  package did not write.

- Verbosity has three levels, resolved from an argument, the
  `ggseg.extra.verbose` option or `GGSEG_EXTRA_VERBOSE`, with
  [`get_verbose()`](https://ggsegverse.github.io/ggseg.extra/reference/get_verbose.md)
  and
  [`as_verbosity()`](https://ggsegverse.github.io/ggseg.extra/reference/as_verbosity.md)
  as accessors. `cleanup` and `output_dir` resolve the same way.

- Pipeline intermediates are cached per step, recording the cache format
  version that wrote them, so an older cache is recomputed rather than
  silently reused. Subcortical snapshots carry a signature of the
  voxels, slab and dimensions they were drawn from, and only what moved
  is redrawn.

- Volumetric and tract builds parallelise through `furrr`: on eight
  cores
  [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
  goes from 337s to 171s with four workers.

- The `atlas_*` verbs from ggseg.formats are re-exported, along with
  [`ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/ggseg_atlas.html)
  and
  [`is_ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/is_ggseg_atlas.html)
  ([\#186](https://github.com/ggsegverse/ggseg.extra/issues/186)).

- `decimate` reduces per-region 3D mesh vertex counts, and
  `vertex_size_limits` filters finished 2D polygons by vertex count.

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
  Volume reading reorients `.mgz` to RAS+ as it has for NIfTI.

### Improvements

- The flatmap projection is no longer cerebellum-specific: the surface
  path, backdrop label and small-area thresholds are supplied by the
  caller, so a second unfolded anatomy can reuse it. The thresholds have
  no defaults, being in the surface’s own units. Cerebellar atlas
  building is unchanged.

- Every `create_*()` takes `min_coverage`: an atlas whose 2D geometry
  covers less than 80% of its `core` labels warns and names the labels
  with no shape.

- The large-atlas warning has a per-atlas-type vertex budget, each just
  above its type’s 90th percentile across 109 installed atlases, and its
  advice names
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md).

- Data loss is reported whatever the verbosity: a structure that fails
  to tessellate, a degenerate centerline, a label dropped for too few
  voxels, a missing FreeSurfer installation and a dropped cerebellar
  nucleus are all named. `verbose` silences progress chatter only.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  says what it inferred and what it lost: labels classified by vertex
  count rather than declaration, labels assumed subcortical, parcels the
  projection did not deliver, and parcels landing on both surfaces.

- A mistyped label in `labels$cortical`, `labels$subcortical` or
  `labels$cerebellar` is reported rather than dropped, and an unaccepted
  `type` or `hemi` value errors before any projection work.

- `lh` and `rh` are read as a hemisphere only as a prefix, a suffix, or
  a token between separators, so `Entorhinal` is no longer
  right-hemisphere.

- A region named in `core` but absent from the geometry is dropped from
  `core`, `palette`, `meshes_df`, `vertices_df` and `vol_idx`, with the
  dropped labels named; a build left with nothing to draw aborts.

- [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  no longer multiplies an atlas’s vertex count. It and
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  close the hairline gaps they would otherwise open along shared
  boundaries while leaving genuine anatomical gaps open, controlled by
  `close_gaps`.
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
  preserves row order, which is draw order.

- The grey outline behind a subcortical atlas sorts to the bottom layer
  in every view, including the per-hemisphere
  `cortex_left`/`cortex_right` names, so it no longer paints over its
  own structures.

- The default subcortical slabs tile the bounding box of the atlas’s own
  labels – three coronal, three axial, one sagittal – rather than
  indices calibrated on a 256-cube, so no panel is empty whatever the
  voxel size. The sagittal slab is clipped to the left of the midline
  and named `sagittal_left`.

- The context silhouette is taken from a single representative slice per
  view rather than projected through the slab, and is never dilated –
  all of which used to flatten the mantle into a blob.

- Label ids colliding with the FreeSurfer indices the silhouette uses
  are moved onto free values before the volume and lookup table are
  written, so a real structure no longer absorbs the silhouette.

- `registration = "mni152"` refuses a volume in right-handed (RAS) voxel
  order rather than silently mirroring left and right, and registered
  surface projections pass `--srcsubject` so labels come back as
  integers.

- Volume handling is honest about what it can place:
  [`read_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_volume.md)
  says when it cannot orient an MGZ, `coord_to_voxel()`’s fallback reads
  the voxel size from the header, and
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  declares `coord_space = "mm"`.

- FreeSurfer’s own output travels with a failure: stderr is captured
  whatever the verbosity, quoted in the error and chained as
  `Caused by error:`. A failing command carries the condition class
  `ggseg_extra_fs_command_error`.

- A build with `cleanup = TRUE` cannot delete files it did not write:
  every `create_*()` stops when `output_dir/atlas_name` already holds
  files an earlier build did not make. `atlas_name` must be a single
  name.

- Mistakes are reported before the expensive work: an unknown view or
  hemisphere, a missing `input_aseg`, an unusable `breaks`, a missing
  volume.

- `cleanup` no longer deletes a cache the next run needs: a run stopping
  short of the last step keeps its working directory and says which
  steps can reuse it.

- Arguments are validated before work starts – `steps`, `smoothness`,
  `decimate`, `registration`, `tube_segments` and the grouped lists –
  with an invalid grouped list reported against the argument the caller
  passed.

- Every function orders its arguments the same way, and mistyped or
  misplaced arguments are caught by
  [`rlang::check_dots_empty()`](https://rlang.r-lib.org/reference/check_dots_empty.html).

- Pipelines are faster where it counts: the label-stamping loops make
  one pass over the volume instead of one per label (about 44x on a
  400-parcel atlas, byte-identical output), the per-voxel argmax streams
  the running winner, and
  [`read_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/read_tractography.md)
  reads `.tck` files without a quadratic slow-down.

- Pipelines report their total run time, extracting contours no longer
  attaches terra to the search path, and a relative `output_dir` is made
  absolute on every platform.

### Bug fixes

- Building an atlas warns when its vertex indices do not fit the vertex
  space its type implies. The 2D geometry is unaffected, so it warns
  rather than failing.

- `labels` and `exclude` are honoured exactly: geometry an operation was
  not asked to touch comes back byte-identical.
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md),
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
  and
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  previously rewrote excluded labels.

- Slivers reopened by smoothing or simplifying go to a label the
  operation was asked to touch, so they are closed rather than reverted.

- Subcortical 3D meshes are placed in the volume’s own world
  coordinates. Tessellation emits tkRAS, which is the identity only for
  a conformed volume; for a volume in its own space the axes are
  permuted and, where the handedness differs, left and right are
  swapped.

- `mri_vol2vol` is given a transform FreeSurfer 8 accepts: the
  `mni152.register.dat` matrix is converted to an LTA against the
  volumes being registered. Affected
  [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  and
  [`coregister_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/coregister_volume.md).

- A parcellation on a grid too coarse to carry a cortical ribbon is
  resampled onto the `aseg`’s grid rather than the `aseg` down to it, so
  the backdrop keeps its sulci instead of falling back to a solid
  mantle.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  declares the backdrop it writes, so the subcortical atlas keeps its
  grey brain silhouette.

- An atlas whose lookup table carries no colours ships no palette, and
  says so, instead of one the pipeline invented. An atlas published with
  a palette still uses it.

- A step’s cache records what it was built from – the package version,
  the cache format and the step’s own inputs – and recomputes when any
  of it moves.

- [`read_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/read_lut.md)
  keeps a `context` group name instead of flattening it to `TRUE`, reads
  a label containing a space as a single token, and no longer truncates
  label names to 29 characters.
  [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md)
  holds every column to a standard that keeps the round trip lossless.

- The workflow templates
  [`use_atlas_github_actions()`](https://ggsegverse.github.io/ggseg.extra/reference/use_atlas_github_actions.md)
  writes resolve dependencies against the ggsegverse r-universe.

- `display` holds the source’s own name for a region again, rather than
  a copy of the derived `region`.

- The cerebellar pipeline builds `label` from the source name rather
  than the derived region, so a published cerebellar atlas’s join and
  palette key is not rewritten.

- The tract pipeline prunes snapshots its slabs cannot name, as the
  subcortical one did, so a projection left by an earlier slab
  configuration no longer aborts the build on a cache-format mismatch.

- The cerebellar orphan rescue only considers vertices the flatmap
  triangulation uses, so a region is no longer rescued onto a vertex
  that belongs to no face and then dropped for having no geometry. A
  structure that reaches no drawable vertex says so.

- `default_tract_slabs()` takes three axial and three coronal slabs, as
  `default_subcortical_slabs()` does, and drops the ones no label
  reaches. The three sagittal slabs stay for the commissural tracts.

- [`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md),
  [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  and
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md)
  return the atlas they built rather than `NULL`.

- [`read_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/read_tractography.md)
  reads a `.tck` file from where its header says the track data starts,
  aborts rather than fabricating coordinates for a truncated `.trk`,
  reports a header declaring more streamlines than the file holds, and
  reads to the end when the declared count is `0`.

- [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  turns streamlines to run the same way before computing a centerline,
  so a bundle stored in both directions is no longer shortened or
  collapsed. It also names an atlas after its tract rather than after
  the temporary directory.

- A tract atlas’s `sagittal_left` and `sagittal_right` show the
  hemisphere they are named for, placed from where the brain sits in
  `input_aseg`.

- Tract 2D projections line up with the anatomical reference and reuse
  the same centerline as the 3D tube; `n_points` reaches the tube in
  [`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md).

- `tube_radius = "density"` uses the middle of `density_radius_range`
  rather than silently producing the widest possible tube.

- [`read_neuromaps_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/read_neuromaps_volume.md)
  keeps a parcellation a parcellation: a volume of whole-number labels,
  or one given a `label_table`, is sampled with nearest-neighbour
  interpolation instead of being blended and binned.

- An atlas built from a `.nii.gz` without an `atlas_name` is named after
  the file, not `<name>_nii`.

- [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  reports a FreeSurfer step that produced nothing, and the lookup-table
  readers accept a file
  [`write_lut()`](https://ggsegverse.github.io/ggseg.extra/reference/write_lut.md)
  wrote.

- [`sitrep()`](https://ggsegverse.github.io/ggseg.extra/reference/sitrep.md)
  no longer reports
  [`create_cortical_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_annotation.md)
  as needing FreeSurfer, and suggests installing neuromapr from CRAN.

- `tessellate_remap_label()` writes its isolated label back carrying the
  original affine, so a `.mgz` no longer loses every structure with a
  label id above 255 – the normal case for thalamic nuclei, hippocampal
  subfields and brainstem substructures.

- A subcortical rebuild no longer reuses snapshots drawn from a
  different volume; each is checked against its signature, a changed
  `slabs` is honoured, and `steps = 1:4` no longer deletes every
  snapshot in the cache.

- Contours are no longer traced from files belonging to a different slab
  configuration, and a contour file matching none of the atlas’s views
  aborts naming it.

- Subcortical and tract 2D views are no longer upside down, mirrored or
  drawn in the wrong plane, and contours record that their y-axis points
  up.

- [`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
  no longer leaves white holes in the cortical atlas: the volume is
  filtered to the lookup table before projection, unlabelled cortex
  vertices take their neighbours’ most common label, and cortex is split
  at the correct 1-based midline voxel. It also handles lookup tables
  carrying labels with spaces.

- The brain silhouette behind a subcortical atlas is no longer built
  from the atlas’s own parcels when their ids land between 1000 and
  2999.

- [`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md)
  builds from float-typed volumes, `volume` is forwarded by the GIFTI
  and annotation creators so their atlases carry 3D meshes, and
  `decimate` is honoured by all three.

- [`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md)
  honours `label_table` on the volume path, and tied values no longer
  abort with `'breaks' are not unique`.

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

- [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  with a negative `amount` large enough to erode a region away warns
  naming the regions lost and removes them, so the result still
  validates.

- [`project_volume_anatomical()`](https://ggsegverse.github.io/ggseg.extra/reference/project_volume_anatomical.md)
  warns when `protect_cortex` removes a label entirely, naming the lost
  labels.

- Annotation files whose colour table already defines `unknown` no
  longer produce a duplicate label, and parcellations naming their
  medial wall are treated as context while parcels such as
  `medialorbitofrontal` stay regions.

- Contour extraction no longer crashes on empty or all-`NA` rasters,
  keeps the valid contours when only some are empty, and errors clearly
  when none yields a contour.

- Suggested packages are checked before use in every path that needs
  them, and `ensure_fs_compatible_nifti()` falls through gracefully when
  a NIfTI header cannot be read.

- [`prepare_subcortical_mni152()`](https://ggsegverse.github.io/ggseg.extra/reference/prepare_subcortical_mni152.md)
  converts the aseg through
  [`freesurfer::mri_convert()`](https://rdrr.io/pkg/freesurfer/man/mri_convert.html)
  ([\#118](https://github.com/ggsegverse/ggseg.extra/issues/118)), paths
  containing spaces work, and region names containing `()` or `/` are
  handled throughout.

- Boolean and verbosity options parse spelled-out strings consistently
  across the argument, option and environment-variable channels.

- The bundled atlas template generates a package that passes
  `R CMD check`, and
  [`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
  no longer copies the template’s own `.github/` directory or rewrites
  files under `.git`.

### Documentation

- [`?ggseg.extra`](https://ggsegverse.github.io/ggseg.extra/reference/ggseg.extra-package.md)
  states what these atlases are for: visualising results as general
  anatomical guidance, not precision geometry for analysis. It says
  which approximations are acceptable by design and which are bugs.

- Six vignettes – getting started, pipeline configuration,
  post-processing, system setup, legacy conversion, contributing – and,
  on the website, an atlas creation workflows article plus nine
  step-by-step tutorials covering every pipeline.

- The tutorials are built from reproducible `.qmd.orig` sources, plot
  the atlas at each stage of a build, and teach the current API. Five
  are knitted on every pull request.

- [`vignette("post-processing")`](https://ggsegverse.github.io/ggseg.extra/articles/post-processing.md)
  leads with
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
  and treats polishing a context silhouette and a structure core as
  separate problems.

- Examples for the geometry verbs run under `R CMD check`, and a test
  parses every documented example and asserts each argument it names is
  one the function accepts.

- Help pages are scannable: `@param` says what to pass, with reasoning
  in `@details`; the twelve `create_*()` functions share
  `@family atlas creation`; every creator describes what its returned
  object holds.

- The reference index groups geometry shaping, curation and file reading
  under their own headings, the re-exported `atlas_*` verbs have a
  visible `?atlas-verbs` page, and the website separates **Articles**
  from **Tutorials**.

- Reading annotation files needs the `freesurferformats` package, not a
  FreeSurfer installation, and `SystemRequirements` no longer claims
  FreeSurfer for the tract pipelines.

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
