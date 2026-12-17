# Surfaces, spaces and meshes

An atlas has to answer where its geometry lives before anything can draw
it, and “where” turns out to be three different questions with three
different answers. They are easy to confuse, they share vocabulary, and
getting them mixed up produces an atlas that looks right and is not.

This is the vignette to read before you declare anything about your own
atlas’s coordinates.

## Three questions

``` r

atlas_surfaces()
```

    ## Warning: `atlas_surfaces()` was deprecated in ggseg.formats 0.0.4.9060.
    ## ℹ Please use `atlas_templates()` instead.
    ## This warning is displayed once per session.
    ## Call `lifecycle::last_lifecycle_warnings()` to see where this warning was
    ## generated.

    ## [1] "fsaverage5" "suit"

``` r

atlas_spaces()
```

    ## [1] "mni305" "mni152"

**Which surface do these vertex indices point into?** Some atlases are
not coordinates at all. A cortical parcellation is a list of vertex
numbers, and a vertex number means nothing without the surface it
indexes.
[`atlas_surface()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_template.html)
answers this, and the vocabulary is closed.

**What frame are these coordinates in?** Atlases that carry their own
coordinates — subcortical structures, tracts, white matter — are in a
template space.
[`atlas_space()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_space.html)
answers this, and that vocabulary is closed too.

**What frame is this mesh in?** The 3D meshes are their own objects with
their own provenance, answered by
[`get_mesh_space()`](https://ggsegverse.github.io/ggseg.formats/reference/set_mesh_space.html).
That vocabulary is an open string, because a mesh may come from
anywhere.

Every atlas in the ecosystem answers one of the first two, not both:

``` r

frame_of <- function(atlas) {
  data.frame(
    type = atlas_type(atlas),
    surface = atlas_surface(atlas) %||% NA_character_,
    space = atlas_space(atlas) %||% NA_character_
  )
}

do.call(rbind, lapply(list(dk(), aseg(), tracula()), frame_of))
```

    ## Warning: `atlas_surface()` was deprecated in ggseg.formats 0.0.4.9060.
    ## ℹ Please use `atlas_template()` instead.
    ## This warning is displayed once per session.
    ## Call `lifecycle::last_lifecycle_warnings()` to see where this warning was
    ## generated.

    ##          type    surface  space
    ## 1    cortical fsaverage5   <NA>
    ## 2 subcortical       <NA> mni305
    ## 3       tract       <NA> mni305

A cortical atlas has a surface and no space. A subcortical or tract
atlas has a space and no surface. Neither is missing information: a
vertex index has no coordinate frame, and a coordinate has no surface to
index.

## `suit` is a surface, not a space

The cerebellar atlases are the trap, because SUIT is a template and it
is tempting to call it a space.

``` r

frame_of(suit())
```

    ##         type surface space
    ## 1 cerebellar    suit  <NA>

A cerebellar atlas is vertex indices into the SUIT surface, exactly as a
cortical atlas is indices into fsaverage5. Being in SUIT belongs to the
mesh those indices point at, not to the atlas.
[`atlas_spaces()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_spaces.html)
does not list `suit`, and nothing in the ecosystem sets or reads it.

## What the pipelines set, and what you declare

You do not write `surface` yourself. The creation pipelines derive it
from the atlas type, because the type already determines it: a cortical
atlas indexes fsaverage5, a cerebellar atlas indexes SUIT.

`space` is different. The pipeline does not take the template from the
volume’s header — NIfTI can record one in `sform_code`, but it is set
unreliably — so you declare which template the *input volume* is in:

``` r

create_wholebrain_from_volume(
  input_volume = "my_atlas.nii.gz",
  input_lut = lut,
  anatomical_space = "mni152"
)
```

One volume is in one space, so this is declared once for the whole run
rather than per sub-pipeline.

Note what you read back afterwards. `anatomical_space` says where the
volume *came from*; the pipeline converts the geometry to MNI305 and
records that, so
[`atlas_space()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_space.html)
answers `mni305` whichever of the two you declared. The declaration is
not lost — it is what told the pipeline a conversion was needed.

It is recorded on the sub-atlases that carry coordinates, which is the
subcortical and white matter halves. The cortical half is vertex indices
and records no space at all, as above.

## Where it bites

`space` exists so that ggseg3d can refuse to draw two atlases together
when they do not share a frame. An atlas that records nothing cannot be
checked, so it is skipped rather than silently misplaced:

    Skipping atlas: ... does not record which coordinate space its geometry is in

If a 3D plot is missing an atlas you expected, this is the first thing
to check.

## A separate vocabulary: mesh surfaces

One more set of names, which is where most of the remaining confusion
comes from.
[`atlas_surface()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_template.html)
names *which* surface — `fsaverage5` or `suit`. ggseg.meshes names
*which geometry variant* of it you want to draw on:

``` r

ggseg.meshes::available_cortical_surfaces()
```

    ## [1] "pial"          "white"         "midthickness"  "semi-inflated"
    ## [5] "sphere"        "smoothwm"      "orig"

``` r

ggseg.meshes::available_cerebellar_surfaces()
```

    ## [1] "suit_flat"

These are different questions wearing similar words. `fsaverage5` is a
surface an atlas indexes; `pial` is a shape that surface can take. An
atlas never names the second.

Note the two spellings of SUIT:
[`atlas_surface()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_template.html)
says `suit`, the mesh list says `suit_flat`. They refer to the same
template through different questions — the surface the indices point
into, and the flattened geometry drawn on screen.

## Summary

| Question | Accessor | Vocabulary | Who sets it |
|----|----|----|----|
| Which surface do these indices point into? | [`atlas_surface()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_template.html) | closed: `fsaverage5`, `suit` | derived from type |
| What frame are these coordinates in? | [`atlas_space()`](https://ggsegverse.github.io/ggseg.formats/reference/atlas_space.html) | closed: `mni305`, `mni152` | you, at build time |
| What frame is this mesh in? | [`get_mesh_space()`](https://ggsegverse.github.io/ggseg.formats/reference/set_mesh_space.html) | open string | whoever built the mesh |
| Which geometry of the surface to draw? | `ggseg.meshes::available_*_surfaces()` | closed, per type | you, at plot time |

ggseg.extra records the space, every ggseg.formats verb preserves it,
and ggseg3d enforces it at render.
