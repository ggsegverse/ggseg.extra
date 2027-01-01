#' Combine schematic drawings into one
#'
#' Stacks drawings of the same view into a single SVG, so structures drawn
#' separately can share one view of an atlas: the basal ganglia and the
#' lateral ventricles seen from the side, say, or the thalamus and the
#' hippocampus seen from above. The result is an ordinary drawing, to edit
#' further or pass to [create_schematic_from_svg()].
#'
#' Drawings are stacked back to front, in the order given: where two
#' structures overlap, the one later in `svg` is drawn over the other, as
#' the nearer structure is in a projection. Only one drawing's grey context
#' (the shapes in its `context` group) is kept, behind everything else;
#' the others' context is dropped, since each outline is drawn for its own
#' drawing and they rarely match.
#'
#' The drawings must share a frame: the same plane, the same side viewed
#' from and the same scale. They are read from the `data-plane`,
#' `data-viewed-from` and `data-units-per-mm` attributes of each drawing's
#' `<svg>` element, as schematic templates carry them; a drawing without
#' them is trusted. Stacking a slice onto a projection is allowed: a
#' midline slice of the corpus callosum over a projection of the brainstem
#' is still one view from the side.
#'
#' @param svg Paths to two or more SVG drawings, back to front. Names, if
#'   given, identify the drawings in `context` and in messages; otherwise
#'   their file names do.
#' @param path Where to write the combined SVG.
#' @param context Which drawing's grey context to keep: its position or
#'   name in `svg`. `NULL` keeps none.
#'
#' @return `path`, invisibly.
#' @export
#' @family schematic atlases
#' @examplesIf rlang::is_installed("xml2")
#' drawing <- function(...) {
#'   svg <- tempfile(fileext = ".svg")
#'   writeLines(c(
#'     '<svg xmlns="http://www.w3.org/2000/svg" data-plane="axial"',
#'     '  viewBox="0 0 100 60">',
#'     ...,
#'     "</svg>"
#'   ), svg)
#'   svg
#' }
#' outline <- '<g id="context"><path id="brain" d="M0,0 h100 v60 h-100 z"/></g>'
#' back <- drawing(outline, '<path id="Thalamus" d="M20,10 h30 v40 h-30 z"/>')
#' front <- drawing(outline, '<circle id="Pineal" cx="50" cy="30" r="8"/>')
#'
#' combined <- combine_schematic_svg(
#'   c(thalamus = back, pineal = front),
#'   tempfile(fileext = ".svg")
#' )
#' create_schematic_from_svg(combined)
combine_schematic_svg <- function(svg, path, context = 1L) {
  rlang::check_installed("xml2", reason = "to combine SVG drawings")
  if (length(svg) < 2L) {
    cli::cli_abort("{.arg svg} needs at least two drawings to combine.")
  }
  missing_files <- svg[!file.exists(svg)]
  if (length(missing_files)) {
    cli::cli_abort("Cannot find {.path {missing_files}}.")
  }
  drawings <- names(svg)
  if (is.null(drawings) || !all(nzchar(drawings))) {
    drawings <- tools::file_path_sans_ext(basename(svg))
  }
  keep_context <- combine_context_index(context, drawings)

  docs <- lapply(svg, xml2::read_xml)
  frame <- combine_check_frame(docs, drawings)

  combined <- rlang::exec(
    xml2::xml_new_root,
    "svg",
    xmlns = "http://www.w3.org/2000/svg",
    viewBox = combine_view_box(docs),
    `data-drawing` = tools::file_path_sans_ext(basename(path)),
    !!!as.list(frame)
  )
  root <- xml2::xml_root(combined)

  if (!is.na(keep_context)) {
    backdrop <- xml2::xml_add_child(root, "g", `data-layer` = "context")
    combine_copy_children(docs[[keep_context]], backdrop)
    xml2::xml_remove(combine_outside_context(backdrop))
    if (!length(xml2::xml_children(backdrop))) {
      xml2::xml_remove(backdrop)
    }
  }
  for (i in seq_along(docs)) {
    layer <- xml2::xml_add_child(root, "g", `data-layer` = drawings[i])
    combine_copy_children(docs[[i]], layer)
    xml2::xml_remove(combine_context_groups(layer))
  }

  ids <- xml2::xml_attr(xml2::xml_find_all(root, ".//*[@id]"), "id")
  repeated <- unique(ids[duplicated(ids)])
  if (length(repeated)) {
    cli::cli_abort(c(
      "The drawings share {length(repeated)} id{?s}: {.val {repeated}}.",
      "i" = "Every shape in the combined drawing needs its own id; rename
        them in one of the drawings first."
    ))
  }

  xml2::write_xml(combined, path)
  invisible(path)
}

#' @noRd
combine_context_index <- function(context, drawings) {
  if (is.null(context)) {
    return(NA_integer_)
  }
  index <- if (is.character(context)) match(context, drawings) else context
  valid <- length(index) == 1L &&
    !is.na(index) &&
    index %in% seq_along(drawings)
  if (!valid) {
    cli::cli_abort(c(
      "{.arg context} must name one of the drawings, or be {.code NULL}.",
      "i" = "Drawings: {.val {drawings}}."
    ))
  }
  as.integer(index)
}

#' The shared frame of the drawings, as root attributes for the result
#' @noRd
combine_check_frame <- function(docs, drawings) {
  frame_attrs <- c("data-plane", "data-viewed-from", "data-units-per-mm")
  roots <- lapply(docs, xml2::xml_root)
  values <- vapply(
    frame_attrs,
    function(attr) vapply(roots, xml2::xml_attr, character(1), attr = attr),
    character(length(roots))
  )
  values <- t(matrix(values, nrow = length(roots)))
  shared <- apply(
    values,
    1L,
    function(v) unique(v[!is.na(v)]),
    simplify = FALSE
  )
  clash <- lengths(shared) > 1L
  if (any(clash)) {
    differing <- vapply(
      which(clash),
      function(i) {
        paste0(
          frame_attrs[i],
          ": ",
          paste(drawings, values[i, ], sep = " = ", collapse = ", ")
        )
      },
      character(1)
    )
    cli::cli_abort(c(
      "The drawings are not of the same view.",
      stats::setNames(differing, rep("x", length(differing))),
      "i" = "Only drawings of one plane, seen from one side at one scale,
        can be stacked."
    ))
  }
  known <- lengths(shared) == 1L
  stats::setNames(unlist(shared[known]), frame_attrs[known])
}

#' @noRd
combine_view_box <- function(docs) {
  boxes <- vapply(
    docs,
    function(doc) {
      box <- xml2::xml_attr(xml2::xml_root(doc), "viewBox")
      if (is.na(box)) {
        cli::cli_abort(
          "Every drawing needs a {.field viewBox} to be combined."
        )
      }
      as.numeric(strsplit(trimws(box), "[[:space:],]+")[[1]])
    },
    numeric(4)
  )
  left <- min(boxes[1, ])
  top <- min(boxes[2, ])
  right <- max(boxes[1, ] + boxes[3, ])
  bottom <- max(boxes[2, ] + boxes[4, ])
  paste(left, top, right - left, bottom - top)
}

#' @noRd
combine_copy_children <- function(doc, parent) {
  for (child in xml2::xml_children(xml2::xml_root(doc))) {
    xml2::xml_add_child(parent, child)
  }
}

context_group_xpath <- "*[local-name() = 'g' and @id = 'context']"

#' Nodes under `layer` with no context group in or below them and not
#' inside one; only the topmost of them, so each is removed once
#' @noRd
combine_outside_context <- function(layer) {
  xml2::xml_find_all(
    layer,
    sprintf(
      paste0(
        ".//*[not(descendant-or-self::%1$s) and not(ancestor::%1$s)",
        " and parent::*[descendant-or-self::%1$s or @data-layer = 'context']]"
      ),
      context_group_xpath
    )
  )
}

#' @noRd
combine_context_groups <- function(layer) {
  xml2::xml_find_all(layer, paste0(".//", context_group_xpath))
}
