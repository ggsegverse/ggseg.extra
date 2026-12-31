# The regions each view shows better than any other view does

A region belongs to whichever view draws it largest. Views that win
nothing show only what their neighbours already show.

## Usage

``` r
atlas_view_best_regions(atlas)
```

## Arguments

- atlas:

  A `ggseg_atlas` object with 2D geometry.

## Value

A named list, one element per view, holding the labels that view draws
larger than any other view does. Views winning nothing are kept in the
list as empty elements, so the result always names every view.

## See also

[`atlas_view_remove_redundant()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_redundant.md),
which drops the views this function finds nothing for.

Other atlas geometry:
[`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md),
[`atlas_polish()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_polish.md),
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md),
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md),
[`atlas_view_region_counts()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_region_counts.md),
[`atlas_view_remove_empty()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_empty.md),
[`atlas_view_remove_redundant()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_redundant.md),
[`atlas_view_remove_sparse()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_view_remove_sparse.md),
[`count_vertices()`](https://ggsegverse.github.io/ggseg.extra/reference/count_vertices.md)

## Examples

``` r
lengths(atlas_view_best_regions(ggseg.formats::aseg()))
#>       axial_1       axial_2     coronal_2 sagittal_left 
#>             1            10             6            12 
```
