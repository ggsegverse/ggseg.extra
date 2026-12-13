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
- The Harvard-Oxford *combined* atlas volume

The combined volume is the one to be careful about. An FSL install ships
Harvard-Oxford as two files, cortical and subcortical, and this tutorial
is about the single-file case. The combined image lives in [NeuroVault
collection 262](https://neurovault.org/collections/262/) and is 560 KB:

``` r

url <- paste0(
  "https://neurovault.org/media/images/262/",
  "HarvardOxford-cort_and_sub-maxprob-thr25-1mm.nii.gz.nii.gz"
)
ho_volume <- file.path(tempdir(), "ho_combined.nii.gz")
download.file(url, ho_volume, mode = "wb")
```

The doubled `.nii.gz` is not a typo: the upload kept its filename and
NeuroVault appended its own extension.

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

vol <- readNifti(ho_volume)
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
# White matter: kept, not zeroed. See below.
remapped[arr == 1L] <- 1L
remapped[arr == 12L] <- 12L

dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)
remapped_path <- file.path(output_dir, "ho_combined_remapped.nii.gz")
writeNifti(asNifti(remapped, reference = vol), remapped_path)
```

Two things to notice. First, the cortical IDs (101–148) are copied as-is
because they are already well above FreeSurfer’s reserved range, and the
white matter labels (IDs 1 and 12) are carried across unchanged. Second,
unlisted IDs are automatically excluded from the atlas, so anything you
leave out of these loops is dropped.

White matter is the one group worth saying something about. It is
deliberately kept out of the *surface* projection — it is the interior
the cortical mantle encloses, so sampling it onto the surface would fill
the sulci the ribbon exists to show. That is an argument about drawing
it alongside the cortex, not about whether it can be drawn at all, so
the pipeline builds it as an atlas of its own in step 6. Declare it in
the lookup table and it comes back in `$white_matter`; leave those IDs
out and nothing is lost but that atlas.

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

white_matter_labels <- c(
  "Left Cerebral White Matter", "Right Cerebral White Matter"
)

set.seed(42)
n <- length(subcortical_labels) +
  length(cortical_labels) +
  length(white_matter_labels)

lut <- data.frame(
  idx = c(subcort_remapped_ids, 101:148, 1L, 12L),
  label = c(subcortical_labels, cortical_labels, white_matter_labels),
  R = sample(50:220, n, replace = TRUE),
  G = sample(50:220, n, replace = TRUE),
  B = sample(50:220, n, replace = TRUE),
  A = rep(255L, n),
  type = c(
    rep("subcortical", length(subcortical_labels)),
    rep("cortical", length(cortical_labels)),
    rep("white_matter", length(white_matter_labels))
  ),
  stringsAsFactors = FALSE
)

head(lut, 10)
#>    idx                   label   R   G   B   A        type
#> 1  203  Left Lateral Ventricle  98  84 219 255 subcortical
#> 2  204           Left Thalamus 114  65  61 255 subcortical
#> 3  205            Left Caudate 202 150 177 255 subcortical
#> 4  206            Left Putamen 123 118 203 255 subcortical
#> 5  207           Left Pallidum 195 167  90 255 subcortical
#> 6  208              Brain-Stem 171 179 115 255 subcortical
#> 7  209        Left Hippocampus  98 131 105 255 subcortical
#> 8  210           Left Amygdala 177 201 201 255 subcortical
#> 9  211          Left Accumbens  96 162 147 255 subcortical
#> 10 214 Right Lateral Ventricle  73 195  74 255 subcortical
```

A lookup table is one row per label: the integer `idx` as it appears in
the volume, the `label` that integer means, an RGBA colour, and here the
`type` that says which pipeline the label belongs to. The first ten rows
are the remapped subcortical structures, which is why `idx` starts at
203 rather than 3.

The `type` column is the key piece. Without it, the pipeline falls back
to a vertex-count heuristic — counting how many surface vertices each
label covers after volume-to-surface projection — which works for
clear-cut cases but gets unreliable for regions near the
cortical/subcortical boundary. It warns whenever it runs, and you should
treat that warning as a request to declare the labels instead. If you
know which labels belong where (and you usually do), spell it out. The
column takes exactly `"cortical"`, `"subcortical"`, `"cerebellar"` or
`"white_matter"`; anything else — `"Cortical"`, `"cortex"` — stops the
build before the projection starts, naming the values it could not read,
and `NA` leaves that one label to the fallback.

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

lut <- lut_classify_anatomy(remapped_path, lut)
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
write_lut(lut, "my_atlas_LUT.txt")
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
  output_dir = output_dir,
  steps = 1:2
)

result$cortical_labels
#>  [1] "Angular Gyrus"                           
#>  [2] "Central Opercular Cortex"                
#>  [3] "Cingulate Gyrus anterior"                
#>  [4] "Cingulate Gyrus posterior"               
#>  [5] "Cuneal Cortex"                           
#>  [6] "Frontal Medial Cortex"                   
#>  [7] "Frontal Operculum Cortex"                
#>  [8] "Frontal Orbital Cortex"                  
#>  [9] "Frontal Pole"                            
#> [10] "Heschls Gyrus"                           
#> [11] "Inferior Frontal Gyrus pars opercularis" 
#> [12] "Inferior Frontal Gyrus pars triangularis"
#> [13] "Inferior Temporal Gyrus anterior"        
#> [14] "Inferior Temporal Gyrus posterior"       
#> [15] "Inferior Temporal Gyrus temporooccipital"
#> [16] "Insular Cortex"                          
#> [17] "Intracalcarine Cortex"                   
#> [18] "Juxtapositional Lobule Cortex"           
#> [19] "Lateral Occipital Cortex inferior"       
#> [20] "Lateral Occipital Cortex superior"       
#> [21] "Lingual Gyrus"                           
#> [22] "Middle Frontal Gyrus"                    
#> [23] "Middle Temporal Gyrus anterior"          
#> [24] "Middle Temporal Gyrus posterior"         
#> [25] "Middle Temporal Gyrus temporooccipital"  
#> [26] "Occipital Fusiform Gyrus"                
#> [27] "Occipital Pole"                          
#> [28] "Paracingulate Gyrus"                     
#> [29] "Parahippocampal Gyrus anterior"          
#> [30] "Parahippocampal Gyrus posterior"         
#> [31] "Parietal Operculum Cortex"               
#> [32] "Planum Polare"                           
#> [33] "Planum Temporale"                        
#> [34] "Postcentral Gyrus"                       
#> [35] "Precentral Gyrus"                        
#> [36] "Precuneous Cortex"                       
#> [37] "Subcallosal Cortex"                      
#> [38] "Superior Frontal Gyrus"                  
#> [39] "Superior Parietal Lobule"                
#> [40] "Superior Temporal Gyrus anterior"        
#> [41] "Superior Temporal Gyrus posterior"       
#> [42] "Supracalcarine Cortex"                   
#> [43] "Supramarginal Gyrus anterior"            
#> [44] "Supramarginal Gyrus posterior"           
#> [45] "Temporal Fusiform Cortex anterior"       
#> [46] "Temporal Fusiform Cortex posterior"      
#> [47] "Temporal Occipital Fusiform Cortex"      
#> [48] "Temporal Pole"
result$subcortical_labels
#>  [1] "Left Amygdala"           "Left Hippocampus"       
#>  [3] "Right Amygdala"          "Right Hippocampus"      
#>  [5] "Left Lateral Ventricle"  "Left Thalamus"          
#>  [7] "Left Caudate"            "Left Putamen"           
#>  [9] "Left Pallidum"           "Brain-Stem"             
#> [11] "Left Accumbens"          "Right Lateral Ventricle"
#> [13] "Right Thalamus"          "Right Caudate"          
#> [15] "Right Putamen"           "Right Pallidum"         
#> [17] "Right Accumbens"
result$cerebellar_labels
#> character(0)
result$white_matter_labels
#> [1] "Left Cerebral White Matter"  "Right Cerebral White Matter"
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

It is worth watching while it works, so set up progress reporting and
parallelism first. This belongs in an interactive session rather than in
a script that knits a document: `handlers(global = TRUE)` installs a
global calling handler, which errors when something else is already
handling conditions — knitr, for one.

``` r

library(progressr)
library(future)

plan(multicore, workers = 4)
handlers("cli")
handlers(global = TRUE)
```

[System
setup](https://ggsegverse.github.io/ggseg.extra/articles/system-setup.md)
goes into which
[`plan()`](https://future.futureverse.org/reference/plan.html) is worth
using for which pipeline.

``` r

ho <- create_wholebrain_from_volume(
  input_volume = remapped_path,
  input_lut = lut,
  atlas_name = "ho",
  output_dir = output_dir,
  skip_existing = FALSE,
  cleanup = FALSE
)
#> ℹ `core` of "ho_cortical" holds 2 rows of what looks like contextual geometry
#>   rather than a parcel: "lh_unknown" and "rh_unknown".
#> ℹ core is the list of parcels, so backdrop in it is coloured and ordered as a
#>   parcel.
#> ℹ Keep the geometry and drop the core row when rebuilding "ho_cortical", as
#>   `dk()` and `aseg()` do.
#> This message is displayed once per session.
#> Warning: Atlas has 11703 vertices, against a budget of 10000 for 2 white_matter region.
#> ℹ A large atlas is slow to plot and makes the package that ships it bigger.
#> ℹ `atlas_polish(atlas)` simplifies and smooths it in one step.

ho$cortical
#> 
#> ── ho_cortical ggseg atlas ─────────────────────────────────────────────────────
#> Type: cortical
#> Regions: 48
#> Hemispheres: left, right
#> Views: inferior, lateral, medial, superior
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (vertices)
#> ────────────────────────────────────────────────────────────────────────────────
#>    hemi                                   region
#> 1  left                             frontal pole
#> 2  left                           insular cortex
#> 3  left                   superior frontal gyrus
#> 4  left                     middle frontal gyrus
#> 5  left inferior frontal gyrus pars triangularis
#> 6  left  inferior frontal gyrus pars opercularis
#> 7  left                         precentral gyrus
#> 8  left                            temporal pole
#> 9  left         superior temporal gyrus anterior
#> 10 left        superior temporal gyrus posterior
#>                                          label
#> 1                              lh_Frontal_Pole
#> 2                            lh_Insular_Cortex
#> 3                    lh_Superior_Frontal_Gyrus
#> 4                      lh_Middle_Frontal_Gyrus
#> 5  lh_Inferior_Frontal_Gyrus_pars_triangularis
#> 6   lh_Inferior_Frontal_Gyrus_pars_opercularis
#> 7                          lh_Precentral_Gyrus
#> 8                             lh_Temporal_Pole
#> 9          lh_Superior_Temporal_Gyrus_anterior
#> 10        lh_Superior_Temporal_Gyrus_posterior
#>                                     display
#> 1                              Frontal_Pole
#> 2                            Insular_Cortex
#> 3                    Superior_Frontal_Gyrus
#> 4                      Middle_Frontal_Gyrus
#> 5  Inferior_Frontal_Gyrus_pars_triangularis
#> 6   Inferior_Frontal_Gyrus_pars_opercularis
#> 7                          Precentral_Gyrus
#> 8                             Temporal_Pole
#> 9          Superior_Temporal_Gyrus_anterior
#> 10        Superior_Temporal_Gyrus_posterior
#> ... with 86 more rows
```

Printing an atlas gives you its type, how many regions it holds, which
hemispheres and views it carries, whether it can be plotted in 2D and
3D, and the first rows of `$core` — the table of parcels your own data
joins against. `label` is what the parcellation called the region,
carrying its hemisphere; `region` is the plot-legend name, shared by
both sides; `display` keeps the source spelling.

The pipeline does up to six things in sequence:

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
2.  **Classify labels** — Splits labels into cortical, subcortical,
    cerebellar and white matter using the priority system described
    above.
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
6.  **Run the white matter pipeline** — Filters the volume to keep only
    the white matter labels and runs them through the same tessellation
    the subcortical step uses. This step only runs if white matter
    labels were detected in step 2.

The result is a named list with `$cortical`, `$subcortical`,
`$cerebellar` and `$white_matter` — up to four separate `ggseg_atlas`
objects. Any element is `NULL` if no labels of that type were found (or
if the corresponding step was skipped).

### The message about `unknown` rows

Projection assigns every vertex the best label it can find, and a
combined volume does not reach all of them. Harvard-Oxford stops at the
cortical ribbon, so the medial wall gets no label, and the pipeline
keeps it as geometry named `unknown` on each hemisphere — a hole in the
medial view would be worse.

Building that hemisphere’s data trips the check
[`ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/ggseg_atlas.html)
runs on any atlas with a backdrop in `$core`, so the message above is
about an atlas mid-pipeline, not the one you are handed:

``` r

grep("unknown", atlas_regions(ho$cortical), value = TRUE)
#> character(0)
grep("unknown", unique(atlas_sf(ho$cortical)$label), value = TRUE)
#> [1] "lh_unknown" "rh_unknown"
```

No region, but the geometry is there: the pipeline has already done what
the message asks for. Nothing for you to do.

## Cerebellar labels in the mix

Harvard-Oxford stops at the cerebellum, so there is nothing here for
step 5 to build and this tutorial has no cerebellar plot to show you:

``` r

result$cerebellar_labels
#> character(0)
is.null(ho$cerebellar)
#> [1] TRUE
```

That is the ordinary case for a slot with no labels behind it —
`$cerebellar` is `NULL`, step 5 never runs, and nothing warns, because a
parcellation that does not cover the cerebellum is not doing anything
wrong.

Other whole-brain parcellations do cover it — the Buckner atlas and the
combined Schaefer+Melbourne parcellations are the common examples.
Declaring those labels works exactly like the other types: set
`type = "cerebellar"` on their rows,

``` r

lut$type[lut$label %in% c("Left I-IV", "Right I-IV", "Vermis VI")] <-
  "cerebellar"
```

or name them with `force_type = list(cerebellar = ...)`, or leave them
to the heuristic. Step 5 then filters the volume to those labels,
transforms them into SUIT cerebellar space and runs the cerebellar
pipeline, and `$cerebellar` comes back a `ggseg_atlas` with SUIT flatmap
polygons and 3D meshes, ready for `ggplot() + geom_brain()` and
[`ggseg3d()`](https://ggsegverse.github.io/ggseg3d/reference/ggseg3d.html).

If the classification puts a cerebellar lobule in the subcortical bucket
or the reverse, `force_type = list(cerebellar = ...)` is the override.

For the cerebellar pipeline itself — SUIT surfaces, flatmap projection,
MNI-to-SUIT transforms, and plots of a real cerebellar atlas — see the
[cerebellar
tutorial](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-cerebellar-atlas.md).

## Checking the result

This is the pipeline most likely to need you, and most of what goes
wrong goes wrong quietly: the build succeeds, the picture looks like a
brain, and the atlas is not the one you meant. Run `verbose = TRUE` and
read these four things in order before you trust a whole-brain atlas.

**1. The classification.** Four lists, printed at the end of step 2:

    i 48 cortical, 17 subcortical, 0 cerebellar labels
    i 2 white matter labels: "Left Cerebral White Matter" and "Right
    Cerebral White Matter"

Count them against what you declared. A label in the wrong list is the
single most common fault, and it is silent — a subcortical structure
classified as cortical is projected onto the surface and comes back as a
parcel sitting on the cortex. If one is wrong, the fix is to declare it
rather than argue with the heuristic: a `type` column (see above), or
`force_type` for a one-off.

Where no `type` column covered a label, the pipeline says so rather than
guessing quietly:

    ! Classified 3 labels by surface vertex count, not by anatomy.

Treat that as a request, not a status line. The vertex count measures
how much *surface* a label covers, so a small cortical parcel and a deep
structure look identical to it.

**2. Surface coverage.** One line per hemisphere, from step 1:

    -> lh: 9312 -> 9354 labeled vertices (91% cortex, 888 medial wall)

The percentage is how much of the cortex your labels reached. For a
parcellation meant to cover the whole cortex, that number should be high
— 91% here, with the remainder being medial wall, which has no cortex to
label. A number far below what the parcellation claims to cover is the
symptom of a volume in the wrong space: the labels are landing somewhere
the surface is not. That is a `registration` problem, not a parcellation
problem.

**3. Registration.** The one that cannot be seen. `"header"` trusts the
volume’s own affine; `"mni152"` applies FreeSurfer’s MNI152-to-MNI305
transform. Choosing wrong moves every vertex about 2 mm and yields an
atlas that looks entirely plausible. Nothing in a NIfTI header records
which space it is, so no check will tell you — you have to know what
your volume is, and the pipeline writes `registration.txt` beside the
overlays so the next person can see what you chose.

**4. The regions you did not expect.** Before saving, read
[`atlas_regions()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_regions.html)
on each atlas. Anything there you would not want someone colouring by
data — `unknown`, a ventricle, a white matter label that slipped into
the subcortical list — is either context
([`atlas_region_contextual()`](https://ggsegverse.github.io/ggseg.formats/reference/region_manipulation.html))
or should be removed
([`atlas_region_remove()`](https://ggsegverse.github.io/ggseg.formats/reference/region_manipulation.html)).

### When the build stops

Three errors are worth knowing on sight, because the message names the
fix:

- **Labels that collide once made safe for a file name.** Two rows whose
  names differ only in punctuation become one snapshot file and one
  region. Rename them in the lookup table.
- **`mri_vol2surf failed to produce output`.** FreeSurfer could not
  sample your volume. Usually the volume is not where its header says it
  is, or the subject directory is missing.
- **A `type` value the column does not take.** It takes exactly
  `"cortical"`, `"subcortical"`, `"cerebellar"` and `"white_matter"`.
  This one stops the build before the projection starts, which is the
  cheapest moment to find it.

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

``` r

plot(ho_cort)
```

![Harvard-Oxford cortical parcellation on the fsaverage5 surface, 48
coloured regions across lateral, medial, inferior and superior
views.](figures/tutorial-wholebrain-atlas-plot-cortical-1.png)

The cortical half, projected from the volume onto the surface.

Lower `keep` values produce simpler polygons with fewer vertices —
important for keeping atlas file sizes manageable. The right value
depends on your atlas: parcellations with many small regions need higher
`keep` values than those with a few large ones.

### Polish the backdrop apart from the parcels

The subcortical atlas is two kinds of geometry in one object, and one
setting cannot serve both. The structures are small and compact and
carry no detail worth keeping, so they simplify hard and want
`atlas_smooth(method = "close")`, which is what rounds a
marching-squares parcel into a recognisable nucleus. It is not the
default; `chaikin` is. The `cortex` silhouette is the opposite: what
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
  atlas_smooth(smoothness = 0.4, exclude = "^cortex", method = "close")
```

``` r

plot(ho_sub)
```

![Harvard-Oxford subcortical structures across axial, coronal and
sagittal views, drawn in front of a faint cortex
silhouette.](figures/tutorial-wholebrain-atlas-plot-subcortical-1.png)

The subcortical half, with the silhouette polished apart from the
structures.

`chaikin` rounds by moving vertices rather than dilating, so it takes
the voxel staircase off the outline and leaves every sulcus open. Count
the rings before and after if you want to see it: polishing
Hammersmith’s backdrop like a parcel took its outline from 46 rings to
19, and the settings above keep 45 of the 46.

### The white matter atlas

Step 6 produced one more. It is two hemispheres of a single region — a
solid interior rather than a parcellation, which is what cerebral white
matter is when nothing has subdivided it.

Step 6 draws the same `cortex` silhouette behind it that step 4 draws
behind the subcortical structures, so this atlas is two kinds of
geometry in one object exactly as `ho_sub` is, and wants the same
four-line treatment. Polish it as a single shape and the silhouette is
the thing you lose:

``` r

ho_wm <- ho$white_matter |>
  atlas_simplify(keep = 0.5, pattern = "^cortex") |>
  atlas_smooth(smoothness = 0.35, pattern = "^cortex", method = "chaikin") |>
  atlas_simplify(keep = 0.25, exclude = "^cortex") |>
  atlas_smooth(smoothness = 0.4, exclude = "^cortex", method = "close")

ho_wm
#> 
#> ── ho_white_matter ggseg atlas ─────────────────────────────────────────────────
#> Type: white_matter
#> Regions: 1
#> Hemispheres: left, right
#> Views: axial_1, axial_2, axial_3, coronal_1, coronal_2, coronal_3,
#> sagittal_left
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (meshes)
#> ────────────────────────────────────────────────────────────────────────────────
#>    hemi                region                       label               display
#> 1  left cerebral white matter  Left_Cerebral_White_Matter Cerebral_White_Matter
#> 2 right cerebral white matter Right_Cerebral_White_Matter Cerebral_White_Matter
```

``` r

plot(ho_wm)
```

![Cerebral white matter as one region per hemisphere, across axial,
coronal and sagittal
views.](figures/tutorial-wholebrain-atlas-plot-white-matter-1.png)

The fourth atlas: white matter, built by step 6 from the same volume.

A parcellation that subdivides the white matter into named tracts comes
back here as many regions rather than two, and is worth plotting the
same way.

You can also remove unwanted regions from the subcortical atlas
(ventricles, white matter), just like in the [subcortical
tutorial](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-subcortical-atlas.md):

``` r

ho_sub <- ho_sub |>
  atlas_region_remove("Ventricle", match_on = "label")
```

## Structuring atlas metadata

The [post-processing
vignette](https://ggsegverse.github.io/ggseg.extra/articles/post-processing.md)
covers this in detail — the key idea is that `label` stays
machine-readable, matching the source parcellation, while `region` is
what a plot legend shows.

The pipeline has already done the first half of that job. It derives
`region` from your table’s labels: in lower case, hemisphere taken off,
underscores turned into spaces. `Left_Thalamus` and `Right_Thalamus`
both arrive as region `thalamus`, and the label keeps the side.

``` r

head(atlas_regions(ho_cort), 4)
#> [1] "frontal pole"           "insular cortex"         "superior frontal gyrus"
#> [4] "middle frontal gyrus"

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

ho_sub
#> 
#> ── ho_subcortical ggseg atlas ──────────────────────────────────────────────────
#> Type: subcortical
#> Regions: 8
#> Hemispheres: left, NA, right
#> Views: axial_1, axial_2, axial_3, coronal_1, coronal_2, coronal_3,
#> sagittal_left
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (meshes)
#> ────────────────────────────────────────────────────────────────────────────────
#>     hemi      region            label     display     structure
#> 1   left    thalamus    Left_Thalamus    Thalamus  diencephalon
#> 2   left     caudate     Left_Caudate     Caudate basal ganglia
#> 3   left     putamen     Left_Putamen     Putamen basal ganglia
#> 4   left    pallidum    Left_Pallidum    Pallidum basal ganglia
#> 5   <NA>  brain stem       Brain-Stem  Brain-Stem     brainstem
#> 6   left hippocampus Left_Hippocampus Hippocampus        limbic
#> 7   left    amygdala    Left_Amygdala    Amygdala        limbic
#> 8   left   accumbens   Left_Accumbens   Accumbens basal ganglia
#> 9  right    thalamus   Right_Thalamus    Thalamus  diencephalon
#> 10 right     caudate    Right_Caudate     Caudate basal ganglia
#> ... with 5 more rows
```

`structure` has arrived from the join, alongside the `region` the
pipeline derived and the `label` Harvard-Oxford gave it.

[`atlas_core_add()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_core_add.html)
(from ggseg.formats) does a left join into `$core` and rebuilds the
atlas in one step — no need to manually reconstruct with
[`ggseg_atlas()`](https://ggsegverse.github.io/ggseg.formats/reference/ggseg_atlas.html).
It joins on `region`, so those lowercase names are the keys to write in
your own table.

What is left to do by hand is the half the pipeline cannot guess:
grouping columns like `structure` above, and any renaming the
parcellation deserves that its own labels do not spell out.

## Saving

The pipeline hands back one list holding several atlases, and that list
is not what you save. [`save()`](https://rdrr.io/r/base/save.html)
stores *named objects from an environment*, found by name through its
`list` argument, so each atlas has to be assigned to an object of its
own first. `save(ho, ...)` would store the whole pipeline result —
cortical, subcortical and white matter in one blob — under a single
name, which is not what any wrapper function expects to load.

So assign each atlas you intend to ship, then name those objects:

``` r

.hoCort <- ho_cort
.hoSub <- ho_sub
.hoWM <- ho_wm

save(
  list = c(".hoCort", ".hoSub", ".hoWM"),
  file = "R/sysdata.rda",
  compress = "xz"
)
```

The names in `list` are strings, and
[`save()`](https://rdrr.io/r/base/save.html) does not check that they
mean what you think: a typo stores nothing under that name and fails,
while a name left over from an earlier draft stores a stale object
without complaint. Keep the assignment and the string next to each
other, as above.

Prefixing with `.` keeps the objects hidden from the package namespace —
users access them through wrapper functions like `hoCort()` and
`hoSub()` that load and return the data on demand. See
[`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md)
for scaffolding an atlas package with the right structure.

## When to use wholebrain versus separate pipelines

[`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
is the right choice when you have a single volume containing cortical,
subcortical, cerebellar and/or white matter labels and you want the
pipeline to handle the split. If you already have cortical annotations
as surface files (`.annot`, `.label.gii`, `.dlabel.nii`), subcortical
segmentations as separate volumes, and cerebellar parcellations as
SUIT-space GIFTI labels, you’re better off running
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

## Publishing it

`use_data()` puts the atlas in a package; it does not make that package
something anyone else can install. [Publishing an
atlas](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-publishing-an-atlas.md)
picks up from here — scaffolding the repository with
[`setup_atlas_repo()`](https://ggsegverse.github.io/ggseg.extra/reference/setup_atlas_repo.md),
filling in `DESCRIPTION`, the build script that regenerates the atlas
from source, continuous integration, getting it onto GitHub and tagging
a release.

If the atlas covers a parcellation other people use, consider
contributing it to [ggsegverse](https://github.com/ggsegverse) rather
than keeping it to yourself: an atlas in the ecosystem is installed the
same way as every other, and gets the same checks run against it.
