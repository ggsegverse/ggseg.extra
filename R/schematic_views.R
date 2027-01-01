#' Schematic views for a volume atlas
#'
#' Builds the rows of a `views` table that draw an atlas as schematics
#' instead of projecting slabs of the volume. Pass them, alone or bound to
#' projection views from [subcortical_views()], as the `views` of
#' [create_subcortical_from_volume()]: the pipeline makes the meshes from
#' the volume as always, and draws each schematic view from template
#' drawings, so the 2D and 3D of the atlas come from the same run.
#'
#' Each label is drawn as the template structure named in the colour
#' table's `schematic` column, on the side in its `hemi` column: a label
#' with `schematic = "putamen"` and `hemi = "left"` is drawn as the left
#' putamen of every drawing that has one. A FreeSurfer colour table needs no
#' `schematic` column: the templates record the FreeSurfer label number of
#' each structure they draw, and labels are matched on that. Labels drawn in
#' no view are left without 2D geometry.
#'
#' An atlas that subdivides a structure the templates draw whole, such as
#' one with several thalamic nuclei all marked `schematic = "thalamus"`, is
#' fitted into the drawn outline. The volume's voxels are projected (or
#' sliced) as the template is drawn, each part of the outline goes to the
#' nearest region, and the borders between regions are smoothed. This
#' needs the volume's `anatomical_space`, to place it in the templates'
#' MNI152 frame; without it such a structure is left unlabelled. A region
#' that is hidden in every drawing, such as a nucleus beneath another in a
#' view from above, is drawn in none.
#'
#' Templates of one hemisphere show the right; give a view
#' `hemisphere = "left"` to draw it mirrored, as the left. Several drawings
#' in one view are stacked back to front, keeping the first one's grey
#' context; they must show the same plane from the same side.
#'
#' @param name View names, as [ggseg.formats::atlas_views()] will report
#'   them; no spaces.
#' @param drawing The drawings each view is made of: template names, as
#'   listed by `ggseg.schematics::schematic_drawings()`, or paths to SVG
#'   files in the template format. A list gives a view several drawings,
#'   stacked back to front.
#' @param hemisphere `"left"` to mirror a view's drawings, which show the
#'   right, to the left; `NA`, the default, draws them as they are.
#'
#' @return A data frame with one row per view: `name`, `type`
#'   (`"schematic"`), `drawing` (a list column) and `hemisphere`.
#' @export
#' @family schematic atlases
#' @examples
#' schematic_views(
#'   name = c("left_medial", "right_medial", "superior"),
#'   drawing = list(
#'     "basal-ganglia_medial",
#'     "basal-ganglia_medial",
#'     c("hippocampus_dorsal", "thalamus_dorsal")
#'   ),
#'   hemisphere = c("left", NA, NA)
#' )
schematic_views <- function(name, drawing, hemisphere = NA_character_) {
  if (!is.character(name) || !length(name) || anyNA(name)) {
    cli::cli_abort("{.arg name} must be a character vector of view names.")
  }
  drawing <- as.list(drawing)
  if (length(drawing) != length(name)) {
    cli::cli_abort(
      "{.arg drawing} needs one entry per view: {length(name)}, not
        {length(drawing)}."
    )
  }
  if (!all(vapply(drawing, is.character, logical(1)))) {
    cli::cli_abort("Every {.arg drawing} must be character.")
  }
  hemisphere <- rep_len(as.character(hemisphere), length(name))
  bad_side <- setdiff(stats::na.omit(hemisphere), c("left", "right"))
  if (length(bad_side)) {
    cli::cli_abort(
      "{.arg hemisphere} must be {.val left}, {.val right} or {.val {NA}},
        not {.val {bad_side}}."
    )
  }
  views <- data.frame(name = name, type = "schematic", hemisphere = hemisphere)
  views$drawing <- drawing
  views[, c("name", "type", "drawing", "hemisphere")]
}

#' Split a views table into projection and schematic rows
#' @noRd
split_schematic_views <- function(views) {
  if (!is.data.frame(views) || !"type" %in% names(views)) {
    return(list(projection = views, schematic = NULL))
  }
  is_schematic <- views$type %in% "schematic"
  schematic <- views[is_schematic, , drop = FALSE]
  projection <- views[!is_schematic, , drop = FALSE]
  projection <- projection[,
    setdiff(names(projection), c("drawing", "hemisphere")),
    drop = FALSE
  ]
  list(
    projection = if (nrow(projection)) projection,
    schematic = if (nrow(schematic)) schematic,
    given = views$name
  )
}

#' Stack views tables whose columns differ, as projection and schematic
#' tables do
#' @noRd
bind_views <- function(tables) {
  columns <- unique(unlist(lapply(tables, names)))
  filled <- lapply(tables, function(table) {
    for (column in setdiff(columns, names(table))) {
      table[[column]] <- if (column == "drawing") {
        I(vector("list", nrow(table)))
      } else {
        rep(NA, nrow(table))
      }
    }
    table[columns]
  })
  views <- do.call(rbind, filled)
  rownames(views) <- NULL
  views
}

#' Refuse schematic rows in a pipeline that cannot draw them
#' @noRd
reject_schematic_views <- function(views, fn) {
  if (!is.null(split_schematic_views(views)$schematic)) {
    cli::cli_abort(c(
      "{.fn {fn}} cannot draw schematic views.",
      "i" = "Schematic views are drawn by
        {.fn create_subcortical_from_volume}."
    ))
  }
  invisible(views)
}

#' Put an atlas's views in the order its views table gave them; views the
#' table did not name (cortex slices) follow
#' @noRd
order_views_as_given <- function(atlas, given) {
  views <- ggseg.formats::atlas_views(atlas)
  ggseg.formats::atlas_view_reorder(
    atlas,
    c(intersect(given, views), setdiff(views, given))
  )
}

#' Draw the schematic views of an atlas under construction
#'
#' @param views Schematic rows of a views table.
#' @param colortable The pipeline's colour table, with `idx`, `label` and,
#'   optionally, `schematic`.
#' @param core The atlas core, with `label` and `hemi`.
#' @return An sf with `label`, `view` and geometry.
#' @noRd
schematic_view_geometry <- function(
  views,
  colortable,
  core,
  verbose,
  voxels = NULL
) {
  rlang::check_installed("xml2", reason = "to draw schematic views")
  labels <- schematic_label_table(colortable, core)

  svgs <- vapply(
    seq_len(nrow(views)),
    function(i) {
      drawings <- schematic_drawing_paths(views$drawing[[i]])
      if (identical(views$hemisphere[i], "left")) {
        drawings <- vapply(
          drawings,
          function(svg) mirror_schematic_svg(svg, tempfile(fileext = ".svg")),
          character(1)
        )
      }
      relabelled <- vapply(
        drawings,
        schematic_relabel_for_atlas,
        character(1),
        labels = labels,
        verbose = verbose,
        voxels = voxels
      )
      if (length(relabelled) == 1L) {
        return(relabelled[[1]])
      }
      combine_schematic_svg(
        stats::setNames(relabelled, basename(drawings)),
        tempfile(fileext = ".svg")
      )
    },
    character(1)
  )
  names(svgs) <- views$name

  regions <- lapply(seq_along(svgs), function(i) {
    drawn <- read_svg_regions(svgs[[i]], labels$label, 16L)
    drawn$view <- views$name[i]
    drawn
  })
  regions <- do.call(rbind, regions)
  sf::st_sf(
    label = regions$label,
    view = regions$view,
    geometry = sf::st_geometry(regions)
  )
}

#' Relabel one drawing with the atlas's labels
#'
#' Shapes already named with an atlas label keep it, as in a drawing
#' subdivided the atlas's way; the other labels name the structures they
#' are drawn as.
#' @noRd
schematic_relabel_for_atlas <- function(svg, labels, verbose, voxels = NULL) {
  doc <- xml2::read_xml(svg)
  coloured <- xml2::xml_find_all(
    doc,
    paste0(
      "//*[@data-structure and not(ancestor-or-self::",
      context_group_xpath,
      ")]"
    )
  )
  unnamed <- !xml2::xml_attr(coloured, "id") %in% labels$label
  drawn <- paste(
    xml2::xml_attr(coloured, "data-structure"),
    xml2::xml_attr(coloured, "data-hemisphere")
  )[unnamed]
  todo <- labels[paste(labels$structure, labels$hemisphere) %in% drawn, ]
  if (!nrow(todo)) {
    return(svg)
  }
  side <- paste(todo$structure, todo$hemisphere)
  shared <- unique(side[duplicated(side)])
  fitted <- fit_shared_structures(
    doc,
    todo[side %in% shared, ],
    labels,
    voxels
  )
  unfitted <- setdiff(shared, names(fitted))
  if (length(unfitted)) {
    cli::cli_inform(c(
      "i" = "Several labels are drawn as the same structure and side in
        {.path {basename(svg)}}, and it cannot be fitted, so it is left
        unlabelled there: {.val {unfitted}}.",
      " " = "Fitting needs a template drawing and the volume's
        {.arg anatomical_space}; or draw the subdivision with shapes named
        after the labels."
    ))
  }
  placeholders <- fitted_placeholders(names(fitted))
  todo <- rbind(
    todo[!side %in% shared, c("structure", "label", "hemisphere")],
    placeholders
  )
  if (!nrow(todo)) {
    return(svg)
  }
  relabel <- function() {
    relabel_schematic_svg(svg, tempfile(fileext = ".svg"), todo)
  }
  out <- if (isTRUE(verbose)) relabel() else suppressMessages(relabel())
  if (!length(fitted)) {
    return(out)
  }
  doc <- xml2::read_xml(out)
  for (i in seq_along(fitted)) {
    group <- xml2::xml_find_first(
      doc,
      sprintf("//*[@id = '%s']", placeholders$label[i])
    )
    replace_with_fitted(
      group,
      fitted[[i]],
      placeholders$structure[i],
      placeholders$hemisphere[i]
    )
  }
  xml2::write_xml(doc, out)
  out
}


#' Placeholder labels that claim a fitted outline during relabelling, so it
#' can be found and replaced afterwards
#' @noRd
fitted_placeholders <- function(sides) {
  parts <- strsplit(as.character(sides), " ", fixed = TRUE)
  structure <- vapply(parts, `[`, character(1), 1L)
  hemisphere <- vapply(parts, `[`, character(1), 2L)
  data.frame(
    structure = structure,
    label = paste0("fit-", structure, "-", hemisphere, recycle0 = TRUE),
    hemisphere = hemisphere
  )
}


#' Fit each structure several labels share into its outline
#'
#' @return A list of fitted sf tables named by "structure hemisphere"; a
#'   structure that cannot be fitted is left out.
#' @noRd
fit_shared_structures <- function(doc, rows, labels, voxels) {
  if (!nrow(rows) || is.null(voxels)) {
    return(list())
  }
  slice <- schematic_drawing_metadata(doc)
  if (is.null(slice)) {
    return(list())
  }
  doc <- xml2::xml_ns_strip(doc)
  root <- xml2::xml_root(doc)
  mirrored <- identical(xml2::xml_attr(root, "data-mirrored"), "true")
  coloured <- xml2::xml_find_all(
    doc,
    paste0(
      "//*[@data-structure and not(ancestor-or-self::",
      context_group_xpath,
      ")]"
    )
  )
  node_side <- paste(
    xml2::xml_attr(coloured, "data-structure"),
    xml2::xml_attr(coloured, "data-hemisphere")
  )
  sides <- unique(paste(rows$structure, rows$hemisphere))
  fitted <- lapply(sides, function(side) {
    group <- rows[paste(rows$structure, rows$hemisphere) == side, ]
    members <- coloured[node_side == side]
    outline <- polygonal_shape(sf::st_union(sf::st_sfc(lapply(
      members,
      svg_shape_geometry
    )))[[1]])
    fit_schematic_structure(
      outline,
      voxels,
      group,
      schematic_occluder_idx(slice, group, labels),
      slice,
      group$hemisphere[1],
      mirrored
    )
  })
  names(fitted) <- sides
  fitted[!vapply(fitted, is.null, logical(1))]
}


#' Ids of the atlas labels drawn in front of a structure, on its side
#' @noRd
schematic_occluder_idx <- function(slice, group, rows) {
  structure <- group$structure[1]
  regions <- slice$regions
  behind <- as.character(regions$behind[regions$structure == structure])
  in_front <- unlist(strsplit(behind[!is.na(behind)], ";", fixed = TRUE))
  in_front <- setdiff(in_front[nzchar(in_front)], structure)
  rows <- rows[rows$structure %in% in_front, ]
  rows$idx[rows$hemisphere == group$hemisphere[1]]
}

#' The label, template structure and side of every label with one
#' @noRd
schematic_label_table <- function(colortable, core) {
  structure <- colortable$schematic %||% rep(NA_character_, nrow(colortable))
  from_id <- schematic_structure_for_id(colortable$idx)
  structure[is.na(structure)] <- from_id[is.na(structure)]
  labels <- data.frame(
    structure = structure,
    label = colortable$label,
    idx = colortable$idx
  )
  labels$hemisphere <- core$hemi[match(labels$label, core$label)]
  labels <- labels[!is.na(labels$structure) & !is.na(labels$hemisphere), ]
  if (!nrow(labels)) {
    cli::cli_abort(c(
      "No label says which template structure it is drawn as.",
      "i" = "Add a {.field schematic} column to the colour table naming each
        label's structure, such as {.val putamen}."
    ))
  }
  rownames(labels) <- NULL
  labels
}

#' Template structure for FreeSurfer label numbers, from the templates'
#' aseg_id column
#' @noRd
schematic_structure_for_id <- function(idx) {
  structure <- rep(NA_character_, length(idx))
  if (is.null(idx) || !rlang::is_installed("ggseg.schematics")) {
    return(structure)
  }
  regions <- utils::read.csv(
    file.path(schematic_template_dir(), "regions.csv"),
    colClasses = "character"
  )
  regions <- regions[regions$role == "region" & nzchar(regions$aseg_id), ]
  ids <- strsplit(regions$aseg_id, ";", fixed = TRUE)
  known <- data.frame(
    id = as.integer(unlist(ids)),
    structure = rep(regions$structure, lengths(ids)),
    shared = rep(lengths(ids), lengths(ids))
  )
  # A number an outline carries alone names its structure; one merged into
  # a larger outline (the temporal horn in the whole lateral ventricle)
  # does not.
  known <- known[order(known$shared), ]
  known <- known[!duplicated(known$id), ]
  known$structure[match(as.integer(idx), known$id)]
}

#' Paths of a view's drawings: files as given, template names resolved
#' @noRd
schematic_drawing_paths <- function(drawing) {
  is_file <- file.exists(drawing)
  paths <- drawing
  if (!all(is_file)) {
    rlang::check_installed(
      "ggseg.schematics",
      reason = "to draw schematic views from its templates"
    )
    paths[!is_file] <- file.path(
      schematic_template_dir(),
      "with-context",
      "filled",
      paste0(drawing[!is_file], ".svg")
    )
    unknown <- drawing[!file.exists(paths)]
    if (length(unknown)) {
      cli::cli_abort(c(
        "Unknown schematic drawing{?s}: {.val {unknown}}.",
        "i" = "See {.fn ggseg.schematics::schematic_drawings} for the
          templates, or give a path to an SVG file."
      ))
    }
  }
  paths
}

#' @noRd
schematic_template_dir <- function() {
  system.file("templates", package = "ggseg.schematics")
}
