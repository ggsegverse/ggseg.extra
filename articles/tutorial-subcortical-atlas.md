# Tutorial: Creating a subcortical atlas

Subcortical atlases represent the structures beneath the cortical
surface: thalamus, hippocampus, amygdala, caudate, putamen, and others.
They come from volumetric segmentations like FreeSurfer’s `aseg.mgz`,
where each voxel is assigned a label.

The pipeline tessellates labelled voxel regions into 3D meshes and
(optionally) creates 2D projection views that collapse a slab of the
volume onto a single plane.

This tutorial recreates the aseg atlas — the same pipeline behind
`data-raw/make_aseg_atlas.R` in ggseg.formats.

## What you need

- FreeSurfer installed with the `fsaverage5` subject

``` r

library(ggseg.extra)
library(dplyr)
```

``` r

fs_dir <- freesurfer::fs_dir()
subjects_dir <- file.path(fs_dir, "subjects")

aseg_volume <- file.path(subjects_dir, "fsaverage5", "mri", "aseg.mgz")
color_lut <- file.path(fs_dir, "ASegStatsLUT.txt")

if (!file.exists(color_lut)) {
  color_lut <- file.path(fs_dir, "FreeSurferColorLUT.txt")
}
```

## Regions and context

[`create_subcortical_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_subcortical_from_volume.md)
takes a segmentation volume and a colour lookup table, and the table
does more than name things. It decides what the atlas is made of:

- a label the table lists is a **region**, with a colour, a 3D mesh and
  a shape in each 2D view;
- a row whose `context` column is `TRUE` is **context**: grey anatomy
  the regions are drawn against, with no mesh;
- a row whose `context` column names a group joins one silhouette called
  after it, so a parcellation’s cortical labels marked
  `context = "cortex"` are one ribbon rather than a patchwork;
- a label that is in the volume but not in the table is **not drawn** at
  all.

Nothing is worked out from a label’s id or its name, so the table is
where the decision is made. That cuts both ways: a volume carrying a
whole `aparc+aseg` holds a hundred labels this atlas is not about, and
leaving them undeclared is what keeps white matter and the ventricles
off the picture — draw them and they fill the hollow the ribbon reads
by. For a subcortical atlas the cortex is the obvious context — it shows
where the deep structures sit without competing for colour — so say so
before building:

``` r

lut <- read_lut(color_lut)
lut$context <- grepl("Cortex", lut$label)

lut[lut$context, c("idx", "label", "context")]
#>    idx                   label context
#> 3    3    Left-Cerebral-Cortex    TRUE
#> 7    8  Left-Cerebellum-Cortex    TRUE
#> 23  42   Right-Cerebral-Cortex    TRUE
#> 27  47 Right-Cerebellum-Cortex    TRUE
```

Deciding this in the table, rather than turning the cortex grey
afterwards, changes how it is drawn. A region is projected through the
whole slab it sits in, which turns a cortical ribbon into a solid shape.
Context is traced on a single slice, so the ribbon keeps its folds.

## Creating the atlas

Each structure’s hemisphere is read from its label (`Left-Thalamus`,
`Right-Putamen`); if your labels don’t carry one, give the table a
`hemi` column, as [Lookup tables and
colours](https://ggsegverse.github.io/ggseg.extra/articles/tutorial-lookup-tables.md)
describes. The pipeline tessellates each region into a 3D mesh, then
creates 2D projection views:

``` r

aseg_raw <- create_subcortical_from_volume(
  input_volume = aseg_volume,
  input_lut = lut,
  atlas_name = "aseg"
)

aseg_raw
#> 
#> ── aseg ggseg atlas ────────────────────────────────────────────────────────────
#> Type: subcortical
#> Regions: 25
#> Hemispheres: left, NA, right
#> Views: axial_1, axial_2, coronal_1, coronal_2, sagittal_left, axial_3,
#> coronal_3
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (meshes)
#> ────────────────────────────────────────────────────────────────────────────────
#>    hemi                  region                        label
#> 1  left   cerebral white matter   Left-Cerebral-White-Matter
#> 2  left       lateral ventricle       Left-Lateral-Ventricle
#> 3  left            inf lat vent            Left-Inf-Lat-Vent
#> 4  left cerebellum white matter Left-Cerebellum-White-Matter
#> 5  left                thalamus                Left-Thalamus
#> 6  left                 caudate                 Left-Caudate
#> 7  left                 putamen                 Left-Putamen
#> 8  left                pallidum                Left-Pallidum
#> 9  <NA>           3rd ventricle                3rd-Ventricle
#> 10 <NA>           4th ventricle                4th-Ventricle
#>                    display
#> 1    Cerebral-White-Matter
#> 2        Lateral-Ventricle
#> 3             Inf-Lat-Vent
#> 4  Cerebellum-White-Matter
#> 5                 Thalamus
#> 6                  Caudate
#> 7                  Putamen
#> 8                 Pallidum
#> 9            3rd-Ventricle
#> 10           4th-Ventricle
#> ... with 29 more rows
```

``` r

plot(aseg_raw)
```

![The full aseg segmentation across all seven projection views, every
region filled, including white matter and ventricles, with the cortex in
grey behind them.](figures/tutorial-subcortical-atlas-plot-raw-1.png)

Stage 1 — everything aseg labels, on every view the pipeline made.

That is the whole segmentation, and it is not yet an atlas anyone would
want: white matter dominates the picture, and half the views say the
same thing twice. The rest of this tutorial is subtraction.

The default pipeline creates seven projection views focused on the
subcortical range: three axial slabs, three coronal slabs, and one
sagittal (`axial_1` to `axial_3`, `coronal_1` to `coronal_3`,
`sagittal_left`). Each view collapses a slab of the volume onto a single
plane, giving you spatial context without the complexity of individual
slices.

## Removing unwanted regions

The aseg segmentation contains everything — white matter, ventricles,
CSF. For a subcortical atlas, most of these are noise. Remove them:

``` r

aseg_raw <- aseg_raw |>
  atlas_region_remove("White-Matter", match_on = "label") |>
  atlas_region_remove("WM-hypointensities", match_on = "label") |>
  atlas_region_remove("-Ventricle", match_on = "label") |>
  atlas_region_remove("-Vent$", match_on = "label") |>
  atlas_region_remove("CSF", match_on = "label")
```

Patterns are regular expressions, so `-Vent$` matches “3rd-Vent” and
“4th-Vent” without catching “Ventral-DC.”

``` r

plot(aseg_raw)
```

![The same views with white matter, ventricles and CSF gone, leaving the
deep grey structures on the grey
cortex.](figures/tutorial-subcortical-atlas-plot-removed-1.png)

Stage 2 — the structures we actually want, once the bulk tissue is gone.

The white matter is gone, and what is left is what the atlas is for. The
grey cortex stays: the table declared it context, not a region, so it
gives the structures somewhere to sit without taking a colour.

## Changing your mind about context

The table is the place to decide, but not the only chance.
[`atlas_region_contextual()`](https://ggsegverse.github.io/ggseg.formats/reference/region_manipulation.html)
turns a region of an atlas you already have into context, and
[`atlas_context_remove()`](https://ggsegverse.github.io/ggseg.formats/reference/region_manipulation.html)
drops the context altogether:

``` r

# Grey out the brain stem as well
aseg_raw |>
  atlas_region_contextual("Brain-Stem", match_on = "label")

# No backdrop at all
aseg_raw |>
  atlas_context_remove()
```

A region made context this way keeps the shape it was built with,
projected through its slab, so for anything with folds the table gives
the better picture.

## Selecting views

Not all projection views are equally useful. Keep the ones that show
your structures best:

``` r

aseg_raw <- aseg_raw |>
  atlas_view_keep("axial_3|coronal_2|coronal_3|sagittal_left")
```

``` r

plot(aseg_raw)
```

![One axial, two coronal and one sagittal view of the deep grey
structures, the other three views
gone.](figures/tutorial-subcortical-atlas-plot-views-1.png)

Stage 3 — only the views that show the structures well.

Three views are gone. Two showed almost nothing, and one added no
information while costing as much space as the views that carry the
atlas — the reader still has to check it to find that out.

## Cleaning up the layout

Gather views into a compact arrangement:

``` r

aseg_raw <- aseg_raw |>
  atlas_view_gather()
```

``` r

plot(aseg_raw)
```

![The same four views packed together, with the empty space between them
closed up.](figures/tutorial-subcortical-atlas-plot-gathered-1.png)

Stage 4 — gathered. Same geometry, less white space.

Nothing was added or removed here; the views were simply packed
together. It matters more than it sounds: an atlas is usually printed
small, and the white space between views is space the structures could
have had.

## Tidying the geometry

Every outline here is still made of mesh triangle edges, so each nucleus
is bounded by a staircase rather than a line anyone would draw.
[`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)
gives the price, and says where it is being paid:

``` r

vertices <- count_vertices(aseg_raw)

sum(vertices)
#> [1] 12031
sum(vertices[grepl(context_pattern(aseg_raw), names(vertices))])
#> [1] 8803
```

Most of the atlas is the cortex. That matters for what comes next: the
`create_*()` functions warn above ten thousand vertices, and here the
context geometry alone accounts for the bulk of it.

Tidying is a separate post-processing step in two parts —
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
drops vertices,
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
rounds off what is left — and on a subcortical atlas **both have to be
applied twice**, because the context and the structures want opposite
things. The silhouette is only useful while its sulci and gyri survive,
so it needs gentle settings; the nuclei need firmer ones to read as
smooth shapes. A single pass tuned for nuclei flattens the cortical
ribbon into a blob.

Simplify each separately. `context_pattern`, handed over without
brackets, selects whatever this atlas draws as context:

``` r

aseg_raw <- aseg_raw |>
  atlas_simplify(keep = 0.5, pattern = context_pattern) |>
  atlas_simplify(keep = 0.25, exclude = context_pattern)

sum(count_vertices(aseg_raw))
#> [1] 7055
```

``` r

plot(aseg_raw)
```

![The same four views after simplification, with fewer vertices and
straighter but still angular outlines on both the structures and the
cortex
silhouette.](figures/tutorial-subcortical-atlas-plot-simple-1.png)

Stage 5 — simplified. Most of the vertices are gone; the corners they
left behind are not.

`keep = 0.5` on the context is deliberately mild. It drops roughly a
quarter of the contour rings, which is a real loss, but the alternative
is a silhouette whose sulci close up as soon as it is smoothed.
Simplification is topology-aware, so neighbouring structures lose the
same vertices and no gaps open between them.

Then smooth each separately, naming the method both times:

``` r

aseg_simple <- aseg_raw

aseg_raw <- aseg_raw |>
  atlas_smooth(
    smoothness = 0.35,
    pattern = context_pattern,
    method = "chaikin"
  ) |>
  atlas_smooth(
    smoothness = 0.4,
    exclude = context_pattern,
    method = "close"
  )

sum(count_vertices(aseg_raw))
#> [1] 8428
```

``` r

plot(aseg_raw)
```

![The same four views after smoothing, with rounded structure outlines
and a cortex silhouette that still shows its
sulci.](figures/tutorial-subcortical-atlas-plot-smooth-1.png)

Stage 6 — smoothed. The staircases are gone and the silhouette still has
its folds.

`method = "chaikin"` is the default, and for the context it is the one
to keep. `method = "close"` dilates and then erodes, which fills any
hole narrower than the smoothing distance — and on a cortex silhouette
those holes are the sulci, so asking for it destroys exactly what the
context is for. Chaikin’s corner-cutting preserves rings instead.

Rather than take that on trust, smooth the same silhouette both ways and
count the closed contours that survive. A sulcus, to the geometry, is a
ring; vertices will not show it, because both methods resample:

``` r

# Only the context, whose rings are what is at stake. `group` restarts per
# view, so the view belongs in the key.
count_context_rings <- function(atlas) {
  polys <- atlas_polygons(atlas)
  keep <- grepl(context_pattern(atlas), polys$label)
  sum(vapply(
    polys$geometry[keep],
    function(p) nrow(unique(as.data.frame(p)[c("view", "group", "subgroup")])),
    integer(1)
  ))
}

both <- lapply(c(chaikin = "chaikin", close = "close"), function(m) {
  atlas_smooth(
    aseg_simple,
    smoothness = 0.35,
    pattern = context_pattern,
    method = m
  )
})

c(
  before = count_context_rings(aseg_simple),
  vapply(both, count_context_rings, integer(1))
)
#>  before chaikin   close 
#>     224     189      47
```

Chaikin keeps most of the silhouette’s rings; `close` keeps markedly
fewer, and a lost ring is a notch that has closed up. The two figures
below show the same thing at publication size.

``` r

plot(both$chaikin)
```

![All four views after smoothing the silhouette with chaikin; its sulcal
notches still cut into the
outline.](figures/tutorial-subcortical-atlas-plot-smooth-chaikin-1.png)

Chaikin — the default. The whole atlas is shown; look at the silhouette
behind the structures, whose folds survive the rounding.

``` r

plot(both$close)
```

![The same four views smoothed with close; the silhouette is thicker and
its narrower notches have
merged.](figures/tutorial-subcortical-atlas-plot-smooth-close-1.png)

`close` — a thicker, plainer silhouette. The broad folds remain; the
narrow ones have closed up, which is what the ring count measures.

Notice that the count went back up. Smoothing is not a reduction step:
chaikin, the default, subdivides each corner it cuts, and `close`
resamples what it traces. Simplify to set the budget, smooth to set the
look, and read the total after both rather than after either.

These four numbers — two thresholds and two smoothing strengths — are
the ones worth experimenting with, and none of them requires re-running
the pipeline.

## Adding metadata

The raw labels are technical identifiers like “Left-Thalamus”, and the
pipeline derives `region` from them.
[`atlas_core_add()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_core_add.html)
joins a study’s own grouping onto `core` and hands back the atlas, so
there is no need to take it apart and reassemble it — which is also how
an atlas loses the space and provenance it was built with.

``` r

# Key the table on the atlas's own spelling of `region`. The pipeline has
# already lowercased and de-punctuated what the LUT called "Left-Thalamus",
# so there is nothing left to normalise.
aseg_metadata <- data.frame(
  region = c(
    "thalamus", "caudate", "putamen", "pallidum",
    "hippocampus", "amygdala", "accumbens area", "ventraldc",
    "brain stem"
  ),
  structure = c(
    "diencephalon", "basal ganglia", "basal ganglia", "basal ganglia",
    "limbic", "limbic", "basal ganglia", "diencephalon",
    "brainstem"
  )
)

aseg <- aseg_raw |>
  atlas_core_add(aseg_metadata, by = "region") |>
  atlas_region_rename("^accumbens area$", "nucleus accumbens", match_on = "region") |>
  atlas_region_rename("^ventraldc$", "ventral DC", match_on = "region")
```

## Rebuilding and saving

Construct the final atlas from modified components:

``` r

aseg
#> 
#> ── aseg ggseg atlas ────────────────────────────────────────────────────────────
#> Type: subcortical
#> Regions: 17
#> Hemispheres: left, NA, right
#> Views: axial_3, coronal_2, coronal_3, sagittal_left
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (meshes)
#> ────────────────────────────────────────────────────────────────────────────────
#>    hemi            region               label        display     structure
#> 1  left          thalamus       Left-Thalamus       Thalamus  diencephalon
#> 2  left           caudate        Left-Caudate        Caudate basal ganglia
#> 3  left           putamen        Left-Putamen        Putamen basal ganglia
#> 4  left          pallidum       Left-Pallidum       Pallidum basal ganglia
#> 5  <NA>        brain stem          Brain-Stem     Brain-Stem     brainstem
#> 6  left       hippocampus    Left-Hippocampus    Hippocampus        limbic
#> 7  left          amygdala       Left-Amygdala       Amygdala        limbic
#> 8  left nucleus accumbens Left-Accumbens-area Accumbens-area basal ganglia
#> 9  left        ventral DC      Left-VentralDC      VentralDC  diencephalon
#> 10 left            vessel         Left-vessel         vessel          <NA>
#> ... with 17 more rows
```

``` r

sort(atlas_labels(aseg))
#>  [1] "Brain-Stem"           "CC_Anterior"          "CC_Central"          
#>  [4] "CC_Mid_Anterior"      "CC_Mid_Posterior"     "CC_Posterior"        
#>  [7] "Left-Accumbens-area"  "Left-Amygdala"        "Left-Caudate"        
#> [10] "Left-choroid-plexus"  "Left-Hippocampus"     "Left-Pallidum"       
#> [13] "Left-Putamen"         "Left-Thalamus"        "Left-VentralDC"      
#> [16] "Left-vessel"          "Optic-Chiasm"         "Right-Accumbens-area"
#> [19] "Right-Amygdala"       "Right-Caudate"        "Right-choroid-plexus"
#> [22] "Right-Hippocampus"    "Right-Pallidum"       "Right-Putamen"       
#> [25] "Right-Thalamus"       "Right-VentralDC"      "Right-vessel"

table(atlas_core(aseg)$structure)
#> 
#> basal ganglia     brainstem  diencephalon        limbic 
#>             8             1             4             4
```

``` r

plot(aseg)
```

![The same four views as the previous figure, unchanged; the structures
now carry readable names in the atlas core rather than FreeSurfer
identifiers.](figures/tutorial-subcortical-atlas-plot-1.png)

Stage 7 — the finished atlas. Same geometry as stage 6; what changed is
the names behind it.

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
