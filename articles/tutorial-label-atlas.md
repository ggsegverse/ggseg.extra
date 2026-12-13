# Tutorial: Creating an atlas from label files

Sometimes you have brain regions defined as individual FreeSurfer label
files rather than a complete annotation. This happens when you extract
results from vertex-wise analyses, combine regions from different
sources, or work with manually defined ROIs.

[`create_cortical_from_labels()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_labels.md)
builds an atlas from a collection of `.label` files.

## What label files contain

FreeSurfer label files are text files that list which vertices belong to
a region:

    #!ascii label
    5432
    1234  -23.5  12.3  45.6  0.0
    1235  -23.8  12.1  45.9  0.0
    ...

The first line is a header, the second is the vertex count, and
subsequent lines contain the vertex index and its coordinates. Label
files conventionally include hemisphere in the filename:
`lh.motor.label` or `rh.motor.label`.

``` r

library(ggseg.extra)
library(ggseg)
library(ggplot2)
library(dplyr)
```

## Basic usage

Collect your label files and create an atlas:

``` r

label_dir <- file.path(
  freesurfer::fs_dir(), "subjects", "fsaverage5", "label"
)

ba_labels <- list.files(
  label_dir,
  pattern = "^[lr]h\\.BA[0-9]+.*\\.label$",
  full.names = TRUE
)

length(ba_labels)
#> [1] 18
head(basename(ba_labels))
#> [1] "lh.BA1_exvivo.label"  "lh.BA2_exvivo.label"  "lh.BA3a_exvivo.label"
#> [4] "lh.BA3b_exvivo.label" "lh.BA44_exvivo.label" "lh.BA45_exvivo.label"
```

``` r

ba_atlas <- create_cortical_from_labels(
  label_files = ba_labels,
  atlas_name = "brodmann"
)
#> Warning: Dropping 1 label with no geometry.
#> ✖ Dropped: "lh_BA3a_exvivo"
#> ℹ A label kept in core without a shape counts towards the region total and
#>   cannot be drawn.

ba_atlas
#> 
#> ── brodmann ggseg atlas ────────────────────────────────────────────────────────
#> Type: cortical
#> Regions: 9
#> Hemispheres: left, right
#> Views: lateral, medial
#> Palette: ✖
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (vertices)
#> ────────────────────────────────────────────────────────────────────────────────
#>     hemi      region          label     display
#> 1   left  ba1 exvivo  lh_BA1_exvivo  BA1_exvivo
#> 2   left  ba2 exvivo  lh_BA2_exvivo  BA2_exvivo
#> 3   left ba3b exvivo lh_BA3b_exvivo BA3b_exvivo
#> 4   left ba44 exvivo lh_BA44_exvivo BA44_exvivo
#> 5   left ba45 exvivo lh_BA45_exvivo BA45_exvivo
#> 6   left ba4a exvivo lh_BA4a_exvivo BA4a_exvivo
#> 7   left ba4p exvivo lh_BA4p_exvivo BA4p_exvivo
#> 8   left  ba6 exvivo  lh_BA6_exvivo  BA6_exvivo
#> 9  right  ba1 exvivo  rh_BA1_exvivo  BA1_exvivo
#> 10 right  ba2 exvivo  rh_BA2_exvivo  BA2_exvivo
#> ... with 7 more rows
```

The function detects hemisphere from filename prefixes (`lh.` or `rh.`)
and derives region names from the rest of the filename.

## Custom names and colours

Override auto-detected names when the filenames don’t produce readable
labels:

``` r

atlas <- create_cortical_from_labels(
  label_files = c(
    "lh.motor.label", "rh.motor.label",
    "lh.visual.label", "rh.visual.label"
  ),
  region_names = c(
    "primary motor", "primary motor",
    "primary visual", "primary visual"
  ),
  colours = c("#E74C3C", "#E74C3C", "#3498DB", "#3498DB")
)
```

Left and right hemisphere versions of the same region should share the
same region name — the hemisphere column distinguishes them.

This set does not quite manage it: `lh.BA3a_exvivo` projects to no
polygons at this resolution, so the pipeline drops it and says so,
leaving eight regions on the left against nine on the right. A label
kept in `core` without geometry would count towards the region total and
still not draw, which is why dropping it is the safer default.

## The 2D geometry

There is nothing extra to switch on: the call above already ran the full
pipeline, the same one behind
[`create_cortical_from_annotation()`](https://ggsegverse.github.io/ggseg.extra/reference/create_cortical_from_annotation.md),
projecting the inflated mesh triangles straight to 2D and converting
them to sf polygons. The atlas is ready to plot.

``` r

atlas_views(ba_atlas)
#> [1] "lateral" "medial"
```

``` r

plot(ba_atlas)
```

![Brodmann area regions straight from the pipeline, drawn on a grey
cortical silhouette, with stepped boundaries traced from the
mesh.](figures/tutorial-label-atlas-plot-raw-1.png)

Stage 1 — straight out of the pipeline, boundaries still following the
mesh.

The boundaries are staircases, because the pipeline traces the edges of
mesh triangles rather than drawing a line through them.

Four label files cover a small part of the cortex, and the grey behind
them is the rest of it. Any vertex no label claims becomes a silhouette
region, `lh_cortex` or `rh_cortex`, so a sparse parcellation still reads
as somewhere on a brain rather than as shapes in empty space. It is
context rather than a region: it is not in `$core`, so it takes no
colour and no legend entry, and
[`context_pattern()`](https://ggsegverse.github.io/ggseg.extra/reference/context_pattern.md)
matches it when you want to treat it differently from the regions — as
the next section does.

## Tidying the geometry

As with any pipeline output, the polygons arrive at mesh resolution.
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
drops vertices and
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
rounds off what is left:

``` r

sum(count_vertices(ba_atlas))
#> [1] 5329

ba_atlas <- ba_atlas |>
  atlas_simplify(keep = 0.2, exclude = context_pattern) |>
  atlas_smooth(exclude = context_pattern)

sum(count_vertices(ba_atlas))
#> [1] 3731
```

``` r

plot(ba_atlas)
```

![The same Brodmann regions after simplification and smoothing, with
rounded boundaries.](figures/tutorial-label-atlas-plot-tidy-1.png)

Stage 2 — simplified and smoothed.

The totals above show what the two steps cost, and the areas read more
cleanly for it — which is the trade this step exists to make.

## Post-processing

Clean up region names:

``` r

# The pipeline has already turned "lh.BA1_exvivo.label" into region
# "ba1 exvivo"; what is left to drop is the suffix, with the space the
# sanitiser put there. `atlas_region_rename()` edits `region` and hands the
# atlas back, so nothing else about it has to be rebuilt.
ba_atlas <- atlas_region_rename(
  ba_atlas,
  " exvivo$",
  "",
  match_on = "region"
)

sort(unique(atlas_regions(ba_atlas)))
#> [1] "ba1"  "ba2"  "ba3a" "ba3b" "ba44" "ba45" "ba4a" "ba4p" "ba6"
```

``` r

ggplot() +
  geom_brain(atlas = ba_atlas, aes(fill = region)) +
  scale_fill_viridis_d(na.value = "grey80") +
  theme_void()
```

![2D brain atlas plot showing Brodmann area regions across lateral and
medial views of both hemispheres, filled with a viridis colour
scale.](figures/tutorial-label-atlas-plot-1.png)

Stage 3 — the finished atlas, drawn through ggplot2 with a viridis fill.

[`plot()`](https://rdrr.io/r/graphics/plot.default.html) is the quick
look — base graphics, the atlas’s own palette, no customisation. When
you want to control the colours, go through ggplot2:
[`geom_brain()`](https://ggsegverse.github.io/ggseg/reference/ggbrain.html)
draws the same atlas as a layer you can add scales and themes to. Map
something to `fill` when you do, or there is nothing for a fill scale to
colour and every region comes back as `na.value`.

## Finding label files

FreeSurfer ships with several sets of label files. Brodmann areas are
the most common:

``` r

label_dir <- file.path(
  freesurfer::fs_dir(), "subjects", "fsaverage5", "label"
)

length(list.files(label_dir, "^[lr]h\\.BA.*\\.label$", full.names = TRUE))
#> [1] 18
```

Other useful labels include V1/V2, MT, and entorhinal cortex. Any label
file that maps to the same surface (typically fsaverage5) can be
combined into one atlas.

## Combining regions from different sources

Label-based atlases are useful when you want to mix regions from
different analyses or atlases. Each label file is independent, so you
can combine freely:

``` r

my_labels <- c(
  "lh.BA1_exvivo.label",
  "lh.BA2_exvivo.label",
  "lh.V1.label",
  "rh.BA1_exvivo.label",
  "rh.BA2_exvivo.label",
  "rh.V1.label"
)

atlas <- create_cortical_from_labels(
  label_files = file.path(label_dir, my_labels),
  atlas_name = "somatosensory_visual",
  region_names = c(
    "BA1", "BA2", "V1",
    "BA1", "BA2", "V1"
  ),
  colours = c(
    "#E74C3C", "#C0392B", "#3498DB",
    "#E74C3C", "#C0392B", "#3498DB"
  )
)
```

The only constraint is that all label files must reference the same
surface mesh. Labels created for fsaverage won’t match fsaverage5
vertices without resampling.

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
