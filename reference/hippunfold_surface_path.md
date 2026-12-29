# Path to a bundled HippUnfold folded surface

Returns the path to the HippUnfold midthickness surface of one
hemisphere in one template space. Unlike
[`hippunfold_flatmap_path()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_flatmap_path.md),
which is the flat sheet an atlas is drawn on, these carry the
hippocampus where the template puts it, which is what a volume is
sampled against.

## Usage

``` r
hippunfold_surface_path(
  hemi = c("lh", "rh"),
  template = hippunfold_templates()
)
```

## Arguments

- hemi:

  `"lh"` or `"rh"`.

- template:

  One of
  [`hippunfold_templates()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_templates.md).

## Value

File path to a `.surf.gii` file.

## See also

[`hippunfold_flatmap_path()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_flatmap_path.md)
for the unfolded sheet.

## Examples

``` r
hippunfold_surface_path("lh")
#> [1] "/home/runner/work/_temp/Library/ggseg.extra/extdata/hippocampus/MNI152NLin2009cAsym_L_midthickness.surf.gii"
```
