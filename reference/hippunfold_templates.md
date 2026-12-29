# Template spaces a hippocampal volume can be sampled in

HippUnfold publishes its surfaces for several standard templates, every
one in the same vertex order. A volume is therefore sampled on the
surface belonging to *its own* template and still lands on the shared
unfolded sheet, with no registration anywhere. These are the templates
whose surfaces ggseg.extra bundles.

## Usage

``` r
hippunfold_templates()
```

## Value

A character vector of template names.

## See also

[`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md),
which takes one.

## Examples

``` r
hippunfold_templates()
#> [1] "MNI152NLin2009cAsym" "MNI152NLin6Asym"    
```
