describe("tract_centerline_from_points", {
  it("returns NULL for too few points", {
    expect_null(
      tract_centerline_from_points(matrix(rnorm(30), ncol = 3), n_points = 10)
    )
  })

  it("orders a straight point cloud into a centerline along its length", {
    t <- seq(0, 1, length.out = 300)
    line <- cbind(x = t * 100, y = 0, z = 0)
    cl <- tract_centerline_from_points(line, n_points = 20L)

    expect_identical(dim(cl), c(20L, 3L))
    # endpoints sit at the ends of the line (order may be reversed)
    xends <- sort(c(cl[1, 1], cl[20, 1]))
    expect_lt(xends[1], 5) # one end near x = 0
    expect_gt(xends[2], 95) # other end near x = 100
  })

  it("resamples roughly uniformly along arc length", {
    t <- seq(0, 1, length.out = 300)
    line <- cbind(t * 100, 0, 0)
    cl <- tract_centerline_from_points(line, n_points = 20L)
    seg <- sqrt(rowSums(diff(cl)^2))
    expect_lt(stats::sd(seg) / mean(seg), 0.1)
  })

  it("follows a curved (quarter-circle) tract", {
    a <- seq(0, pi / 2, length.out = 300)
    arc <- cbind(x = cos(a) * 50, y = 0, z = sin(a) * 50)
    cl <- tract_centerline_from_points(arc, n_points = 30L)
    # both arc endpoints are matched by some centerline endpoint
    ends <- rbind(cl[1, ], cl[30, ])
    d0 <- min(sqrt(rowSums(sweep(ends, 2, arc[1, ])^2)))
    d1 <- min(sqrt(rowSums(sweep(ends, 2, arc[nrow(arc), ])^2)))
    expect_lt(d0, 8)
    expect_lt(d1, 8)
  })
})

describe("create_tract_from_volume argument forwarding", {
  it("passes n_points and coord_space on to the tractography builder", {
    cap <- new.env()
    local_mocked_bindings(
      create_tract_from_tractography = function(...) {
        cap$args <- list(...)
        invisible(NULL)
      }
    )

    arr <- array(0L, dim = c(40L, 40L, 40L))
    for (i in 5:35) {
      arr[i, i, 20L] <- 1L
    }
    vol <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(RNifti::asNifti(arr), vol)

    lut <- data.frame(idx = 1L, label = "tract_a", R = 1L, G = 2L, B = 3L)

    create_tract_from_volume(
      input_volume = vol,
      input_lut = lut,
      n_points = 17L,
      steps = 1
    )

    expect_identical(cap$args$tube_opts$n_points, 17L)
    expect_identical(cap$args$coord_space, "mm")
  })

  it("lets an explicit tube_opts n_points win", {
    cap <- new.env()
    local_mocked_bindings(
      create_tract_from_tractography = function(...) {
        cap$args <- list(...)
        invisible(NULL)
      }
    )

    arr <- array(0L, dim = c(40L, 40L, 40L))
    for (i in 5:35) {
      arr[i, i, 20L] <- 1L
    }
    vol <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(RNifti::asNifti(arr), vol)

    lut <- data.frame(idx = 1L, label = "tract_a", R = 1L, G = 2L, B = 3L)

    create_tract_from_volume(
      input_volume = vol,
      input_lut = lut,
      n_points = 17L,
      tube_opts = list(n_points = 99L),
      steps = 1
    )

    expect_identical(cap$args$tube_opts$n_points, 99L)
  })
})

describe("create_tract_from_volume segmentation check", {
  it("aborts before reading the volume when 2D steps lack a segmentation", {
    expect_error(
      create_tract_from_volume(
        input_volume = "never_read.nii.gz",
        input_lut = data.frame(idx = 1L, label = "tract_a")
      ),
      "input_aseg.*required for steps 2-4"
    )
  })
})

describe("create_tract_from_volume", {
  it("builds a type=tract atlas from a label volume (3D)", {
    # two diagonal "tracts" of voxels in a small volume
    arr <- array(0L, dim = c(40L, 40L, 40L))
    for (k in 5:35) {
      arr[k, k, 20] <- 1L # tract 1: x=y diagonal
      arr[k, 20, k] <- 2L # tract 2: x=z diagonal
    }
    vol <- RNifti::asNifti(arr)
    RNifti::pixdim(vol) <- c(1, 1, 1)
    vpath <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(vol, vpath)

    lut <- data.frame(
      idx = c(1L, 2L),
      label = c("tract_a", "tract_b"),
      R = c(255L, 0L),
      G = c(0L, 255L),
      B = c(0L, 0L)
    )

    atlas <- create_tract_from_volume(
      input_volume = vpath,
      input_lut = lut,
      min_voxels = 10L,
      atlas_name = "toy",
      output_dir = withr::local_tempdir(),
      steps = 1L,
      verbose = FALSE
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_identical(ggseg.formats::atlas_type(atlas), "tract")
    expect_identical(length(atlas_labels(atlas)), 2L)
  })

  it("drops the ids `exclude_idx` names", {
    arr <- array(0L, dim = c(40L, 40L, 40L))
    for (k in 5:35) {
      arr[k, k, 20] <- 1L
      arr[k, 20, k] <- 2L
    }
    vol <- RNifti::asNifti(arr)
    RNifti::pixdim(vol) <- c(1, 1, 1)
    vpath <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(vol, vpath)

    lut <- data.frame(
      idx = c(1L, 2L),
      label = c("tract_a", "tract_b"),
      R = c(255L, 0L),
      G = c(0L, 255L),
      B = c(0L, 0L)
    )

    atlas <- create_tract_from_volume(
      input_volume = vpath,
      input_lut = lut,
      exclude_idx = 2L,
      min_voxels = 10L,
      atlas_name = "toy",
      output_dir = withr::local_tempdir(),
      steps = 1L,
      verbose = FALSE
    )

    expect_identical(atlas_labels(atlas), "tract_a")
  })
})


describe("create_tract_from_volume from a 4D probabilistic stack", {
  # Two tubes crossing at the centre of the grid, one along x and one along
  # y, with a Gaussian fall-off from the axis so the threshold bites.
  # Bundle b peaks lower than bundle a, so a winner-takes-all label map would
  # hand their shared voxels to a.
  crossing_stack <- function() {
    n <- 40L
    arr <- array(0, dim = c(n, n, n, 2L))
    g <- expand.grid(i = 1:n, j = 1:n, k = 1:n)
    falloff <- function(d2) exp(-d2 / 2)
    arr[,,, 1L] <- 0.8 * falloff((g$j - 20)^2 + (g$k - 20)^2)
    arr[,,, 2L] <- 0.4 * falloff((g$i - 20)^2 + (g$k - 20)^2)
    arr[arr < 0.05] <- 0
    arr
  }

  write_stack <- function(arr) {
    vol <- RNifti::asNifti(arr)
    vpath <- withr::local_tempfile(
      fileext = ".nii.gz",
      .local_envir = parent.frame()
    )
    RNifti::writeNifti(vol, vpath)
    vpath
  }

  capture_centerlines <- function(env) {
    local_mocked_bindings(
      create_tract_from_tractography = function(...) {
        env$args <- list(...)
        invisible(NULL)
      },
      .env = parent.frame()
    )
  }

  lut <- data.frame(
    idx = c(1L, 2L),
    label = c("along_x", "along_y"),
    R = c(255L, 0L),
    G = c(0L, 255L),
    B = c(0L, 0L)
  )

  it("fits one centerline per bundle although the bundles overlap", {
    cap <- new.env()
    capture_centerlines(cap)
    vpath <- write_stack(crossing_stack())

    create_tract_from_volume(
      input_volume = vpath,
      input_lut = lut,
      steps = 1L,
      verbose = FALSE
    )

    cl <- cap$args$input_tracts
    expect_named(cl, c("along_x", "along_y"))
    expect_gt(diff(range(cl$along_x[, 1])), 30)
    expect_lt(diff(range(cl$along_x[, 2])), 3)
    expect_gt(diff(range(cl$along_y[, 2])), 30)
    expect_lt(diff(range(cl$along_y[, 1])), 3)
    expect_identical(cap$args$input_lut$label, c("along_x", "along_y"))
  })

  it("thresholds each bundle against its own peak", {
    cap <- new.env()
    capture_centerlines(cap)
    arr <- crossing_stack()
    vpath <- write_stack(arr)

    create_tract_from_volume(
      input_volume = vpath,
      input_lut = lut,
      prob_threshold = 0.5,
      steps = 1L,
      verbose = FALSE
    )

    # an absolute 0.5 would leave bundle b (peak 0.4) with nothing
    expect_named(cap$args$input_tracts, c("along_x", "along_y"))
  })

  it("leaves a 3D label volume untouched by prob_threshold", {
    arr <- array(0L, dim = c(40L, 40L, 40L))
    for (k in 5:35) {
      arr[k, k, 20] <- 1L
    }
    vpath <- write_stack(arr)
    lut3d <- data.frame(idx = 1L, label = "tract_a", R = 1L, G = 2L, B = 3L)

    run <- function(...) {
      cap <- new.env()
      capture_centerlines(cap)
      create_tract_from_volume(
        input_volume = vpath,
        input_lut = lut3d,
        min_voxels = 10L,
        steps = 1L,
        verbose = FALSE,
        ...
      )
      cap$args$input_tracts
    }

    expect_identical(run(), run(prob_threshold = 0.9))
  })

  it("rejects a prob_threshold outside (0, 1]", {
    vpath <- write_stack(crossing_stack())
    for (bad in list(0, 1.5, -0.1, NA_real_, c(0.2, 0.3), "0.25")) {
      expect_error(
        create_tract_from_volume(
          input_volume = vpath,
          input_lut = lut,
          prob_threshold = bad,
          steps = 1L
        ),
        "prob_threshold"
      )
    }
  })

  it("errors when a LUT idx exceeds the number of slices", {
    vpath <- write_stack(crossing_stack())
    expect_error(
      create_tract_from_volume(
        input_volume = vpath,
        input_lut = data.frame(idx = 3L, label = "ghost"),
        steps = 1L
      ),
      "has only 2 along"
    )
  })

  it("warns and drops a bundle with too few voxels above threshold", {
    cap <- new.env()
    capture_centerlines(cap)
    arr <- crossing_stack()
    arr[,,, 2L] <- 0
    arr[18:22, 20L, 20L, 2L] <- 1
    vpath <- write_stack(arr)

    expect_warning(
      create_tract_from_volume(
        input_volume = vpath,
        input_lut = lut,
        steps = 1L,
        verbose = FALSE
      ),
      "along_y"
    )
    expect_named(cap$args$input_tracts, "along_x")
  })
})


describe("thin_evenly", {
  it("leaves a vector at or under the cap untouched", {
    expect_identical(thin_evenly(1:10, 10L), 1:10)
    expect_identical(thin_evenly(1:3, 10L), 1:3)
  })

  it("thins to exactly the cap, keeping both ends", {
    out <- thin_evenly(1:1000, 50L)
    expect_length(out, 50L)
    expect_identical(out[1], 1L)
    expect_identical(out[50], 1000L)
  })

  it("is deterministic, so the build stays reproducible", {
    expect_identical(thin_evenly(1:1000, 50L), thin_evenly(1:1000, 50L))
  })
})


describe("voxels_to_world", {
  it("applies the affine to linear voxel indices", {
    dims <- c(4L, 5L, 6L)
    xf <- matrix(
      c(2, 0, 0, 10, 0, 3, 0, 20, 0, 0, 4, 30, 0, 0, 0, 1),
      nrow = 4,
      byrow = TRUE
    )
    # linear index 1 is voxel (1,1,1), i.e. zero-based (0,0,0)
    expect_equal(
      voxels_to_world(1L, dims, xf),
      matrix(c(10, 20, 30), nrow = 1),
      ignore_attr = TRUE
    )
  })

  it("matches a per-label which(arr.ind) scan", {
    dims <- c(7L, 8L, 9L)
    arr <- array(0L, dim = dims)
    arr[c(3L, 40L, 111L, 300L)] <- 5L
    xf <- matrix(
      c(-1, 0, 0, 4, 0, 2, 0, -6, 0, 0, 3, 1, 0, 0, 0, 1),
      nrow = 4,
      byrow = TRUE
    )

    ijk <- which(arr == 5L, arr.ind = TRUE) - 1L
    expected <- t(xf %*% rbind(t(ijk), 1))[, 1:3, drop = FALSE]

    expect_equal(
      voxels_to_world(which(arr == 5L), dims, xf),
      expected,
      ignore_attr = TRUE
    )
  })
})
