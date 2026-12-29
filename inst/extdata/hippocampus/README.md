# HippUnfold surfaces bundled with ggseg.extra

All MIT licensed by the Khan Computational Imaging Lab; see LICENSE beside
this file.

Every file carries 7262 vertices in HippUnfold's `0p5mm` order and identical
face topology, so a vertex index means the same place on the unfolded sheet
whichever template its coordinates came from. That correspondence is what
lets a volume in any of these spaces be sampled without registration.

The names are shortened from upstream: a path over 100 bytes in the built
tarball is an `R CMD check` portability NOTE, and the BIDS names reach 120.

| File here | Upstream file | Repository, commit |
| --- | --- | --- |
| `unfold_midthickness.surf.gii` | `tpl-avg_space-unfold_den-0p5mm_midthickness.surf.gii` | khanlab/hippunfold `hippunfold/resources/unfold_template_hipp/`, 544fdb6e37eb42567b1ad3c7f4901a180bdb19b8 |
| `MNI152NLin2009cAsym_{L,R}_midthickness.surf.gii` | `tpl-MNI152NLin2009cAsym_hemi-{L,R}_space-T1w_den-0p5mm_label-hipp_midthickness.surf.gii` | khanlab/hippunfold-templateflow, 88c96348233b3264383fac9d76a3606819216a07 |
| `MNI152NLin6Asym_{L,R}_midthickness.surf.gii` | `tpl-MNI152NLin6Asym_hemi-{L,R}_space-T1w_den-0p5mm_label-hipp_midthickness.surf.gii` | khanlab/hippunfold-templateflow, 88c96348233b3264383fac9d76a3606819216a07 |

hippunfold-templateflow publishes eight further templates at this density.
Supporting one is dropping its two files here under the same naming scheme
and adding its name to `hippunfold_templates()`.
