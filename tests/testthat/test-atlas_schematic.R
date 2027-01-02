skip_if_not_installed("xml2")

local_svg <- function(..., env = parent.frame()) {
  path <- withr::local_tempfile(fileext = ".svg", .local_envir = env)
  writeLines(
    c(
      '<svg xmlns="http://www.w3.org/2000/svg" id="svg1" width="100" height="100">',
      ...,
      "</svg>"
    ),
    path
  )
  path
}

region_area <- function(regions, label) {
  as.numeric(sf::st_area(sf::st_geometry(regions)[regions$label == label]))
}

describe("read_svg_regions()", {
  it("reads every named shape kind with its fill", {
    svg <- local_svg(
      '<path id="a" d="M0,0 h10 v10 h-10 z" fill="#FF0000"/>',
      '<rect id="b" x="20" y="0" width="10" height="20" style="fill:#00FF00"/>',
      '<circle id="c" cx="50" cy="50" r="5"/>',
      '<polygon id="d" points="70,0 80,0 80,10"/>'
    )
    regions <- read_svg_regions(svg)
    expect_equal(regions$label, c("a", "b", "c", "d"))
    expect_equal(region_area(regions, "a"), 100)
    expect_equal(region_area(regions, "b"), 200)
    expect_equal(region_area(regions, "d"), 50)
    expect_equal(regions$colour[1:2], c("#FF0000", "#00FF00"))
  })

  it("flips y so the drawing's top is up", {
    svg <- local_svg(
      '<rect id="top" x="0" y="0" width="10" height="10"/>',
      '<rect id="bottom" x="0" y="50" width="10" height="10"/>'
    )
    regions <- read_svg_regions(svg)
    centre_y <- sf::st_coordinates(sf::st_centroid(sf::st_geometry(regions)))[,
      "Y"
    ]
    expect_gt(
      centre_y[regions$label == "top"],
      centre_y[regions$label == "bottom"]
    )
  })

  it("applies transforms", {
    svg <- local_svg(
      '<g transform="translate(100,0) scale(2)">',
      '  <rect id="a" x="0" y="0" width="10" height="10"/>',
      "</g>"
    )
    regions <- read_svg_regions(svg)
    expect_equal(region_area(regions, "a"), 400)
    expect_equal(sf::st_bbox(regions)[["xmin"]], 100)
  })

  it("does not name unnamed shapes after the root svg element", {
    svg <- local_svg(
      '<path d="M0,0 h10 v10 h-10 z"/>',
      '<path id="a" d="M20,0 h10 v10 h-10 z"/>'
    )
    expect_equal(read_svg_regions(svg)$label, "a")
  })

  it("ignores unnamed text", {
    svg <- local_svg(
      '<text x="0" y="0">caption</text>',
      '<path id="a" d="M20,0 h10 v10 h-10 z"/>'
    )
    expect_equal(read_svg_regions(svg)$label, "a")
  })

  it("aborts when a region is drawn as text", {
    svg <- local_svg('<text id="a" x="0" y="0">a</text>')
    expect_error(read_svg_regions(svg), "cannot be read as shapes")
  })

  it("skips Inkscape's generated names, hidden shapes and definitions", {
    svg <- local_svg(
      '<path id="path123" d="M0,0 h10 v10 h-10 z"/>',
      '<path id="hidden" d="M0,0 h10 v10 h-10 z" style="display:none"/>',
      '<defs><path id="defined" d="M0,0 h10 v10 h-10 z"/></defs>',
      '<path id="a" d="M20,0 h10 v10 h-10 z"/>'
    )
    expect_equal(read_svg_regions(svg)$label, "a")
  })

  it("keeps only the given labels", {
    svg <- local_svg(
      '<path id="a" d="M0,0 h10 v10 h-10 z"/>',
      '<path id="b" d="M20,0 h10 v10 h-10 z"/>'
    )
    expect_equal(read_svg_regions(svg, labels = "b")$label, "b")
  })

  it("names a group's shapes after the group and merges them", {
    svg <- local_svg(
      '<g id="a">',
      '  <path d="M0,0 h10 v10 h-10 z"/>',
      '  <path d="M20,0 h10 v10 h-10 z"/>',
      "</g>"
    )
    regions <- read_svg_regions(svg)
    expect_equal(regions$label, "a")
    expect_equal(region_area(regions, "a"), 200)
  })

  it("gives an overlap to the shape drawn last", {
    svg <- local_svg(
      '<path id="under" d="M0,0 h20 v10 h-20 z"/>',
      '<path id="over" d="M10,0 h20 v10 h-20 z"/>'
    )
    regions <- read_svg_regions(svg)
    expect_equal(region_area(regions, "under"), 100)
    expect_equal(region_area(regions, "over"), 200)
  })

  it("marks shapes in the context group as context", {
    svg <- local_svg(
      '<g id="context">',
      '  <path id="context_cortex" d="M0,0 h50 v50 h-50 z"/>',
      '  <path id="cerebellum" d="M60,0 h10 v10 h-10 z"/>',
      '  <path d="M80,0 h10 v10 h-10 z"/>',
      "</g>",
      '<path id="a" d="M10,10 h10 v10 h-10 z"/>'
    )
    regions <- read_svg_regions(svg, labels = "a")
    expect_equal(
      regions$label,
      c("context_cortex", "context_cerebellum", "context_3", "a")
    )
    expect_equal(regions$context, c(TRUE, TRUE, TRUE, FALSE))
    expect_equal(region_area(regions, "context_cortex"), 2400)
  })
})

describe("create_schematic_from_svg()", {
  it("builds an atlas with context geometry outside core", {
    svg <- local_svg(
      '<g id="context"><path id="context_brain" d="M0,0 h90 v90 h-90 z"/></g>',
      '<path id="Left-Caudate" d="M10,10 h20 v20 h-20 z" fill="#7ABDE6"/>',
      '<path id="Right-Caudate" d="M50,10 h20 v20 h-20 z" fill="#7ABDE6"/>'
    )
    atlas <- create_schematic_from_svg(svg)
    expect_equal(
      ggseg.formats::atlas_labels(atlas),
      c("Left-Caudate", "Right-Caudate")
    )
    expect_equal(ggseg.formats::atlas_core(atlas)$hemi, c("left", "right"))
    expect_setequal(
      ggseg.formats::atlas_sf(atlas)$label,
      c("context_brain", "Left-Caudate", "Right-Caudate")
    )
    expect_named(
      ggseg.formats::atlas_palette(atlas),
      c("Left-Caudate", "Right-Caudate")
    )
  })

  it("makes each drawing a view, in the order given", {
    lateral <- local_svg(
      '<path id="Caudate" d="M0,0 h10 v10 h-10 z" fill="#7ABDE6"/>',
      '<path id="Putamen" d="M20,0 h10 v10 h-10 z" fill="#EC0DB0"/>'
    )
    medial <- local_svg(
      '<path id="Caudate" d="M0,0 h10 v20 h-10 z" fill="#7ABDE6"/>',
      '<path id="Pallidum" d="M20,0 h10 v10 h-10 z" fill="#0CB030"/>'
    )
    atlas <- create_schematic_from_svg(
      c(medial = medial, lateral = lateral),
      atlas_name = "basal_ganglia"
    )
    expect_identical(ggseg.formats::atlas_views(atlas), c("medial", "lateral"))
    expect_identical(
      ggseg.formats::atlas_labels(atlas),
      c("Caudate", "Pallidum", "Putamen")
    )
    geom <- ggseg.formats::atlas_sf(atlas)
    expect_identical(
      sort(geom$view[geom$label == "Caudate"]),
      c("lateral", "medial")
    )
    medial_box <- sf::st_bbox(geom[geom$view == "medial", ])
    lateral_box <- sf::st_bbox(geom[geom$view == "lateral", ])
    expect_lt(medial_box[["xmax"]], lateral_box[["xmin"]])
  })

  it("names unnamed views after their files", {
    first <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    second <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    atlas <- create_schematic_from_svg(c(first, second), atlas_name = "two")
    expect_identical(
      ggseg.formats::atlas_views(atlas),
      tools::file_path_sans_ext(basename(c(first, second)))
    )
  })

  it("needs a name for an atlas of several drawings", {
    first <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    second <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    expect_error(create_schematic_from_svg(c(first, second)), "atlas_name")
  })

  it("rejects view names with spaces", {
    first <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    expect_error(
      create_schematic_from_svg(c("basal ganglia" = first), atlas_name = "x"),
      "cannot contain spaces"
    )
  })

  it("rejects repeated view names", {
    first <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    expect_error(
      create_schematic_from_svg(c(a = first, a = first), atlas_name = "x"),
      "own view name"
    )
  })

  it("aborts when no shape names a region", {
    svg <- local_svg('<path d="M0,0 h10 v10 h-10 z"/>')
    expect_error(create_schematic_from_svg(svg), "No shape")
  })

  it("aborts on a missing file", {
    expect_error(create_schematic_from_svg("no-such.svg"), "Cannot find")
  })

  it("accepts undrawn labels while coverage stays above min_coverage", {
    svg <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    expect_no_warning(
      create_schematic_from_svg(svg, labels = c("a", "b"), min_coverage = 0.5)
    )
  })

  it("warns about undrawn labels when coverage falls below min_coverage", {
    svg <- local_svg('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    expect_warning(
      create_schematic_from_svg(svg, labels = c("a", "b")),
      "not drawn"
    )
  })
})

describe("write_schematic_svg()", {
  it("round-trips through create_schematic_from_svg()", {
    svg <- local_svg(
      '<path id="Left-Caudate" d="M10,10 h20 v20 h-20 z" fill="#7ABDE6"/>',
      '<path id="Left-Putamen" d="M40,10 h20 v30 h-20 z" fill="#EC0DB0"/>'
    )
    atlas <- create_schematic_from_svg(svg)
    out <- withr::local_tempfile(fileext = ".svg")
    write_schematic_svg(atlas, out)
    again <- create_schematic_from_svg(out, template = atlas)
    expect_equal(
      ggseg.formats::atlas_labels(again),
      ggseg.formats::atlas_labels(atlas)
    )
    area <- function(a) {
      as.numeric(sf::st_area(ggseg.formats::atlas_sf(a)))
    }
    expect_equal(area(again), area(atlas), tolerance = 1e-6)
  })

  it("asks for a view when the atlas has several", {
    expect_error(
      write_schematic_svg(ggseg.formats::aseg(), tempfile()),
      "is needed"
    )
  })
})

describe("inkscape_objects_to_paths()", {
  it("aborts when Inkscape is not installed", {
    local_mocked_bindings(Sys.which = function(...) "", .package = "base")
    expect_error(inkscape_objects_to_paths("a.svg"), "needs Inkscape")
  })

  it("converts text to a readable region", {
    skip_if(!nzchar(Sys.which("inkscape")), "Inkscape not available")
    svg <- local_svg(
      '<text id="a" x="10" y="50" font-size="40">A</text>'
    )
    atlas <- create_schematic_from_svg(svg, inkscape = TRUE)
    expect_equal(ggseg.formats::atlas_labels(atlas), "a")
  })
})

describe("parse_svg_path()", {
  it("reads absolute line commands into a ring", {
    rings <- parse_svg_path("M0,0 L10,0 L10,10 L0,10 Z")
    expect_length(rings, 1L)
    expect_equal(
      unname(rings[[1]]),
      rbind(c(0, 0), c(10, 0), c(10, 10), c(0, 10))
    )
  })

  it("reads relative commands as offsets from the current point", {
    expect_equal(
      unname(parse_svg_path("m0,0 l10,0 l0,10 l-10,0 z")[[1]]),
      unname(parse_svg_path("M0,0 L10,0 L10,10 L0,10 Z")[[1]])
    )
  })

  it("reads horizontal and vertical commands", {
    expect_equal(
      unname(parse_svg_path("M0,0 H10 V10 H0 Z")[[1]]),
      rbind(c(0, 0), c(10, 0), c(10, 10), c(0, 10))
    )
    expect_equal(
      unname(parse_svg_path("M0,0 h10 v10 h-10 z")[[1]]),
      rbind(c(0, 0), c(10, 0), c(10, 10), c(0, 10))
    )
  })

  it("treats coordinates after a moveto as an implicit lineto", {
    expect_equal(
      unname(parse_svg_path("M0,0 10,0 10,10 0,10 Z")[[1]]),
      rbind(c(0, 0), c(10, 0), c(10, 10), c(0, 10))
    )
  })

  it("returns one ring per subpath", {
    rings <- parse_svg_path("M0,0 L10,0 L10,10 Z M20,20 L30,20 L30,30 Z")
    expect_length(rings, 2L)
    expect_equal(unname(rings[[2]][1, ]), c(20, 20))
  })

  it("drops a subpath with fewer than three distinct points", {
    expect_length(parse_svg_path("M0,0 L10,0 Z"), 0L)
  })

  it("closes back to the subpath's start", {
    rings <- parse_svg_path("M5,5 L10,5 L10,10 Z L20,20 L20,30 Z")
    expect_equal(unname(rings[[2]][1, ]), c(5, 5))
  })

  it("samples a cubic curve at `segments` points", {
    ring <- parse_svg_path("M0,0 C0,10 10,10 10,0 L0,0 Z", segments = 8L)[[1]]
    expect_identical(nrow(ring), 10L)
    expect_equal(unname(ring[9, ]), c(10, 0))
  })

  it("reflects the control point of a smooth cubic", {
    smooth <- parse_svg_path(
      "M0,0 C0,10 10,10 10,0 S20,-10 20,0 Z",
      segments = 4L
    )
    spelt <- parse_svg_path(
      "M0,0 C0,10 10,10 10,0 C10,-10 20,-10 20,0 Z",
      segments = 4L
    )
    expect_equal(smooth[[1]], spelt[[1]])
  })

  it("reflects the control point of a smooth quadratic", {
    smooth <- parse_svg_path("M0,0 Q5,10 10,0 T20,0 Z", segments = 4L)
    spelt <- parse_svg_path("M0,0 Q5,10 10,0 Q15,-10 20,0 Z", segments = 4L)
    expect_equal(smooth[[1]], spelt[[1]])
  })

  it("samples an arc", {
    ring <- parse_svg_path("M0,0 A5,5 0 0,1 10,0 L5,10 Z", segments = 8L)[[1]]
    expect_gte(nrow(ring), 8L)
    expect_equal(unname(ring[nrow(ring), ]), c(5, 10))
  })

  it("reads arc flags written without separators", {
    packed <- parse_svg_path("M0,0 a5 5 0 015 5 L0,10 Z", segments = 8L)
    spaced <- parse_svg_path("M0,0 a5 5 0 0 1 5 5 L0,10 Z", segments = 8L)
    expect_equal(packed[[1]], spaced[[1]])
  })

  it("errors when the data does not start with a command", {
    expect_error(parse_svg_path("10,0 L5,5"), "must start with a command")
  })
})

describe("svg_arc()", {
  it("is a straight jump when the arc is degenerate", {
    expect_equal(
      svg_arc(c(0, 0), 5, 5, 0, 0, 1, c(0, 0), 8L),
      matrix(c(0, 0), 1L)
    )
    expect_equal(
      svg_arc(c(0, 0), 0, 5, 0, 0, 1, c(10, 0), 8L),
      matrix(c(10, 0), 1L)
    )
  })

  it("samples `segments` points and lands exactly on the end point", {
    out <- svg_arc(c(0, 0), 5, 5, 0, 0, 1, c(10, 0), 8L)
    expect_identical(nrow(out), 8L)
    expect_equal(unname(out[8, ]), c(10, 0))
  })

  it("sweeps to opposite sides for the two sweep flags", {
    # sweep = 1 is clockwise in SVG's y-down frame, so it bows to negative y
    sweep_one <- svg_arc(c(0, 0), 5, 5, 0, 0, 1, c(10, 0), 8L)
    sweep_nil <- svg_arc(c(0, 0), 5, 5, 0, 0, 0, c(10, 0), 8L)
    expect_lt(min(sweep_one[, 2]), 0)
    expect_gt(max(sweep_nil[, 2]), 0)
  })

  it("takes the long way round when the large-arc flag is set", {
    short <- svg_arc(c(0, 0), 5, 5, 0, 0, 1, c(5, 5), 16L)
    long <- svg_arc(c(0, 0), 5, 5, 0, 1, 1, c(5, 5), 16L)
    span <- function(x) diff(range(x[, 1])) + diff(range(x[, 2]))
    expect_gt(span(long), span(short))
  })

  it("grows radii too small to reach", {
    out <- svg_arc(c(0, 0), 1, 1, 0, 0, 1, c(10, 0), 8L)
    expect_identical(nrow(out), 8L)
    expect_equal(unname(out[8, ]), c(10, 0))
  })
})
