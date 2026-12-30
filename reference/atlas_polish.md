# Simplify and smooth an atlas against a vertex budget

**\[experimental\]**

The two things a finished atlas usually needs at once: fewer vertices,
and its voxel staircase rounded off. Doing them separately means
deciding which order they go in, and the answer is not obvious -
rounding *adds* vertices, so smoothing after simplifying undoes some of
the reduction, while simplifying after smoothing replaces the new curves
with straight chords and puts the staircase back.

`atlas_polish()` owns that order so a build does not have to rediscover
it.

## Usage

``` r
atlas_polish(
  atlas,
  keep = 0.1,
  smoothness = 0.4,
  method = c("chaikin", "close", "ksmooth", "spline"),
  close_gaps = TRUE,
  pattern = NULL,
  exclude = NULL,
  labels = lifecycle::deprecated()
)
```

## Arguments

- atlas:

  A `ggseg_atlas`.

- keep:

  Proportion of the original vertices to aim for. See details.

- smoothness:

  Smoothing strength between 0 and 1, passed to
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md).

- method:

  Smoothing method, passed to
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md).
  The default `"chaikin"` keeps holes open; `"close"` rounds solid
  shapes more cleanly but fills them.

- close_gaps:

  Whether to hand back the slivers the operations open between
  neighbouring regions. See
  [`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md).

- pattern:

  Which labels to polish: a regular expression, or a function that takes
  the atlas and returns one. Pass `context_pattern`, without calling it,
  to select the atlas's context.

- exclude:

  Optional regex. Matching labels are left alone.

- labels:

  **\[deprecated\]** Renamed to `pattern`.

## Value

The `ggseg_atlas`, simplified and rounded.

## Details

`keep` is a budget on the result, not on an intermediate: the atlas is
simplified to `keep` of the vertices it arrived with, then rounded under
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)'s
`"preserve"` budget, which simplifies the rounding back towards that
same count.

It is a dial rather than a guarantee, and the low end is the loose end.
Simplification will not take a ring below the handful of vertices that
holds its shape, so an atlas of many small rings lands well above what
was asked. On `ggsegJHU`'s tract atlas (14,667 vertices):

|  |  |  |  |
|----|----|----|----|
| `keep` | asked | [`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md) alone | `atlas_polish()` |
| 0.05 | 733 | 2,636 | 3,989 |
| 0.10 | 1,467 | 3,341 | 4,890 |
| 0.20 | 2,933 | 4,729 | 6,437 |
| 0.50 | 7,334 | 8,570 | 10,417 |

Most of that gap is the floor, not the rounding:
[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
on its own misses the same target the same way. Rounding then adds
roughly a third more, which the `"preserve"` budget takes back only as
far as the floor allows. Ask for what you want, then look at what you
got.

## See also

[`atlas_simplify()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_simplify.md)
and
[`atlas_smooth()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_smooth.md)
for the separate steps, when a build needs to interleave them
differently.

Other atlas geometry:
[`atlas_dilate()`](https://ggsegverse.github.io/ggseg.extra/reference/atlas_dilate.md),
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
sum(count_vertices(dk))
#> [1] 6766

polished <- atlas_polish(dk, keep = 0.2)
sum(count_vertices(polished))
#> [1] 3668

if (FALSE) { # \dontrun{
# The usual shape of a build: the context silhouette and the structures
# want different budgets, so they get a call each.
dk |>
  atlas_polish(
    keep = 0.4,
    smoothness = 0.4,
    method = "chaikin",
    pattern = context_pattern
  ) |>
  atlas_polish(keep = 0.1, smoothness = 0.4, exclude = context_pattern)
} # }
```
