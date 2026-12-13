# System setup

Using pre-built atlases requires nothing beyond R. Creating your own
atlases may require external software depending on the pipeline.

## What each pipeline needs

| Pipeline | R packages | System tools |
|----|----|----|
| **Cortical** (annotation, labels) | `freesurferformats` | None |
| **Cortical** (neuromaps volume) | `freesurfer`, `neuromapr` | FreeSurfer |
| **Subcortical** | `freesurfer`, `Rvcg`, `terra` | FreeSurfer |
| **Whole-brain** | `freesurfer`, `RNifti`, `Rvcg`, `terra` | FreeSurfer |
| **Cerebellar** (GIFTI, annotation) | `gifti` or `freesurferformats` | None |
| **Cerebellar** (volume) | `freesurfer`, `RNifti`, `gifti` | FreeSurfer |
| **Tract** (tractography) | `RNifti`, `Rvcg` | None |
| **Tract** (volume) | `RNifti`, `Rvcg`, `princurve` | None |
| **GIFTI / CIFTI** | `gifti` or `ciftiTools` | Connectome Workbench (CIFTI only) |

The cortical mesh-projection pipeline is the lightest — it runs in
seconds with no system tools and minimal R dependencies. All heavier
packages (`freesurfer`, `Rvcg`, `terra`, etc.) are in Suggests and only
loaded when a pipeline actually needs them.

## FreeSurfer

[FreeSurfer](https://surfer.nmr.mgh.harvard.edu/fswiki/DownloadAndInstall)
is needed by the subcortical, whole-brain, cerebellar volume, and
neuromaps volume pipelines. The cortical annotation pipeline needs the
`freesurferformats` R package (not FreeSurfer itself) to read `.annot`
and `.label` files, and the tract pipelines need no system tools at all.

On macOS, you also need:

- [XQuartz](https://www.xquartz.org/)
- [Xcode](https://developer.apple.com/xcode/) command line tools

Verify your installation:

``` r

freesurfer::fs_dir()
```

## Parallel processing

ggseg.extra uses the [furrr](https://furrr.futureverse.org/) package for
parallel processing. By default, processing runs sequentially.

To enable parallel processing, set up a `future` plan before running
atlas creation functions:

``` r

library(future)

plan(multicore, workers = 4)
```

**Prefer `multicore` where it is available.** The pipelines hand each
worker a whole volume, which under `multicore` costs nothing: forked
workers share the parent’s memory copy-on-write. A `multisession` worker
is a fresh R process, so the volume is serialised to it over a socket –
for a 256^3 aseg that is 67 MB per worker, which is more work than the
projection it was sent to compute. Measured on an 8-core machine, the
projection step runs about 3.4x faster under
`plan(multicore, workers = 4)` and slightly *slower* under
`plan(multisession, workers = 4)` than it does sequentially.

`multicore` is unavailable on Windows, and RStudio disables it by
default. There `multisession` is the only parallel option, and
sequential is often the better choice.

``` r

plan(multisession, workers = 4)
```

To return to sequential processing:

``` r

plan(sequential)
```

## Progress bars

ggseg.extra uses [progressr](https://progressr.futureverse.org/) to
report progress during long-running operations. Progress reporting is
disabled by default.

To enable progress bars:

``` r

library(progressr)

handlers("cli")
handlers(global = TRUE)
```

This gives you a cli-style progress bar that updates as each region or
step completes. It works with both sequential and parallel execution.

`handlers(global = TRUE)` installs a global calling handler, so it
belongs in an interactive session rather than in a script that renders a
document. Called while something else is already handling conditions –
knitr, for one – it errors with *should not be called with handlers on
the stack*. Drop that line and keep `handlers("cli")` when you want
progress from a pipeline running inside a build script.

## Checking your setup

Run the setup report to verify everything is in place:

``` r

sitrep()
```
