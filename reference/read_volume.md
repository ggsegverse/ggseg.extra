# Read a neuroimaging volume

Reads volume data from the formats the atlas pipelines take: FreeSurfer
MGZ, and NIfTI. By default it reorients to RAS+, so `dim1` runs
Left-to-Right, `dim2` Posterior-to-Anterior and `dim3`
Inferior-to-Superior.

## Usage

``` r
read_volume(file, reorient = TRUE)
```

## Arguments

- file:

  Path to a volume file (`.mgz`, `.nii`, `.nii.gz`).

- reorient:

  If `TRUE` (default), reorient the volume to RAS+. If `FALSE`, return
  the array in the file's native voxel order.

## Value

A 3D array, in RAS+ when `reorient = TRUE`.

## Details

Returns a 3D array. The class of that array depends on the format, which
is worth knowing before relying on it: a NIfTI comes back as an RNifti
`niftiImage`, an array that still carries its header, while an MGZ comes
back a plain array because `freesurferformats` returns one. Code that
needs the affine for certain reads it from the file rather than from the
result.

Exported because the orientation is the point. The pipelines compare
voxel coordinates against what this returns, so a script computing a
bounding box to feed them has to see the volume in the same frame.
Reading the file another way puts the box in a different frame, and the
result is geometry in the wrong place rather than an error.

## Examples

``` r
if (FALSE) { # \dontrun{
vol <- read_volume("aseg.mgz")
dim(vol)

# The file's own voxel order, unchanged.
native <- read_volume("aseg.mgz", reorient = FALSE)
} # }
```
