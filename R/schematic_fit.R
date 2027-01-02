#' Labelled voxels of a volume in MNI152 millimetres
#'
#' `NULL` when the volume's space is not recorded, since a drawing's
#' coordinates are MNI152 and the voxels cannot be placed in it otherwise.
#' @noRd
schematic_volume_voxels <- function(input_volume, idx, anatomical_space) {
  if (is.null(anatomical_space)) {
    return(NULL)
  }
  grid <- read_volume_grid(input_volume)
  if (is.null(grid)) {
    return(NULL)
  }
  volume <- read_volume(input_volume, reorient = FALSE)
  ijk <- which(array(volume %in% idx, dim(volume)), arr.ind = TRUE)
  world <- cbind(ijk - 1, 1) %*% t(grid$vox2ras)
  if (identical(anatomical_space, "mni305")) {
    world <- world %*% t(mni305_to_mni152)
  }
  structure(
    data.frame(
      idx = volume[ijk],
      x = world[, 1],
      y = world[, 2],
      z = world[, 3]
    ),
    voxel_mm = mean(sqrt(colSums(grid$vox2ras[1:3, 1:3]^2)))
  )
}


#' A template drawing's row of slices.csv, with the structures drawn in front
#' of each of its shapes from regions.csv
#' @noRd
schematic_drawing_metadata <- function(doc) {
  drawing <- xml2::xml_attr(xml2::xml_root(doc), "data-drawing")
  dir <- schematic_template_dir()
  if (is.na(drawing) || !nzchar(dir)) {
    return(NULL)
  }
  slices <- utils::read.csv(file.path(dir, "slices.csv"))
  slice <- slices[slices$drawing == drawing, ]
  if (nrow(slice) != 1L) {
    return(NULL)
  }
  regions <- utils::read.csv(file.path(dir, "regions.csv"))
  slice <- as.list(slice)
  slice$regions <- regions[regions$drawing == drawing, ]
  slice
}


#' Fit an atlas's subdivision of one structure into its drawn outline
#'
#' The atlas's voxels are projected (or sliced) as the drawing is, in its
#' MNI152 frame; each point of the outline goes to the region nearest it, and
#' the borders between regions are redrawn as smooth curves.
#' @param outline The drawn outline, in the page frame `svg_shape_geometry()`
#'   returns.
#' @param voxels From `schematic_volume_voxels()`.
#' @param group Label table rows to fit: `label` and `idx`.
#' @param occluder_idx Ids of structures drawn in front of this one.
#' @param slice From `schematic_drawing_metadata()`.
#' @param hemisphere The side the voxels are of.
#' @param mirrored Whether the drawing was mirrored.
#' @return An sf of `label` and `geometry`, or `NULL` when no voxel falls on
#'   the outline's plane.
#' @noRd
fit_schematic_structure <- function(
  outline,
  voxels,
  group,
  occluder_idx,
  slice,
  hemisphere,
  mirrored
) {
  cells <- schematic_voxel_cells(
    voxels,
    group$idx,
    occluder_idx,
    slice,
    hemisphere,
    mirrored
  )
  if (is.null(cells)) {
    return(NULL)
  }
  cells <- smooth_voxel_cells(cells)
  size <- attr(cells, "size")
  points <- data.frame(
    x = size * (cells$col + 0.5),
    y = size * (cells$row + 0.5),
    label = group$label[match(cells$idx, group$idx)]
  )
  points <- reseed_outside_labels(points, outline, size)
  regions <- nearest_label_regions(points, outline)
  if (nrow(regions) == 1L) {
    return(sf::st_sf(label = regions$label, geometry = sf::st_sfc(outline)))
  }
  units <- slice$svg_units_per_mm
  partition_outline(outline, regions, 10 * units, 0.6 * units)
}


#' The voxel seen in each drawing-sized cell, nearest the viewer first
#'
#' A painter's algorithm: voxels of the structure and of those drawn in front
#' of it are sorted by depth and the nearest one wins each cell. A cell won by
#' a structure in front is hidden, as it is in the drawing.
#' @noRd
schematic_voxel_cells <- function(
  voxels,
  idx,
  occluder_idx,
  slice,
  hemisphere,
  mirrored
) {
  if (mirrored) {
    # A mirrored drawing shows the other hemisphere as if it were the one
    # drawn: reflect the voxels into the drawn side, fit them there, and
    # flip the page back below.
    voxels$x <- -voxels$x
    hemisphere <- swap_sides(hemisphere)
  }
  axis <- c(mni_x = "x", mni_y = "y", mni_z = "z")
  depth_axis <- c(sagittal = "x", coronal = "y", axial = "z")[[slice$plane]]
  voxel_mm <- attr(voxels, "voxel_mm")
  keep <- voxels$idx %in% c(idx, occluder_idx)
  if (identical(slice$structure_type, "slice")) {
    at <- as.numeric(sub(".*[=<>]", "", slice$structure_at_mm))
    keep <- keep & abs(voxels[[depth_axis]] - at) <= 1.5 * voxel_mm
  }
  shown <- voxels[keep, ]
  if (!any(shown$idx %in% idx)) {
    return(NULL)
  }
  depth <- shown[[depth_axis]]
  if (!nearest_is_high(slice$viewed_from, hemisphere)) {
    depth <- -depth
  }
  shown <- shown[order(depth), ]
  side <- if (mirrored) -1 else 1
  x <- side *
    (slice$h_scale * shown[[axis[[slice$horizontal_axis]]]] + slice$h_offset)
  y <- -(slice$v_scale * shown[[axis[[slice$vertical_axis]]]] + slice$v_offset)
  size <- abs(slice$h_scale) * voxel_mm
  cells <- data.frame(
    col = floor(x / size),
    row = floor(y / size),
    idx = shown$idx
  )
  won <- cells[!duplicated(cells[c("col", "row")], fromLast = TRUE), ]
  won <- won[won$idx %in% idx, ]
  if (identical(slice$structure_type, "projection")) {
    won <- show_occluded_labels(won, cells[cells$idx %in% idx, ])
  }
  structure(won, size = size)
}


#' Give a region hidden by its own neighbours a patch of its own
#'
#' In a projection the painter's algorithm hands each cell to whichever voxel
#' is nearest the viewer, so a region lying under its neighbours wins nothing
#' and is drawn in no view at all: the ventral posterior nuclei sit beneath
#' the lateral and pulvinar nuclei and vanish from a thalamus seen from
#' above.
#'
#' A projection has already given up on depth -- it flattens the structure by
#' definition and claims nothing about what is on top -- so a region may be
#' carved out of whoever covers it. The patch grows out from its centre of
#' mass through the cells it actually occupies, taking the thickest first and
#' stopping at the size its share of the structure's volume warrants, so it
#' lands in the right place relative to its neighbours and keeps a shape of
#' its own rather than coming out a disc.
#'
#' Sizing the patch by volume rather than by who is thicker in the column is
#' deliberate: a deep thick region would otherwise outbid a thin superficial
#' one everywhere and turn the painter's algorithm inside out.
#'
#' Only regions hidden by their own siblings are given a patch. A region
#' behind a structure the drawing lists in `behind` wins no cell the group
#' holds, so it is not reached here and stays hidden, as the drawing says.
#'
#' This is only for projections. On a slice a region off the plane is
#' genuinely not there, and drawing it would make the cut a lie.
#' @noRd
show_occluded_labels <- function(won, all_cells) {
  missing <- setdiff(unique(all_cells$idx), won$idx)
  if (!length(missing) || !nrow(won)) {
    return(won)
  }
  share <- table(all_cells$idx)
  budget <- stats::setNames(
    pmax(1L, as.integer(round(nrow(won) * as.numeric(share) / sum(share)))),
    names(share)
  )
  cell_of <- function(d) paste(d$col, d$row)
  key_won <- cell_of(won)
  # Sequential on purpose: each patch carved out changes what is left for the
  # next, and no region may be emptied to make room for another.
  for (m in missing) {
    voxels <- all_cells[all_cells$idx == m, c("col", "row")]
    mine <- stats::aggregate(list(n = rep(1L, nrow(voxels))), voxels, sum)
    here <- match(cell_of(mine), key_won)
    mine <- mine[!is.na(here), , drop = FALSE]
    here <- here[!is.na(here)]
    if (!nrow(mine)) {
      next
    }
    want <- min(budget[[as.character(m)]], nrow(mine))
    take <- grow_patch(mine, want)
    take <- take[keep_without_emptying(won$idx, here[take])]
    if (!length(take)) {
      next
    }
    won$idx[here[take]] <- m
  }
  won
}


#' Which of these cells can be taken without leaving a region with none
#'
#' A running tally, not a vectorised one: whether a cell can be taken depends
#' on how many its holder still has after the earlier ones went.
#' @param owner The label holding each cell.
#' @param at Positions in `owner` of the cells being taken, in priority order.
#' @return A logical along `at`.
#' @noRd
keep_without_emptying <- function(owner, at) {
  remaining <- table(owner)
  keep <- logical(length(at))
  for (i in seq_along(at)) {
    held <- as.character(owner[at[i]])
    if (remaining[[held]] > 1L) {
      remaining[[held]] <- remaining[[held]] - 1L
      keep[i] <- TRUE
    }
  }
  keep
}


#' Grow a patch of `want` cells from a region's centre through its own cells
#'
#' Taking the nearest `want` cells by radius would draw every patch as a
#' disc. Growing instead from the centre into whichever neighbouring cell the
#' region is thickest in follows the footprint it really has, so the patch
#' looks like the parcels around it.
#' @param cells Candidate cells with `col`, `row` and voxel count `n`.
#' @noRd
grow_patch <- function(cells, want) {
  key <- paste(cells$col, cells$row)
  chosen <- logical(nrow(cells))
  seed <- which.min(
    (cells$col - mean(cells$col))^2 + (cells$row - mean(cells$row))^2
  )
  neighbours <- function(i) {
    nb <- match(
      paste(
        cells$col[i] + c(1L, -1L, 0L, 0L),
        cells$row[i] + c(0L, 0L, 1L, -1L)
      ),
      key
    )
    nb[!is.na(nb)]
  }
  chosen[seed] <- TRUE
  frontier <- neighbours(seed)
  # Region growing is a walk: which cell comes next depends on what has been
  # taken already, so there is nothing to vectorise here.
  while (sum(chosen) < want && length(frontier)) {
    frontier <- unique(frontier[!chosen[frontier]])
    if (!length(frontier)) {
      break
    }
    best <- frontier[which.max(cells$n[frontier])]
    chosen[best] <- TRUE
    frontier <- c(frontier, neighbours(best))
  }
  which(chosen)
}


#' Whether the voxel nearest the viewer has the highest depth coordinate
#'
#' A lateral view is from outside the hemisphere drawn, a medial one from
#' the other side. A structure on the midline is seen as the right side is.
#' @noRd
nearest_is_high <- function(viewed_from, hemisphere) {
  right <- !identical(hemisphere, "left")
  switch(
    viewed_from,
    lateral = right,
    medial = !right,
    anterior = ,
    superior = TRUE,
    posterior = ,
    inferior = FALSE,
    cli::cli_abort("Unknown viewing side {.val {viewed_from}}.")
  )
}


#' Give each cell the label most of its 3x3 neighbourhood has
#'
#' Removes the single-voxel speckle a projection leaves, which would
#' otherwise become regions of their own. A region too thin to win any vote
#' keeps its own cells rather than vanish.
#' @noRd
smooth_voxel_cells <- function(cells) {
  ids <- unique(cells$idx)
  if (length(ids) < 2L) {
    return(cells)
  }
  at <- cbind(cells$row - min(cells$row) + 2L, cells$col - min(cells$col) + 2L)
  grid <- matrix(0L, max(at[, 1]) + 1L, max(at[, 2]) + 1L)
  grid[at] <- match(cells$idx, ids)
  counts <- vapply(
    seq_along(ids),
    function(k) neighbourhood_sum(grid == k)[at],
    numeric(nrow(cells))
  )
  counts <- matrix(counts, nrow(cells))
  smoothed <- ids[max.col(counts, ties.method = "first")]
  erased <- cells$idx %in% setdiff(ids, smoothed)
  smoothed[erased] <- cells$idx[erased]
  cells$idx <- smoothed
  cells
}


#' Sum of each cell's 3x3 neighbourhood; cells beyond the edge count 0
#' @noRd
neighbourhood_sum <- function(mask) {
  rows <- seq_len(nrow(mask))
  cols <- seq_len(ncol(mask))
  padded <- matrix(0, nrow(mask) + 2L, ncol(mask) + 2L)
  padded[rows + 1L, cols + 1L] <- mask
  offsets <- expand.grid(row = 0:2, col = 0:2)
  Reduce(
    `+`,
    Map(
      function(row, col) padded[rows + row, cols + col],
      offsets$row,
      offsets$col
    )
  )
}


#' Move regions that mostly miss the outline into it
#'
#' An atlas never lines up exactly with a drawing, and a small region at the
#' edge can fall outside it altogether. Such a region is replaced by a disc
#' at the nearest point inside the outline, so it is drawn rather than lost.
#' @noRd
reseed_outside_labels <- function(points, outline, size) {
  outline_sfc <- sf::st_sfc(outline)
  xy <- sf::st_as_sf(points, coords = c("x", "y"))
  inside <- lengths(sf::st_intersects(xy, outline_sfc)) > 0
  share <- tapply(inside, points$label, mean)
  core <- sf::st_buffer(outline_sfc, -size)
  if (sf::st_is_empty(core[[1]])) {
    core <- outline_sfc
  }
  min_radius <- 0.08 * sqrt(as.numeric(sf::st_area(outline_sfc)))
  for (label in names(share)[share < 0.25]) {
    own <- points[points$label == label, ]
    centre <- sf::st_point(c(mean(own$x), mean(own$y)))
    target <- sf::st_coordinates(sf::st_cast(
      sf::st_nearest_points(sf::st_sfc(centre), core),
      "POINT"
    ))[2, 1:2]
    radius <- max(0.5 * sqrt(nrow(own) * size^2 / pi), min_radius)
    grid <- expand.grid(
      x = target[1] + seq(-radius, radius, by = size / 2),
      y = target[2] + seq(-radius, radius, by = size / 2)
    )
    disc <- grid[(grid$x - target[1])^2 + (grid$y - target[2])^2 <= radius^2, ]
    near <- (points$x - target[1])^2 + (points$y - target[2])^2 <= radius^2
    points <- rbind(
      points[points$label != label & !near, ],
      data.frame(x = disc$x, y = disc$y, label = label)
    )
  }
  points
}


#' Split an outline among labels, each point going to the nearest labelled
#' cell
#' @noRd
nearest_label_regions <- function(points, outline) {
  points <- points[!duplicated(points[c("x", "y")]), ]
  xy <- sf::st_as_sf(points, coords = c("x", "y"))
  envelope <- sf::st_as_sfc(sf::st_bbox(sf::st_union(
    sf::st_sfc(outline),
    sf::st_union(xy)
  )))
  tiles <- sf::st_collection_extract(
    sf::st_voronoi(sf::st_union(xy), envelope[[1]]),
    "POLYGON"
  )
  owner <- points$label[vapply(
    sf::st_intersects(tiles, xy),
    `[`,
    integer(1),
    1L
  )]
  labels <- unique(owner)
  geometry <- lapply(labels, function(label) {
    mine <- sf::st_intersection(
      sf::st_union(tiles[owner == label]),
      sf::st_sfc(outline)
    )
    largest_polygon(mine)
  })
  drawn <- !vapply(geometry, sf::st_is_empty, logical(1))
  sf::st_sf(label = labels[drawn], geometry = sf::st_sfc(geometry[drawn]))
}


#' The largest polygon of a geometry, or an empty polygon
#' @noRd
largest_polygon <- function(geometry) {
  parts <- sf::st_sfc(geometry)
  if (inherits(parts, c("sfc_GEOMETRYCOLLECTION", "sfc_GEOMETRY"))) {
    parts <- sf::st_collection_extract(parts, "POLYGON")
  }
  if (!length(parts) || all(sf::st_is_empty(parts))) {
    return(sf::st_polygon())
  }
  parts <- sf::st_cast(parts, "POLYGON")
  parts[[which.max(sf::st_area(parts))]]
}


#' Redraw the borders between fitted regions as smooth curves
#'
#' Each border shared by two regions is fitted with a spline, the outline
#' itself is kept as drawn, and the faces the curves cut the outline into go
#' to the region covering most of each.
#' @param spacing Drawing units between a spline's control points.
#' @param extend How far a border reaching the outline is extended past it,
#'   so it cuts the outline cleanly.
#' @noRd
partition_outline <- function(outline, regions, spacing, extend) {
  outline_sfc <- sf::st_sfc(outline)
  near_edge <- sf::st_buffer(sf::st_boundary(outline_sfc), extend / 2)
  arcs <- lapply(shared_borders(regions), function(xy) {
    fitted <- fit_arc(xy, spacing)
    ends <- sf::st_sfc(
      sf::st_point(fitted[1, ]),
      sf::st_point(fitted[nrow(fitted), ])
    )
    if (any(lengths(sf::st_intersects(ends, near_edge)) > 0)) {
      extend_ends(fitted, extend)
    } else {
      fitted
    }
  })
  lines <- c(
    sf::st_sfc(lapply(arcs, sf::st_linestring)),
    sf::st_boundary(outline_sfc)
  )
  faces <- sf::st_cast(
    sf::st_collection_extract(
      sf::st_polygonize(sf::st_union(lines)),
      "POLYGON"
    ),
    "POLYGON"
  )
  inside <- lengths(sf::st_intersects(
    sf::st_point_on_surface(faces),
    outline_sfc
  )) >
    0
  faces <- faces[inside]

  shared <- face_overlap(faces, sf::st_geometry(regions))
  owner <- max.col(shared, ties.method = "first")
  # A small region can be outbid on every face it touches. It takes the face
  # it overlaps most, provided that face's owner keeps at least one other.
  for (p in which(!seq_len(nrow(regions)) %in% owner)) {
    spare <- shared[, p] > 0 & tabulate(owner, nrow(regions))[owner] > 1
    if (any(spare)) {
      owner[which(spare)[which.max(shared[spare, p])]] <- p
    }
  }
  geometry <- lapply(seq_len(nrow(regions)), function(p) {
    mine <- faces[owner == p]
    if (!length(mine)) {
      return(sf::st_polygon())
    }
    polygonal_shape(sf::st_intersection(sf::st_union(mine), outline_sfc)[[1]])
  })
  geometry <- carve_lost_regions(geometry, regions, outline_sfc)
  drawn <- !vapply(geometry, sf::st_is_empty, logical(1))
  sf::st_sf(
    label = regions$label[drawn],
    geometry = sf::st_sfc(geometry[drawn])
  )
}


#' Area each region covers of each face, as a faces by regions matrix
#' @noRd
face_overlap <- function(faces, regions) {
  pieces <- sf::st_intersection(
    sf::st_sf(face = seq_along(faces), geometry = faces, agr = "constant"),
    sf::st_sf(region = seq_along(regions), geometry = regions, agr = "constant")
  )
  shared <- matrix(0, length(faces), length(regions))
  if (nrow(pieces)) {
    area <- as.numeric(sf::st_area(pieces))
    shared[cbind(pieces$face, pieces$region)] <- area
  }
  shared
}


#' A region that won no face keeps its own shape, cut out of its neighbours,
#' so it is never silently dropped
#' @noRd
carve_lost_regions <- function(geometry, regions, outline_sfc) {
  lost <- which(vapply(geometry, sf::st_is_empty, logical(1)))
  for (p in lost) {
    own <- sf::st_intersection(sf::st_geometry(regions)[p], outline_sfc)
    if (!length(own) || sf::st_is_empty(own[[1]])) {
      next
    }
    geometry[[p]] <- polygonal_shape(own[[1]])
    others <- setdiff(
      which(!vapply(geometry, sf::st_is_empty, logical(1))),
      p
    )
    for (q in others) {
      geometry[[q]] <- polygonal_shape(
        sf::st_difference(sf::st_sfc(geometry[[q]]), own)[[1]]
      )
    }
  }
  geometry
}


#' The borders each pair of regions shares, as coordinate matrices
#'
#' A border against the background lies on the outline and is not returned:
#' the outline itself is kept.
#' @noRd
shared_borders <- function(regions) {
  boundaries <- sf::st_boundary(sf::st_geometry(regions))
  pairs <- utils::combn(length(boundaries), 2L, simplify = FALSE)
  borders <- lapply(pairs, function(pair) {
    shared <- sf::st_intersection(boundaries[pair[1]], boundaries[pair[2]])
    if (!length(shared) || sf::st_is_empty(shared[[1]])) {
      return(list())
    }
    lapply(as_linestrings(shared), split_closed_arc)
  })
  unlist(unlist(borders, recursive = FALSE), recursive = FALSE)
}


#' The line parts of a geometry, merged into as few lines as possible
#' @noRd
as_linestrings <- function(geometry) {
  geometry <- sf::st_sfc(geometry)
  if (inherits(geometry, c("sfc_GEOMETRYCOLLECTION", "sfc_GEOMETRY"))) {
    geometry <- sf::st_collection_extract(geometry, "LINESTRING")
  }
  geometry <- geometry[sf::st_dimension(geometry) == 1L]
  if (!length(geometry)) {
    return(sf::st_sfc())
  }
  sf::st_cast(
    sf::st_line_merge(sf::st_cast(sf::st_union(geometry), "MULTILINESTRING")),
    "LINESTRING"
  )
}


#' A closed line split in two, so each half can be fitted as a curve
#' @noRd
split_closed_arc <- function(arc) {
  xy <- sf::st_coordinates(arc)[, 1:2, drop = FALSE]
  if (!isTRUE(all.equal(xy[1, ], xy[nrow(xy), ]))) {
    return(list(xy))
  }
  half <- ceiling(nrow(xy) / 2)
  list(xy[1:half, ], xy[half:nrow(xy), ])
}


#' A line extended straight on at both ends
#' @noRd
extend_ends <- function(xy, by) {
  unit <- function(v) v / sqrt(sum(v^2))
  head <- unit(xy[1, ] - xy[min(3, nrow(xy)), ])
  tail <- unit(xy[nrow(xy), ] - xy[max(1, nrow(xy) - 2), ])
  rbind(xy[1, ] + head * by, xy, xy[nrow(xy), ] + tail * by)
}


#' A stepped border fitted with a cubic spline through its endpoints
#'
#' The curve is sampled densely, then thinned to within half a drawing unit
#' of it. Endpoints stay put, so borders that meet still meet.
#' @noRd
fit_arc <- function(xy, spacing, tolerance = 0.5) {
  curve <- sf::st_linestring(fit_arc_curve(xy, spacing))
  thinned <- sf::st_simplify(sf::st_sfc(curve), dTolerance = tolerance)
  sf::st_coordinates(thinned)[, 1:2]
}


#' @noRd
fit_arc_curve <- function(xy, spacing) {
  steps <- sqrt(rowSums(diff(xy)^2))
  length <- sum(steps)
  n_ctrl <- min(max(4L, ceiling(length / spacing) + 2L), nrow(xy) - 1L)
  if (n_ctrl < 4L) {
    return(xy)
  }
  t <- c(0, cumsum(steps)) / length
  basis <- splines::bs(t, df = n_ctrl, degree = 3L, intercept = TRUE)
  inner <- basis[, 2:(n_ctrl - 1L), drop = FALSE]
  start <- xy[1, ]
  end <- xy[nrow(xy), ]
  ctrl <- vapply(
    1:2,
    function(k) {
      target <- xy[, k] - basis[, 1] * start[k] - basis[, n_ctrl] * end[k]
      c(start[k], qr.coef(qr(inner), target), end[k])
    },
    numeric(n_ctrl)
  )
  samples <- max(10L, ceiling(length))
  fitted <- stats::predict(basis, seq(0, 1, length.out = samples)) %*% ctrl
  fitted[1, ] <- start
  fitted[samples, ] <- end
  fitted
}


#' Replace a drawing's outline group with the regions fitted into it
#'
#' The regions are written in the group's own coordinate frame, so a
#' mirrored drawing needs no special case.
#' @noRd
replace_with_fitted <- function(group, fitted, structure, hemisphere) {
  to_local <- solve(svg_node_transform(xml2::xml_parent(group)))
  fill <- svg_fill_colour(xml2::xml_find_first(group, ".//*[@d]"))
  for (i in seq_len(nrow(fitted))) {
    xml2::xml_add_sibling(
      group,
      "path",
      id = fitted$label[i],
      `data-structure` = structure,
      `data-hemisphere` = hemisphere,
      fill = fill,
      `fill-rule` = "evenodd",
      d = local_path_data(sf::st_geometry(fitted)[[i]], to_local),
      .where = "before"
    )
  }
  xml2::xml_remove(group)
}


#' SVG path data for a page-frame polygon, in a node's local frame
#' @noRd
local_path_data <- function(geometry, to_local) {
  polygons <- if (inherits(geometry, "MULTIPOLYGON")) {
    unclass(geometry)
  } else {
    list(unclass(geometry))
  }
  rings <- unlist(polygons, recursive = FALSE)
  paste(
    vapply(
      rings,
      function(xy) {
        xy <- xy[-nrow(xy), , drop = FALSE]
        local <- cbind(xy[, 1], -xy[, 2], 1) %*% t(to_local)
        points <- paste(
          format_svg_number(local[, 1]),
          format_svg_number(local[, 2]),
          sep = ","
        )
        paste0("M", points[1], " L", paste(points[-1], collapse = " "), " Z")
      },
      character(1)
    ),
    collapse = " "
  )
}
