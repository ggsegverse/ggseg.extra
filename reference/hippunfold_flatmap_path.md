# Path to the bundled HippUnfold unfolded surface

Returns the path to the HippUnfold unfolded hippocampal surface
(`tpl-avg_space-unfold_den-0p5mm_midthickness.surf.gii`) shipped with
ggseg.extra. It is the 2D sheet a hippocampal atlas is drawn on: one
template for both hemispheres, in HippUnfold's `0p5mm` vertex order, the
same order as the per-hemisphere 3D meshes from
[`ggseg.formats::get_hippocampal_mesh()`](https://ggsegverse.github.io/ggseg.formats/reference/get_hippocampal_mesh.html).

## Usage

``` r
hippunfold_flatmap_path()
```

## Value

File path to the unfolded `.surf.gii` file.

## Examples

``` r
hippunfold_flatmap_path()
#> [1] "/home/runner/work/_temp/Library/ggseg.extra/extdata/hippocampus/unfold_midthickness.surf.gii"
```
