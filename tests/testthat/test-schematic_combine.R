skip_if_not_installed("xml2")

local_drawing <- function(
  ...,
  attrs = 'data-plane="sagittal" data-viewed-from="lateral"',
  view_box = "0 0 100 100",
  env = parent.frame()
) {
  path <- withr::local_tempfile(fileext = ".svg", .local_envir = env)
  writeLines(
    c(
      sprintf(
        '<svg xmlns="http://www.w3.org/2000/svg" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" viewBox="%s" %s>',
        view_box,
        attrs
      ),
      ...,
      "</svg>"
    ),
    path
  )
  path
}

outline <- function(id) {
  sprintf(
    '<g stroke="#fff"><g id="context"><path id="%s" d="M0,0 h100 v100 h-100 z"/></g></g>',
    id
  )
}

layer_ids <- function(path) {
  doc <- xml2::read_xml(path)
  xml2::xml_attr(
    xml2::xml_find_all(doc, "//*[local-name() = 'g' and @data-layer]"),
    "data-layer"
  )
}

shape_ids <- function(path) {
  doc <- xml2::read_xml(path)
  xml2::xml_attr(xml2::xml_find_all(doc, "//*[@id]"), "id")
}

describe("combine_schematic_svg()", {
  it("stacks drawings back to front behind one context", {
    back <- local_drawing(
      outline("context_back"),
      '<path id="Caudate" d="M10,10 h40 v40 h-40 z" fill="#7ABDE6"/>'
    )
    front <- local_drawing(
      outline("context_front"),
      '<path id="Putamen" d="M30,30 h40 v40 h-40 z" fill="#EC0DB0"/>'
    )
    path <- withr::local_tempfile(fileext = ".svg")
    result <- combine_schematic_svg(c(back = back, front = front), path)

    expect_identical(result, path)
    expect_identical(layer_ids(path), c("context", "back", "front"))
    expect_identical(
      shape_ids(path),
      c("context", "context_back", "Caudate", "Putamen")
    )

    atlas <- create_schematic_from_svg(path)
    geom <- ggseg.formats::atlas_sf(atlas)
    caudate <- geom[geom$label == "Caudate", ]
    expect_equal(as.numeric(sf::st_area(caudate)), 1600 - 400)
  })

  it("keeps the context of the drawing named, or none", {
    first <- local_drawing(outline("context_first"))
    second <- local_drawing(outline("context_second"))
    path <- withr::local_tempfile(fileext = ".svg")

    combine_schematic_svg(c(a = first, b = second), path, context = "b")
    expect_contains(shape_ids(path), "context_second")
    expect_false("context_first" %in% shape_ids(path))

    combine_schematic_svg(c(a = first, b = second), path, context = NULL)
    expect_false(any(grepl("^context", shape_ids(path))))
  })

  it("drops grey shapes of structures another drawing colours in", {
    callosum <- local_drawing(
      paste0(
        '<g id="context">',
        '<path id="context_cortex" data-structure="cerebral-cortex"',
        ' d="M0,0 h100 v100 h-100 z"/>',
        '<path id="context_brainstem" data-structure="brainstem"',
        ' d="M40,60 h20 v40 h-20 z"/>',
        "</g>"
      ),
      paste0(
        '<path id="Callosum" data-structure="corpus-callosum"',
        ' d="M20,20 h60 v10 h-60 z"/>'
      )
    )
    brainstem <- local_drawing(
      outline("context_other"),
      paste0(
        '<path id="Brainstem" data-structure="brainstem"',
        ' d="M42,62 h16 v36 h-16 z"/>'
      )
    )
    path <- withr::local_tempfile(fileext = ".svg")
    combine_schematic_svg(c(callosum = callosum, brainstem = brainstem), path)

    expect_contains(shape_ids(path), c("context_cortex", "Brainstem"))
    expect_false("context_brainstem" %in% shape_ids(path))
  })

  it("rejects a context that names no drawing", {
    first <- local_drawing(outline("context_first"))
    second <- local_drawing(outline("context_second"))
    expect_error(
      combine_schematic_svg(c(a = first, b = second), tempfile(), "c"),
      "must name one of the drawings"
    )
    expect_error(
      combine_schematic_svg(c(first, second), tempfile(), 3),
      "must name one of the drawings"
    )
  })

  it("carries the shared frame and covers every drawing", {
    first <- local_drawing(view_box = "-10 -20 100 100")
    second <- local_drawing(view_box = "0 0 150 50")
    path <- withr::local_tempfile(fileext = ".svg")
    combine_schematic_svg(c(first, second), path)

    root <- xml2::xml_root(xml2::read_xml(path))
    expect_identical(xml2::xml_attr(root, "viewBox"), "-10 -20 160 100")
    expect_identical(xml2::xml_attr(root, "data-plane"), "sagittal")
    expect_identical(xml2::xml_attr(root, "data-viewed-from"), "lateral")
    expect_identical(
      xml2::xml_attr(root, "data-drawing"),
      tools::file_path_sans_ext(basename(path))
    )
  })

  it("refuses drawings of different views", {
    lateral <- local_drawing()
    medial <- local_drawing(
      attrs = 'data-plane="sagittal" data-viewed-from="medial"'
    )
    expect_error(
      combine_schematic_svg(c(lateral = lateral, medial = medial), tempfile()),
      "not of the same view"
    )
  })

  it("trusts drawings that do not state their view", {
    stated <- local_drawing('<path id="a" d="M0,0 h10 v10 h-10 z"/>')
    unstated <- local_drawing(
      '<path id="b" d="M0,0 h10 v10 h-10 z"/>',
      attrs = ""
    )
    path <- withr::local_tempfile(fileext = ".svg")
    combine_schematic_svg(c(stated, unstated), path)
    expect_false("context" %in% layer_ids(path))
    expect_identical(shape_ids(path), c("a", "b"))
    expect_identical(
      xml2::xml_attr(xml2::xml_root(xml2::read_xml(path)), "data-plane"),
      "sagittal"
    )
  })

  it("keeps Inkscape labels readable", {
    first <- local_drawing(
      '<path id="path12" inkscape:label="Caudate" d="M0,0 h10 v10 h-10 z"/>'
    )
    second <- local_drawing(
      '<path id="path13" inkscape:label="Putamen" d="M20,0 h10 v10 h-10 z"/>'
    )
    path <- withr::local_tempfile(fileext = ".svg")
    combine_schematic_svg(c(first, second), path)
    atlas <- create_schematic_from_svg(path)
    expect_identical(
      sort(ggseg.formats::atlas_labels(atlas)),
      c("Caudate", "Putamen")
    )
  })

  it("refuses ids repeated across drawings", {
    first <- local_drawing('<path id="Caudate" d="M0,0 h10 v10 h-10 z"/>')
    second <- local_drawing('<path id="Caudate" d="M0,0 h10 v10 h-10 z"/>')
    expect_error(
      combine_schematic_svg(c(first, second), tempfile()),
      "share 1 id"
    )
  })

  it("needs two drawings, each on disk with a viewBox", {
    only <- local_drawing()
    expect_error(combine_schematic_svg(only, tempfile()), "at least two")
    expect_error(
      combine_schematic_svg(c(only, tempfile()), tempfile()),
      "Cannot find"
    )
    boxless <- withr::local_tempfile(fileext = ".svg")
    writeLines('<svg xmlns="http://www.w3.org/2000/svg"></svg>', boxless)
    expect_error(
      combine_schematic_svg(c(only, boxless), tempfile()),
      "viewBox"
    )
  })
})

describe("mirror_schematic_svg()", {
  it("flips the drawing and swaps its sides", {
    svg <- local_drawing(
      '<path id="putamen_right" data-structure="putamen" data-hemisphere="right" d="M10,10 h30 v40 h-30 z"/>',
      '<path id="brainstem_midline" data-structure="brainstem" data-hemisphere="midline" d="M60,10 h10 v10 h-10 z"/>'
    )
    path <- withr::local_tempfile(fileext = ".svg")
    expect_identical(mirror_schematic_svg(svg, path), path)

    root <- xml2::xml_root(xml2::read_xml(path))
    expect_identical(xml2::xml_attr(root, "viewBox"), "-100 0 100 100")
    expect_identical(xml2::xml_attr(root, "data-mirrored"), "true")
    expect_setequal(shape_ids(path), c("putamen_left", "brainstem_midline"))

    atlas <- create_schematic_from_svg(path)
    geom <- ggseg.formats::atlas_sf(atlas)
    putamen <- sf::st_bbox(geom[geom$label == "putamen_left", ])
    expect_equal(unname(putamen[c("xmin", "xmax")]), c(-40, -10))
    expect_identical(
      ggseg.formats::atlas_core(atlas)$hemi[
        ggseg.formats::atlas_core(atlas)$label == "putamen_left"
      ],
      "left"
    )
  })

  it("restores the original when mirrored twice", {
    svg <- local_drawing(
      '<path id="putamen_right" data-structure="putamen" data-hemisphere="right" d="M10,10 h30 v40 h-30 z"/>'
    )
    once <- mirror_schematic_svg(svg, withr::local_tempfile(fileext = ".svg"))
    twice <- mirror_schematic_svg(once, withr::local_tempfile(fileext = ".svg"))
    root <- xml2::xml_root(xml2::read_xml(twice))
    expect_true(is.na(xml2::xml_attr(root, "data-mirrored")))
    expect_identical(xml2::xml_attr(root, "viewBox"), "0 0 100 100")
    expect_identical(shape_ids(twice), "putamen_right")
  })

  it("is not stacked with drawings that are not mirrored", {
    svg <- local_drawing()
    mirrored <- mirror_schematic_svg(
      svg,
      withr::local_tempfile(fileext = ".svg")
    )
    expect_error(
      combine_schematic_svg(c(svg, mirrored), tempfile()),
      "data-mirrored"
    )
  })

  it("needs a drawing with a viewBox", {
    expect_error(mirror_schematic_svg(tempfile(), tempfile()), "Cannot find")
    boxless <- withr::local_tempfile(fileext = ".svg")
    writeLines('<svg xmlns="http://www.w3.org/2000/svg"></svg>', boxless)
    expect_error(mirror_schematic_svg(boxless, tempfile()), "viewBox")
  })
})
