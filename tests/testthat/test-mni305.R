reg_lines <- function(matrix_lines) {
  c("fsaverage", "1.000000", "1.000000", "0.150000", matrix_lines, "tkregister")
}

write_register <- function(matrix_lines) {
  path <- withr::local_tempfile(fileext = ".dat", .local_envir = parent.frame())
  writeLines(reg_lines(matrix_lines), path)
  path
}

real_register_lines <- c(
  "9.975314e-01 -7.324822e-03 1.760415e-02 9.570923e-01",
  "-1.296475e-02 -9.262221e-03 9.970638e-01 -1.781596e+01",
  "-1.459537e-02 -1.000945e+00 2.444772e-03 -1.854964e+01",
  "0 0 0 1"
)

describe("read_tkregister_matrix()", {
  it("reads the 4x4 out of a register.dat", {
    result <- read_tkregister_matrix(write_register(real_register_lines))

    expect_identical(dim(result), c(4L, 4L))
    expect_identical(result[4, ], c(0, 0, 0, 1))
    expect_equal(result[1, 1], 0.9975314, tolerance = 1e-7)
  })

  it("refuses a registration that is not a tkregister matrix", {
    path <- withr::local_tempfile(fileext = ".dat")
    writeLines(
      c("fsaverage", "1", "1", "0.15", real_register_lines, "ras2ras"),
      path
    )

    expect_error(read_tkregister_matrix(path), "not a tkregister matrix")
  })
})

describe("world_to_mni305()", {
  it("lands MNI152 world coordinates within millimetres of where they were", {
    # MNI152 and MNI305 describe the same population average, so the map
    # between them is near-identity. The measured displacement is ~4.4 mm.
    transform <- world_to_mni305(
      mni152_1mm_grid(),
      write_register(real_register_lines)
    )

    expect_identical(round(transform[1:3, 1:3]), diag(3))
    expect_lt(
      corner_displacement_mm(transform, mni152_1mm_grid()),
      mni152_max_shift_mm()
    )
  })

  it("picks the direction that is a plausible map, not the one that mirrors", {
    # Composed the other way round the registration flips y and z and lands
    # 312 mm out. Pinned because a determinant check would NOT catch it: a
    # double reflection has a positive determinant (+0.996 measured).
    grid <- mni152_1mm_grid()
    registration <- read_tkregister_matrix(
      write_register(real_register_lines)
    )
    wrong <- registration %*% scanner_to_tkreg(grid)

    expect_gt(det(wrong[1:3, 1:3]), 0)
    expect_false(identical(round(wrong[1:3, 1:3]), diag(3)))
    expect_gt(corner_displacement_mm(wrong, grid), 100)
    expect_false(is_plausible_mni305_map(wrong, grid))
  })

  it("converts the 2 mm grid too, which shares the 1 mm tkreg frame", {
    # An exact 2x decimation sharing the sform origin, so the registration
    # applies precisely -- measured at the same 4.4 mm as the 1 mm grid.
    two_mm <- list(
      vox2ras = rbind(
        c(-2, 0, 0, 90),
        c(0, 2, 0, -126),
        c(0, 0, 2, -72),
        c(0, 0, 0, 1)
      ),
      dim = c(91L, 109L, 91L)
    )

    transform <- world_to_mni305(two_mm, write_register(real_register_lines))

    expect_identical(round(transform[1:3, 1:3]), diag(3))
  })

  it("aborts rather than guessing on a volume that is already MNI305", {
    # A conformed 256^3 LIA volume is fsaverage's own frame, so asking to
    # bring it in FROM MNI152 is a mistake: both compositions land ~277 mm
    # out and neither is plausible.
    conformed <- list(
      vox2ras = rbind(
        c(-1, 0, 0, 128),
        c(0, 0, 1, -128),
        c(0, -1, 0, 128),
        c(0, 0, 0, 1)
      ),
      dim = c(256L, 256L, 256L)
    )

    expect_error(
      world_to_mni305(conformed, write_register(real_register_lines)),
      "Cannot establish the registration's direction"
    )
  })

  it("aborts on a right-handed volume rather than mirroring it", {
    # The one error class this ecosystem does not ship. Measured 187 mm.
    right_handed <- list(
      vox2ras = rbind(
        c(1, 0, 0, -90),
        c(0, 1, 0, -126),
        c(0, 0, 1, -72),
        c(0, 0, 0, 1)
      ),
      dim = c(182L, 218L, 182L)
    )

    expect_error(
      world_to_mni305(right_handed, write_register(real_register_lines)),
      "Cannot establish the registration's direction"
    )
  })

  it("aborts on an MNI152 grid whose field of view has been shifted", {
    # 30 mm off centre measures 33.2 mm, past the 10 mm bound.
    shifted <- list(
      vox2ras = rbind(
        c(-1, 0, 0, 90),
        c(0, 1, 0, -96),
        c(0, 0, 1, -72),
        c(0, 0, 0, 1)
      ),
      dim = c(182L, 218L, 182L)
    )

    expect_error(
      world_to_mni305(shifted, write_register(real_register_lines)),
      "Cannot establish the registration's direction"
    )
  })
})

describe("applying the transform", {
  it("moves mesh vertices and leaves the rest of the mesh alone", {
    transform <- world_to_mni305(
      mni152_1mm_grid(),
      write_register(real_register_lines)
    )
    mesh <- list(
      vertices = data.frame(x = c(0, 10), y = c(0, 10), z = c(0, 10)),
      faces = data.frame(i = 1, j = 2, k = 3)
    )

    moved <- mesh_to_mni305(mesh, transform)

    expect_identical(moved$faces, mesh$faces)
    expect_false(identical(moved$vertices, mesh$vertices))
    # Near-identity, so nothing should travel far.
    shift <- as.matrix(moved$vertices) - as.matrix(mesh$vertices)
    expect_lt(max(sqrt(rowSums(shift^2))), mni152_max_shift_mm())
  })

  it("moves a coordinate matrix and keeps its shape", {
    transform <- world_to_mni305(
      mni152_1mm_grid(),
      write_register(real_register_lines)
    )
    coords <- matrix(
      c(0, 10, 0, 10, 0, 10),
      ncol = 3,
      dimnames = list(NULL, c("x", "y", "z"))
    )

    moved <- coords_to_mni305(coords, transform)

    expect_identical(dim(moved), dim(coords))
    expect_identical(colnames(moved), colnames(coords))
    expect_lt(max(abs(moved - coords)), mni152_max_shift_mm())
  })

  it("is a no-op without a transform", {
    expect_null(mesh_to_mni305(NULL, diag(4)))
    expect_identical(
      coords_to_mni305(matrix(1:3, ncol = 3), NULL),
      matrix(1:3, ncol = 3)
    )
  })
})


describe("resolve_anatomical_space()", {
  it("records nothing when the space is not declared", {
    expect_identical(
      resolve_anatomical_space(NULL),
      list(transform = NULL, space = NULL)
    )
  })

  it("records mni305 without touching the coordinates", {
    # Already where everything is being brought to, so there is nothing to do
    # but say so -- and no reference volume is needed to say it.
    expect_identical(
      resolve_anatomical_space("mni305"),
      list(transform = NULL, space = "mni305")
    )
  })

  it("refuses an mni152 build with no volume to compose against", {
    expect_error(
      resolve_anatomical_space("mni152"),
      "without a readable reference volume"
    )
  })

  it("refuses a space outside the vocabulary", {
    expect_error(resolve_anatomical_space("talairach"), "anatomical_space")
  })
})


describe("centerlines_to_mni305()", {
  it("moves points and rotates tangents without translating them", {
    # A tangent is a direction: translating one corrupts it, and
    # tract_color = "orientation" reads them as unit vectors.
    transform <- world_to_mni305(
      mni152_1mm_grid(),
      write_register(real_register_lines)
    )
    unit <- matrix(
      c(1, 0, 0, 0, 1, 0),
      ncol = 3,
      byrow = TRUE,
      dimnames = list(NULL, c("x", "y", "z"))
    )
    df <- data.frame(label = c("a", "b"))
    df$points <- list(unit, unit)
    df$tangents <- list(unit, unit)

    result <- centerlines_to_mni305(df, transform)

    # Points pick up the translation; tangents keep unit length.
    expect_false(identical(result$points[[1]], unit))
    expect_equal(
      sqrt(rowSums(result$tangents[[1]]^2)),
      c(1, 1),
      tolerance = 1e-8
    )
    # And the rotation is near-identity, so a tangent barely turns.
    expect_lt(max(abs(result$tangents[[1]] - unit)), 0.05)
  })

  it("is a no-op without a transform", {
    df <- data.frame(label = "a")
    df$points <- list(matrix(1:3, ncol = 3))

    expect_identical(centerlines_to_mni305(df, NULL), df)
  })
})
