mkdir <- function(path, ...) {
  dir.create(path, recursive = TRUE, showWarnings = FALSE, ...)
}

#' @noRd
load_rda <- function(path, envir = parent.frame()) {
  if (!file.exists(path)) {
    cli::cli_abort("Required file not found: {.file {path}}")
  }
  load(path, envir = envir)
}

#' Make a path absolute the same way on every platform
#'
#' normalizePath() leaves a path that does not exist yet untouched on Unix
#' but makes it absolute on Windows, so a new relative output directory used
#' to stay relative everywhere but Windows.
#'
#' @param path Path, possibly relative or starting with `~`
#' @return Absolute path as a character string
#' @noRd
absolute_path <- function(path) {
  as.character(fs::path_abs(path.expand(path)))
}
