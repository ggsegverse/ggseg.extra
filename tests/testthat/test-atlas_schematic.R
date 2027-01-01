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
