#' Create a schematic atlas from an SVG drawing
#'
#' Turns a drawing into a 2D-only atlas: every shape whose `id` or Inkscape
#' label names a region becomes that region's polygon. Use it for
#' schematics, drawings that keep which regions border which rather than
#' their true shape, and for hand-finishing an atlas written out by
#' [write_schematic_svg()].
#'
#' Shapes are painted in document order, as SVG draws them: where two
#' regions overlap, the one higher in the stacking order keeps the overlap.
#' A region may be a single shape or a group of shapes; a group named after
#' a region gives that name to every shape inside it. Shapes that name no
#' region (annotations, guides, a background outline) are ignored and hide
#' nothing.
#'
#' Paths, rectangles, circles, ellipses, polygons and polylines are read in
#' R, including curves, arcs and transforms, so no extra software is needed.
#' Rectangle corners are drawn square. Text, clones (`<use>`) and embedded
#' images cannot be read this way: convert them to paths first, in Inkscape
#' with *Path > Object to Path*, or pass `inkscape = TRUE` to have Inkscape
#' do it for you.
#'
#' @param svg Path to an SVG file, or several: each drawing becomes one view
#'   of the atlas, in the order given. Name them to name the views
#'   (`c(lateral = "lateral.svg", medial = "medial.svg")`), without spaces,
#'   as ggseg layouts read a space as a separator; unnamed, several
#'   drawings take their file names and a single one is called
#'   `"schematic"`. A region drawn in more than one view has one row in the
#'   atlas and a shape in each view.
#' @param template An optional `ggseg_atlas` whose regions the drawing
#'   shows. Its labels are the names looked for, and the new atlas copies its
#'   hemispheres, region and display names and colours, so data for the
#'   template plots on the schematic unchanged.
#' @param labels Names to look for when there is no `template`. By default
#'   every shape with a name of its own is a region, skipping the names
#'   Inkscape generates (`path123`, `g45`, `rect7`, ...). Colours then come
#'   from the drawing's fills, and hemispheres, regions and display names
#'   are derived from the labels.
#' @param atlas_name Name of the new atlas. Defaults to the template's name
#'   with `_schematic` appended, or the file name of a single drawing.
#' @param inkscape If `TRUE`, Inkscape first converts every object to a
#'   path. Needed only for text and clones; requires Inkscape on the
#'   system.
#' @param segments Points each curve segment is drawn with.
#' @template min_coverage
#'
#' @return A subcortical `ggseg_atlas` with 2D geometry only, one view per
#'   drawing.
#' @export
#' @family schematic atlases
#' @examplesIf rlang::is_installed("xml2")
#' svg <- tempfile(fileext = ".svg")
#' writeLines(c(
#'   '<svg xmlns="http://www.w3.org/2000/svg" width="100" height="60">',
#'   '  <path id="Left-Caudate" d="M10,10 h30 v40 h-30 z" fill="#7ABDE6"/>',
#'   '  <circle id="Right-Caudate" cx="75" cy="30" r="20" fill="#7ABDE6"/>',
#'   "</svg>"
#' ), svg)
#' atlas <- create_schematic_from_svg(svg)
#' atlas
create_schematic_from_svg <- function(
  svg,
  template = NULL,
  labels = NULL,
  atlas_name = NULL,
  inkscape = FALSE,
  segments = 16L,
  min_coverage = NULL
) {
  min_coverage <- get_min_coverage(min_coverage)
  rlang::check_installed("xml2", reason = "to read SVG drawings")
  missing_files <- svg[!file.exists(svg)]
  if (length(missing_files)) {
    cli::cli_abort("Cannot find {.path {missing_files}}.")
  }
  views <- schematic_view_names(svg)
  if (!is.null(template)) {
    ggseg.formats::assert_ggseg_atlas(template)
    labels <- ggseg.formats::atlas_labels(template)
  }
  if (is.null(atlas_name) && is.null(template) && length(svg) > 1L) {
    cli::cli_abort(
      "{.arg atlas_name} is needed to name an atlas of several drawings."
    )
  }

  regions <- lapply(seq_along(svg), function(i) {
    file <- if (isTRUE(inkscape)) inkscape_objects_to_paths(svg[i]) else svg[i]
    drawn <- read_svg_regions(file, labels, segments)
    if (!nrow(drawn)) {
      cli::cli_abort(c(
        "No shape in {.path {svg[i]}} names a region.",
        "i" = "Give each region's shape an {.field id} or Inkscape label
          matching its atlas label."
      ))
    }
    drawn$view <- views[i]
    drawn
  })
  regions <- do.call(rbind, regions)
  if (!is.null(labels)) {
    undrawn <- setdiff(labels, regions$label)
    coverage <- 1 - length(undrawn) / length(labels)
    if (coverage < min_coverage) {
      cli::cli_warn(c(
        "{length(undrawn)} label{?s} {?is/are} not drawn and left out of the
          atlas.",
        "i" = "Not drawn: {.val {undrawn}}."
      ))
    }
  }

  atlas_name <- atlas_name %||%
    if (!is.null(template)) {
      paste0(ggseg.formats::atlas_name(template), "_schematic")
    } else {
      tools::file_path_sans_ext(basename(svg))
    }

  schematic_atlas(regions, template, atlas_name, views)
}

#' Write an atlas view to an SVG drawing
#'
#' Writes one view of an atlas as an SVG with one path per region, named by
#' its label in both the `id` and the Inkscape label, and filled with its
#' palette colour. Edit it in any vector editor and read it back with
#' [create_schematic_from_svg()], passing the atlas as `template`.
#'
#' A projected view is a good starting point for a hand-drawn schematic:
#' the regions are already in place and named.
#'
#' @param atlas A `ggseg_atlas` with 2D geometry.
#' @param path Where to write the SVG.
#' @param view The view to write. Needed when the atlas has more than one.
#'
#' @return `path`, invisibly.
#' @export
#' @family schematic atlases
#' @examplesIf rlang::is_installed("xml2")
#' svg <- tempfile(fileext = ".svg")
#' atlas <- ggseg.formats::aseg()
#' write_schematic_svg(atlas, svg, view = ggseg.formats::atlas_views(atlas)[1])
write_schematic_svg <- function(atlas, path, view = NULL) {
  rlang::check_installed("xml2", reason = "to write SVG drawings")
  ggseg.formats::assert_ggseg_atlas(atlas)
  geom <- ggseg.formats::atlas_sf(atlas)
  views <- unique(geom$view)
  if (is.null(view)) {
    if (length(views) > 1L) {
      cli::cli_abort(c(
        "{.arg view} is needed: the atlas has {length(views)} views.",
        "i" = "Choose one of {.val {views}}."
      ))
    }
    view <- views
  }
  if (!view %in% views) {
    cli::cli_abort(c(
      "{.val {view}} is not a view of this atlas.",
      "i" = "Choose one of {.val {views}}."
    ))
  }

  labels <- ggseg.formats::atlas_labels(atlas)
  geom <- geom[geom$view == view & geom$label %in% labels, ]
  palette <- ggseg.formats::atlas_palette(atlas)

  margin <- 10
  bbox <- sf::st_bbox(geom)
  width <- bbox[["xmax"]] - bbox[["xmin"]] + 2 * margin
  height <- bbox[["ymax"]] - bbox[["ymin"]] + 2 * margin
  origin <- c(bbox[["xmin"]] - margin, bbox[["ymax"]] + margin)

  doc <- xml2::xml_new_root(
    "svg",
    xmlns = "http://www.w3.org/2000/svg",
    "xmlns:inkscape" = "http://www.inkscape.org/namespaces/inkscape",
    width = format_svg_number(width),
    height = format_svg_number(height),
    viewBox = paste(0, 0, format_svg_number(width), format_svg_number(height))
  )
  layer <- xml2::xml_add_child(
    doc,
    "g",
    id = "regions",
    "inkscape:groupmode" = "layer",
    "inkscape:label" = "regions"
  )
  for (i in seq_len(nrow(geom))) {
    label <- geom$label[i]
    fill <- palette[label] %||% NA
    fill <- if (is.na(fill)) "#BFBFBF" else col_to_hex(fill)
    xml2::xml_add_child(
      layer,
      "path",
      id = label,
      "inkscape:label" = label,
      d = svg_path_data(sf::st_geometry(geom)[[i]], origin),
      style = sprintf(
        paste0(
          "fill:%s;fill-rule:evenodd;",
          "stroke:#ffffff;stroke-width:1;stroke-linejoin:round"
        ),
        fill
      )
    )
  }
  xml2::write_xml(doc, path)
  invisible(path)
}


#' View names for the drawings: their names, else file names, else
#' "schematic" for a single unnamed drawing
#' @noRd
schematic_view_names <- function(svg) {
  views <- names(svg)
  if (is.null(views) || !all(nzchar(views))) {
    views <- if (length(svg) == 1L) {
      "schematic"
    } else {
      tools::file_path_sans_ext(basename(svg))
    }
  }
  spaced <- views[grepl("[[:space:]]", views)]
  if (length(spaced)) {
    cli::cli_abort(c(
      "View names cannot contain spaces: {.val {spaced}}.",
      "i" = "{.fn ggseg::position_brain} reads a space as a separator; use
        underscores, as in {.val basal-ganglia_lateral}."
    ))
  }
  if (anyDuplicated(views)) {
    cli::cli_abort(c(
      "Each drawing needs its own view name.",
      "i" = "Repeated: {.val {unique(views[duplicated(views)])}}."
    ))
  }
  views
}


# Reading ---------------------------------------------------------------------

#' Convert every object in an SVG to a path with Inkscape
#'
#' Returns the path of a converted copy; the original is left untouched.
#' @noRd
inkscape_objects_to_paths <- function(svg) {
  inkscape <- Sys.which("inkscape")
  if (!nzchar(inkscape)) {
    cli::cli_abort(c(
      "{.code inkscape = TRUE} needs Inkscape, which was not found.",
      "i" = "Install it from {.url https://inkscape.org}, or convert text and
        clones to paths by hand."
    ))
  }
  out <- tempfile(fileext = ".svg")
  run_inkscape(inkscape, svg, out)
  out
}

# nocov start
run_inkscape <- function(inkscape, svg, out) {
  processx::run(
    inkscape,
    c(
      svg,
      "--actions=select-all:all;object-unlink-clones;object-to-path",
      "--export-plain-svg",
      paste0("--export-filename=", out)
    )
  )
}
# nocov end

svg_shape_tags <- c("path", "rect", "circle", "ellipse", "polygon", "polyline")
svg_unreadable_tags <- c("text", "use", "image")
svg_hidden_ancestors <- c(
  "defs",
  "clipPath",
  "mask",
  "symbol",
  "pattern",
  "marker",
  "metadata",
  "namedview"
)
inkscape_generated_id <- paste0(
  "^(path|rect|circle|ellipse|polygon|polyline|g|layer|text|tspan|use)",
  "[-_]?[0-9]+(-[0-9]+)*$"
)

#' Read the region shapes of an SVG as disjoint polygons
#'
#' Returns an sf data frame with `label`, `colour` and `geometry`, in SVG
#' user units with y pointing up.
#' @noRd
read_svg_regions <- function(svg, labels = NULL, segments = 16L) {
  doc <- xml2::xml_ns_strip(xml2::read_xml(svg))
  elements <- xml2::xml_find_all(doc, "//*")
  elements <- elements[!vapply(elements, svg_is_hidden, logical(1))]
  tags <- xml2::xml_name(elements)

  unreadable <- elements[tags %in% svg_unreadable_tags]
  unreadable <- unreadable[
    !is.na(vapply(
      unreadable,
      svg_region_name,
      character(1),
      labels = labels
    ))
  ]
  if (length(unreadable)) {
    cli::cli_abort(c(
      "Some regions are drawn with elements that cannot be read as shapes:
        {.val {unique(xml2::xml_name(unreadable))}}.",
      "i" = "Convert them to paths (Inkscape: {.emph Path > Object to Path}),
        or pass {.code inkscape = TRUE}."
    ))
  }

  shapes <- elements[tags %in% svg_shape_tags]
  in_context <- vapply(shapes, svg_in_context, logical(1))
  names <- vapply(shapes, svg_region_name, character(1), labels = labels)
  names[in_context] <- svg_context_names(shapes[in_context])
  keep <- !is.na(names)
  shapes <- shapes[keep]
  names <- names[keep]
  in_context <- in_context[keep]
  if (!length(shapes)) {
    return(sf::st_sf(
      label = character(),
      colour = character(),
      context = logical(),
      geometry = sf::st_sfc()
    ))
  }

  geometries <- lapply(shapes, svg_shape_geometry, segments = segments)
  colours <- vapply(shapes, svg_fill_colour, character(1))
  visible <- paint_in_order(geometries)

  region_labels <- unique(names)
  merged <- lapply(region_labels, function(label) {
    parts <- visible[names == label]
    parts <- parts[!vapply(parts, sf::st_is_empty, logical(1))]
    if (!length(parts)) {
      return(sf::st_polygon())
    }
    sf::st_union(sf::st_sfc(parts))[[1]]
  })
  drawn <- !vapply(merged, sf::st_is_empty, logical(1))
  if (!all(drawn)) {
    cli::cli_warn(c(
      "Regions hidden entirely by shapes drawn over them are left out.",
      "i" = "Hidden: {.val {region_labels[!drawn]}}."
    ))
  }
  first_colour <- colours[match(region_labels, names)]

  sf::st_sf(
    label = region_labels[drawn],
    colour = first_colour[drawn],
    context = in_context[match(region_labels, names)][drawn],
    geometry = sf::st_sfc(merged[drawn])
  )
}

#' Shapes inside a group with id `context` are grey backdrop, not regions
#' @noRd
svg_in_context <- function(node) {
  chain <- c(list(node), as.list(xml2::xml_parents(node)))
  any(vapply(
    chain,
    function(n) {
      identical(xml2::xml_name(n), "g") &&
        identical(xml2::xml_attr(n, "id"), "context")
    },
    logical(1)
  ))
}

#' Context shapes keep their own name, prefixed `context_` when it lacks one
#' @noRd
svg_context_names <- function(nodes) {
  own <- vapply(
    nodes,
    function(n) {
      name <- xml2::xml_attr(n, "label")
      if (is.na(name)) xml2::xml_attr(n, "id") else name
    },
    character(1)
  )
  own[is.na(own)] <- paste0("context_", which(is.na(own)))
  ifelse(grepl("^context", own), own, paste0("context_", own))
}

#' Hidden elements and those inside non-rendered containers draw nothing
#' @noRd
svg_is_hidden <- function(node) {
  chain <- c(list(node), as.list(xml2::xml_parents(node)))
  for (n in chain) {
    if (xml2::xml_name(n) %in% svg_hidden_ancestors) {
      return(TRUE)
    }
    display <- svg_property(n, "display")
    visibility <- svg_property(n, "visibility")
    if (identical(display, "none") || identical(visibility, "hidden")) {
      return(TRUE)
    }
  }
  FALSE
}

#' The region a shape belongs to: its own name, or its nearest named group
#'
#' Inkscape's Objects panel renames `inkscape:label`, not `id`, so both are
#' looked at.
#' @noRd
svg_region_name <- function(node, labels = NULL) {
  chain <- c(list(node), as.list(xml2::xml_parents(node)))
  chain <- chain[vapply(chain, xml2::xml_name, character(1)) != "svg"]
  for (n in chain) {
    candidates <- c(
      xml2::xml_attr(n, "label"),
      xml2::xml_attr(n, "id")
    )
    candidates <- candidates[!is.na(candidates) & nzchar(candidates)]
    if (is.null(labels)) {
      candidates <- candidates[!grepl(inkscape_generated_id, candidates)]
      if (identical(xml2::xml_attr(n, "groupmode"), "layer")) {
        candidates <- character()
      }
    } else {
      candidates <- candidates[candidates %in% labels]
    }
    if (length(candidates)) {
      return(candidates[[1]])
    }
  }
  NA_character_
}

#' A presentation property from the style attribute, else the attribute
#' @noRd
svg_property <- function(node, property) {
  style <- xml2::xml_attr(node, "style")
  if (!is.na(style)) {
    declarations <- strsplit(style, ";", fixed = TRUE)[[1]]
    keys <- trimws(sub(":.*", "", declarations))
    hit <- which(keys == property)
    if (length(hit)) {
      return(trimws(sub("^[^:]*:", "", declarations[hit[length(hit)]])))
    }
  }
  value <- xml2::xml_attr(node, property)
  if (is.na(value)) NULL else trimws(value)
}

#' A property as inherited down the tree
#' @noRd
svg_inherited_property <- function(node, property, default) {
  chain <- c(list(node), as.list(xml2::xml_parents(node)))
  for (n in chain) {
    value <- svg_property(n, property)
    if (!is.null(value) && value != "inherit") {
      return(value)
    }
  }
  default
}

svg_fill_colour <- function(node) {
  fill <- svg_inherited_property(node, "fill", "#000000")
  hex <- tryCatch(col_to_hex(fill), error = function(e) NA_character_)
  if (grepl("^(none|url)", fill)) NA_character_ else hex
}

col_to_hex <- function(colour) {
  rgb <- grDevices::col2rgb(colour)
  grDevices::rgb(rgb[1, ], rgb[2, ], rgb[3, ], maxColorValue = 255)
}

#' A shape's area in SVG user units, transforms applied, y flipped up
#' @noRd
svg_shape_geometry <- function(node, segments = 16L) {
  rings <- switch(
    xml2::xml_name(node),
    path = parse_svg_path(xml2::xml_attr(node, "d"), segments),
    polygon = ,
    polyline = list(svg_points(xml2::xml_attr(node, "points"))),
    rect = list(svg_rect(node)),
    circle = list(svg_ellipse(
      svg_length(node, "cx"),
      svg_length(node, "cy"),
      svg_length(node, "r"),
      svg_length(node, "r"),
      segments * 4L
    )),
    ellipse = list(svg_ellipse(
      svg_length(node, "cx"),
      svg_length(node, "cy"),
      svg_length(node, "rx"),
      svg_length(node, "ry"),
      segments * 4L
    ))
  )
  transform <- svg_node_transform(node)
  rings <- lapply(rings, function(xy) {
    moved <- cbind(xy, 1) %*% t(transform)
    cbind(moved[, 1], -moved[, 2])
  })
  fill_rule <- svg_inherited_property(node, "fill-rule", "nonzero")
  rings_to_polygon(rings, fill_rule)
}

svg_length <- function(node, attr, default = 0) {
  value <- xml2::xml_attr(node, attr)
  if (is.na(value)) {
    return(default)
  }
  as.numeric(sub("(px|pt|mm|cm|in)$", "", trimws(value)))
}

svg_rect <- function(node) {
  x <- svg_length(node, "x")
  y <- svg_length(node, "y")
  w <- svg_length(node, "width")
  h <- svg_length(node, "height")
  rbind(c(x, y), c(x + w, y), c(x + w, y + h), c(x, y + h))
}

svg_ellipse <- function(cx, cy, rx, ry, n) {
  t <- seq(0, 2 * pi, length.out = n + 1L)[-1L]
  cbind(cx + rx * cos(t), cy + ry * sin(t))
}

svg_number_pattern <- "[-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?"

svg_numbers <- function(text) {
  as.numeric(regmatches(
    text,
    gregexpr(svg_number_pattern, text, perl = TRUE)
  )[[1]])
}

svg_points <- function(points) {
  values <- svg_numbers(points)
  matrix(values[seq_len(2L * (length(values) %/% 2L))], ncol = 2L, byrow = TRUE)
}

#' The full transform of a node: every ancestor's, then its own
#' @noRd
svg_node_transform <- function(node) {
  chain <- rev(c(list(node), as.list(xml2::xml_parents(node))))
  Reduce(
    function(m, n) m %*% parse_svg_transform(xml2::xml_attr(n, "transform")),
    chain,
    diag(3)
  )
}

#' Parse an SVG transform attribute into a 3x3 affine matrix
#' @noRd
parse_svg_transform <- function(transform) {
  m <- diag(3)
  if (is.na(transform) || !nzchar(trimws(transform))) {
    return(m)
  }
  calls <- regmatches(
    transform,
    gregexpr("[A-Za-z]+\\s*\\([^)]*\\)", transform)
  )[[1]]
  for (call in calls) {
    name <- trimws(sub("\\(.*", "", call))
    m <- m %*% svg_transform_step(name, svg_numbers(sub("^[^(]*", "", call)))
  }
  m
}

svg_transform_step <- function(name, args) {
  affine <- function(a, b, c, d, e, f) {
    matrix(c(a, b, 0, c, d, 0, e, f, 1), 3L)
  }
  switch(
    name,
    matrix = affine(args[1], args[2], args[3], args[4], args[5], args[6]),
    translate = affine(
      1,
      0,
      0,
      1,
      args[1],
      if (length(args) > 1) args[2] else 0
    ),
    scale = {
      sy <- if (length(args) > 1) args[2] else args[1]
      affine(args[1], 0, 0, sy, 0, 0)
    },
    rotate = {
      a <- args[1] * pi / 180
      rotation <- affine(cos(a), sin(a), -sin(a), cos(a), 0, 0)
      if (length(args) == 3L) {
        affine(1, 0, 0, 1, args[2], args[3]) %*%
          rotation %*%
          affine(1, 0, 0, 1, -args[2], -args[3])
      } else {
        rotation
      }
    },
    skewX = affine(1, 0, tan(args[1] * pi / 180), 1, 0, 0),
    skewY = affine(1, tan(args[1] * pi / 180), 0, 1, 0, 0),
    cli::cli_abort("Unknown SVG transform {.val {name}}.")
  )
}

#' Parse SVG path data into a list of rings
#'
#' Handles every path command, absolute and relative, with curves and arcs
#' sampled at `segments` points each. The walk's state lives in an
#' environment so that the command handlers below can read and move the
#' current point without threading it back and forth.
#' @noRd
parse_svg_path <- function(d, segments = 16L) {
  state <- svg_path_state(d)
  while (state$pos <= length(state$tokens)) {
    svg_path_command(state, d)
    upper <- toupper(state$command)
    if (upper %in% c("Z", "M")) {
      svg_path_move(state, upper)
      next
    }
    offset <- if (svg_path_is_relative(state)) state$current else c(0, 0)
    if (upper %in% c("C", "S", "Q", "T")) {
      svg_path_curve(state, upper, offset, segments)
      next
    }
    if (upper %in% c("L", "H", "V")) {
      svg_path_line(state, upper, offset)
    } else if (upper == "A") {
      svg_path_arc(state, offset, segments)
    } else {
      cli::cli_abort("Unknown path command {.val {state$command}}.")
    }
    state$last_cubic <- state$last_quad <- NULL
  }
  svg_path_finish_ring(state)
  state$rings
}

#' The walk's state: the tokens, where we are in them, and the rings so far
#' @noRd
svg_path_state <- function(d) {
  state <- new.env(parent = emptyenv())
  state$tokens <- regmatches(
    d,
    gregexpr(
      paste0("[MmLlHhVvCcSsQqTtAaZz]|", svg_number_pattern),
      d,
      perl = TRUE
    )
  )[[1]]
  state$d <- d
  state$pos <- 1L
  state$rings <- list()
  state$ring <- list()
  state$current <- c(0, 0)
  state$start <- c(0, 0)
  state$command <- NULL
  state$last_cubic <- NULL
  state$last_quad <- NULL
  state
}

#' Read the next command letter, or keep the last one for repeated arguments
#' @noRd
svg_path_command <- function(state, d) {
  if (grepl("^[A-Za-z]$", state$tokens[state$pos])) {
    state$command <- state$tokens[state$pos]
    state$pos <- state$pos + 1L
  } else if (is.null(state$command)) {
    cli::cli_abort("Path data must start with a command: {.val {d}}.")
  }
  invisible(state)
}

svg_path_is_relative <- function(state) {
  state$command == tolower(state$command)
}

svg_path_take <- function(state) {
  value <- as.numeric(state$tokens[state$pos])
  state$pos <- state$pos + 1L
  value
}

#' Arc flags may be written without separators: "a5 5 0 015 5".
#' @noRd
svg_path_take_flag <- function(state) {
  token <- state$tokens[state$pos]
  if (nchar(token) > 1L && substr(token, 1L, 1L) %in% c("0", "1")) {
    state$tokens[state$pos] <- substring(token, 2L)
    return(as.numeric(substr(token, 1L, 1L)))
  }
  svg_path_take(state)
}

svg_path_point <- function(state, offset) {
  c(svg_path_take(state), svg_path_take(state)) + offset
}

svg_path_finish_ring <- function(state) {
  if (length(state$ring)) {
    xy <- do.call(rbind, state$ring)
    if (nrow(unique(xy)) >= 3L) {
      state$rings[[length(state$rings) + 1L]] <- xy
    }
  }
  state$ring <- list()
  invisible(state)
}

svg_path_add <- function(state, xy) {
  if (!length(state$ring)) {
    state$ring <- list(matrix(state$current, 1L))
  }
  state$ring[[length(state$ring) + 1L]] <- xy
  state$current <- xy[nrow(xy), ]
  invisible(state)
}

#' Close a subpath (Z) or begin one (M)
#'
#' Coordinates following a moveto are a lineto, which is why M leaves the
#' command as L on the way out.
#' @noRd
svg_path_move <- function(state, upper) {
  relative <- svg_path_is_relative(state)
  svg_path_finish_ring(state)
  if (upper == "Z") {
    state$current <- state$start
  } else {
    offset <- if (relative) state$current else c(0, 0)
    state$current <- svg_path_point(state, offset)
    state$start <- state$current
    state$ring <- list(matrix(state$current, 1L))
    state$command <- if (relative) "l" else "L"
  }
  state$last_cubic <- state$last_quad <- NULL
  invisible(state)
}

#' One straight segment: L, H or V
#' @noRd
svg_path_line <- function(state, upper, offset) {
  from <- state$current
  xy <- switch(
    upper,
    L = svg_path_point(state, offset),
    H = c(svg_path_take(state) + offset[1], from[2]),
    V = c(from[1], svg_path_take(state) + offset[2])
  )
  svg_path_add(state, matrix(xy, 1L))
}

#' One curve: C, S, Q or T
#'
#' S and T give no first control point; it is the previous one reflected in
#' the current point, or the current point itself when there was none.
#' @noRd
svg_path_curve <- function(state, upper, offset, segments) {
  cubic <- upper %in% c("C", "S")
  previous <- if (cubic) state$last_cubic else state$last_quad
  ctrl <- if (upper %in% c("C", "Q")) {
    svg_path_point(state, offset)
  } else if (is.null(previous)) {
    state$current
  } else {
    2 * state$current - previous
  }
  if (cubic) {
    second <- svg_path_point(state, offset)
    end <- svg_path_point(state, offset)
    svg_path_add(
      state,
      cubic_bezier(state$current, ctrl, second, end, segments)
    )
    state$last_cubic <- second
    state$last_quad <- NULL
  } else {
    end <- svg_path_point(state, offset)
    svg_path_add(
      state,
      quadratic_bezier(state$current, ctrl, end, segments)
    )
    state$last_quad <- ctrl
    state$last_cubic <- NULL
  }
  invisible(state)
}

#' One elliptical arc (A)
#' @noRd
svg_path_arc <- function(state, offset, segments) {
  rx <- svg_path_take(state)
  ry <- svg_path_take(state)
  rotation <- svg_path_take(state)
  large <- svg_path_take_flag(state)
  sweep <- svg_path_take_flag(state)
  end <- svg_path_point(state, offset)
  svg_path_add(
    state,
    svg_arc(state$current, rx, ry, rotation, large, sweep, end, segments)
  )
}

cubic_bezier <- function(p0, p1, p2, p3, segments) {
  t <- seq(0, 1, length.out = segments + 1L)[-1L]
  w <- cbind((1 - t)^3, 3 * (1 - t)^2 * t, 3 * (1 - t) * t^2, t^3)
  w %*% rbind(p0, p1, p2, p3)
}

quadratic_bezier <- function(p0, p1, p2, segments) {
  t <- seq(0, 1, length.out = segments + 1L)[-1L]
  w <- cbind((1 - t)^2, 2 * (1 - t) * t, t^2)
  w %*% rbind(p0, p1, p2)
}

#' Sample an SVG elliptical arc, following the SVG implementation notes
#' (endpoint to centre parameterisation)
#' @noRd
#' The arc's centre in the rotated frame, with radii grown if they cannot
#' reach between the two points
#' @noRd
svg_arc_centre <- function(x1, y1, rx, ry, large, sweep) {
  lambda <- x1^2 / rx^2 + y1^2 / ry^2
  if (lambda > 1) {
    rx <- rx * sqrt(lambda)
    ry <- ry * sqrt(lambda)
  }
  numerator <- rx^2 * ry^2 - rx^2 * y1^2 - ry^2 * x1^2
  denominator <- rx^2 * y1^2 + ry^2 * x1^2
  coef <- sqrt(max(0, numerator / denominator)) *
    if (large == sweep) -1 else 1
  list(
    rx = rx,
    ry = ry,
    cx = coef * rx * y1 / ry,
    cy = -coef * ry * x1 / rx
  )
}

#' The angle swept, turned the way the sweep flag asks for
#' @noRd
svg_arc_delta <- function(delta, sweep) {
  if (!sweep && delta > 0) {
    return(delta - 2 * pi)
  }
  if (sweep && delta < 0) {
    return(delta + 2 * pi)
  }
  delta
}

svg_arc <- function(p0, rx, ry, rotation, large, sweep, p1, segments) {
  if (isTRUE(all.equal(p0, p1)) || rx == 0 || ry == 0) {
    return(matrix(p1, 1L))
  }
  rx <- abs(rx)
  ry <- abs(ry)
  phi <- rotation * pi / 180
  cp <- cos(phi)
  sp <- sin(phi)
  half <- (p0 - p1) / 2
  x1 <- cp * half[1] + sp * half[2]
  y1 <- -sp * half[1] + cp * half[2]
  found <- svg_arc_centre(x1, y1, rx, ry, large, sweep)
  rx <- found$rx
  ry <- found$ry
  cx1 <- found$cx
  cy1 <- found$cy
  centre <- c(cp * cx1 - sp * cy1, sp * cx1 + cp * cy1) + (p0 + p1) / 2

  angle <- function(u, v) atan2(u[1] * v[2] - u[2] * v[1], sum(u * v))
  from <- c((x1 - cx1) / rx, (y1 - cy1) / ry)
  to <- c((-x1 - cx1) / rx, (-y1 - cy1) / ry)
  theta <- angle(c(1, 0), from)
  delta <- svg_arc_delta(angle(from, to), sweep)

  t <- theta + delta * seq(0, 1, length.out = segments + 1L)[-1L]
  out <- cbind(
    centre[1] + rx * cos(t) * cp - ry * sin(t) * sp,
    centre[2] + rx * cos(t) * sp + ry * sin(t) * cp
  )
  out[nrow(out), ] <- p1
  out
}

#' Combine a shape's rings by its fill rule
#'
#' `evenodd` toggles inside and outside at every ring. `nonzero` is
#' approximated the way drawing tools produce it: rings wound against the
#' largest ring are holes, the rest add area.
#' @noRd
rings_to_polygon <- function(rings, fill_rule = "nonzero") {
  polygons <- lapply(rings, function(xy) {
    closed <- rbind(xy, xy[1, ])
    sf::st_make_valid(sf::st_polygon(list(closed)))
  })
  keep <- vapply(polygons, function(p) !sf::st_is_empty(p), logical(1))
  polygons <- polygons[keep]
  rings <- rings[keep]
  if (!length(polygons)) {
    return(sf::st_polygon())
  }
  combined <- if (fill_rule == "evenodd") {
    Reduce(sf::st_sym_difference, polygons)
  } else {
    winding <- vapply(rings, signed_area, numeric(1))
    outer_sign <- sign(winding[which.max(abs(winding))])
    filled <- sf::st_union(sf::st_sfc(polygons[sign(winding) == outer_sign]))
    holes <- polygons[sign(winding) != outer_sign]
    if (length(holes)) {
      sf::st_difference(filled, sf::st_union(sf::st_sfc(holes)))[[1]]
    } else {
      filled[[1]]
    }
  }
  polygonal_shape(combined)
}

# polygonal_only() works on a geometry column; these shapes are single.
polygonal_shape <- function(geometry) {
  polygonal_only(sf::st_sfc(geometry))[[1L]]
}

signed_area <- function(xy) {
  x <- xy[, 1]
  y <- xy[, 2]
  sum(x * c(y[-1], y[1]) - c(x[-1], x[1]) * y) / 2
}

#' Each shape minus everything drawn after it
#'
#' SVG draws in document order, so a later shape covers an earlier one.
#' Walking from the top of the stack down keeps one running union.
#' @noRd
paint_in_order <- function(geometries) {
  visible <- vector("list", length(geometries))
  covered <- NULL
  for (i in rev(seq_along(geometries))) {
    shape <- geometries[[i]]
    visible[[i]] <- if (is.null(covered) || sf::st_is_empty(shape)) {
      shape
    } else {
      polygonal_shape(sf::st_difference(shape, covered))
    }
    if (!sf::st_is_empty(shape)) {
      covered <- if (is.null(covered)) shape else sf::st_union(covered, shape)
    }
  }
  visible
}


# Building ---------------------------------------------------------------------

schematic_atlas <- function(regions, template, atlas_name, views) {
  geom <- sf::st_sf(
    label = regions$label,
    view = regions$view,
    geometry = sf::st_geometry(regions)
  )
  regions <- regions[!regions$context & !duplicated(regions$label), ]
  if (!is.null(template)) {
    template_core <- ggseg.formats::atlas_core(template)
    core <- template_core[match(regions$label, template_core$label), ]
    palette <- ggseg.formats::atlas_palette(template)
    palette <- palette[intersect(names(palette), regions$label)]
  } else {
    hemi <- vapply(regions$label, detect_hemi, character(1), USE.NAMES = FALSE)
    core <- data.frame(
      hemi = hemi,
      region = label_to_region(regions$label),
      label = regions$label,
      display = derive_display(label_to_region(
        regions$label,
        normalize = FALSE
      ))
    )
    has_colour <- !is.na(regions$colour)
    palette <- if (any(has_colour)) {
      stats::setNames(regions$colour[has_colour], regions$label[has_colour])
    }
  }
  rownames(core) <- NULL
  atlas <- ggseg.formats::ggseg_atlas(
    atlas = atlas_name,
    type = "subcortical",
    core = core,
    data = ggseg.formats::ggseg_data_subcortical(geom = geom),
    palette = if (length(palette)) palette
  )
  if (length(views) > 1L) {
    atlas <- ggseg.formats::atlas_view_reorder(atlas, views)
  }
  ggseg.formats::as_polygon_atlas(atlas)
}


# Writing ---------------------------------------------------------------------

#' SVG path data for a polygon, y flipped down and moved to the page origin
#' @noRd
svg_path_data <- function(geometry, origin) {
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
        x <- format_svg_number(xy[, 1] - origin[1])
        y <- format_svg_number(origin[2] - xy[, 2])
        points <- paste(x, y, sep = ",")
        paste0("M", points[1], " L", paste(points[-1], collapse = " "), " Z")
      },
      character(1)
    ),
    collapse = " "
  )
}

format_svg_number <- function(x) {
  trimws(formatC(round(x, 3), format = "fg", digits = 10))
}
