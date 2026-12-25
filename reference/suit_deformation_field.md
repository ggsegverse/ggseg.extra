# Path to the cached SUIT deformation field

**\[experimental\]**

Returns the path to the nonlinear deformation field that transforms
volumes from MNI152 space into SUIT cerebellar space. The file is never
fetched here: it must already be in the cache, put there by
[`suit_fetch_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_fetch_deformation_field.md).
A rebuild with the asset cached therefore touches the network not at
all.

Two MNI templates are supported:

- `"MNI152NLin6AsymC"`: FSL MNI152 template (used by FreeSurfer). Use
  this for FreeSurfer's Buckner cerebellar atlases.

- `"MNI152NLin2009cSymC"`: ICBM 2009c symmetric template.

## Usage

``` r
suit_deformation_field(
  template = c("MNI152NLin6AsymC", "MNI152NLin2009cSymC"),
  cache_dir = NULL
)
```

## Arguments

- template:

  Which MNI template the source volume is in. Default
  `"MNI152NLin6AsymC"` (FreeSurfer/FSL).

- cache_dir:

  Directory holding the cached files. Defaults to
  `tools::R_user_dir("ggseg.extra", "data")`, which honours the
  `R_USER_DATA_DIR` environment variable, so CI can restore a cache
  there and point at it without changing any call.

## Value

Path to the cached deformation field NIfTI file.

## See also

[`suit_fetch_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_fetch_deformation_field.md)
to populate the cache.

## Examples

``` r
if (FALSE) { # \dontrun{
xfm <- suit_deformation_field()
suit_vol <- transform_mni_to_suit(mni_volume, xfm)
} # }
```
