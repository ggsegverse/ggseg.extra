#' Bring an atlas's `region` up to the current derivation
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Recomputes `region` from the value the atlas already carries, using the
#' current [label_to_region()] rule. For an atlas built before that rule
#' dropped redundant tokens, this is what takes `7networks lh vis 1` down to
#' `vis 1` without rebuilding the atlas from its source volumes.
#'
#' Only `region` moves. `label` is the canonical key and is never touched,
#' `display` keeps the source's own name, and the geometry is renamed in step
#' so the `sf` table and `core` cannot disagree.
#'
#' The rule is idempotent, so running this on an atlas that is already current
#' returns it unchanged.
#'
#' @param atlas A `ggseg_atlas`.
#' @param verbose Report how many regions changed.
#' @return The atlas, with `region` rewritten.
#' @seealso [label_to_region()] for the rule itself.
#' @family atlas manipulations
#' @export
#' @examples
#' \dontrun{
#' atlas <- migrate_atlas_region(atlas)
#' }
migrate_atlas_region <- function(atlas, verbose = get_verbose()) {
  if (!ggseg.formats::is_ggseg_atlas(atlas)) {
    cli::cli_abort("{.arg atlas} must be a {.cls ggseg_atlas}.")
  }

  current <- unique(ggseg.formats::atlas_core(atlas)$region)
  current <- current[!is.na(current)]
  wanted <- label_to_region(current)
  changed <- current[current != wanted]

  if (length(changed) == 0L) {
    if (verbose) {
      cli::cli_alert_info("{.field region} is already current.")
    }
    return(atlas)
  }

  for (i in which(current != wanted)) {
    atlas <- ggseg.formats::atlas_region_rename(
      atlas,
      pattern = paste0("^", escape_regex(current[i]), "$"),
      replacement = wanted[i],
      match_on = "region",
      ignore.case = FALSE
    )
  }

  if (verbose) {
    cli::cli_alert_success(
      "Rewrote {length(changed)} region{?s}, e.g.
       {.val {changed[1]}} -> {.val {wanted[current == changed[1]][1]}}"
    )
  }
  atlas
}

#' Quote a literal string for use where a regular expression is expected
#'
#' `atlas_region_rename()` matches on a pattern, and region names really do
#' contain metacharacters -- JHU ships `fornix (column and body)`.
#' @noRd
escape_regex <- function(x) {
  gsub("([.|()\\^{}+$*?\\[\\]\\\\])", "\\\\\\1", x, perl = TRUE)
}
