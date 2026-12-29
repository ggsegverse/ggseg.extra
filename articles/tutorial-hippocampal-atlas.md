# Tutorial: Creating a hippocampal atlas

The hippocampus is a sheet of cortex rolled into a scroll and tucked
into the temporal lobe. Every way of slicing it cuts across that scroll,
which is why a coronal slice shows subfields as nested crescents that
change shape along the structure.
[HippUnfold](https://doi.org/10.7554/eLife.77945) solves this the way
cartographers solve the globe: it unrolls the hippocampus into a flat
sheet, where one axis is the long axis from head to tail and the other
runs across the subfields.

ggseg.extra bundles the HippUnfold surfaces and builds `ggseg_atlas`
objects of type `"hippocampal"` from them. They plot with
`ggplot() + geom_brain()` like any other atlas, and render in 3D on the
folded hippocampus with
[`ggseg3d()`](https://ggsegverse.github.io/ggseg3d/reference/ggseg3d.html).

## What you need

Nothing beyond the package itself. Unlike the cortical and subcortical
pipelines, neither hippocampal route needs FreeSurfer — the surfaces are
bundled, and the geometry is read straight from them.

``` r

library(ggseg.extra)
library(ggseg)
library(ggplot2)
```

## Two ways in

Which one you use depends on the format your parcellation is already in.

- **HippUnfold label files** (`.label.gii`) already on the HippUnfold
  surface. Use
  [`create_hippocampal_from_gifti()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_gifti.md).
- **A labelled volume** in a standard template. Use
  [`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md),
  which samples the volume at the hippocampal surface.

## From HippUnfold label files

HippUnfold’s own subfield parcellation ships as one label file per
hemisphere. The hemisphere is read from the BIDS `hemi-` entity in the
file name.

``` r

basename(hipp_labels)
#> [1] "hemi-L_den-0p5mm_label-hipp_subfields.label.gii"
#> [2] "hemi-R_den-0p5mm_label-hipp_subfields.label.gii"

hippo <- create_hippocampal_from_gifti(
  hipp_labels,
  atlas_name = "hippunfold",
  verbose = FALSE
)
hippo
#> 
#> ── hippunfold ggseg atlas ──────────────────────────────────────────────────────
#> Type: hippocampal
#> Regions: 5
#> Hemispheres: left, right
#> Views: flatmap
#> Palette: ✔
#> Rendering: ✔ ggseg
#> ✔ ggseg3d (vertices)
#> ────────────────────────────────────────────────────────────────────────────────
#>     hemi    region           label   display
#> 1   left subiculum  left_Subiculum Subiculum
#> 2   left       ca1        left_CA1       CA1
#> 3   left       ca2        left_CA2       CA2
#> 4   left       ca3        left_CA3       CA3
#> 5   left       ca4        left_CA4       CA4
#> 6  right subiculum right_Subiculum Subiculum
#> 7  right       ca1       right_CA1       CA1
#> 8  right       ca2       right_CA2       CA2
#> 9  right       ca3       right_CA3       CA3
#> 10 right       ca4       right_CA4       CA4
```

Both hemispheres share one unfolded template, so the two sheets are
stored side by side, left then right.

``` r

ggplot() +
  geom_brain(atlas = hippo) +
  theme_brain()
```

![Two rectangular sheets side by side, each divided into horizontal
bands: subiculum along the bottom, then CA1, CA2, CA3 and a thin CA4
strip at the top.](figures/tutorial-hippocampal-atlas-gifti-plot-1.png)

HippUnfold’s own BigBrain subfields on the unfolded sheet. The subfield
axis runs bottom to top, so the bands are horizontal.

The bands run bottom to top in the order the subfields follow across the
sheet: subiculum, CA1, CA2, CA3, CA4. This atlas is bundled with
ggseg.formats as
[`hippunfold()`](https://ggsegverse.github.io/ggseg.formats/reference/hippunfold.html),
built by exactly this call.

## From a volume

Most parcellations you will want to draw are not on the hippocampal
surface at all. They are labelled volumes.
[`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md)
samples one at the surface, which puts a parcellation that knows nothing
about HippUnfold onto the same sheet.

The example here is the [Melbourne subcortex
atlas](https://github.com/yetianmed/subcortex), whose finest scale
divides each hippocampus into five parts along its long axis. `template`
says which space the volume is in, and `pattern` keeps only the labels
you want.

``` r

head(tian_lut, 3)
#>   idx          label
#> 1   1 HIP-head-m1-rh
#> 2   2 HIP-head-m2-rh
#> 3   3    THA-VAip-rh

melbourne <- create_hippocampal_from_volume(
  tian_fsl,
  input_lut = tian_lut,
  template = "MNI152NLin6Asym",
  pattern = "^HIP",
  atlas_name = "melbourne_hippocampus",
  verbose = FALSE
)
unique(ggseg.formats::atlas_regions(melbourne))
#> [1] "hip head m1" "hip head m2" "hip head l"  "hip body"    "hip tail"
```

``` r

ggplot() +
  geom_brain(atlas = melbourne) +
  theme_brain()
```

![The same two sheets, now divided into vertical bands running left to
right: tail, body, lateral head and medial
head.](figures/tutorial-hippocampal-atlas-volume-plot-1.png)

The Melbourne subcortex atlas sampled onto the same sheet. It divides
the hippocampus along its length rather than by subfield, so the bands
run the other way.

Put this next to the subfield plot above, and you will see the two
atlases cutting the same sheet along perpendicular axes. That is not a
coincidence — they measure different things. HippUnfold’s subfields vary
across the sheet, and Melbourne’s connectivity-derived parcels vary
along it. Seeing that at a glance is what the flat sheet is for.

## Templates, and why nothing is registered

`template` is not a registration target. HippUnfold publishes its
surface for several template spaces in one shared vertex order, so a
volume is sampled on the surface belonging to *its own* space and the
labels still land on the shared sheet. No transform is computed
anywhere.

The Melbourne atlas is published in both spaces the pipeline bundles, so
you can check that rather than take it on trust.

``` r

melbourne_2009c <- create_hippocampal_from_volume(
  tian_2009c,
  input_lut = tian_lut,
  template = "MNI152NLin2009cAsym",
  pattern = "^HIP",
  atlas_name = "melbourne_2009c",
  verbose = FALSE
)

identical(
  ggseg.formats::atlas_regions(melbourne),
  ggseg.formats::atlas_regions(melbourne_2009c)
)
#> [1] TRUE
```

Name the wrong template and nothing errors: every region shifts by the
difference between the two templates, a median of 1.3 mm here, and the
result looks plausible. No NIfTI header says which space a volume is in,
so this is the one thing you must get right yourself.

[`hippunfold_templates()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_templates.md)
tells you which spaces are bundled.

``` r

hippunfold_templates()
#> [1] "MNI152NLin2009cAsym" "MNI152NLin6Asym"
```

## Inside the whole-brain pipeline

[`create_wholebrain_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_wholebrain_from_volume.md)
can draw the hippocampus of the volume it is already splitting. Naming a
template in `hippocampal_opts` turns on a seventh step and adds a
`hippocampal` element to the returned list.

``` r

atlases <- create_wholebrain_from_volume(
  input_volume = "my_parcellation.nii.gz",
  input_lut = my_lut,
  hippocampal_opts = list(template = "MNI152NLin6Asym", pattern = "^HIP")
)

atlases$hippocampal
```

This is deliberately not a fifth share of the label split. The
hippocampus keeps whatever type the classifier gave it and still appears
in that atlas; the sheet draws the same labels a second way. So the step
reads the whole volume rather than a filtered copy. It asks the
geometry, not the label names, which parcels reach the hippocampus.

That also means a whole-brain volume contributes whatever it happens to
put there, commonly amygdala at the hippocampal head, which is what
`pattern` is for.

## There is no MNI305 or fsaverage support

One atlas is conspicuously missing. FreeSurfer’s own hippocampal
subfield segmentation is the most widely used of them all, and you
cannot pass it to
[`create_hippocampal_from_volume()`](https://ggsegverse.github.io/ggseg.extra/reference/create_hippocampal_from_volume.md).
It is in fsaverage space, and
[`hippunfold_templates()`](https://ggsegverse.github.io/ggseg.extra/reference/hippunfold_templates.md)
lists only MNI152 variants.

The missing piece is not the transform. MNI152 to MNI305 is an affine
the package already computes, and applying it to the surface before
sampling works: it lifts the share of hippocampal vertices that receive
a label from about 48% to about 75%, displacing the surface by the 2 mm
the two spaces differ by.

It was left out because the drawing you would get misrepresents the
atlas. Three reasons, none of them about sampling.

**FreeSurfer mixes subfields with layers.** The molecular layer and the
dentate granule cell layer are labels of their own, so a surface passing
through the ribbon cuts them wherever it happens to fall. Sampling the
inner, middle and outer surfaces returns three different answers: CA3
and CA4 on the inner surface, molecular layer and presubiculum on the
outer, a mixture in between. No single surface can produce a subfield
map from a scheme built that way.

**The tail is one label.** FreeSurfer labels the whole hippocampal tail
as a single structure, which takes a sixth of the sheet, where
HippUnfold carries its subfields through to the end.

**It is one brain.** The segmentation is a single subject, and about a
quarter of the sheet falls outside any hippocampal label. Registration
is not what costs that quarter. We warped the volume nonlinearly into
two MNI152 templates, fitting each one independently. Both land within
three points of the affine FreeSurfer ships with, and none of the three
recovers more of the sheet:

| Route into the sheet                  | Sheet labelled |
|---------------------------------------|----------------|
| FreeSurfer’s own affine               | 75.2%          |
| Nonlinear warp to MNI152NLin6Asym     | 73.2%          |
| Nonlinear warp to MNI152NLin2009cAsym | 75.6%          |

When three routes agree, the miss belongs to the segmentation rather
than to the space it is carried through. That on its own is not a
verdict: sampled the same way, Julich-Brain misses as much, and only the
Melbourne atlas above does appreciably better at about eleven percent.
It compounds the two problems above rather than standing on its own.

Added up, under a third of the sheet carries a label you could fairly
set against subfields:

| Share of the sheet    |       |
|-----------------------|-------|
| Subfields             | 31.5% |
| Laminar labels        | 20.6% |
| Undifferentiated tail | 16.3% |
| Fissure and fimbria   | 4.6%  |
| No label              | 27.0% |

If you have an fsaverage-space volume that is *not* laminar and does
subdivide the tail, the support is a small addition rather than a hard
problem; open an issue. Resampling the volume into one of the MNI152
templates first works today, and the coverage in the table above is what
to expect from it.

## What to check in a result

- **Coverage.** A template-derived parcellation should claim most of the
  sheet. Much less means the volume is probably not in the template you
  named.
- **Hemispheres.** A label’s hemisphere comes from the surface that
  sampled it, never from its name. A warning that labels were dropped
  because the opposite hemisphere’s surface sampled them is the
  signature of the wrong template.
- **The backdrop.** Grey is where the volume puts nothing hippocampal.
  Nothing is grown into it, so a large grey area is a finding about the
  source atlas rather than about the projection. Compare it against
  another atlas sampled the same way before reading much into it: a
  quarter of the sheet left grey is common.
