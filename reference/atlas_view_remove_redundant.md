# Keep only the views that show some region better than any other

A slab layout produces more panels than an atlas needs. This keeps a
view when it is the largest drawing of at least one region, and drops
the rest.

## Usage

``` r
atlas_view_remove_redundant(atlas)
```

## Arguments

- atlas:

  A `ggseg_atlas` object with 2D geometry.

## Value

The `ggseg_atlas`, in the representation it arrived in.

## Details

Coverage is the point, and it falls out rather than being asked for.
Every drawn region is largest in exactly one view, that view is kept, so
every region survives somewhere. There is no separate coverage pass to
keep in step with the rule.

This is what
[`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md)
approximates and sometimes gets wrong. Counting regions per view
measures how busy a panel is, not whether it earns its place: on `aseg`
it drops the only view in which the right cerebellar cortex is legible,
because that view holds few other structures, while keeping a dense
panel that shows nothing better than its neighbours.

A view may survive on a single region. That is the intent – it is the
only good look at that structure – and it leaves the reader a choice of
panel depending on which structures they care about. An atlas that ends
up with many one-region views is telling you its structures do not share
a plane, which is worth seeing rather than smoothing away.

Size is read as drawn area, summed per region per view, so a region
split into pieces by a slab is judged on the whole of what that view
shows.

Run this after the regions have been removed, for the reason given in
[`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md):
a slab full of ventricles looks well populated until the ventricles are
taken out.

## See also

[`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md)
for the region-count rule this replaces, and
[`atlas_view_best_regions()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_best_regions.md)
to see which regions each view wins before dropping anything.

Other atlas geometry:
[`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md),
[`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md),
[`atlas_view_best_regions()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_best_regions.md),
[`atlas_view_region_counts()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_region_counts.md),
[`atlas_view_remove_empty()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_empty.md),
[`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md),
[`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)

## Examples

``` r
aseg <- ggseg.formats::aseg()

# Which regions each view shows better than any other view does
atlas_view_best_regions(aseg)
#> $axial_2
#>  [1] "Left-VentralDC"          "Left-vessel"            
#>  [3] "Right-Accumbens-area"    "Right-Caudate"          
#>  [5] "Right-Cerebellum-Cortex" "Right-Pallidum"         
#>  [7] "Right-Putamen"           "Right-Thalamus"         
#>  [9] "Right-VentralDC"         "Right-choroid-plexus"   
#> [11] "Right-vessel"           
#> 
#> $coronal_2
#> [1] "Brain-Stem"        "Left-Amygdala"     "Left-Hippocampus" 
#> [4] "Optic-Chiasm"      "Right-Amygdala"    "Right-Hippocampus"
#> 
#> $sagittal_left
#>  [1] "CC_Anterior"            "CC_Central"             "CC_Mid_Anterior"       
#>  [4] "CC_Mid_Posterior"       "CC_Posterior"           "Left-Accumbens-area"   
#>  [7] "Left-Caudate"           "Left-Cerebellum-Cortex" "Left-Pallidum"         
#> [10] "Left-Putamen"           "Left-Thalamus"          "Left-choroid-plexus"   
#> 

atlas_view_remove_redundant(aseg)
#> 
#> ── aseg ggseg atlas ────────────────────────────────────────────────────────────
#> Type: subcortical
#> Regions: 18
#> Hemispheres: left, midline, right
#> Views: axial_2, coronal_2, sagittal_left
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (meshes)
#> ────────────────────────────────────────────────────────────────────────────────
#>       hemi            region                  label              display
#> 1     left cerebellum cortex Left-Cerebellum-Cortex    cerebellum cortex
#> 2     left          thalamus          Left-Thalamus             thalamus
#> 3     left           caudate           Left-Caudate              caudate
#> 4     left           putamen           Left-Putamen              putamen
#> 5     left          pallidum          Left-Pallidum             pallidum
#> 6  midline        brain stem             Brain-Stem           brain stem
#> 7     left       hippocampus       Left-Hippocampus          hippocampus
#> 8     left          amygdala          Left-Amygdala             amygdala
#> 9     left    accumbens area    Left-Accumbens-area            accumbens
#> 10    left         ventraldc         Left-VentralDC ventral diencephalon
#>        structure
#> 1     cerebellum
#> 2  basal ganglia
#> 3  basal ganglia
#> 4  basal ganglia
#> 5  basal ganglia
#> 6      brainstem
#> 7         limbic
#> 8         limbic
#> 9  basal ganglia
#> 10  diencephalon
#> ... with 19 more rows
```
