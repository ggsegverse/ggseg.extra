# Tutorial: Creating a tract atlas

Tract atlases represent white matter pathways derived from diffusion MRI
tractography. Unlike cortical or subcortical atlases where regions are
contiguous surfaces, tracts are tube-like structures that follow
streamline bundles through the brain.

The pipeline reads tractography files, computes a centerline for each
tract, wraps it in a tube mesh, and (optionally) creates 2D projection
views.

This tutorial recreates the TRACULA atlas — the same pipeline behind
`data-raw/make_tracula_atlas.R` in ggseg.formats.

## What you need

- FreeSurfer installed with TRACULA training data (`trctrain/`)

``` r

library(ggseg.extra)
library(dplyr)
```

## Finding tractography files

TRACULA training data ships with FreeSurfer in the `trctrain/`
directory. Each `.trk` file contains streamlines for one tract:

``` r

fs_dir <- freesurfer::fs_dir()
tract_dir <- file.path(fs_dir, "trctrain", "hcp", "mgh_1017", "mni")

tract_files <- list.files(tract_dir, pattern = "\\.trk$", full.names = TRUE)
aseg_file <- file.path(tract_dir, "aparc+aseg.nii.gz")

length(tract_files)
#> [1] 42
```

The `aparc+aseg.nii.gz` provides cortex outlines for 2D projections. If
it’s missing, you can still create a 3D-only atlas.

## Creating the atlas

[`create_tract_from_tractography()`](https://ggsegverse.github.io/ggseg.extra/reference/create_tract_from_tractography.md)
reads each tractography file, computes a centerline, and generates a
tube mesh around it. The `input_aseg` provides cortex context for 2D
views:

> **The tracts and the `aseg` must be the same brain**
>
> Nothing checks this, and nothing errors when it is false. Both are
> rasterised onto a shared grid, so tracts drawn on their own template
> against a reference from another one line up on paper and overhang the
> silhouette in every panel: one atlas we rebuilt spanned 192 mm front
> to back against a brain of 170 mm, with 40% of its voxels outside the
> brain altogether.
>
> If the tracts come from a different template, register them first —
> [`coregister_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/coregister_volume.md),
> or `mri_robust_register` and `mri_vol2vol` — so the labels are in the
> reference’s space before the build sees them.

> **Say which space the volume is in**
>
> `anatomical_space` tells the build what `input_aseg` — and so the
> streamlines — are in. The TRACULA training data ships on the FSL/SPM
> MNI152 1 mm grid, so `"mni152"` is the honest answer, and the finished
> centerlines are converted to MNI305 on the way out. That is what lets
> the atlas be drawn beside one built on `fsaverage`:
> [`ggseg3d::add_atlas()`](https://ggsegverse.github.io/ggseg3d/reference/add_atlas.html)
> compares the two atlases’ spaces and skips the pair rather than
> misplacing one of them.
>
> Leave it out and the atlas simply does not record a space, which is
> the right answer when you do not know — but
> [`add_atlas()`](https://ggsegverse.github.io/ggseg3d/reference/add_atlas.html)
> will then decline to combine it.
>
> Do not confuse it with `coord_space`, directly below, which says
> whether the streamline numbers are voxel indices or millimetres rather
> than what those millimetres mean.

``` r

tracula_raw <- create_tract_from_tractography(
  input_tracts = tract_files,
  input_aseg = aseg_file,
  atlas_name = "tracula",
  anatomical_space = "mni152"
)

tracula_raw
#> 
#> ── tracula ggseg atlas ─────────────────────────────────────────────────────────
#> Type: tract
#> Regions: 26
#> Hemispheres: midline, left, right
#> Views: axial_1, axial_2, axial_3, coronal_1, coronal_2, coronal_3,
#> sagittal_midline, sagittal_left, sagittal_right
#> Palette: ✖
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (centerlines)
#> ────────────────────────────────────────────────────────────────────────────────
#>       hemi               region                label              display
#> 1  midline       acomm.bbr.prep       acomm.bbr.prep       acomm.bbr.prep
#> 2  midline    cc.bodyc.bbr.prep    cc.bodyc.bbr.prep    cc.bodyc.bbr.prep
#> 3  midline    cc.bodyp.bbr.prep    cc.bodyp.bbr.prep    cc.bodyp.bbr.prep
#> 4  midline   cc.bodypf.bbr.prep   cc.bodypf.bbr.prep   cc.bodypf.bbr.prep
#> 5  midline   cc.bodypm.bbr.prep   cc.bodypm.bbr.prep   cc.bodypm.bbr.prep
#> 6  midline    cc.bodyt.bbr.prep    cc.bodyt.bbr.prep    cc.bodyt.bbr.prep
#> 7  midline     cc.genu.bbr.prep     cc.genu.bbr.prep     cc.genu.bbr.prep
#> 8  midline  cc.rostrum.bbr.prep  cc.rostrum.bbr.prep  cc.rostrum.bbr.prep
#> 9  midline cc.splenium.bbr.prep cc.splenium.bbr.prep cc.splenium.bbr.prep
#> 10    left          af.bbr.prep       lh.af.bbr.prep          af.bbr.prep
#> ... with 32 more rows
```

``` r

plot(tracula_raw)
```

![All reconstructed tracts on every projection view the pipeline
produced, crowded and
overlapping.](figures/tutorial-tract-atlas-plot-raw-1.png)

Stage 1 — every tract on every view the pipeline made.

Key parameters, all passed together in `tube_opts`:

- **`tube_radius`** controls tube thickness. Larger values make tracts
  more visible at the cost of anatomical precision. It also takes
  `"density"`, to scale thickness by how many streamlines pass through
  each point.
- **`tube_segments`** controls the number of vertices around the tube
  circumference. Six gives hexagonal cross-sections; 12+ gives smoother
  tubes.
- **`n_points`** controls centerline resolution. More points capture
  finer curvature.

``` r

create_tract_from_tractography(
  input_tracts = tract_files,
  input_aseg = aseg_file,
  atlas_name = "tracula",
  tube_opts = list(tube_radius = 3, tube_segments = 12)
)
```

## Post-processing

### Selecting views

Keep the projections that show your tracts best:

``` r

tracula_raw <- tracula_raw |>
  atlas_view_keep(c("axial_2", "coronal_3", "sagittal_midline"))
```

> **Pick the views by name**
>
> The build makes nine — `axial_1` to `axial_3`, `coronal_1` to
> `coronal_3`, and `sagittal_midline`, `sagittal_left`,
> `sagittal_right`. Three are kept here because the rest add little for
> these tracts; any of the nine would do.
>
> The sagittal context looks different from the other two, and
> deliberately so. Axial and coronal draw one plane, which is already a
> closed outline with its sulci intact. A single sagittal plane is not:
> a slab is about half a hemisphere thick, and one cut through it
> crosses the cortical ribbon at a glancing angle, coming back as
> disconnected patches. So the sagittal context is projected across the
> whole slab, the same way the tracts standing on it are — but as a
> share rather than a maximum. A voxel is drawn where cortex fills more
> than about a third (0.35) of the slab’s slices, which keeps the
> outline and the gyral pattern; drawing it wherever cortex appears in
> any one slice fills every sulcus the slab passes through and returns a
> solid shape.
>
> [`atlas_view_keep()`](https://ggsegverse.github.io/ggseg.formats/reference/view_manipulation.html)
> matches whole names. `match = "pattern"` would read each entry as a
> regular expression instead, so `"sagittal"` would take all three.
>
> Keeping three views has a cost worth knowing: a tract that only ever
> appeared in a dropped view has no 2D geometry left, and the finished
> atlas reports the shortfall as a coverage figure rather than silently
> shipping it. Five of the 26 tracts go that way here. They keep their
> 3D geometry and their row in `core`; it is the projections that are
> gone.

``` r

plot(tracula_raw)
```

![The tracts on the three retained projection views: one axial, one
coronal and one
sagittal.](figures/tutorial-tract-atlas-plot-views-1.png)

Stage 2 — down to the three views that show the tracts.

### The cortex outline is already context

`input_aseg` gives each view a grey cortex silhouette, and the build
marks it contextual on its own —
[`atlas_context()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_context.html)
reports `cortex` on a finished tract atlas. There is no step to add
here.

Nor is there a region to convert: the outline lives in the geometry and
never enters `core`, so `atlas_region_contextual("cortex")` has nothing
to match and says so. Reach for that verb when a *parcel* of your own
should be drawn as backdrop rather than as data.

### Removing small fragments

After view selection, some tracts may appear as tiny slivers in certain
views. Remove fragments below a minimum area:

``` r

tracula_raw <- tracula_raw |>
  atlas_prune_small(
    min_area = 500,
    views = c("axial", "coronal"),
    match = "pattern"
  ) |>
  atlas_prune_small(min_area = 50)
#> ℹ Removed 44 geometries below area 500
#> ℹ Removed 4 geometries below area 50
```

``` r

plot(tracula_raw)
```

![The same views with the small cross-sectional fragments removed,
leaving the coherent tract
bodies.](figures/tutorial-tract-atlas-plot-despeckled-1.png)

Stage 3 — the specks are gone.

The specks were real geometry — a tract crossing an axial slab leaves a
dot where it passes through — but a dot carries no shape and reads as
noise, so dropping them costs nothing and quiets the figure
considerably.

The first call applies a higher threshold to axial and coronal views
(where tracts appear in cross-section and produce small dots). The
second call applies a lower threshold everywhere to catch remaining
slivers.

### Tidying the geometry

The tube outlines are still traced from mesh triangles, so every tract
edge is a staircase.
[`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)
gives the price, and says where it is being paid:

``` r

vertices <- count_vertices(tracula_raw)

sum(vertices)
#> [1] 15691
sum(vertices[grepl(context_pattern(), names(vertices))])
#> [1] 8749
```

Most of the atlas is the cortex silhouette rather than the tracts, which
is worth knowing before tuning anything: the `create_*()` functions warn
when an atlas passes its vertex budget — 2000 vertices per region, so
52,000 for these 26 tracts — and on a tract atlas the context is usually
the reason it gets there.

Tidying is a separate post-processing step in two parts —
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
drops vertices,
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
rounds off what is left — and both are applied twice, because the
context and the tracts want different things. The silhouette is only
useful while its sulci survive, so it needs gentle settings; the tubes
can take firmer ones.

Simplify each separately:

``` r

tracula_raw <- tracula_raw |>
  atlas_simplify(keep = 0.5, pattern = context_pattern) |>
  atlas_simplify(keep = 0.3, exclude = context_pattern)

sum(count_vertices(tracula_raw))
#> [1] 8862
```

Simplification is topology-aware, so neighbouring geometries lose the
same vertices and no gaps open between them. Keep an eye on the tracts
as you lower `keep`: a tube cross-section is a small ring to begin with,
and there is a point below which it stops reading as a tube and starts
reading as a polygon.

Then smooth each separately, and note the second argument:

``` r

tracula_raw <- tracula_raw |>
  atlas_smooth(
    smoothness = 0.35,
    pattern = context_pattern,
    method = "chaikin"
  ) |>
  atlas_smooth(smoothness = 0.4, exclude = context_pattern)

sum(count_vertices(tracula_raw))
#> [1] 10112
```

``` r

plot(tracula_raw)
```

![The same seven views with the tracts drawn as smooth tapering bands
and a cortex silhouette that still shows its
sulci.](figures/tutorial-tract-atlas-plot-polished-1.png)

Stage 4 — simplified and smoothed. The tube edges are clean and the
silhouette still has its folds.

`method = "chaikin"` is the default, and for the context it is the one
to keep. `method = "close"` dilates and then erodes, which fills any
hole narrower than the smoothing distance — on a cortex silhouette those
holes are the sulci, so asking for it destroys exactly what the context
is for. Chaikin’s corner-cutting preserves rings instead.

Notice that the count went back up. Smoothing is not a reduction step:
chaikin, the default, subdivides each corner it cuts, and `close`
resamples what it traces. Simplify to set the budget, smooth to set the
look, and read the total after both rather than after either.

This atlas stays heavy even so — forty-two tracts across seven views,
each with its own silhouette, is a lot of geometry. If the total matters
more than the coverage, the levers are the same ones used above: fewer
views, or fewer tracts.

## Adding metadata

Join tract group information — which tracts are commissural, which are
projection fibres, which are association. The column is called
`tract_group` rather than `group`:
[`atlas_core_add()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_core_add.html)
refuses names the plotting packages own, and `group` is one of them.

``` r

tracula_metadata <- data.frame(
  label = c(
    "lh.cst.bbr.prep", "rh.cst.bbr.prep",
    "lh.ilf.bbr.prep", "rh.ilf.bbr.prep",
    "lh.uf.bbr.prep", "rh.uf.bbr.prep",
    "lh.atr.bbr.prep", "rh.atr.bbr.prep",
    "acomm.bbr.prep",
    "cc.genu.bbr.prep", "cc.rostrum.bbr.prep", "cc.splenium.bbr.prep",
    "cc.bodyc.bbr.prep", "cc.bodyp.bbr.prep", "cc.bodypf.bbr.prep",
    "cc.bodypm.bbr.prep", "cc.bodyt.bbr.prep"
  ),
  region_pretty = c(
    "corticospinal tract", "corticospinal tract",
    "inferior longitudinal fasciculus", "inferior longitudinal fasciculus",
    "uncinate fasciculus", "uncinate fasciculus",
    "anterior thalamic radiation", "anterior thalamic radiation",
    "anterior commissure",
    "callosal genu", "callosal rostrum", "callosal splenium",
    "callosal body (central)", "callosal body (posterior)",
    "callosal body (prefrontal)", "callosal body (premotor)",
    "callosal body (temporal)"
  ),
  tract_group = c(
    "projection", "projection",
    "association", "association",
    "association", "association",
    "projection", "projection",
    "commissural",
    "commissural", "commissural", "commissural",
    "commissural", "commissural", "commissural", "commissural",
    "commissural"
  )
)

# `atlas_core_add()` joins onto `core` and hands the atlas back, so the
# object keeps everything the pipeline put in it. Taking it apart with
# `atlas_core()` and rebuilding with `ggseg_atlas()` silently drops the
# anatomical space declared above, which is what lets ggseg3d refuse to
# combine this atlas with one in another space.
pretty <- stats::setNames(
  tracula_metadata$region_pretty,
  tracula_metadata$label
)

tracula <- tracula_raw |>
  atlas_core_add(tracula_metadata[c("label", "tract_group")], by = "label") |>
  atlas_region_rename(
    ".*",
    \(region) ifelse(region %in% names(pretty), pretty[region], region),
    match_on = "region"
  )
#> Warning: polygons covers only 88% of core labels.
#> ℹ Missing from polygons: "lh.ar.bbr.prep", "lh.or.bbr.prep",
#>   "lh.slf2.bbr.prep", "rh.or.bbr.prep", and "rh.slf2.bbr.prep".
#> ℹ This is informational; the atlas is still valid.
#> polygons covers only 88% of core labels.
#> ℹ Missing from polygons: "lh.ar.bbr.prep", "lh.or.bbr.prep",
#>   "lh.slf2.bbr.prep", "rh.or.bbr.prep", and "rh.slf2.bbr.prep".
#> ℹ This is informational; the atlas is still valid.
```

## Rebuilding and saving

``` r

tracula
#> 
#> ── tracula ggseg atlas ─────────────────────────────────────────────────────────
#> Type: tract
#> Regions: 26
#> Hemispheres: midline, left, right
#> Views: axial_2, coronal_3, sagittal_midline
#> Palette: ✖
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (centerlines)
#> ────────────────────────────────────────────────────────────────────────────────
#>       hemi                     region                label              display
#> 1  midline        anterior commissure       acomm.bbr.prep       acomm.bbr.prep
#> 2  midline    callosal body (central)    cc.bodyc.bbr.prep    cc.bodyc.bbr.prep
#> 3  midline  callosal body (posterior)    cc.bodyp.bbr.prep    cc.bodyp.bbr.prep
#> 4  midline callosal body (prefrontal)   cc.bodypf.bbr.prep   cc.bodypf.bbr.prep
#> 5  midline   callosal body (premotor)   cc.bodypm.bbr.prep   cc.bodypm.bbr.prep
#> 6  midline   callosal body (temporal)    cc.bodyt.bbr.prep    cc.bodyt.bbr.prep
#> 7  midline              callosal genu     cc.genu.bbr.prep     cc.genu.bbr.prep
#> 8  midline           callosal rostrum  cc.rostrum.bbr.prep  cc.rostrum.bbr.prep
#> 9  midline          callosal splenium cc.splenium.bbr.prep cc.splenium.bbr.prep
#> 10    left                af.bbr.prep       lh.af.bbr.prep          af.bbr.prep
#>    tract_group
#> 1  commissural
#> 2  commissural
#> 3  commissural
#> 4  commissural
#> 5  commissural
#> 6  commissural
#> 7  commissural
#> 8  commissural
#> 9  commissural
#> 10        <NA>
#> ... with 32 more rows
```

``` r

sort(atlas_labels(tracula))
#>  [1] "acomm.bbr.prep"       "cc.bodyc.bbr.prep"    "cc.bodyp.bbr.prep"   
#>  [4] "cc.bodypf.bbr.prep"   "cc.bodypm.bbr.prep"   "cc.bodyt.bbr.prep"   
#>  [7] "cc.genu.bbr.prep"     "cc.rostrum.bbr.prep"  "cc.splenium.bbr.prep"
#> [10] "lh.af.bbr.prep"       "lh.ar.bbr.prep"       "lh.atr.bbr.prep"     
#> [13] "lh.cbd.bbr.prep"      "lh.cbv.bbr.prep"      "lh.cst.bbr.prep"     
#> [16] "lh.emc.bbr.prep"      "lh.fat.bbr.prep"      "lh.fx.bbr.prep"      
#> [19] "lh.ilf.bbr.prep"      "lh.mlf.bbr.prep"      "lh.or.bbr.prep"      
#> [22] "lh.slf1.bbr.prep"     "lh.slf2.bbr.prep"     "lh.slf3.bbr.prep"    
#> [25] "lh.uf.bbr.prep"       "mcp.bbr.prep"         "rh.af.bbr.prep"      
#> [28] "rh.ar.bbr.prep"       "rh.atr.bbr.prep"      "rh.cbd.bbr.prep"     
#> [31] "rh.cbv.bbr.prep"      "rh.cst.bbr.prep"      "rh.emc.bbr.prep"     
#> [34] "rh.fat.bbr.prep"      "rh.fx.bbr.prep"       "rh.ilf.bbr.prep"     
#> [37] "rh.mlf.bbr.prep"      "rh.or.bbr.prep"       "rh.slf1.bbr.prep"    
#> [40] "rh.slf2.bbr.prep"     "rh.slf3.bbr.prep"     "rh.uf.bbr.prep"

table(atlas_core(tracula)$group, useNA = "ifany")
#> Warning: Unknown or uninitialised column: `group`.
#> < table of extent 0 >
```

The table above covers the tracts this training set names unambiguously;
the rest keep their raw labels and an `NA` group. Note the join key is
the label exactly as the pipeline wrote it, `.bbr.prep` and all — strip
the extension first and nothing matches, silently.

``` r

ggplot2::ggplot() +
  ggseg::geom_brain(atlas = tracula, ggplot2::aes(fill = region)) +
  ggplot2::scale_fill_viridis_d(na.value = "grey80") +
  ggplot2::theme_void()
```

![2D brain atlas plot showing white matter tracts including
corticospinal tract, uncinate fasciculus, and cingulum across axial,
coronal, and sagittal projection views, filled with a viridis colour
scale.](figures/tutorial-tract-atlas-plot-1.png)

Stage 5 — the finished atlas, drawn through ggplot2 with a viridis fill.

[`plot()`](https://rdrr.io/r/graphics/plot.default.html) is the quick
look, using the atlas’s own palette.
[`geom_brain()`](https://ggsegverse.github.io/ggseg/reference/ggbrain.html)
is the route when you want to control the colours — map something to
`fill`, or a fill scale has nothing to colour and every region comes
back as `na.value`.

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
