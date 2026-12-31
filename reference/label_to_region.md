# Derive an atlas `region` from a source name

The rule every atlas pipeline here uses to fill the `region` column.
`region` sits between `label` and `display`: more legible than the
machine-safe `label`, less spelled out than `display`, and carrying no
information that another column already holds.

## Usage

``` r
label_to_region(label_name, remove_hemi = TRUE, normalize = TRUE)
```

## Arguments

- label_name:

  Character vector of source names.

- remove_hemi:

  Strip hemisphere affixes, hemisphere tokens and filler (default
  `TRUE`).

- normalize:

  Lower-case and convert separators to spaces (default `TRUE`).

## Value

A character vector of region names.

## Details

So it strips the hemisphere affix, turns brackets, hyphens, underscores
and slashes into spaces, lower-cases, squeezes whitespace – and then
drops two kinds of token that say nothing about which structure this is:
a hemisphere left *inside* the name, and generic filler.

The input is the source's own name for the structure, not the finished
`label`: by the time a label exists the pipeline has usually added its
own hemisphere prefix, and a name like `lh_L_V1_ROI` carries the
hemisphere twice.

Exported because atlas build scripts need to reproduce it exactly. A
script that adds a `name` column keyed on `region`, for instance, has to
key on what the pipeline will actually derive; re-implementing the rule
by hand is how a key silently stops matching (an underscore handled but
a hyphen not, and one region joins to `NA`).

The affixes recognised are `Left`/`Right`, `left`/`right`, `lh`/`rh` and
`L`/`R`, as a prefix or a suffix, separated by `-`, `_`, `.` or a space.
A name is never stripped to nothing, so a structure genuinely named
"left" keeps its name.

## Tokens dropped as redundant

After normalising, any remaining whole token that is a hemisphere
(`left`, `right`, `lh`, `rh`, `l`, `r`) is dropped: `hemi` already
carries it, and leaving it in stops `region` grouping the two sides –
the one job it has. `7Networks_LH_Vis_1` gives `vis 1`, not
`7networks lh vis 1`.

Generic filler is dropped too, but only from a fixed list – `region`,
`parcel`, `network`, `7networks`, `17networks`, `roi` and their plurals.
These name the container, never the structure, so `Region_134` gives
`134`. The list is fixed rather than computed as "whatever every name
shares", because a shared token is often the most meaningful one: every
Mars parcel says `ba` and every CIT168 one says `amy`, and those are
nomenclature, not filler.

## Examples

``` r
label_to_region("Left-Thalamus")
#> [1] "thalamus"
label_to_region("Central_Lateral-Lateral_Posterior_Left")
#> [1] "central lateral lateral posterior"
label_to_region(c("Pu_Left", "SNc_PBP_VTA_Right"))
#> [1] "pu"          "snc pbp vta"
# hemisphere and filler inside the name go too
label_to_region("7Networks_LH_Vis_1")
#> [1] "vis 1"
label_to_region("Region_134")
#> [1] "134"
```
