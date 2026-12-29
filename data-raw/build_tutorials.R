# Developer tooling for building the tutorial pages from their `.orig`
# sources. Not part of the package: source this file (after
# `devtools::load_all()`) and call `knit_tutorials()`. The `.qmd.orig` setup
# chunks call `set_tutorial_options()`, so it must be in scope when knitting.
#
# The tutorials live in `vignettes/articles/`, not `vignettes/` itself. They
# are website-only pages -- `.Rbuildignore` keeps the whole directory out of
# the tarball -- and `vignettes/articles/` is where pkgdown expects those,
# rendering them to the same `articles/<name>.html` a top-level vignette would
# get. `vignettes/tutorials/` would be the obvious name and is the one to
# avoid: pkgdown reserves it for learnr tutorials and excludes it from
# articles entirely, so the pages would silently vanish from the site.
#
# Only tutorials that cannot run unattended are pre-compiled. A tutorial earns
# a `.orig` by needing something a runner does not have: a FreeSurfer subject
# directory, a SUIT template, a neuromaps download --
# or, as in the publishing tutorial, a network fetch that degrades to a
# fallback with different output instead of failing, which would silently
# change the rendered page.
#
# Everything else is a plain `.qmd` that renders live when pkgdown builds the
# site, so its code is executed on every build and cannot quietly drift out of
# step with the API. `tutorial-lookup-tables.qmd` is the current example: pure
# data-frame work, no external files, milliseconds to run.
#
# Note that live articles render against the *installed* package. CI installs
# the current source first, so the site exercises the real thing; a local
# render may not, if the installed copy is older.

knit_tutorials <- function(tutorials = NULL) {
  if (is.null(tutorials)) {
    tutorials <- list.files(
      "vignettes/articles",
      "orig$",
      full.names = TRUE
    )
  }

  build_tutorials <- function(file) {
    cli::cli_h1("Building {basename(file)}")

    # base.dir is the directory the figure paths are resolved against, so it
    # follows the tutorials rather than staying at the vignettes root.
    knitr::opts_knit$set(base.dir = "vignettes/articles/")
    knitr::knit(
      file,
      sub("\\.orig$", "", file)
    )
  }

  lapply(tutorials, build_tutorials)
}

set_tutorial_options <- function() {
  name <- tools::file_path_sans_ext(
    tools::file_path_sans_ext(basename(knitr::current_input()))
  )
  knitr::opts_chunk$set(
    collapse = TRUE,
    comment = "#>",
    error = FALSE,
    fig.path = as.character(fs::path("figures", paste0(name, "-"))),
    fig.retina = 2,
    dpi = 96
  )
  options(
    freesurfer.verbose = FALSE,
    progressr.enabled = TRUE,
    # cli and print() wrap to the console, so a narrow terminal and a runner
    # produce different line breaks throughout. Pinning the width makes a
    # re-knit differ only where the output itself differs.
    width = 80,
    cli.width = 80
  )
  scrub_machine_paths()
  # ImageMagick used to be required because the cortical pipeline built
  # polygons by screenshotting a 3D scene. mesh_projection.R replaced that
  # with direct geometry, so the only thing the check still did was disable
  # every tutorial on machines without ImageMagick -- the CI image among
  # them, since the slim build drops it.
  rlang::is_installed("freesurfer") && freesurfer::have_fs()
}


# Pipelines print the absolute paths they were handed, so a tutorial knitted
# on a laptop and the same tutorial knitted in the container differ on every
# such line. The paths cannot be made stable at the source -- where FreeSurfer
# lives is a property of the machine -- so they are rewritten to the names
# people actually use for them. That keeps a re-knit reviewable: a diff then
# means the output changed, not that someone else ran it.
scrub_machine_paths <- function() {
  # tempdir() is reported both as R returns it and as normalizePath() gives
  # it back, and on macOS those differ (/var/... against /private/var/...).
  # Longest first, so the normalized form is not half-replaced by the raw one.
  temp_paths <- unique(c(normalize_existing(tempdir()), tempdir()))
  temp_paths <- temp_paths[nzchar(temp_paths)]
  temp_paths <- temp_paths[order(nchar(temp_paths), decreasing = TRUE)]

  # The home directory comes last and is the catch-all: anything a tutorial
  # reads from a per-user cache, such as the files neuromapr downloads, is
  # printed with the name of whoever knitted it.
  replacements <- c(
    stats::setNames("$FREESURFER_HOME", fs_home_path()),
    stats::setNames(rep("<tempdir>", length(temp_paths)), temp_paths),
    stats::setNames("~", normalize_existing(path.expand("~")))
  )
  replacements <- replacements[nzchar(names(replacements))]
  replacements <- replacements[order(
    nchar(names(replacements)),
    decreasing = TRUE
  )]

  # cli writes progress and alerts to the message stream, so hooking `output`
  # alone leaves most of the paths in place.
  for (stream in c("output", "message", "warning", "error")) {
    hook_stream(stream, replacements)
  }
}

hook_stream <- function(stream, replacements) {
  previous <- knitr::knit_hooks$get(stream)
  hook <- function(x, options) {
    for (path in names(replacements)) {
      x <- gsub(path, replacements[[path]], x, fixed = TRUE)
    }
    previous(x, options)
  }
  knitr::knit_hooks$set(stats::setNames(list(hook), stream))
}

fs_home_path <- function() {
  if (!rlang::is_installed("freesurfer")) {
    return("")
  }
  tryCatch(normalize_existing(freesurfer::fs_dir()), error = function(e) "")
}

normalize_existing <- function(path) {
  if (length(path) != 1 || is.na(path) || !nzchar(path)) {
    return("")
  }
  normalizePath(path, winslash = "/", mustWork = FALSE)
}


# The cerebellar tutorial needs a real SUIT parcellation, which is not
# bundled: it lives in the Diedrichsen Lab repository the package already
# fetches the deformation field from. Twelve kilobytes, cached under the
# session's temp directory so a re-knit does not re-fetch.
#
# Returns NULL rather than failing when there is no network, so the tutorial
# degrades to its unevaluated form instead of taking the build down. CI
# asserts the download separately, so a silent skip there is not possible.
tutorial_suit_parcellation <- function() {
  filename <- "atl-Anatom_dseg.label.gii"
  cached <- file.path(tempdir(), filename)
  if (file.exists(cached)) {
    return(cached)
  }

  url <- paste0(
    "https://raw.githubusercontent.com/DiedrichsenLab/cerebellar_atlases/",
    "master/Diedrichsen_2009/",
    filename
  )

  ok <- tryCatch(
    {
      utils::download.file(url, cached, mode = "wb", quiet = TRUE)
      file.exists(cached) && file.size(cached) > 0
    },
    error = function(e) FALSE,
    warning = function(w) FALSE
  )

  if (!ok) {
    unlink(cached)
    return(NULL)
  }
  cached
}


# The whole-brain tutorial needs the combined Harvard-Oxford volume -- 48
# cortical regions and 17 subcortical structures in one file. It is not
# bundled, and it is not the pair of separate cort/sub volumes an FSL install
# carries: it is a single image in NeuroVault collection 262, which the
# tutorial links to. 560 KB, cached under the session's temp directory.
#
# Returns NULL rather than failing when there is no network, so the tutorial
# degrades to its unevaluated form instead of taking the build down. CI
# asserts the download separately, so a silent skip there is not possible.
tutorial_ho_volume <- function() {
  filename <- "HarvardOxford-cort_and_sub-maxprob-thr25-1mm.nii.gz"
  cached <- file.path(tempdir(), filename)
  if (file.exists(cached)) {
    return(cached)
  }

  # The upload kept the full filename and NeuroVault appended its own
  # extension, so the doubled .nii.gz is the real path, not a typo.
  url <- paste0(
    "https://neurovault.org/media/images/262/",
    filename,
    ".nii.gz"
  )

  ok <- tryCatch(
    {
      utils::download.file(url, cached, mode = "wb", quiet = TRUE)
      file.exists(cached) && file.size(cached) > 0
    },
    error = function(e) FALSE,
    warning = function(w) FALSE
  )

  if (!ok) {
    unlink(cached)
    return(NULL)
  }
  cached
}


# The hippocampal tutorial needs HippUnfold's own subfield labels, which are
# not bundled: ggseg.extra ships the surfaces, not a parcellation on them.
# They come from the repository the bundled surfaces were taken from, pinned
# to the same commit, so the labels and the surface they index cannot drift
# apart. Two files of five kilobytes each.
#
# Returns NULL rather than failing when there is no network, so the tutorial
# degrades to its unevaluated form instead of taking the build down.
tutorial_hippunfold_labels <- function() {
  commit <- "88c96348233b3264383fac9d76a3606819216a07"
  files <- sprintf(
    "hemi-%s_den-0p5mm_label-hipp_subfields.label.gii",
    c("L", "R")
  )
  cached <- file.path(tempdir(), files)
  if (all(file.exists(cached))) {
    return(cached)
  }

  urls <- paste0(
    "https://raw.githubusercontent.com/khanlab/hippunfold-templateflow/",
    commit,
    "/",
    files
  )
  ok <- all(vapply(
    seq_along(urls),
    function(i) tutorial_download(urls[i], cached[i]),
    logical(1)
  ))

  if (!ok) {
    unlink(cached)
    return(NULL)
  }
  cached
}


# The hippocampal tutorial's volume example. The Melbourne subcortex atlas is
# published in both MNI152 variants the pipeline samples in, which is what
# makes it the one to use here: the same parcellation, in two template
# spaces, has to land on the same sheet.
#
# `variant` is "1mm" for the FSL MNI152NLin6Asym grid or "2009cAsym" for the
# other. Returns NULL rather than failing when there is no network.
tutorial_tian_volume <- function(variant = c("1mm", "2009cAsym")) {
  variant <- match.arg(variant)
  filename <- paste0("Tian_Subcortex_S4_3T_", variant, ".nii.gz")
  cached <- file.path(tempdir(), filename)
  if (file.exists(cached)) {
    return(cached)
  }
  url <- paste0(
    "https://raw.githubusercontent.com/yetianmed/subcortex/master/",
    "Group-Parcellation/3T/Subcortex-Only/",
    filename
  )
  if (!tutorial_download(url, cached)) {
    unlink(cached)
    return(NULL)
  }
  cached
}


# The names of the Melbourne parcels, one per line in index order, which is
# the lookup table the pipeline wants with the line number as `idx`.
tutorial_tian_lut <- function() {
  cached <- file.path(tempdir(), "Tian_Subcortex_S4_3T_label.txt")
  if (!file.exists(cached)) {
    url <- paste0(
      "https://raw.githubusercontent.com/yetianmed/subcortex/master/",
      "Group-Parcellation/3T/Subcortex-Only/Tian_Subcortex_S4_3T_label.txt"
    )
    if (!tutorial_download(url, cached)) {
      unlink(cached)
      return(NULL)
    }
  }
  labels <- readLines(cached, warn = FALSE)
  labels <- labels[nzchar(labels)]
  data.frame(
    idx = seq_along(labels),
    label = labels,
    stringsAsFactors = FALSE
  )
}


# One download, quiet, FALSE on any failure.
tutorial_download <- function(url, destination) {
  tryCatch(
    {
      utils::download.file(url, destination, mode = "wb", quiet = TRUE)
      file.exists(destination) && file.size(destination) > 0
    },
    error = function(e) FALSE,
    warning = function(w) FALSE
  )
}
