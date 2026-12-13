# Tutorial: Creating a brain mesh

Every other tutorial here builds an *atlas* — the regions. This one
builds the *surface those regions are drawn on*.

The two are independent. An atlas is labels and the vertex indices they
cover; a mesh is vertices and faces. They meet at one point only: an
atlas’s indices mean something on a mesh built against the same surface,
and nothing at all on any other. [Surfaces, spaces and
meshes](https://ggsegverse.github.io/ggseg.extra/articles/coordinate-frames.md)
is the short version of why that matters.

You need a mesh of your own when the surfaces ggseg.meshes ships are not
the ones you want to draw on — a different template, a different
subject, an inflation you produced yourself.

## What you need

- A surface file: a FreeSurfer binary surface (`lh.pial`, `rh.inflated`)
  or a GIFTI (`.surf.gii`)
- The `freesurferformats` package for FreeSurfer surfaces, or `gifti`
  for GIFTI

A FreeSurfer *installation* is not required to read an ordinary surface
— `freesurferformats` reads the binary directly. The tutorial uses
[`freesurfer::fs_dir()`](https://rdrr.io/pkg/freesurfer/man/fs_dir.html)
below only to find fsaverage5’s surfaces, which do ship with FreeSurfer;
your own surface can come from anywhere.

``` r

library(ggseg.extra)
#> Loading required package: ggseg.formats
library(ggseg.formats)
```

## Describing what the mesh is

[`read_surface_mesh()`](https://ggsegverse.github.io/ggseg.extra/reference/read_surface_mesh.md)
will not read a surface without being told what its coordinates mean,
because a mesh that cannot say what it is cannot be checked against an
atlas later. That description is
[`mesh_space()`](https://ggsegverse.github.io/ggseg.formats/reference/mesh_space.html):

``` r

space <- mesh_space(
  vertex_space = "fsaverage5",
  hemi = "left",
  anatomical = TRUE,
  to_mni305 = diag(4),
  units = "mm",
  surface = "pial",
  source = "fsaverage5 lh.pial"
)

space
#> <mesh_space> (v1)
#> • vertex space: "fsaverage5"
#> • hemisphere: "left"
#> • anatomical, mapped to MNI305
#> • units: "mm"
#> • surface: "pial"
#> • source: fsaverage5 lh.pial
```

The two fields that decide whether the mesh is usable:

- **`vertex_space`** is the surface an atlas’s indices would be counted
  against. Get this wrong and an atlas will still draw — onto the wrong
  vertices.
- **`anatomical`** says whether the coordinates mean a position in a
  brain. A pial or white surface is anatomical. An *inflated* surface is
  not: its vertices have been pushed outward until the sulci open, so a
  point on it is not where that tissue sits. A flatmap is the extreme
  case.

`to_mni305` is the affine that takes these coordinates to MNI305, and
belongs only on an anatomical mesh. `diag(4)` says the coordinates are
already there.

## Reading the surface

``` r

surf_dir <- file.path(freesurfer::fs_dir(), "subjects", "fsaverage5", "surf")

mesh <- read_surface_mesh(
  file.path(surf_dir, "lh.pial"),
  space = space,
  face_index_base = 1L
)

str(mesh, max.level = 1, give.attr = FALSE)
#> List of 2
#>  $ vertices:'data.frame':    10242 obs. of  3 variables:
#>  $ faces   :'data.frame':    20480 obs. of  3 variables:
```

A mesh is two data frames and the description you handed it:

``` r

nrow(mesh$vertices)
#> [1] 10242
nrow(mesh$faces)
#> [1] 20480
head(mesh$vertices, 3)
#>            x          y        z
#> 1 -38.735958 -19.343365 67.22014
#> 2 -16.662487 -69.061226 61.28127
#> 3  -9.717618  -9.233264 46.58034
head(mesh$faces, 3)
#>   i    j    k
#> 1 1 2565 2563
#> 2 1 2563 2566
#> 3 1 2566 2568
```

## The one argument that will catch you

`face_index_base` is what the returned faces count from. The file format
fixes the incoming base — FreeSurfer surfaces arrive 1-based, GIFTI
0-based — so what you are choosing is the base they are converted *to*,
and a mesh built from either format can be made to match the other.

``` r

zero <- read_surface_mesh(
  file.path(surf_dir, "lh.pial"),
  space = space,
  face_index_base = 0L
)

range(mesh$faces$i)
#> [1]     1 10242
range(zero$faces$i)
#> [1]     0 10241
```

The same surface, the same triangles, indices one apart. The meshes
already in the ecosystem disagree on this — ggseg.formats’ inflated
surfaces are 0-based, ggseg.meshes’ cortical surfaces are 1-based —
because four build scripts each chose for themselves before there was
one place to choose. Pick deliberately, and record it:
[`brain_mesh()`](https://ggsegverse.github.io/ggseg.formats/reference/brain_mesh.html)
checks the result against what you declared.

## Reading it back

A mesh carries its description with it, which is what lets a consumer
check it later:

``` r

get_mesh_space(mesh)$vertex_space
#> [1] "fsaverage5"
get_mesh_space(mesh)$anatomical
#> [1] TRUE
get_mesh_space(mesh)$surface
#> [1] "pial"
```

## Using it

[`add_glassbrain()`](https://ggsegverse.github.io/ggseg3d/reference/add_glassbrain.html)
takes a mesh set through `brain_meshes`, which is how a mesh you built
reaches a plot:

``` r

rh <- read_surface_mesh(
  file.path(surf_dir, "rh.pial"),
  space = mesh_space(
    vertex_space = "fsaverage5",
    hemi = "right",
    anatomical = TRUE,
    to_mni305 = diag(4),
    units = "mm",
    surface = "pial",
    source = "fsaverage5 rh.pial"
  ),
  face_index_base = 1L
)

ggseg3d(atlas = aseg()) |>
  add_glassbrain(brain_meshes = list(lh = mesh, rh = rh))
```

## Shipping a set of them

One mesh in a session is a local convenience. A set other people can
install is a package, and ggseg.meshes is the worked example: its
`data-raw/make_cortical_meshes.R` reads six surfaces per hemisphere
through this same function and interpolates two more from them, and
`data-raw/make_cerebellar_meshes.R` does the SUIT flatmap — the extreme
non-anatomical case, where `anatomical = FALSE` and there is no affine
at all.

Read those two scripts before writing your own. The pattern is the same
as an atlas package: a `data-raw/` script that regenerates the data from
source, and the data committed alongside it.
