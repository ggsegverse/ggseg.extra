# Bring an atlas's `region` and `display` up to the current derivations

**\[experimental\]**

Recomputes the two derived name columns from what the atlas already
carries, using the current
[`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md)
and
[`derive_display()`](https://ggsegverse.github.io/ggseg.extra/reference/derive_display.md)
rules. For an atlas built before them, this is what takes
`7networks lh vis 1` down to `vis 1` and `7Networks_LH_Vis_1` up to
`7Networks LH Vis 1`, without rebuilding from the source volumes.

`label` is the canonical key and is never touched, and the geometry is
renamed in step with `core` so the `sf` table and `core` cannot
disagree.

A `display` that someone curated is left alone. The test is whether it
still reads as the source's own spelling of the label: `dk` publishes
`Banks of Superior Temporal Sulcus` for `lh_bankssts`, which no
derivation would produce, so it is kept. the Glasser `L_V1_ROI` is the
raw source name, so it becomes `L V1 ROI`.

Both rules are idempotent, so running this on a current atlas returns it
unchanged.

## Usage

``` r
migrate_atlas_names(atlas, verbose = get_verbose())
```

## Arguments

- atlas:

  The atlas whose derived name columns to bring up to date.

- verbose:

  Report how many names changed.

## Value

The atlas, with `region` and `display` rewritten.

## See also

[`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md)
and
[`derive_display()`](https://ggsegverse.github.io/ggseg.extra/reference/derive_display.md)
for the rules.

## Examples

``` r
if (FALSE) { # \dontrun{
atlas <- migrate_atlas_names(atlas)
} # }
```
