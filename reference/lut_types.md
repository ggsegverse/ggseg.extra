# The values a lookup table's `type` column may hold

A lookup table is where you classify labels so a pipeline does not have
to guess, and `type` says which pipeline builds each one.

## Usage

``` r
lut_types()
```

## Value

A character vector of the accepted `type` values.

## Details

A shorthand for
[`ggseg.formats::atlas_types()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_types.html)
with `from_volume = TRUE`: a lookup table describes a labelled volume,
and `"tract"` geometry is built from streamlines, so no lookup table
declares one.

## See also

[`lut_classify_anatomy()`](https://ggsegverse.github.io/ggseg.extra/reference/lut_classify_anatomy.md),
which fills the column in for you.

## Examples

``` r
lut_types()
#> [1] "cortical"     "subcortical"  "cerebellar"   "white_matter"
```
