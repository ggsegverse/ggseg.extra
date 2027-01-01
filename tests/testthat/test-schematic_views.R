skip_if_not_installed("xml2")

local_side_drawing <- function(..., env = parent.frame()) {
  path <- withr::local_tempfile(fileext = ".svg", .local_envir = env)
  writeLines(
    c(
      paste0(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-100 -100 200 200"',
        ' data-plane="sagittal" data-viewed-from="medial">'
      ),
      paste0(
        '<g id="context"><path id="context_brain" data-structure="brain"',
        ' data-hemisphere="any" d="M-90,-90 h180 v180 h-180 z"/>',
        '<path id="context_brainstem" data-structure="brainstem"',
        ' data-hemisphere="any" d="M60,40 h20 v40 h-20 z"/></g>'
      ),
      ...,
      "</svg>"
    ),
    path
  )
  path
}

part <- function(id, structure, hemisphere, x) {
  sprintf(
    paste0(
      '<path id="%s" data-structure="%s" data-hemisphere="%s"',
      ' fill="#123456" d="M%d,-20 h20 v20 h-20 z"/>'
    ),
    id,
    structure,
    hemisphere,
    x
  )
}

colortable <- data.frame(
  idx = c(12L, 51L, 16L),
  label = c("Left-Putamen", "Right-Putamen", "Brain-Stem"),
  schematic = c("putamen", "putamen", "brainstem")
)
core <- data.frame(
  hemi = c("left", "right", "midline"),
  label = colortable$label
)

describe("schematic_views()", {
  it("builds schematic rows of a views table", {
    views <- schematic_views(
      name = c("left_medial", "superior"),
      drawing = list("basal-ganglia_medial", c("a", "b")),
      hemisphere = c("left", NA)
    )
    expect_identical(names(views), c("name", "type", "drawing", "hemisphere"))
    expect_identical(views$type, c("schematic", "schematic"))
    expect_identical(views$drawing[[2]], c("a", "b"))
    expect_identical(views$hemisphere, c("left", NA))
  })

  it("validates its inputs", {
    expect_error(schematic_views(1, "a"), "view names")
    expect_error(schematic_views(c("a", "b"), "x"), "one entry per view")
    expect_error(schematic_views("a", list(1)), "must be character")
    expect_error(schematic_views("a", "x", "middle"), "must be")
  })
})

describe("split_schematic_views()", {
  it("separates schematic rows from projection rows", {
    projection <- data.frame(
      name = "axial_1",
      type = "axial",
      start = 1,
      end = 5
    )
    schematic <- schematic_views("medial", "x")
    views <- rbind(
      cbind(projection, drawing = NA, hemisphere = NA),
      cbind(schematic, start = NA, end = NA)
    )
    split <- split_schematic_views(views)
    expect_identical(split$projection$name, "axial_1")
    expect_false("drawing" %in% names(split$projection))
    expect_identical(split$schematic$name, "medial")
    expect_identical(split$given, c("axial_1", "medial"))
  })

  it("passes a table without types through as projections", {
    expect_null(split_schematic_views(NULL)$schematic)
    expect_null(split_schematic_views(NULL)$projection)
  })
})

describe("schematic_label_table()", {
  it("pairs each label with its structure and side", {
    labels <- schematic_label_table(colortable, core)
    expect_identical(labels$structure, c("putamen", "putamen", "brainstem"))
    expect_identical(labels$hemisphere, c("left", "right", "midline"))
  })

  it("explains what to add when no label names a structure", {
    local_mocked_bindings(
      schematic_structure_for_id = function(idx) rep(NA_character_, length(idx))
    )
    bare <- colortable[, c("idx", "label")]
    expect_error(schematic_label_table(bare, core), "schematic")
  })
})

describe("schematic_relabel_for_atlas()", {
  it("keeps shapes already named with an atlas label", {
    svg <- local_side_drawing(part("Right-Putamen", "putamen", "right", 0))
    expect_identical(
      schematic_relabel_for_atlas(
        svg,
        schematic_label_table(colortable, core),
        FALSE
      ),
      svg
    )
  })

  it("does not take grey context for a drawn structure", {
    svg <- local_side_drawing(part("putamen_right", "putamen", "right", 0))
    out <- schematic_relabel_for_atlas(
      svg,
      schematic_label_table(colortable, core),
      FALSE
    )
    ids <- xml2::xml_attr(
      xml2::xml_find_all(xml2::read_xml(out), "//*[@id]"),
      "id"
    )
    expect_contains(ids, c("Right-Putamen", "context_brainstem"))
    expect_false("Brain-Stem" %in% ids)
  })

  it("leaves a structure unlabelled when several labels share it", {
    svg <- local_side_drawing(part("putamen_right", "putamen", "right", 0))
    labels <- data.frame(
      structure = "putamen",
      label = c("Putamen-front", "Putamen-back"),
      hemisphere = "right"
    )
    expect_message(
      out <- schematic_relabel_for_atlas(svg, labels, FALSE),
      "putamen right"
    )
    expect_identical(out, svg)
  })
})

describe("schematic_relabel_for_atlas() fitting", {
  it("fits several labels of one structure into its outline", {
    local_mocked_bindings(
      schematic_drawing_metadata = function(doc) {
        list(
          plane = "sagittal",
          structure_type = "projection",
          viewed_from = "medial",
          svg_units_per_mm = 10,
          horizontal_axis = "mni_y",
          h_scale = 10,
          h_offset = 0,
          vertical_axis = "mni_z",
          v_scale = -10,
          v_offset = 0,
          regions = data.frame(structure = "putamen", behind = NA)
        )
      }
    )
    svg <- local_side_drawing(part("putamen_right", "putamen", "right", 0))
    grid <- expand.grid(
      x = 10,
      y = seq(0.2, 1.8, by = 0.4),
      z = seq(0.2, 1.8, by = 0.4)
    )
    voxels <- structure(
      data.frame(idx = ifelse(grid$y < 1, 1L, 2L), grid),
      voxel_mm = 0.4
    )
    labels <- data.frame(
      structure = "putamen",
      label = c("Putamen-back", "Putamen-front"),
      hemisphere = "right",
      idx = 1:2
    )

    out <- schematic_relabel_for_atlas(svg, labels, FALSE, voxels)
    regions <- read_svg_regions(out, labels$label)
    regions <- regions[!regions$context, ]
    expect_setequal(regions$label, labels$label)
    expect_equal(sum(as.numeric(sf::st_area(regions))), 400)
    ids <- xml2::xml_attr(
      xml2::xml_find_all(xml2::read_xml(out), "//*[@id]"),
      "id"
    )
    expect_false(any(c("putamen_right", "fit-putamen-right") %in% ids))
  })
})

describe("schematic_view_geometry()", {
  it("draws each view, mirroring and stacking its drawings", {
    putamen <- local_side_drawing(part("putamen_right", "putamen", "right", 0))
    brainstem <- local_side_drawing(
      part("brainstem_midline", "brainstem", "midline", 40)
    )
    views <- schematic_views(
      name = c("left_medial", "right_medial", "midline"),
      drawing = list(putamen, putamen, c(putamen, brainstem)),
      hemisphere = c("left", NA, NA)
    )
    geom <- schematic_view_geometry(views, colortable, core, FALSE)

    drawn <- geom[!grepl("^context", geom$label), ]
    expect_setequal(
      paste(drawn$view, drawn$label),
      c(
        "left_medial Left-Putamen",
        "right_medial Right-Putamen",
        "midline Right-Putamen",
        "midline Brain-Stem"
      )
    )
    left <- sf::st_bbox(drawn[drawn$view == "left_medial", ])
    right <- sf::st_bbox(drawn[drawn$view == "right_medial", ])
    expect_equal(unname(left["xmin"]), -unname(right["xmax"]))
  })
})

describe("schematic_drawing_paths()", {
  it("keeps paths to files and names unknown drawings", {
    svg <- local_side_drawing()
    expect_identical(schematic_drawing_paths(svg), svg)
    skip_if_not_installed("ggseg.schematics")
    expect_error(schematic_drawing_paths("no-such-drawing"), "Unknown")
  })
})

describe("bind_views()", {
  it("stacks projection and schematic tables", {
    projection <- data.frame(
      name = c("axial_1", "axial_2"),
      type = "axial",
      start = c(1, 6),
      end = c(5, 10)
    )
    views <- bind_views(list(projection, schematic_views("medial", "x")))
    expect_identical(views$name, c("axial_1", "axial_2", "medial"))
    expect_identical(views$start, c(1, 6, NA))
    expect_identical(views$drawing[[3]], "x")
    expect_null(views$drawing[[1]])

    split <- split_schematic_views(views)
    expect_identical(split$projection$name, c("axial_1", "axial_2"))
    expect_identical(split$schematic$name, "medial")
  })
})

describe("reject_schematic_views()", {
  it("refuses schematic rows and passes the rest", {
    expect_error(
      reject_schematic_views(schematic_views("a", "x"), "create_x"),
      "cannot draw schematic views"
    )
    expect_null(reject_schematic_views(NULL, "create_x"))
  })
})

describe("order_views_as_given()", {
  it("follows the views table, then any view it did not name", {
    atlas <- ggseg.formats::aseg()
    views <- ggseg.formats::atlas_views(atlas)
    reordered <- order_views_as_given(atlas, rev(views[-1]))
    expect_identical(
      ggseg.formats::atlas_views(reordered),
      c(rev(views[-1]), views[1])
    )
  })
})
