skip_if_not_installed("xml2")

local_structures <- function(..., env = parent.frame()) {
  path <- withr::local_tempfile(fileext = ".svg", .local_envir = env)
  writeLines(
    c(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">',
      '<g id="context"><path id="context_brain" data-structure="brain" d="M0,0 h100 v100 h-100 z"/></g>',
      ...,
      "</svg>"
    ),
    path
  )
  path
}

shape <- function(id, structure, hemisphere, x) {
  sprintf(
    '<path id="%s" data-structure="%s" data-hemisphere="%s" fill="#123456" d="M%d,10 h10 v10 h-10 z"/>',
    id,
    structure,
    hemisphere,
    x
  )
}

aseg_like <- data.frame(
  structure = c("putamen", "putamen", "brainstem"),
  hemisphere = c("left", "right", NA),
  label = c("Left-Putamen", "Right-Putamen", "Brain-Stem")
)

describe("relabel_schematic_svg()", {
  it("names each structure and side after its atlas label", {
    svg <- local_structures(
      shape("putamen_left", "putamen", "left", 0),
      shape("putamen_right", "putamen", "right", 20),
      shape("brainstem_midline", "brainstem", "midline", 40)
    )
    path <- withr::local_tempfile(fileext = ".svg")
    expect_identical(relabel_schematic_svg(svg, path, aseg_like), path)

    atlas <- create_schematic_from_svg(path, labels = aseg_like$label)
    expect_setequal(ggseg.formats::atlas_labels(atlas), aseg_like$label)
  })

  it("makes one region of a structure drawn in parts", {
    svg <- local_structures(
      shape("Putamen-anterior", "putamen", "right", 0),
      shape("Putamen-posterior", "putamen", "right", 10)
    )
    path <- withr::local_tempfile(fileext = ".svg")
    relabel_schematic_svg(svg, path, aseg_like)

    doc <- xml2::read_xml(path)
    group <- xml2::xml_find_all(doc, "//*[@id = 'Right-Putamen']")
    expect_length(group, 1L)
    expect_identical(
      xml2::xml_attr(xml2::xml_children(group[[1]]), "data-part"),
      c("Putamen-anterior", "Putamen-posterior")
    )

    atlas <- create_schematic_from_svg(path)
    geom <- ggseg.formats::atlas_sf(atlas)
    expect_identical(ggseg.formats::atlas_labels(atlas), "Right-Putamen")
    expect_equal(
      sum(as.numeric(sf::st_area(geom[geom$label == "Right-Putamen", ]))),
      200
    )
  })

  it("leaves context and unmentioned structures alone", {
    svg <- local_structures(
      shape("putamen_right", "putamen", "right", 0),
      shape("claustrum_right", "claustrum", "right", 20)
    )
    path <- withr::local_tempfile(fileext = ".svg")
    expect_message(
      relabel_schematic_svg(svg, path, aseg_like),
      "claustrum \\(right\\)"
    )

    ids <- xml2::xml_attr(
      xml2::xml_find_all(xml2::read_xml(path), "//*[@id]"),
      "id"
    )
    expect_setequal(
      ids,
      c("context", "context_brain", "Right-Putamen", "claustrum_right")
    )
  })

  it("makes one region of several structures given one label", {
    svg <- local_structures(
      shape("hypothalamus_right", "hypothalamus", "right", 0),
      shape("substantia-nigra_right", "substantia-nigra", "right", 20)
    )
    path <- withr::local_tempfile(fileext = ".svg")
    relabel_schematic_svg(
      svg,
      path,
      data.frame(
        structure = c("hypothalamus", "substantia-nigra"),
        label = "Right-VentralDC"
      )
    )
    group <- xml2::xml_find_all(
      xml2::read_xml(path),
      "//*[@id = 'Right-VentralDC']"
    )
    expect_length(group, 1L)
    expect_length(xml2::xml_children(group[[1]]), 2L)
  })

  it("matches any side when no hemisphere is given", {
    svg <- local_structures(shape("putamen_right", "putamen", "right", 0))
    path <- withr::local_tempfile(fileext = ".svg")
    relabel_schematic_svg(
      svg,
      path,
      data.frame(structure = "putamen", label = "Putamen")
    )
    expect_length(
      xml2::xml_find_all(xml2::read_xml(path), "//*[@id = 'Putamen']"),
      1L
    )
  })

  it("aborts when nothing matches", {
    svg <- local_structures(shape("caudate_right", "caudate", "right", 0))
    expect_error(
      relabel_schematic_svg(svg, tempfile(), aseg_like),
      "Structures drawn"
    )
  })

  it("aborts when a shape matches two labels", {
    svg <- local_structures(shape("putamen_right", "putamen", "right", 0))
    labels <- data.frame(
      structure = c("putamen", "putamen"),
      label = c("Putamen", "Right-Putamen")
    )
    expect_error(
      relabel_schematic_svg(svg, tempfile(), labels),
      "more than one row"
    )
  })

  it("validates its inputs", {
    expect_error(
      relabel_schematic_svg(tempfile(), tempfile(), aseg_like),
      "Cannot find"
    )
    svg <- local_structures(shape("putamen_right", "putamen", "right", 0))
    expect_error(
      relabel_schematic_svg(svg, tempfile(), data.frame(structure = "x")),
      "must be a data frame"
    )
  })
})
