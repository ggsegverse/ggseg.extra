#' @param views The views to build, as a data.frame with columns `name`,
#'   `type` ("axial", "coronal", "sagittal"), `start` (first slice) and `end`
#'   (last slice). Each row is one view of the finished atlas: `name` becomes
#'   its `view`, the value [ggseg.formats::atlas_views()] reports and the name
#'   the view verbs match on. `start`/`end` are the band of slices that view
#'   is projected through --- unlike a single slice, a projection shows every
#'   structure in the band in its spatial relationships, like an X-ray.
#'   Rows of type `"schematic"`, made with [schematic_views()], are drawn
#'   from template drawings instead; with only schematic rows, no snapshots
#'   are taken and steps 4 and 5 are skipped.
#'   To mix the two, pass a list of tables, such as
#'   `list(subcortical_views(...), schematic_views(...))`.
#'   `NULL`, the default, derives a set of projections from the volume's
#'   own labels.
#' @param slabs `r lifecycle::badge("deprecated")` Renamed to `views`.
