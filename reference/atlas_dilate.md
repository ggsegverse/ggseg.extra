# Grow or shrink an atlas's regions

Buffers region geometry outward, so structures too thin to read at
plotting size survive. This is the post-creation counterpart of the
snapshot-stage dilation the atlas pipelines used to apply: it works on
the finished atlas, so a build does not have to be repeated to retune
it.

## Usage

``` r
atlas_dilate(
  atlas,
  amount,
  pattern = NULL,
  exclude = NULL,
  labels = lifecycle::deprecated()
)
```

## Arguments

- atlas:

  A `ggseg_atlas` object with 2D geometry.

- amount:

  Buffer distance in geometry units. Positive grows a region, negative
  shrinks it, `0` returns the atlas unchanged.

- pattern, exclude:

  Which labels to dilate, or which to leave alone: a regular expression,
  or a function that takes the atlas and returns one. Pass
  `context_pattern`, without calling it, to select the atlas's context.
  Give at most one.

- labels:

  **\[deprecated\]** Renamed to `pattern`.

## Value

The `ggseg_atlas`, in the representation it arrived in.

## Details

`amount` is a distance in the atlas's own geometry units, not voxels or
pixels. Start small and look: a value that reads well on one atlas will
not transfer to another built on a different grid.

Dilate the structures, not the anatomical context. Grown by even a
little, a grey brain silhouette closes its sulci and flattens into a
blob, so pass `exclude` (or `pattern`) to keep it out.

## See also

[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
and
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
the other post-creation geometry steps.

Other atlas geometry:
[`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md),
[`atlas_view_best_regions()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_best_regions.md),
[`atlas_view_region_counts()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_region_counts.md),
[`atlas_view_remove_empty()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_empty.md),
[`atlas_view_remove_redundant()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_redundant.md),
[`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md),
[`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)

## Examples

``` r
dk <- ggseg.formats::dk()

# Grow the structures and leave the grey brain alone
atlas_dilate(dk, 0.5, exclude = context_pattern)
#> 
#> ── dk ggseg atlas ──────────────────────────────────────────────────────────────
#> Type: cortical
#> Regions: 35
#> Hemispheres: left, right
#> Views: inferior, lateral, medial, superior
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (vertices)
#> ────────────────────────────────────────────────────────────────────────────────
#>    hemi                  region                      label
#> 1  left                bankssts                lh_bankssts
#> 2  left caudalanteriorcingulate lh_caudalanteriorcingulate
#> 3  left     caudalmiddlefrontal     lh_caudalmiddlefrontal
#> 4  left          corpuscallosum          lh_corpuscallosum
#> 5  left                  cuneus                  lh_cuneus
#> 6  left              entorhinal              lh_entorhinal
#> 7  left                fusiform                lh_fusiform
#> 8  left        inferiorparietal        lh_inferiorparietal
#> 9  left        inferiortemporal        lh_inferiortemporal
#> 10 left        isthmuscingulate        lh_isthmuscingulate
#>                              display         lobe
#> 1  Banks of Superior Temporal Sulcus     temporal
#> 2          Caudal Anterior Cingulate    cingulate
#> 3              Caudal Middle Frontal      frontal
#> 4                    Corpus Callosum white matter
#> 5                             Cuneus    occipital
#> 6                         Entorhinal     temporal
#> 7                           Fusiform     temporal
#> 8                  Inferior Parietal     parietal
#> 9                  Inferior Temporal     temporal
#> 10                 Isthmus Cingulate    cingulate
#> ... with 60 more rows
```
