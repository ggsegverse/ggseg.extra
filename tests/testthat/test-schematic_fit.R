block_voxels <- function() {
  grid <- expand.grid(x = 10:12, y = -5:4, z = -3:3)
  structure(
    data.frame(idx = ifelse(grid$y < 0, 1L, 2L), grid),
    voxel_mm = 1
  )
}

side_slice <- list(
  drawing = "block",
  plane = "sagittal",
  structure_type = "projection",
  structure_at_mm = "x>0",
  viewed_from = "medial",
  svg_units_per_mm = 10,
  horizontal_axis = "mni_y",
  h_scale = 10,
  h_offset = 0,
  vertical_axis = "mni_z",
  v_scale = -10,
  v_offset = 0,
  regions = data.frame(structure = "block", behind = NA)
)

block_group <- data.frame(label = c("back", "front"), idx = 1:2)

square <- function(half_width, half_height) {
  sf::st_polygon(list(rbind(
    c(-half_width, -half_height),
    c(half_width, -half_height),
    c(half_width, half_height),
    c(-half_width, half_height),
    c(-half_width, -half_height)
  )))
}

describe("nearest_is_high()", {
  it("looks from the side a drawing is viewed from", {
    expect_true(nearest_is_high("lateral", "right"))
    expect_false(nearest_is_high("lateral", "left"))
    expect_false(nearest_is_high("medial", "right"))
    expect_true(nearest_is_high("medial", "left"))
    expect_false(nearest_is_high("medial", "midline"))
    expect_true(nearest_is_high("superior", "right"))
    expect_false(nearest_is_high("posterior", "left"))
    expect_error(nearest_is_high("above", "right"), "Unknown viewing side")
  })
})

describe("schematic_voxel_cells()", {
  it("keeps the voxel nearest the viewer in each cell", {
    voxels <- block_voxels()
    voxels$idx[voxels$x == 10] <- 3L
    cells <- schematic_voxel_cells(voxels, 1:3, 0L, side_slice, "right", FALSE)
    expect_identical(unique(cells$idx), 3L)
    expect_identical(attr(cells, "size"), 10)
    expect_identical(range(cells$col), c(-5, 4))
    expect_identical(range(cells$row), c(-3, 3))
  })

  it("hides cells a structure in front wins", {
    voxels <- block_voxels()
    voxels$idx[voxels$x == 10 & voxels$y < 0] <- 9L
    cells <- schematic_voxel_cells(voxels, 1:2, 9L, side_slice, "right", FALSE)
    expect_identical(unique(cells$idx), 2L)
  })

  it("flips the horizontal axis of a mirrored drawing", {
    cells <- schematic_voxel_cells(
      block_voxels(),
      1:2,
      0L,
      side_slice,
      "left",
      TRUE
    )
    expect_identical(range(cells$col), c(-4, 5))
    expect_true(all(cells$idx[cells$col > 0] == 1L))
  })

  it("keeps only the voxels near a slice's plane", {
    slice <- utils::modifyList(
      side_slice,
      list(structure_type = "slice", structure_at_mm = "x=11")
    )
    voxels <- block_voxels()
    voxels$x <- voxels$x * 10
    expect_null(schematic_voxel_cells(voxels, 1:2, 0L, slice, "right", FALSE))
  })
})

describe("smooth_voxel_cells()", {
  it("gives a lone cell its neighbours' label", {
    cells <- expand.grid(col = 1:3, row = 1:3)
    cells$idx <- 1L
    cells$idx[5] <- 2L
    expect_identical(unique(smooth_voxel_cells(cells)$idx), 1L)
  })
})

describe("fit_schematic_structure()", {
  it("splits an outline where the atlas splits the structure", {
    fitted <- fit_schematic_structure(
      square(60, 40),
      block_voxels(),
      block_group,
      integer(),
      side_slice,
      "right",
      FALSE
    )
    expect_setequal(fitted$label, c("back", "front"))
    expect_equal(sum(as.numeric(sf::st_area(fitted))), 120 * 80)
    centres <- sf::st_coordinates(sf::st_centroid(sf::st_geometry(fitted)))
    expect_lt(centres[fitted$label == "back", 1], 0)
    expect_gt(centres[fitted$label == "front", 1], 0)
  })

  it("moves a region that misses the outline into it", {
    voxels <- block_voxels()
    voxels$y[voxels$idx == 1L] <- voxels$y[voxels$idx == 1L] - 30
    fitted <- fit_schematic_structure(
      square(60, 40),
      voxels,
      block_group,
      integer(),
      side_slice,
      "right",
      FALSE
    )
    expect_setequal(fitted$label, c("back", "front"))
  })

  it("returns the whole outline for a single label", {
    voxels <- block_voxels()
    voxels$idx <- 1L
    fitted <- fit_schematic_structure(
      square(60, 40),
      voxels,
      block_group,
      integer(),
      side_slice,
      "right",
      FALSE
    )
    expect_identical(fitted$label, "back")
  })
})

describe("fit_arc()", {
  it("smooths a staircase and keeps its ends", {
    steps <- cbind(rep(0:20, each = 2)[-1], rep(0:20, each = 2)[-42])
    fitted <- fit_arc(steps, spacing = 10)
    expect_equal(fitted[1, ], steps[1, ], ignore_attr = TRUE)
    expect_equal(
      fitted[nrow(fitted), ],
      steps[nrow(steps), ],
      ignore_attr = TRUE
    )
    expect_lt(nrow(fitted), nrow(steps))
  })

  it("leaves a line too short to fit as it is", {
    short <- rbind(c(0, 0), c(1, 1), c(2, 0))
    expect_identical(fit_arc_curve(short, 10), short)
  })
})

describe("local_path_data()", {
  it("writes page coordinates in a node's own frame", {
    d <- local_path_data(square(1, 2), diag(3))
    expect_identical(d, "M-1,2 L1,2 1,-2 -1,-2 Z")
    mirrored <- local_path_data(square(1, 2), diag(c(-1, 1, 1)))
    expect_identical(mirrored, "M1,2 L-1,2 -1,-2 1,-2 Z")
  })
})

describe("fitted_placeholders()", {
  it("names a placeholder for each fitted structure and side", {
    placeholders <- fitted_placeholders(c(
      "putamen right",
      "corpus-callosum midline"
    ))
    expect_identical(
      placeholders$label,
      c("fit-putamen-right", "fit-corpus-callosum-midline")
    )
    expect_identical(nrow(fitted_placeholders(NULL)), 0L)
  })
})

describe("schematic_volume_voxels()", {
  it("needs the volume's space", {
    expect_null(schematic_volume_voxels("any.nii.gz", 1L, NULL))
  })

  it("places labelled voxels in MNI152 millimetres", {
    skip_if_not_installed("RNifti")
    volume <- array(0L, c(4, 4, 4))
    volume[2, 3, 4] <- 7L
    path <- withr::local_tempfile(fileext = ".nii.gz")
    image <- RNifti::asNifti(volume)
    RNifti::sform(image) <- structure(
      rbind(c(2, 0, 0, -4), c(0, 2, 0, -4), c(0, 0, 2, -4), c(0, 0, 0, 1)),
      code = 4L
    )
    RNifti::writeNifti(image, path)
    voxels <- schematic_volume_voxels(path, 7L, "mni152")
    expect_identical(voxels$idx, 7L)
    expect_equal(c(voxels$x, voxels$y, voxels$z), c(-2, 0, 2))
    expect_equal(attr(voxels, "voxel_mm"), 2)
  })
})
