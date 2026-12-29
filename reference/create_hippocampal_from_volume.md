# Create hippocampal atlas from a labelled volume

**\[experimental\]**

Samples a labelled volume at the HippUnfold hippocampal surface and
projects the result onto the unfolded hippocampus. This is how an atlas
that was never built on the hippocampal surface – a whole-brain
parcellation, a subfield segmentation delineated in a volume – is drawn
on the same sheet as
[`create_hippocampal_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_gifti.md)
produces.

No registration is performed, and none is needed: HippUnfold publishes
its surface for several templates in one shared vertex order, so the
volume is sampled on the surface belonging to its own template and the
labels land on the shared sheet regardless. Give `template` the space
the volume is in; sampling in the wrong one shifts every region by the
difference between the two templates.

Only the hippocampal ribbon is sampled, so a whole-brain volume
contributes whatever it happens to put there, commonly amygdala at the
hippocampal head. Use `pattern` to keep only the labels you mean. A
vertex the volume says nothing about is left unclaimed and becomes
backdrop, so the grey on a finished sheet is a coverage report on the
source atlas.

## Usage

``` r
create_hippocampal_from_volume(
  input_volume,
  input_lut = NULL,
  template = hippunfold_templates(),
  pattern = NULL,
  verbose = get_verbose(),
  ...,
  atlas_name = NULL,
  output_dir = NULL,
  min_coverage = NULL,
  cleanup = NULL,
  skip_existing = NULL
)
```

## Arguments

- input_volume:

  Path to a labelled NIfTI volume.

- input_lut:

  Lookup table naming the volume's indices: a path to a FreeSurfer-style
  LUT, or a data.frame with `idx` and `label` and optionally `R`, `G`,
  `B`. `NULL` names each index `region_<idx>`.

- template:

  The template space `input_volume` is in; one of
  [`hippunfold_templates()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_templates.md).

- pattern:

  Optional regular expression matched against each label's name in
  `input_lut`. Only matching labels become regions. `NULL`, the default,
  keeps everything the surface samples.

- verbose:

  How much to print: `0` silent, `1` progress (the default), `2` adds
  FreeSurfer's own output. `TRUE` and `FALSE` mean `1` and `0`. Falls
  back to `options("ggseg.extra.verbose")`, then `GGSEG_EXTRA_VERBOSE`.

- ...:

  Not used. Present so that a mistyped or misplaced argument is reported
  against this function rather than silently ignored; anything passed
  here is an error. Geometry is shaped after the build: see
  [`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
  or
  [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
  and
  [`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md)
  individually.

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

- cleanup:

  Remove the intermediate files afterwards. Default `TRUE`, from
  `options("ggseg.extra.cleanup")` or `GGSEG_EXTRA_CLEANUP`.

  The intermediate files live in a folder named after the atlas inside
  `output_dir`, and the whole folder is removed. A build therefore
  refuses to start if that folder already holds files it did not write,
  since removing it would take them too. Choose another `output_dir` or
  `atlas_name`, or pass `FALSE` to build there and keep everything.

- skip_existing:

  Reuse a step's intermediate files when they already exist, instead of
  running the step. Default `FALSE`, from
  `options("ggseg.extra.skip_existing")` or `GGSEG_EXTRA_SKIP_EXISTING`.

  A cache records which ggseg.extra wrote it, not what it was built
  from, so reuse cannot tell that the volume or lookup table has
  changed. Reuse is therefore asked for rather than assumed, and is
  reported when it happens. To continue an interrupted build, either
  pass `TRUE` or leave the finished steps out of `steps`.

## Value

A `ggseg_atlas` object of type "hippocampal".

## See also

[`create_hippocampal_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_gifti.md)
when the parcellation is already on the HippUnfold surface, and
[`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md)
to simplify the result.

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
[`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md),
[`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md),
[`create_tract_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_volume.md),
[`create_white_matter_atlas()`](https://ggsegverse.github.io/ggseg.extra/reference/create_white_matter_atlas.md),
[`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)

## Examples

``` r
if (FALSE) { # \dontrun{
atlas <- create_hippocampal_from_volume(
  input_volume = "julich_mpm.nii.gz",
  input_lut = julich_lut,
  template = "MNI152NLin2009cAsym",
  pattern = "Hippocampus"
)
} # }
```
