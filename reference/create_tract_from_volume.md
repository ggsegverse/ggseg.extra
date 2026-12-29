# Create a white matter tract atlas from a label volume

**\[experimental\]**

Build a tract atlas from a volumetric white-matter tract map rather than
from streamlines: either a 3D *label map* (one integer label per tract,
e.g. AtlasTrack) or a 4D *probabilistic stack* (one probability volume
per tract along the fourth dimension, e.g. Pandora, TractSeg). Each
tract's voxel cloud is reduced to an ordered centerline with a principal
curve, and the centerlines are handed to
[`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md),
which builds the 3D tubes and 2D projection. A 4D stack keeps every
tract intact where tracts overlap; collapsing it to a label map first
would hand each shared voxel to one tract only.

## Usage

``` r
create_tract_from_volume(
  input_volume,
  input_lut,
  n_points = 50L,
  min_voxels = 30L,
  smoother = "smooth_spline",
  prob_threshold = 0.25,
  verbose = get_verbose(),
  ...,
  input_aseg = NULL,
  exclude_idx = NULL,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL
)
```

## Arguments

- input_volume:

  Path or `RNifti` image of the tract volume: a 3D integer label map, or
  a 4D stack with one tract per slice along the fourth dimension.

- input_lut:

  Path to a colour lookup table, or a data.frame with `idx`, `label` (or
  `region`) and colour columns (`R`, `G`, `B`). Supplies tract names and
  colours; labels absent from the volume are ignored. For a 4D stack
  `idx` is the 1-based index of the tract's slice along the fourth
  dimension.

- n_points:

  Number of points along each tract centerline. Also sets the number of
  points the tube is built from, unless `tube_opts` names `n_points`
  explicitly.

- min_voxels:

  Minimum voxel count for a tract to be kept.

- smoother:

  Principal-curve smoother, passed to
  [`princurve::principal_curve()`](https://rdrr.io/pkg/princurve/man/principal_curve.html).

- prob_threshold:

  For a 4D stack only: a voxel belongs to a tract when its value is at
  least this fraction of that tract's own peak value, in `(0, 1]`.
  Relative to the peak so that stacks in absolute probabilities and in
  arbitrary units threshold alike. Ignored for a 3D label map.

- verbose:

  How much to print: `0` silent, `1` progress (the default), `2` adds
  FreeSurfer's own output. `TRUE` and `FALSE` mean `1` and `0`. Falls
  back to `options("ggseg.extra.verbose")`, then `GGSEG_EXTRA_VERBOSE`.

- ...:

  Passed to
  [`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
  (for example `tube_opts`, `slabs`, `steps`).

- input_aseg:

  Path to a segmentation volume in the same space, used to draw the
  grey-brain cortex outline in the 2D views. Required for the 2D
  projection (see `steps`).

- exclude_idx:

  Integer label ids to drop (for example aggregate whole-brain fibre
  masks). Labels with fewer than `min_voxels` voxels, or for which a
  centerline cannot be fit, are dropped automatically with a message.

- atlas_name:

  Name for the atlas. If NULL, derived from the input filename. It also
  names the folder of intermediate files inside `output_dir`, so it must
  be a single name without path separators.

- output_dir:

  Where to put the intermediate files. Defaults to
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html), from
  `options("ggseg.extra.output_dir")` or `GGSEG_EXTRA_OUTPUT_DIR`.

- min_coverage:

  Smallest share of `core` labels that must end up with 2D geometry,
  between 0 and 1. A build that falls below it warns and names the
  labels that have no shape; the warning fires whatever `verbose` is set
  to, because a region that cannot be drawn is data loss rather than
  progress chatter. The build itself still returns, so a long pipeline
  is never thrown away over a threshold. Use `0` to turn the check off.
  Defaults to `0.8`, or to `options("ggseg.extra.min_coverage")`, then
  `GGSEG_EXTRA_MIN_COVERAGE`.

## Value

A `ggseg_atlas` of type `"tract"`, as returned by
[`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md).

## See also

[`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
for the streamline-based counterpart.

Other atlas creation:
[`create_cerebellar_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_annotation.md),
[`create_cerebellar_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_gifti.md),
[`create_cerebellar_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_volume.md),
[`create_cortical_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_annotation.md),
[`create_cortical_from_cifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_cifti.md),
[`create_cortical_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_gifti.md),
[`create_cortical_from_labels()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_labels.md),
[`create_cortical_from_neuromaps()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_neuromaps.md),
[`create_hippocampal_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_gifti.md),
[`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md),
[`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md),
[`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md),
[`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md),
[`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)

## Examples

``` r
if (FALSE) { # \dontrun{
atlas <- create_tract_from_volume(
  input_volume = "AtlasTrack_labels.nii.gz",
  input_lut = "AtlasTrack_LUT.txt",
  input_aseg = "fsaverage/mri/aseg.mgz",
  exclude_idx = c(2000, 2001, 2002, 2003, 2004),
  tube_opts = list(tube_radius = 3)
)
} # }
```
