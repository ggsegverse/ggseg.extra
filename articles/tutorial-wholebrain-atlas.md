# Tutorial: Creating a whole-brain atlas

Most volumetric brain parcellations don’t care about the
cortical/subcortical boundary. They label everything in one file — gyri,
nuclei, white matter tracts, ventricles — using a single set of integer
IDs. The Harvard-Oxford atlas is a classic example: 48 cortical regions
and 17 subcortical structures packed into one NIfTI volume.

That’s convenient for the parcellation, but awkward for visualization.
Cortical regions look best projected onto a surface mesh. Subcortical
structures need 3D volumetric rendering.
[`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
handles both in a single pipeline call, but the setup demands more care
than the purely cortical or subcortical tutorials.

This tutorial walks through the real Harvard-Oxford atlas creation
pipeline — the same code that produces the ggsegHO package. It covers
the parts that trip people up: label ID conflicts, the
cortical/subcortical classification, and the two-pass verification
workflow.

## What you need

- FreeSurfer installed with the `fsaverage5` subject
- The Harvard-Oxford combined atlas volume (available from [NeuroVault
  collection 262](https://neurovault.org/collections/262/))

``` r

library(ggseg.extra)
library(RNifti)
library(dplyr)
```

## The label ID problem

Here is the thing that will silently ruin your atlas if you don’t catch
it.

The Harvard-Oxford combined volume uses IDs 3–11 for left subcortical
structures (3 = Left Lateral Ventricle, 4 = Left Thalamus, etc.).
FreeSurfer’s subcortical pipeline uses label 3 internally as a reference
for left cortex outline geometry. If your atlas also has a label 3, the
pipeline can’t tell which is which, and the brain outline gets
contaminated with ventricle voxels.

The fix is straightforward: remap subcortical IDs to a range that
doesn’t collide with FreeSurfer’s reserved labels. Adding 200 to every
subcortical ID puts them safely out of the way:

``` r

vol <- readNifti("data-raw/HarvardOxford-cort_and_sub-maxprob-thr25-1mm.nii.gz")
arr <- as.array(vol)

subcort_orig_ids <- c(3:11, 14:21)
subcort_remapped_ids <- subcort_orig_ids + 200L

remapped <- array(0L, dim = dim(arr))
for (i in seq_along(subcort_orig_ids)) {
  remapped[arr == subcort_orig_ids[i]] <- subcort_remapped_ids[i]
}
for (idx in 101:148) {
  remapped[arr == idx] <- idx
}

remapped_path <- "data-raw/ho_combined_remapped.nii.gz"
writeNifti(asNifti(remapped, reference = vol), remapped_path)
```

Two things to notice. First, the cortical IDs (101–148) are copied as-is
because they’re already well above FreeSurfer’s reserved range. Second,
the original white matter labels (IDs 1 and 12) are deliberately left
out — they get zeroed, which is exactly what you want. Unlisted IDs are
automatically excluded from the atlas.

## Building a lookup table with type classification

The wholebrain pipeline needs to know which labels are cortical and
which are subcortical. There are three ways to tell it (see the function
documentation for the full priority system), but the most reliable is a
`type` column in the lookup table:

``` r

subcortical_labels <- c(
  "Left Lateral Ventricle", "Left Thalamus", "Left Caudate",
  "Left Putamen", "Left Pallidum", "Brain-Stem",
  "Left Hippocampus", "Left Amygdala", "Left Accumbens",
  "Right Lateral Ventricle", "Right Thalamus", "Right Caudate",
  "Right Putamen", "Right Pallidum", "Right Hippocampus",
  "Right Amygdala", "Right Accumbens"
)

cortical_labels <- c(
  "Frontal Pole", "Insular Cortex",
  "Superior Frontal Gyrus", "Middle Frontal Gyrus",
  "Inferior Frontal Gyrus pars triangularis",
  "Inferior Frontal Gyrus pars opercularis",
  "Precentral Gyrus", "Temporal Pole",
  "Superior Temporal Gyrus anterior",
  "Superior Temporal Gyrus posterior",
  "Middle Temporal Gyrus anterior",
  "Middle Temporal Gyrus posterior",
  "Middle Temporal Gyrus temporooccipital",
  "Inferior Temporal Gyrus anterior",
  "Inferior Temporal Gyrus posterior",
  "Inferior Temporal Gyrus temporooccipital",
  "Postcentral Gyrus", "Superior Parietal Lobule",
  "Supramarginal Gyrus anterior", "Supramarginal Gyrus posterior",
  "Angular Gyrus",
  "Lateral Occipital Cortex superior",
  "Lateral Occipital Cortex inferior",
  "Intracalcarine Cortex", "Frontal Medial Cortex",
  "Juxtapositional Lobule Cortex", "Subcallosal Cortex",
  "Paracingulate Gyrus",
  "Cingulate Gyrus anterior", "Cingulate Gyrus posterior",
  "Precuneous Cortex", "Cuneal Cortex",
  "Frontal Orbital Cortex",
  "Parahippocampal Gyrus anterior",
  "Parahippocampal Gyrus posterior",
  "Lingual Gyrus",
  "Temporal Fusiform Cortex anterior",
  "Temporal Fusiform Cortex posterior",
  "Temporal Occipital Fusiform Cortex",
  "Occipital Fusiform Gyrus",
  "Frontal Operculum Cortex", "Central Opercular Cortex",
  "Parietal Operculum Cortex", "Planum Polare",
  "Heschls Gyrus", "Planum Temporale",
  "Supracalcarine Cortex", "Occipital Pole"
)

set.seed(42)
n <- length(cortical_labels) + length(subcortical_labels)

lut <- data.frame(
  idx = c(subcort_remapped_ids, 101:148),
  label = c(subcortical_labels, cortical_labels),
  R = sample(50:220, n, replace = TRUE),
  G = sample(50:220, n, replace = TRUE),
  B = sample(50:220, n, replace = TRUE),
  A = rep(255L, n),
  type = c(
    rep("subcortical", length(subcortical_labels)),
    rep("cortical", length(cortical_labels))
  ),
  stringsAsFactors = FALSE
)
```

The `type` column is the key piece. Without it, the pipeline falls back
to a vertex-count heuristic — counting how many surface vertices each
label covers after volume-to-surface projection — which works for
clear-cut cases but gets unreliable for regions near the
cortical/subcortical boundary. It warns whenever it runs, and you should
treat that warning as a request to declare the labels instead. If you
know which labels belong where (and you usually do), spell it out. The
column takes exactly `"cortical"`, `"subcortical"` or `"cerebellar"`;
anything else — `"Cortical"`, `"cortex"` — stops the build before the
projection starts, naming the values it could not read, and `NA` leaves
that one label to the fallback.

A second optional column, `hemi`, does the same job for hemisphere. Add
it when your labels don’t carry a side in their names, or when a
parcel’s voxels spill across the midline and it turns up as a region on
both surfaces: `"left"` or `"right"` keeps a cortical parcel on the
surface it belongs to, and the column is passed on to the subcortical
and cerebellar builds, where it sets the region’s hemisphere. [Lookup
tables and
colours](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-lookup-tables.md)
covers both columns.

When you don’t — a fine-grained parcellation with hundreds of numbered
parcels is the usual case —
[`lut_classify_anatomy()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_classify_anatomy.md)
works the column out for you, from where each label sits in FreeSurfer’s
`aparc+aseg` rather than from its name:

``` r

lut <- lut_classify_anatomy("data-raw/ho_combined_remapped.nii.gz", lut)
table(lut$type)
```

Run it once, eyeball the result, and commit the column. That is the
point: a `type` column you have committed is visible in a code review
and reproducible by someone without FreeSurfer, where a classification
inferred at build time is neither.

### When the release ships no colours

Plenty of parcellations come as names only, with every RGB channel set
to `0 0 0 0`. A table that is black from end to end is not a table that
chose black, so
[`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
treats it as unpainted and generates a palette, telling you it has:

    i No colours for 41 regions; generating that many

It paints each atlas on its own, after the split, so the cortical and
subcortical halves each get the whole colour circle rather than a slice
of a shared one — the same thing `by = "type"` does below. Both
hemispheres of a region share a colour.

That is a safety net, not the recommended route: it paints a table
nobody reviews.
[`lut_generate_colors()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_generate_colors.md)
builds the palette in your build script instead, where you can commit
it:

``` r

lut <- lut_generate_colors(lut, by = "type")
write_lut(lut, "data-raw/my_atlas_LUT.txt")
```

Colours are assigned per structure rather than per region, so a
structure’s two hemispheres share one — the way FreeSurfer’s own tables
do. `by = "type"` is what matters on a whole-brain table: the cortical
and subcortical rows become two atlases that are never plotted together,
so a colour only has to be unique within an atlas, and each half gets
the whole colour circle to spend rather than a thin slice of a shared
one. Write the coloured table back out and commit it, for the same
reason you commit the `type` column.

## The two-pass verification workflow

The wholebrain pipeline is the most complex pipeline in ggseg.extra, and
the one most likely to need manual correction. Running the full pipeline
blind is asking for trouble. Instead, run steps 1–2 first to project the
volume onto the surface and classify labels, then inspect the result
before committing to the expensive steps:

``` r

result <- create_wholebrain_from_volume(
  input_volume = remapped_path,
  input_lut = lut,
  atlas_name = "ho",
  output_dir = "data-raw",
  steps = 1:2
)

result$cortical_labels
result$subcortical_labels
```

Check that every cortical region you expect is in `cortical_labels` and
every subcortical structure is in `subcortical_labels`. If the automatic
classification got something wrong — a small cortical region classified
as subcortical because it has few surface vertices, or a large
subcortical structure bleeding onto the surface — you have three
options:

1.  Add or fix the `type` column in your LUT (recommended for
    reproducibility), by hand or with
    [`lut_classify_anatomy()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_classify_anatomy.md)
2.  Name the labels explicitly with
    `force_type = list(cortical = ..., subcortical = ...)`
3.  Adjust the heuristic fallback with
    `projection_opts = list(min_vertices = ...)`

Once the split looks right, run the full pipeline.

## Running the full pipeline

``` r

library(progressr)
library(future)

plan(multicore, workers = 4)
handlers("cli")
handlers(global = TRUE)

ho <- create_wholebrain_from_volume(
  input_volume = remapped_path,
  input_lut = lut,
  atlas_name = "ho",
  output_dir = "data-raw",
  skip_existing = FALSE,
  cleanup = FALSE
)

plan(sequential)
```

The pipeline does up to five things in sequence:

1.  **Project volume onto surface** — `mri_vol2surf` samples the volume
    at multiple cortical depths (default 0–1 in 0.1 steps) and takes the
    maximum label at each vertex. Unlabeled vertices are filled by
    mesh-neighbor dilation, constrained to the cortex mask so labels
    don’t bleed into the medial wall. The volume is registered to the
    surface subject first, using `registration`. The default `"header"`
    trusts the volume’s own affine, which is right when it already sits
    in the target subject’s scanner RAS — a native or conformed volume,
    or one already in fsaverage space. Pass `registration = "mni152"`
    instead for a volume in the MNI152 template space, which applies
    FreeSurfer’s `mni152.register.dat`, the transform between MNI152 and
    the MNI305 space `fsaverage` lives in. The choice moves every vertex
    by about 2 mm, so getting it wrong yields an atlas that looks right
    and is not; see the **Registration** section of
    [`?create_wholebrain_from_volume`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md).
2.  **Classify labels** — Splits labels into cortical, subcortical, and
    cerebellar using the priority system described above.
3.  **Run the cortical pipeline** — Takes the projected cortical labels
    through the same pipeline used by
    [`create_cortical_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_annotation.md):
    the labelled inflated-surface triangles are projected straight to 2D
    polygons, one view at a time. There is no rendering step.
4.  **Run the subcortical pipeline** — Tessellates subcortical voxels
    into 3D meshes and creates projection views. Cortical labels are
    remapped to FreeSurfer’s reference IDs (3 for left cortex, 42 for
    right) so the subcortical pipeline can generate brain outline
    context geometry.
5.  **Run the cerebellar pipeline** — Filters the volume to keep only
    cerebellar labels, samples them onto the SUIT 3D surface, projects
    onto the SUIT flatmap, and tessellates 3D meshes. This step only
    runs if cerebellar labels were detected in step 2.

The result is a named list with `$cortical`, `$subcortical`, and
`$cerebellar` — up to three separate `ggseg_atlas` objects. Any element
is `NULL` if no labels of that type were found (or if the corresponding
step was skipped).

## Cerebellar labels in the mix

Some whole-brain parcellations include cerebellar regions alongside
cortical and subcortical structures — the Buckner atlas and
Schaefer+Melbourne combined parcellations are common examples.

The pipeline handles this as a fifth step. Classification works the same
way as the cortical/subcortical split: you can mark labels as cerebellar
via the `type` column in your LUT (set to `"cerebellar"`), pass them
explicitly with `force_type = list(cerebellar = ...)`, or let the
heuristic sort them out.

``` r

lut <- data.frame(
  idx = c(subcort_remapped_ids, 101:148, 301:310),
  label = c(subcortical_labels, cortical_labels, cerebellar_labels),
  R = sample(50:220, n, replace = TRUE),
  G = sample(50:220, n, replace = TRUE),
  B = sample(50:220, n, replace = TRUE),
  A = rep(255L, n),
  type = c(
    rep("subcortical", length(subcortical_labels)),
    rep("cortical", length(cortical_labels)),
    rep("cerebellar", length(cerebellar_labels))
  ),
  stringsAsFactors = FALSE
)
```

When cerebellar labels are detected, step 5 filters the volume to keep
only those labels, transforms them into SUIT cerebellar space, and runs
them through the cerebellar pipeline. The result lands in `$cerebellar`
— a `ggseg_atlas` with SUIT flatmap polygons and 3D meshes, ready for
`ggplot() + geom_brain()` and
[`ggseg3d()`](https://ggsegverse.github.io/ggseg3d/reference/ggseg3d.html).

The verification workflow at `steps = 1:2` now reports three lists:

``` r

result <- create_wholebrain_from_volume(
  input_volume = remapped_path,
  input_lut = lut,
  atlas_name = "ho",
  output_dir = "data-raw",
  steps = 1:2
)

result$cortical_labels
result$subcortical_labels
result$cerebellar_labels
```

Check all three before running the full pipeline. If the automatic
classification puts a cerebellar lobule into the subcortical bucket (or
vice versa), override with `force_type = list(cerebellar = ...)`.

For the full details on the cerebellar pipeline itself — SUIT surfaces,
flatmap projection, MNI-to-SUIT transforms — see the [cerebellar
tutorial](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-cerebellar-atlas.md).

## What makes this tricky

Three things conspire to make whole-brain atlases harder than their
single-type counterparts.

**Label bleeding.** When a combined volume gets projected onto the
cortical surface, subcortical voxels that sit near the cortical ribbon
can “steal” surface vertices. The thalamus, for instance, is close
enough to the medial surface that its voxels sometimes end up on
cortical vertices during projection. The pipeline handles this with a
refinement step — after classification, it re-projects the volume with
subcortical labels zeroed out, then re-fills using only cortical labels.
But if your subcortical structures are unusually large or your cortical
regions are thin, you may still see artifacts.

**The medial wall boundary.** Dilation fills unlabeled vertices by
spreading neighboring labels across the mesh. Without a constraint,
labels would spread across the medial wall — the flat cut surface
between hemispheres where there’s no cortex. The pipeline uses
FreeSurfer’s `{hemi}.cortex.label` file to mask the medial wall, but
this only works if the label file exists for your target subject (it
ships with fsaverage5 by default).

**Hemisphere splitting for subcortical context.** The subcortical
pipeline needs brain outline geometry to provide spatial context — a
faint cortex outline behind the subcortical structures. For purely
subcortical volumes, this is straightforward because FreeSurfer’s
segmentation already includes cortex labels. For combined volumes, the
pipeline has to synthesize this: it uses the volume’s orientation matrix
to determine which side of the midline each cortical voxel sits on, then
remaps them to FreeSurfer’s reference cortex labels. This uses the
volume’s own orientation matrix, so it works for any volume whose header
is correct, whatever `registration` you chose, but can break with
unusual orientations.

The backdrop is written into the volume the subcortical pipeline is
handed, and the subcortical pipeline draws only what its lookup table
declares, so the whole-brain pipeline declares it too — you do not add a
`context` column for it yourself. It arrives as one silhouette named
`cortex`, whichever route produced it, so that is the label to address
when you polish it.

A parcellation that covers both banks of every sulcus has no sulci left
in it, so that midline-split backdrop is a solid mantle rather than a
recognisable brain. `context_opts = list(silhouette = "aseg")` swaps it
for the cortical ribbon from FreeSurfer’s `aseg`, resampled onto your
volume’s grid, which has sulci — and adds the cerebellum and brain stem
behind the structures, which your own cortical labels cannot supply.
Those are another brain’s sulci, though: the backdrop then describes
`context_opts$subject` (`cvs_avg35_inMNI152` by default), not your
atlas. That is why it is an opt-in rather than something the pipeline
decides for you — ask for it in the build script, where the next reader
can see that the shape is borrowed. A subcortical atlas you build
yourself with
[`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
is a different matter: there the table is yours, and a backdrop it does
not declare is not drawn. [Lookup tables and
colours](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-lookup-tables.md)
covers the `context` column, and the [subcortical
tutorial](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-subcortical-atlas.md)
the atlas it builds.

## Post-processing

The raw atlas usually needs cleanup. Simplify the contours for faster
plotting using topology-preserving simplification:

``` r

ho_cort <- ho$cortical |>
  atlas_simplify(keep = 0.05)

ho_sub <- ho$subcortical |>
  atlas_simplify(keep = 0.05)
```

Lower `keep` values produce simpler polygons with fewer vertices —
important for keeping atlas file sizes manageable. The right value
depends on your atlas: parcellations with many small regions need higher
`keep` values than those with a few large ones.

### Polish the backdrop apart from the parcels

The subcortical atlas is two kinds of geometry in one object, and one
setting cannot serve both. The structures are small and compact and
carry no detail worth keeping, so they simplify hard and want
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)’s
default `close`, which is what rounds a marching-squares parcel into a
recognisable nucleus. The `cortex` silhouette is the opposite: what
makes it read as a brain is its sulcal and gyral shape, which is
fine-scale detail, and its holes. Simplified as hard as a parcel the
gyral crowns straighten into facets, and `method = "close"` fills
anything narrower than the smoothing distance — which a sulcus is — so
the hollow ribbon comes back a solid mass. Addressing them separately
costs two more lines and is the difference between a brain and a potato:

``` r

ho_sub <- ho$subcortical |>
  atlas_simplify(keep = 0.5, pattern = "^cortex") |>
  atlas_smooth(smoothness = 0.35, pattern = "^cortex", method = "chaikin") |>
  atlas_simplify(keep = 0.25, exclude = "^cortex") |>
  atlas_smooth(smoothness = 0.4, exclude = "^cortex")
```

`chaikin` rounds by moving vertices rather than dilating, so it takes
the voxel staircase off the outline and leaves every sulcus open. Count
the rings before and after if you want to see it: polishing
Hammersmith’s backdrop like a parcel took its outline from 46 rings to
19, and the settings above keep 45 of the 46.

You can also remove unwanted regions from the subcortical atlas
(ventricles, white matter), just like in the [subcortical
tutorial](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-subcortical-atlas.md):

``` r

ho_sub <- ho_sub |>
  atlas_region_remove("Ventricle", match_on = "label")
```

## Structuring atlas metadata

Before saving, clean up region names and add grouping columns. The
[post-processing
vignette](https://ggsegverse.github.io/ggseg.extra/articles/post-processing.md)
covers this in detail — the key idea is that `label` stays
machine-readable (matching the source parcellation) while `region`
becomes human-readable for plot legends.

The Harvard-Oxford atlas is a good example of both:

``` r

ho_cort <- ho_cort |>
  atlas_region_rename("Left |Right ", "") |>
  atlas_region_rename("-", " ")

subcort_metadata <- data.frame(
  region = c("thalamus", "caudate", "putamen", "pallidum",
             "hippocampus", "amygdala", "accumbens",
             "brain stem"),
  structure = c("diencephalon", "basal ganglia", "basal ganglia",
                "basal ganglia", "limbic", "limbic",
                "basal ganglia", "brainstem")
)

ho_sub <- ho_sub |>
  atlas_core_add(subcort_metadata, by = "region")
```

[`atlas_core_add()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_core_add.html)
(from ggseg.formats) does a left join into `$core` and rebuilds the
atlas in one step — no need to manually reconstruct with
[`ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/ggseg_atlas.html).

## Saving

The conventional pattern for atlas packages is to save cortical and
subcortical atlases as separate internal data objects:

``` r

.hoCort <- ho_cort
.hoSub <- ho_sub

save(
  list = c(".hoCort", ".hoSub"),
  file = "R/sysdata.rda",
  compress = "xz"
)
```

Prefixing with `.` keeps the objects hidden from the package namespace —
users access them through wrapper functions like `hoCort()` and
`hoSub()` that load and return the data on demand. See
[`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
for scaffolding an atlas package with the right structure.

## When to use wholebrain versus separate pipelines

[`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
is the right choice when you have a single volume containing cortical,
subcortical, and/or cerebellar labels and you want the pipeline to
handle the split. If you already have cortical annotations as surface
files (`.annot`, `.label.gii`, `.dlabel.nii`), subcortical segmentations
as separate volumes, and cerebellar parcellations as SUIT-space GIFTI
labels, you’re better off running
[`create_cortical_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_annotation.md),
[`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md),
and
[`create_cerebellar_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cerebellar_from_gifti.md)
independently. The separate pipelines skip the volume-to-surface
projection step entirely, which means fewer failure modes and faster
execution.

The wholebrain pipeline exists because many standard atlases —
Harvard-Oxford, Brainnetome, Schaefer+Melbourne, Buckner — ship as
single volumetric files. Converting them manually would mean splitting
the volume, projecting cortical labels by hand, transforming cerebellar
labels into SUIT space, and managing the subcortical reference geometry
yourself. The pipeline automates all of that, but it’s still the most
opinionated part of ggseg.extra and the one most likely to need human
intervention.
