#' Relabel a schematic drawing with an atlas's labels
#'
#' Schematic templates name their shapes after structures (`putamen`,
#' `thalamus`), not after any atlas. This renames them with an atlas's
#' labels, so the drawing reads straight into an atlas of whole structures,
#' like the FreeSurfer aseg, with [create_schematic_from_svg()]. A structure
#' drawn in several parts becomes one region: its parts are gathered into a
#' group named after the label.
#'
#' Shapes are found by their `data-structure` attribute and, when `labels`
#' gives a hemisphere, their `data-hemisphere` attribute, as schematic
#' templates carry them. Each keeps its shape and fill; its own `id` moves
#' to `data-part`, so only the group names a region. Several rows may give
#' the same label, to draw several structures as one region. Structures that
#' `labels` does not mention, and the grey context, are left as they are;
#' a message lists the coloured ones, since they name no region and
#' [create_schematic_from_svg()] leaves them out.
#'
#' @param svg Path to an SVG drawing.
#' @param path Where to write the relabelled SVG.
#' @param labels A data frame with a row per atlas region: `structure`, the
#'   structure name used in the drawing; `label`, the atlas label; and,
#'   optionally, `hemisphere`, matched against each part's
#'   `data-hemisphere`. A missing hemisphere matches parts of any side.
#'
#' @return `path`, invisibly.
#' @export
#' @family schematic atlases
#' @examplesIf rlang::is_installed("xml2")
#' svg <- tempfile(fileext = ".svg")
#' writeLines(c(
#'   '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 60">',
#'   '  <path id="Putamen-anterior" data-structure="putamen"',
#'   '    data-hemisphere="right" d="M10,10 h20 v40 h-20 z"/>',
#'   '  <path id="Putamen-posterior" data-structure="putamen"',
#'   '    data-hemisphere="right" d="M30,10 h20 v40 h-20 z"/>',
#'   "</svg>"
#' ), svg)
#'
#' labels <- data.frame(
#'   structure = "putamen",
#'   hemisphere = "right",
#'   label = "Right-Putamen"
#' )
#' whole <- relabel_schematic_svg(svg, tempfile(fileext = ".svg"), labels)
#' create_schematic_from_svg(whole)
relabel_schematic_svg <- function(svg, path, labels) {
  rlang::check_installed("xml2", reason = "to relabel SVG drawings")
  if (!file.exists(svg)) {
    cli::cli_abort("Cannot find {.path {svg}}.")
  }
  if (
    !is.data.frame(labels) || !all(c("structure", "label") %in% names(labels))
  ) {
    cli::cli_abort(
      "{.arg labels} must be a data frame with columns {.field structure}
        and {.field label}."
    )
  }
  hemisphere <- labels$hemisphere %||% rep(NA_character_, nrow(labels))

  doc <- xml2::read_xml(svg)
  parts <- xml2::xml_find_all(
    doc,
    paste0(
      "//*[@data-structure and not(ancestor-or-self::",
      context_group_xpath,
      ")]"
    )
  )
  part_structure <- xml2::xml_attr(parts, "data-structure")
  part_hemisphere <- xml2::xml_attr(parts, "data-hemisphere")

  matched <- lapply(seq_len(nrow(labels)), function(i) {
    which(
      part_structure == labels$structure[i] &
        (is.na(hemisphere[i]) | part_hemisphere %in% hemisphere[i])
    )
  })
  if (!any(lengths(matched))) {
    cli::cli_abort(c(
      "No part of {.path {svg}} belongs to a structure in {.arg labels}.",
      "i" = "Structures drawn: {.val {sort(unique(part_structure))}}."
    ))
  }
  claimed <- unlist(matched)
  if (anyDuplicated(claimed)) {
    cli::cli_abort(c(
      "Some parts match more than one row of {.arg labels}.",
      "i" = "Give each structure and hemisphere one label."
    ))
  }

  unclaimed <- setdiff(seq_along(parts), claimed)
  if (length(unclaimed)) {
    sides <- part_hemisphere[unclaimed]
    # nolint start: object_usage_linter. Used in the cli message below.
    shapes <- unique(ifelse(
      is.na(sides),
      part_structure[unclaimed],
      paste0(part_structure[unclaimed], " (", sides, ")")
    ))
    # nolint end
    cli::cli_inform(c(
      "i" = "{length(shapes)} structure{?s} in {.path {basename(svg)}}
        {?has/have} no label and will not be {?a region/regions}:
        {.val {shapes}}."
    ))
  }

  drawn_labels <- unique(labels$label[lengths(matched) > 0L])
  for (label in drawn_labels) {
    rows <- which(labels$label == label)
    members <- parts[unlist(matched[rows])]
    group <- xml2::xml_add_sibling(
      members[[1]],
      "g",
      id = label,
      `data-structure` = paste(
        unique(labels$structure[rows][lengths(matched[rows]) > 0L]),
        collapse = ";"
      ),
      .where = "before"
    )
    for (member in members) {
      xml2::xml_set_attr(member, "data-part", xml2::xml_attr(member, "id"))
      xml2::xml_set_attr(member, "id", NULL)
      xml2::xml_add_child(group, member)
    }
    xml2::xml_remove(members)
  }

  xml2::write_xml(doc, path)
  invisible(path)
}
