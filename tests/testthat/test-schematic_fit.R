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
    cells <- schematic_voxel_cells(voxels, 3L, 0L, side_slice, "right", FALSE)
    expect_identical(unique(cells$idx), 3L)
    expect_identical(attr(cells, "size"), 10)
    expect_identical(range(cells$col), c(-5, 4))
    expect_identical(range(cells$row), c(-3, 3))
  })

  it("gives a region its siblings hide a patch of a projection", {
    voxels <- block_voxels()
    voxels$idx[voxels$x == 10] <- 3L
    cells <- schematic_voxel_cells(voxels, 1:3, 0L, side_slice, "right", FALSE)
    expect_setequal(unique(cells$idx), 1:3)
    # 70 cells and three regions of equal volume: a third each, bar rounding
    expect_identical(sum(cells$idx == 1L), 23L)
    expect_identical(sum(cells$idx == 2L), 23L)
    expect_identical(sum(cells$idx == 3L), 24L)
    # and the patches sit where the hidden regions are, not anywhere
    expect_lt(max(cells$col[cells$idx == 1L]), 0)
    expect_gt(min(cells$col[cells$idx == 2L]), -1)
  })

  it("leaves a slice alone, where a region off the plane is not there", {
    voxels <- block_voxels()
    voxels$idx[voxels$x == 10] <- 3L
    slice <- utils::modifyList(
      side_slice,
      list(structure_type = "slice", structure_at_mm = "x=10")
    )
    cells <- schematic_voxel_cells(voxels, 1:3, 0L, slice, "right", FALSE)
    expect_identical(unique(cells$idx), 3L)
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

  it("fits the other side into a mirrored slice", {
    slice <- utils::modifyList(
      side_slice,
      list(structure_type = "slice", structure_at_mm = "x=11")
    )
    left <- block_voxels()
    left$x <- -left$x
    cells <- schematic_voxel_cells(left, 1:2, 0L, slice, "left", TRUE)
    expect_false(is.null(cells))
    expect_identical(range(cells$col), c(-4, 5))
  })

  it("places the other side on its own half of a mirrored left-right view", {
    slice <- utils::modifyList(
      side_slice,
      list(plane = "axial", viewed_from = "superior", horizontal_axis = "mni_x")
    )
    right <- block_voxels()
    left <- right
    left$x <- -left$x
    drawn <- schematic_voxel_cells(right, 1:2, 0L, slice, "right", FALSE)
    mirrored <- schematic_voxel_cells(left, 1:2, 0L, slice, "left", TRUE)
    expect_true(all(drawn$col > 0))
    expect_true(all(mirrored$col < 0))
  })

  it("looks at the midline from the mirrored side", {
    slice <- utils::modifyList(side_slice, list(viewed_from = "lateral"))
    voxels <- structure(
      data.frame(idx = 1:2, x = c(1, -1), y = 0, z = 0),
      voxel_mm = 1
    )
    seen <- function(mirrored) {
      schematic_voxel_cells(voxels, 1:2, 0L, slice, "midline", mirrored)$idx
    }
    expect_identical(seen(FALSE), 1L)
    expect_identical(seen(TRUE), 2L)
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

describe("keep_without_emptying()", {
  it("refuses the cell that would leave a region with none", {
    owner <- c(1L, 1L, 2L)
    # both of region 1's cells wanted, then region 2's only one
    expect_identical(keep_without_emptying(owner, c(1L, 2L)), c(TRUE, FALSE))
    expect_identical(keep_without_emptying(owner, 3L), FALSE)
  })

  it("allows every cell when the holders can spare them", {
    owner <- c(1L, 1L, 1L, 2L, 2L)
    expect_identical(keep_without_emptying(owner, c(1L, 2L)), c(TRUE, TRUE))
  })
})

describe("grow_patch()", {
  it("grows a connected patch through the thickest cells, not a disc", {
    cells <- data.frame(
      col = c(1L, 2L, 3L, 4L, 5L, 3L, 3L),
      row = c(1L, 1L, 1L, 1L, 1L, 2L, 3L),
      n = c(1L, 1L, 5L, 1L, 1L, 4L, 3L)
    )
    got <- cells[grow_patch(cells, 3L), ]
    expect_identical(nrow(got), 3L)
    # it walks up the thick arm rather than taking the nearest cells by radius
    expect_setequal(paste(got$col, got$row), c("3 1", "3 2", "3 3"))
    touching <- as.matrix(stats::dist(
      got[c("col", "row")],
      method = "manhattan"
    ))
    diag(touching) <- Inf
    expect_true(all(apply(touching, 1, min) == 1))
  })

  it("stops when the footprint runs out", {
    cells <- data.frame(col = 1:2, row = 1L, n = 1L)
    expect_identical(grow_patch(cells, 10L), 1:2)
  })
})

describe("show_occluded_labels()", {
  it("sizes a patch by the region's share of the voxels", {
    all_cells <- data.frame(
      col = c(rep(1:10, 2), rep(1:10, each = 1)),
      row = 1L,
      idx = c(rep(1L, 10), rep(2L, 10), rep(2L, 10))
    )
    won <- data.frame(col = 1:10, row = 1L, idx = 1L)
    out <- show_occluded_labels(won, all_cells)
    # region 2 has twice the voxels of region 1, so two thirds of 10 cells
    expect_identical(sum(out$idx == 2L), 7L)
    expect_identical(sum(out$idx == 1L), 3L)
  })

  it("places the patch at the hidden region's centre of mass", {
    all_cells <- rbind(
      data.frame(col = 1:10, row = 1L, idx = 1L),
      data.frame(col = 8:9, row = 1L, idx = 2L)
    )
    won <- data.frame(col = 1:10, row = 1L, idx = 1L)
    out <- show_occluded_labels(won, all_cells)
    expect_true(all(out$col[out$idx == 2L] %in% 8:9))
  })

  it("never empties the region it carves the patch out of", {
    all_cells <- rbind(
      data.frame(col = 1:2, row = 1L, idx = 1L),
      data.frame(col = rep(1:2, 20), row = 1L, idx = 2L)
    )
    won <- data.frame(col = 1:2, row = 1L, idx = 1L)
    out <- show_occluded_labels(won, all_cells)
    expect_gte(sum(out$idx == 1L), 1L)
  })

  it("leaves a region no cell of the group covers alone", {
    all_cells <- rbind(
      data.frame(col = 1:5, row = 1L, idx = 1L),
      data.frame(col = 90:95, row = 1L, idx = 2L)
    )
    won <- data.frame(col = 1:5, row = 1L, idx = 1L)
    expect_identical(show_occluded_labels(won, all_cells), won)
  })
})

describe("smooth_voxel_cells()", {
  it("gives a stray cell its neighbours' label", {
    cells <- expand.grid(col = 1:8, row = 1:3)
    cells$idx <- ifelse(cells$col > 5, 2L, 1L)
    stray <- cells$col == 2 & cells$row == 2
    cells$idx[stray] <- 2L
    smoothed <- smooth_voxel_cells(cells)
    expect_identical(smoothed$idx[stray], 1L)
    expect_true(all(smoothed$idx[cells$col > 6] == 2L))
  })

  it("keeps a region too thin to win any vote", {
    cells <- expand.grid(col = 1:8, row = 1:8)
    cells$idx <- 1L
    thin <- cells$col %in% 4:5 & cells$row %in% 4:5
    cells$idx[thin] <- 2L
    expect_identical(smooth_voxel_cells(cells)$idx[thin], rep(2L, 4))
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

describe("partition_outline()", {
  it("keeps a region outbid on every face", {
    outline <- square(60, 40)
    regions <- sf::st_sf(
      label = c("big", "small"),
      geometry = sf::st_sfc(square(60, 40), square(5, 5))
    )
    parted <- partition_outline(outline, regions, 100, 6)
    expect_setequal(parted$label, c("big", "small"))
  })
})

describe("extend_ends()", {
  it("continues a line straight on at both ends", {
    line <- rbind(c(0, 0), c(1, 0), c(2, 0))
    expect_equal(extend_ends(line, 3), rbind(c(-3, 0), line, c(5, 0)))
  })
})

describe("split_closed_arc()", {
  it("halves a closed line and keeps an open one whole", {
    ring <- sf::st_linestring(rbind(
      c(0, 0),
      c(1, 0),
      c(1, 1),
      c(0, 1),
      c(0, 0)
    ))
    halves <- split_closed_arc(ring)
    expect_length(halves, 2)
    expect_equal(halves[[1]][1, ], c(X = 0, Y = 0))
    open <- sf::st_linestring(rbind(c(0, 0), c(1, 0)))
    expect_length(split_closed_arc(open), 1)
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
      c("fit:putamen:right", "fit:corpus-callosum:midline")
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
