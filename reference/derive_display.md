# Derive a human-readable `display` from a source name

The rule the pipelines use to fill `display` when the lookup table
offers no name of its own. `display` is the column a legend or an axis
shows, so it is the most readable of the three: separators become spaces
and the result is title-cased.

## Usage

``` r
derive_display(source_name)
```

## Arguments

- source_name:

  Character vector of source names, hemisphere already removed.

## Value

A character vector of display names.

## Details

A token that already carries a capital or a digit is left exactly as the
source wrote it. Those are acronyms and designations – `ROI`, `BA`,
`CA1`, `SNc`, `VentralDC` – and title-casing them produces `Roi` and
`Ca1`, which is wrong rather than merely ugly. Everything else is
title-cased, so small words stay down: `fornix (column and body)` gives
`Fornix (Column and Body)`.

Nothing here invents words. An abbreviation the source chose stays
abbreviated; pass a `display` column in the lookup table to publish a
fuller name, and the pipelines use it instead.

## See also

[`label_to_region()`](https://ggsegverse.github.io/ggseg.extra/reference/label_to_region.md)
for the grouping key derived alongside it.

## Examples

``` r
derive_display("7Networks_LH_Vis_1")
#> [1] "7Networks LH Vis 1"
derive_display("L_V1_ROI")
#> [1] "L V1 ROI"
derive_display("hippocampus_head_med")
#> [1] "Hippocampus Head Med"
```
