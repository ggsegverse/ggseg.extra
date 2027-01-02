skip_if_not_installed("xml2")

local_side_drawing <- function(
  ...,
  context_side = "any",
  env = parent.frame()
) {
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
        sprintf(' data-hemisphere="%s"', context_side),
        ' d="M60,40 h20 v40 h-20 z"/></g>'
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

  it("takes a list of tables", {
    views <- list(
      data.frame(name = "axial_1", type = "axial", start = 1, end = 5),
      schematic_views("medial", "x")
    )
    split <- split_schematic_views(views)
    expect_identical(split$schematic$name, "medial")
    expect_identical(split$given, c("axial_1", "medial"))
  })

  it("refuses two views with one name", {
    views <- list(
      data.frame(name = "medial", type = "axial", start = 1, end = 5),
      schematic_views("medial", "x")
    )
    expect_error(split_schematic_views(views), "own name")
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

  it("leaves out labels the core does not have", {
    labels <- schematic_label_table(colortable, core[-3, ])
    expect_false("Brain-Stem" %in% labels$label)
  })

  it("puts a label with no side on the midline", {
    sideless <- core
    sideless$hemi[3] <- NA
    labels <- schematic_label_table(colortable, sideless)
    expect_identical(labels$hemisphere[labels$label == "Brain-Stem"], "midline")
  })

  it("explains what to add when no label names a structure", {
    local_mocked_bindings(
      schematic_structure_for_id = function(idx) rep(NA_character_, length(idx))
    )
    bare <- colortable[, c("idx", "label")]
    expect_error(schematic_label_table(bare, core), "schematic")
  })
})

describe("schematic_structures()", {
  it("takes the schematic column as given", {
    expect_identical(
      schematic_structures(colortable),
      c("putamen", "putamen", "brainstem")
    )
  })

  it("matches only FreeSurfer's own names by label number", {
    local_mocked_bindings(
      schematic_structure_for_id = function(idx) {
        c("10" = "thalamus", "49" = "thalamus")[as.character(idx)]
      }
    )
    table <- data.frame(
      idx = c(10L, 49L, 10L),
      label = c("Left-Thalamus-Proper", "Right-Thalamus", "lh_nucleus")
    )
    expect_identical(
      unname(schematic_structures(table)),
      c("thalamus", "thalamus", NA)
    )
  })

  it("refuses an atlas numbered its own way with nothing to go on", {
    table <- data.frame(idx = c(10L, 49L), label = c("nuc_a", "nuc_b"))
    expect_error(schematic_structures(table), "schematic")
  })

  it("refuses structure names that are not single words", {
    table <- colortable
    table$schematic[1] <- "lateral ventricle"
    expect_error(schematic_structures(table), "single words")
  })
})

describe("is_freesurfer_label()", {
  it("knows FreeSurfer's names for its label numbers", {
    expect_identical(
      is_freesurfer_label(
        c(12L, 10L, 251L, 12L, 99999L),
        c(
          "Left-Putamen",
          "Left-Thalamus-Proper",
          "CC_Posterior",
          "putamen",
          "x"
        )
      ),
      c(TRUE, TRUE, TRUE, FALSE, FALSE)
    )
  })
})

describe("schematic_structure_for_id()", {
  it("reads the structures the templates draw for each number", {
    skip_if_not_installed("ggseg.schematics")
    expect_identical(
      schematic_structure_for_id(c(12L, 51L, 44L, 4L, 251L, 16L, 99999L)),
      c(
        "putamen",
        "putamen",
        "inferior-lateral-ventricle",
        "lateral-ventricle",
        "corpus-callosum",
        "brainstem",
        NA
      )
    )
  })
})

describe("schematic_occluder_idx()", {
  it("finds the labels drawn in front of a structure, on its side", {
    slice <- list(
      regions = data.frame(
        structure = c("caudate", "putamen"),
        behind = c("putamen", NA)
      )
    )
    labels <- data.frame(
      structure = c("putamen", "putamen", "caudate"),
      hemisphere = c("left", "right", "right"),
      idx = c(12L, 51L, 50L)
    )
    group <- labels[labels$structure == "caudate", ]
    expect_identical(schematic_occluder_idx(slice, group, labels), 51L)
    group <- labels[labels$idx == 51L, ]
    expect_identical(schematic_occluder_idx(slice, group, labels), integer())
  })
})

describe("schematic_drawing_metadata()", {
  it("reads a template's plane, scale and drawing order", {
    skip_if_not_installed("ggseg.schematics")
    doc <- xml2::read_xml(schematic_drawing_paths("basal-ganglia_medial"))
    slice <- schematic_drawing_metadata(doc)
    expect_identical(slice$plane, "sagittal")
    expect_identical(slice$viewed_from, "medial")
    expect_identical(slice$svg_units_per_mm, 10L)
    expect_contains(slice$regions$structure, c("caudate", "putamen"))
  })

  it("has nothing to say about a drawing that is not a template", {
    doc <- xml2::read_xml(local_side_drawing())
    expect_null(schematic_drawing_metadata(doc))
  })
})

describe("check_schematic_drawings()", {
  it("resolves every drawing before anything is built", {
    expect_null(check_schematic_drawings(NULL))
    views <- schematic_views("a", local_side_drawing())
    expect_identical(check_schematic_drawings(views), views)
    skip_if_not_installed("ggseg.schematics")
    expect_error(
      check_schematic_drawings(schematic_views("a", "no-such-drawing")),
      "Unknown"
    )
  })
})

describe("svg_units_per_mm()", {
  it("reads a drawing's scale, or takes the templates' 10", {
    expect_identical(svg_units_per_mm(local_side_drawing()), 10)
    drawing <- local_side_drawing()
    doc <- xml2::read_xml(drawing)
    xml2::xml_set_attr(xml2::xml_root(doc), "data-units-per-mm", "2")
    xml2::write_xml(doc, drawing)
    expect_identical(svg_units_per_mm(drawing), 2)
  })
})

describe("report_undrawn_labels()", {
  it("keeps labels no view draws and names them", {
    components <- list(core = data.frame(label = c("a", "b")))
    drawn <- data.frame(label = "a")
    expect_message(
      kept <- report_undrawn_labels(components, drawn),
      "drawn in no view"
    )
    expect_identical(kept, components)
    expect_no_message(report_undrawn_labels(
      components,
      data.frame(label = c("a", "b"))
    ))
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

  it("leaves a drawing alone when only its grey context matches a label", {
    svg <- local_side_drawing(
      part("Right-Putamen", "putamen", "right", 0),
      context_side = "midline"
    )
    labels <- schematic_label_table(colortable, core)
    expect_identical(schematic_relabel_for_atlas(svg, labels, FALSE), svg)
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
    expect_false(any(c("putamen_right", "fit:putamen:right") %in% ids))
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
    expect_equal(unname(right["xmax"] - right["xmin"]), 2)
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
    expect_error(
      reject_schematic_views(list(schematic_views("a", "x")), "create_x"),
      "cannot draw schematic views"
    )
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
