# Download the SUIT deformation field into the cache

**\[experimental\]**

Fetches the nonlinear MNI152-to-SUIT deformation field from the
Diedrichsen Lab cerebellar atlases repository and caches it, so that
every later build can run offline. This is the only place in the
cerebellar pipeline that uses the network, and it never runs unless you
call it.

The download is pinned to a fixed upstream commit and verified against a
recorded MD5 checksum, so a changed upstream file is reported rather
than silently used. The file is about 13 MB per template.

## Usage

``` r
suit_fetch_deformation_field(
  template = c("MNI152NLin6AsymC", "MNI152NLin2009cSymC"),
  cache_dir = NULL,
  overwrite = FALSE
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

- overwrite:

  Re-download even when the file is already cached.

## Value

Path to the cached deformation field NIfTI file, invisibly.

## See also

[`suit_deformation_field()`](https://ggsegverse.github.io/ggseg.extra/reference/suit_deformation_field.md)
to read the cached path back.

## Examples

``` r
if (FALSE) { # \dontrun{
suit_fetch_deformation_field()
} # }
```
