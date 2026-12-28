# Render a hex logo for an atlas package

Draws the atlas in its own palette inside the ggsegverse brand hex: an
off-white hexagon with one inset teal line and the package name in the
brand font Nelphim. Where the atlas carries contextual geometry - the
polygons it draws behind its regions, such as a whole-brain slice - that
silhouette is drawn faintly behind, so that an atlas of a few deep
structures still reads as a brain rather than as specks on a blank
ground.

## Usage

``` r
atlas_hex_logo(
  atlas,
  name,
  out = "man/figures/logo.png",
  view = NULL,
  hemi = NULL,
  context = c("fill", "outline", "none"),
  fill = "#f2f0ef",
  border = "#29393e",
  text_colour = "#29393e",
  width_in = 4,
  dpi = 300
)
```

## Arguments

- atlas:

  A `ggseg_atlas` object.

- name:

  Text under the brain, normally the package name.

- out:

  Path of the PNG to write.

- view, hemi:

  Passed through to select the geometry drawn; `NULL` picks the per-type
  default described above.

- context:

  How to draw the atlas's contextual geometry behind its regions:
  `"fill"` (the default) a faint silhouette, `"outline"` its outline
  only, or `"none"`. Atlases carrying no context ignore this.

- fill:

  Hexagon ground colour.

- border:

  Colour of the inset line, the region outlines and the context
  silhouette.

- text_colour:

  Colour of `name`.

- width_in:

  Width of the PNG in inches; the height follows the hexagon.

- dpi:

  Resolution of the PNG.

## Value

`out`, invisibly, with the fitted text size in mm as the `text_size`
attribute, the font family used as the `font` attribute and the view
drawn as the `view` attribute.

## Details

A cortical atlas is shown as the left lateral surface. Any other atlas
is shown in whichever of its views draws the most regions, because a
fixed default under-sells atlases whose structures fall outside one
slice.

The name is set at one size for every package, the size at which
`"ggsegHammersmith"` fills the available width, so that names of
ordinary length match across the family; a longer name shrinks to fit.
The width available is measured at the name's own height, where the
hexagon has already begun to narrow.

Nelphim is not bundled: its licence does not allow redistribution. The
first call downloads the brand `woff2` from the ggsegverse website into
`tools::R_user_dir("ggseg.extra", "cache")` and converts it with the
`woff2_decompress` command-line tool. Without that tool or network
access the name falls back to Montserrat or a serif font with a warning;
the family used is the `font` attribute of the return value.

## Examples

``` r
# \donttest{
out <- tempfile(fileext = ".png")
logo <- atlas_hex_logo(ggseg.formats::dk(), "ggsegDK", out)
#> Warning: Nelphim is unavailable: `woff2_decompress` is not installed.
#> ℹ The name is set in "serif" instead.
attr(logo, "view")
#> [1] "lateral"
# }
```
