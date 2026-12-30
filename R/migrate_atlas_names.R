#' Bring an atlas's `region` and `display` up to the current derivations
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' Recomputes the two derived name columns from what the atlas already
#' carries, using the current [label_to_region()] and [derive_display()]
#' rules. For an atlas built before them, this is what takes
#' `7networks lh vis 1` down to `vis 1` and `7Networks_LH_Vis_1` up to
#' `7Networks LH Vis 1`, without rebuilding from the source volumes.
#'
#' `label` is the canonical key and is never touched, and the geometry is
#' renamed in step with `core` so the `sf` table and `core` cannot disagree.
#'
#' A `display` that someone curated is left alone. The test is whether it
#' still reads as the source's own spelling of the label: `dk` publishes
#' `banks of superior temporal sulcus` for `lh_bankssts`, which no
#' derivation would produce, so it is kept. the Glasser `L_V1_ROI` is the raw
#' source name, so it becomes `L V1 ROI`.
#'
#' Both rules are idempotent, so running this on a current atlas returns it
#' unchanged.
#'
#' @param atlas The atlas whose derived name columns to bring up to date.
#' @param verbose Report how many names changed.
#' @return The atlas, with `region` and `display` rewritten.
#' @seealso [label_to_region()] and [derive_display()] for the rules.
#' @family atlas manipulations
#' @export
#' @examples
#' \dontrun{
#' atlas <- migrate_atlas_names(atlas)
#' }
migrate_atlas_names <- function(atlas, verbose = get_verbose()) {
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
    return(migrate_display_column(atlas, verbose))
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
  migrate_display_column(atlas, verbose)
}

#' Rewrite an auto-derived `display`, leaving a curated one alone
#' @noRd
migrate_display_column <- function(atlas, verbose) {
  core <- ggseg.formats::atlas_core(atlas)
  if (!"display" %in% names(core)) {
    return(atlas)
  }
  derived <- source_name(core$label) == core$display
  derived[is.na(derived)] <- FALSE
  if (!any(derived)) {
    return(atlas)
  }
  wanted <- core$display
  wanted[derived] <- derive_display(core$display[derived])
  moved <- sum(wanted != core$display)
  if (moved == 0L) {
    return(atlas)
  }
  core$display <- wanted
  if (verbose) {
    cli::cli_alert_success("Rewrote {moved} auto-derived display name{?s}.")
  }
  ggseg.formats::set_atlas_core(atlas, core)
}

#' Quote a literal string for use where a regular expression is expected
#'
#' `atlas_region_rename()` matches on a pattern, and region names really do
#' contain metacharacters -- JHU ships `fornix (column and body)`.
#' @noRd
escape_regex <- function(x) {
  gsub("([.|()\\^{}+$*?\\[\\]\\\\])", "\\\\\\1", x, perl = TRUE)
}
