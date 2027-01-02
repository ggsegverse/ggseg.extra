#' Check a set of schematic template drawings
#'
#' Checks a folder of schematic templates: SVG drawings in
#' `with-context/filled/`, described by `slices.csv` (one row per drawing:
#' plane, slice or projection, the side it is seen from and the scale that
#' maps MNI millimetres to SVG units) and `regions.csv` (one row per path:
#' its structure, hemisphere, role and the structures drawn in front of it).
#'
#' The geometry check needs nothing else. Every path must be listed in
#' `regions.csv` and the other way round, a path's `data-structure` and
#' `data-hemisphere` must match its listed structure and hemisphere, the
#' `<svg>` element's `data-viewed-from` must match the side listed in
#' `slices.csv`, coloured parts must not overlap, and the
#' parts of one structure must join without slivers between them.
#'
#' Given a `segmentation`, each drawn structure is also compared with the
#' same structure in the segmentation, sliced or projected as the drawing
#' is, in millimetres. Structures hidden behind others in a projection are
#' compared on their visible part only. The drawings are left-right mirror
#' images, so the right hemisphere is compared.
#'
#' @param dir Folder holding `slices.csv`, `regions.csv` and
#'   `with-context/filled/`.
#' @param segmentation Optional path to a NIfTI label volume in MNI space.
#' @param labels Lookup for `segmentation`: a data frame or CSV path with
#'   columns `id`, `structure` (named as in `regions.csv`) and `hemisphere`.
#' @param space Space of `segmentation`. `"MNI305"` (fsaverage) is converted
#'   to MNI152 before comparing, as the drawings are in MNI152.
#'
#' @return A list, invisibly, with `geometry` (one row per problem found)
#'   and `comparison` (one row per drawn structure found in the
#'   segmentation: sizes, centre offset, share inside and Dice, in mm), and
#'   a summary printed.
#' @examples
#' # the template set ggseg.schematics ships
#' if (rlang::is_installed("ggseg.schematics")) {
#'   checked <- check_schematic_templates(
#'     system.file("templates", package = "ggseg.schematics")
#'   )
#'   utils::head(checked$geometry)
#' }
#' @export
#' @family schematic atlases
check_schematic_templates <- function(
  dir,
  segmentation = NULL,
  labels = NULL,
  space = c("MNI152", "MNI305")
) {
  rlang::check_installed("xml2", reason = "to read SVG drawings")
  space <- match.arg(space)
  slices <- utils::read.csv(file.path(dir, "slices.csv"))
  regions <- utils::read.csv(file.path(dir, "regions.csv"))
  regions$behind[is.na(regions$behind)] <- ""
  drawings <- lapply(
    stats::setNames(slices$drawing, slices$drawing),
    read_template_drawing,
    dir = dir
  )

  geometry <- do.call(
    rbind,
    lapply(slices$drawing, function(d) {
      check_drawing_geometry(
        drawings[[d]],
        regions[regions$drawing == d, ],
        slices$svg_units_per_mm[slices$drawing == d],
        slices$viewed_from[slices$drawing == d]
      )
    })
  )
  comparison <- NULL
  if (!is.null(segmentation)) {
    if (is.null(labels)) {
      cli::cli_abort("{.arg labels} is needed with {.arg segmentation}.")
    }
    if (is.character(labels)) {
      labels <- utils::read.csv(labels)
    }
    voxels <- segmentation_voxels(segmentation, labels, space)
    comparison <- do.call(
      rbind,
      lapply(seq_len(nrow(slices)), function(i) {
        compare_drawing(
          drawings[[slices$drawing[i]]],
          regions[regions$drawing == slices$drawing[i], ],
          slices[i, ],
          voxels
        )
      })
    )
  }

  report_template_check(slices$drawing, geometry, comparison)
  invisible(list(geometry = geometry, comparison = comparison))
}

read_template_drawing <- function(drawing, dir) {
  svg <- file.path(dir, "with-context", "filled", paste0(drawing, ".svg"))
  doc <- xml2::xml_ns_strip(xml2::read_xml(svg))
  paths <- xml2::xml_find_all(doc, "//path")
  drawing <- data.frame(
    id = xml2::xml_attr(paths, "id"),
    structure = xml2::xml_attr(paths, "data-structure"),
    hemisphere = xml2::xml_attr(paths, "data-hemisphere"),
    geometry = I(lapply(paths, svg_shape_geometry))
  )
  attr(drawing, "viewed_from") <- xml2::xml_attr(
    xml2::xml_root(doc),
    "data-viewed-from"
  )
  drawing
}

check_drawing_geometry <- function(paths, listed, units_per_mm, viewed_from) {
  problems <- character()
  drawn_from <- attr(paths, "viewed_from")
  if (is.null(drawn_from) || is.na(drawn_from)) {
    problems <- "<svg> has no data-viewed-from"
  } else if (!identical(drawn_from, viewed_from)) {
    problems <- "<svg> data-viewed-from differs from slices.csv"
  }
  unlisted <- setdiff(paths$id, listed$id)
  undrawn <- setdiff(listed$id, paths$id)
  if (length(unlisted) || length(undrawn)) {
    problems <- c(
      problems,
      sprintf(
        "ids differ from regions.csv: %s",
        toString(sort(c(unlisted, undrawn)))
      )
    )
  }
  both <- intersect(paths$id, listed$id)
  drawn <- paths[match(both, paths$id), ]
  expected <- listed[match(both, listed$id), ]
  structure_differs <- drawn$structure != expected$structure
  hemisphere_missing <- is.na(drawn$hemisphere)
  hemisphere_differs <- !hemisphere_missing &
    drawn$hemisphere != expected$hemisphere
  problems <- c(
    problems,
    sprintf("%s: data-structure differs", both[structure_differs]),
    sprintf("%s: no data-hemisphere", both[hemisphere_missing]),
    sprintf("%s: data-hemisphere differs", both[hemisphere_differs])
  )

  parts <- paths[!grepl("^context_", paths$id), ]
  shapes <- sf::st_sfc(parts$geometry)
  mm2 <- units_per_mm^2
  pairs <- which(sf::st_intersects(shapes, sparse = FALSE), arr.ind = TRUE)
  pairs <- pairs[pairs[, 1] < pairs[, 2], , drop = FALSE]
  overlap <- vapply(
    seq_len(nrow(pairs)),
    function(k) {
      piece <- sf::st_intersection(shapes[pairs[k, 1]], shapes[pairs[k, 2]])
      sum(as.numeric(sf::st_area(piece))) / mm2
    },
    numeric(1)
  )
  big <- overlap > 0.01
  problems <- c(
    problems,
    sprintf(
      "overlap %s/%s %.2f mm2",
      parts$id[pairs[big, 1]],
      parts$id[pairs[big, 2]],
      overlap[big]
    )
  )

  coloured <- listed[listed$role == "region", ]
  groups <- split(coloured$id, paste(coloured$structure, coloured$hemisphere))
  for (group in names(groups)) {
    ids <- intersect(groups[[group]], paths$id)
    if (length(ids) < 2L) {
      next
    }
    slivers <- count_slivers(
      sf::st_union(sf::st_sfc(paths$geometry[match(ids, paths$id)])),
      0.6 * mm2
    )
    if (slivers) {
      problems <- c(
        problems,
        sprintf("%s: %d sliver(s)", sub(" .*", "", group), slivers)
      )
    }
  }
  data.frame(
    drawing = rep(listed$drawing[1], length(problems)),
    problem = problems
  )
}

count_slivers <- function(union, max_area) {
  polygons <- sf::st_cast(sf::st_sfc(union), "POLYGON")
  holes <- unlist(
    lapply(polygons, function(p) utils::tail(unclass(p), -1L)),
    recursive = FALSE
  )
  sum(vapply(
    holes,
    function(ring) abs(signed_area(ring)) < max_area,
    logical(1)
  ))
}

# FreeSurfer wiki, CoordinateSystems: MNI152 = N %*% MNI305.
mni305_to_mni152 <- matrix(
  c(
    0.9975,
    -0.0073,
    0.0176,
    -0.0429,
    0.0146,
    1.0009,
    -0.0024,
    1.5496,
    -0.0130,
    -0.0093,
    0.9971,
    1.1840,
    0,
    0,
    0,
    1
  ),
  4,
  byrow = TRUE
)

#' Labelled voxels of a segmentation as MNI152 millimetres
#' @noRd
segmentation_voxels <- function(path, labels, space) {
  rlang::check_installed("RNifti", reason = "to read the segmentation")
  volume <- RNifti::readNifti(path)
  xform <- RNifti::xform(volume)
  ijk <- which(
    array(as.array(volume) %in% labels$id, dim(volume)),
    arr.ind = TRUE
  )
  world <- cbind(ijk - 1, 1) %*% t(xform)
  if (space == "MNI305") {
    world <- world %*% t(mni305_to_mni152)
  }
  row <- match(as.array(volume)[ijk], labels$id)
  list(
    xyz = world[, 1:3, drop = FALSE],
    structure = labels$structure[row],
    hemisphere = labels$hemisphere[row],
    size = sqrt(colSums(xform[1:3, 1:3]^2))
  )
}

#' A structure sliced or projected as the drawing is, as a polygon in mm
#' @noRd
reference_shape <- function(voxels, structure, slice) {
  axes <- c(sagittal = 1L, coronal = 2L, axial = 3L)
  depth <- axes[[slice$plane]]
  shown <- setdiff(1:3, depth)
  keep <- voxels$structure == structure & voxels$hemisphere == "right"
  xyz <- voxels$xyz[keep, , drop = FALSE]
  size <- voxels$size[shown]
  plane_xy <- xyz[, shown, drop = FALSE]
  if (slice$structure_type == "slice") {
    at <- as.numeric(sub(".*[=<>]", "", slice$structure_at_mm))
    layer <- round((xyz[, depth] - at) / voxels$size[depth])
    inside <- abs(layer) <= 1
    cell <- round(sweep(plane_xy, 2, size, "/"))
    key <- paste(cell[, 1], cell[, 2])
    counts <- table(key[inside])
    plane_xy <- plane_xy[
      inside & key %in% names(counts)[counts >= 2],
      ,
      drop = FALSE
    ]
  }
  # A quarter-voxel grid keeps a converted segmentation's sub-voxel shift.
  step <- size / 4
  centres <- unique(sweep(round(sweep(plane_xy, 2, step, "/")), 2, step, "*"))
  if (!nrow(centres)) {
    return(sf::st_polygon())
  }
  squares <- lapply(seq_len(nrow(centres)), function(k) {
    centre <- centres[k, ]
    half <- size / 2
    sf::st_polygon(list(rbind(
      centre + c(-half[1], -half[2]),
      centre + c(half[1], -half[2]),
      centre + c(half[1], half[2]),
      centre + c(-half[1], half[2]),
      centre + c(-half[1], -half[2])
    )))
  })
  sf::st_union(sf::st_sfc(squares))[[1]]
}

compare_drawing <- function(paths, listed, slice, voxels) {
  shown <- listed[listed$role != "backdrop", ]
  structures <- intersect(
    unique(shown$structure),
    voxels$structure[voxels$hemisphere == "right"]
  )
  if (!length(structures)) {
    return(NULL)
  }
  references <- lapply(
    stats::setNames(structures, structures),
    reference_shape,
    voxels = voxels,
    slice = slice
  )
  to_mm <- function(g) {
    (g - c(slice$h_offset, -slice$v_offset)) *
      diag(c(1 / slice$h_scale, -1 / slice$v_scale))
  }
  rows <- lapply(structures, function(structure) {
    parts <- shown[
      shown$structure == structure &
        shown$hemisphere %in% c("right", "any", "midline"),
    ]
    reference <- references[[structure]]
    if (!nrow(parts) || sf::st_is_empty(reference)) {
      return(NULL)
    }
    drawn <- to_mm(sf::st_union(sf::st_sfc(
      paths$geometry[match(parts$id, paths$id)]
    ))[[1]])
    in_front <- strsplit(parts$behind[1], ";", fixed = TRUE)[[1]]
    for (other in intersect(in_front, names(references))) {
      reference <- polygonal_shape(sf::st_difference(
        reference,
        references[[other]]
      ))
    }
    reference_area <- as.numeric(sf::st_area(reference))
    if (reference_area < 4) {
      return(NULL)
    }
    drawn_area <- as.numeric(sf::st_area(drawn))
    overlap <- sf::st_intersection(reference, drawn)
    overlap_area <- if (sf::st_is_empty(overlap)) {
      0
    } else {
      sum(as.numeric(sf::st_area(overlap)))
    }
    extent <- function(g) {
      b <- sf::st_bbox(g)
      c(b[["xmax"]] - b[["xmin"]], b[["ymax"]] - b[["ymin"]])
    }
    offset <- sf::st_coordinates(sf::st_centroid(drawn)) -
      sf::st_coordinates(sf::st_centroid(reference))
    data.frame(
      drawing = slice$drawing,
      structure = structure,
      reference_width = extent(reference)[1],
      reference_height = extent(reference)[2],
      drawn_width = extent(drawn)[1],
      drawn_height = extent(drawn)[2],
      offset_horizontal = offset[1],
      offset_vertical = offset[2],
      percent_inside = 100 * overlap_area / reference_area,
      dice = 2 * overlap_area / (reference_area + drawn_area)
    )
  })
  do.call(rbind, rows)
}

report_template_check <- function(drawings, geometry, comparison) {
  failing <- unique(geometry$drawing)
  summary <- "Geometry: {length(drawings) - length(failing)} of
    {length(drawings)} drawing{?s} OK, {nrow(geometry)} problem{?s}."
  names(summary) <- if (length(failing)) "x" else "v"
  escape <- function(x) gsub("([{}])", "\\1\\1", x)
  problems <- sprintf(
    "%s: %s",
    escape(geometry$drawing),
    escape(geometry$problem)
  )
  names(problems) <- rep("*", length(problems))
  segmentation <- if (!is.null(comparison)) {
    c(
      "i" = "Compared {nrow(comparison)} drawn structure{?s} with the
        segmentation; median {round(stats::median(comparison$percent_inside))}%
        inside, median Dice {round(stats::median(comparison$dice), 2)}."
    )
  }
  cli::cli_inform(c(summary, problems, segmentation))
}
