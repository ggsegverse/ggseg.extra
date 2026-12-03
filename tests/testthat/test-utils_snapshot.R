.cap <- new.env()

describe("create_cortex_slices picking by content", {
  # 8x8x8 volume: cortex (label 1001) only on sagittal slice 3, coronal slice
  # 6 and axial slice 2, none of which is its slab's midpoint.
  make_vol <- function() {
    vol <- array(0L, dim = c(8, 8, 8))
    vol[3, , ] <- 1001L
    vol[, 6, ] <- 1001L
    # nolint next: commas_linter. air formats empty subscripts without spaces.
    vol[,, 2] <- 1001L
    vol
  }

  it("takes the slice holding the most cortex, not the slab midpoint", {
    # Axial and coronal only: sagittal picks the thinnest section instead,
    # since cortex area there peaks where the slice skims the sheet. See
    # thinnest_cortex_slice().
    slabs <- rbind(
      data.frame(name = "cor", type = "coronal", start = 1, end = 8),
      data.frame(name = "ax", type = "axial", start = 1, end = 8)
    )
    result <- create_cortex_slices(slabs, c(8, 8, 8), vol = make_vol())

    expect_identical(result$y[result$view == "coronal"], 6L)
    expect_identical(result$z[result$view == "axial"], 2L)
  })

  it("stays inside the slab", {
    slabs <- data.frame(
      name = "sag",
      type = "sagittal",
      start = 5,
      end = 8
    )
    result <- create_cortex_slices(slabs, c(8, 8, 8), vol = make_vol())

    expect_gte(result$x, 5L)
    expect_lte(result$x, 8L)
  })

  it("falls back to the midpoint when the slab holds no cortex", {
    slabs <- data.frame(name = "sag", type = "sagittal", start = 5, end = 7)
    empty <- array(0L, dim = c(8, 8, 8))
    empty[3, , ] <- 1001L
    result <- create_cortex_slices(slabs, c(8, 8, 8), vol = empty)

    expect_identical(result$x, 6)
  })

  it("breaks ties toward the slab midpoint", {
    # Every axial slice here holds the same amount of cortex.
    uniform <- array(0L, dim = c(8, 8, 8))
    uniform[, 6, ] <- 1001L
    slabs <- data.frame(name = "ax", type = "axial", start = 3, end = 7)
    result <- create_cortex_slices(slabs, c(8, 8, 8), vol = uniform)

    expect_identical(result$z, 5L)
  })

  it("falls back to the midpoint when given no volume", {
    slabs <- data.frame(name = "ax", type = "axial", start = 1, end = 8)
    expect_identical(create_cortex_slices(slabs, c(8, 8, 8))$z, 4)
  })

  it("lets an explicit cortex_x win over the content search", {
    slabs <- data.frame(name = "sag", type = "sagittal", start = 1, end = 8)
    result <- create_cortex_slices(
      slabs,
      c(8, 8, 8),
      cortex_x = 7,
      vol = make_vol()
    )
    expect_identical(result$x, 7)
  })
})


describe("create_cortex_slices", {
  it("creates slices matching views", {
    views <- data.frame(
      name = c("axial_1", "coronal_1", "sagittal"),
      type = c("axial", "coronal", "sagittal"),
      start = c(85, 110, 128),
      end = c(95, 120, 128),
      stringsAsFactors = FALSE
    )
    dims <- c(256, 256, 256)

    result <- create_cortex_slices(views, dims)

    expect_s3_class(result, "data.frame")
    expect_identical(nrow(result), 3L)
    expect_true(all(c("x", "y", "z", "view", "name") %in% names(result)))
  })

  it("takes an unnamed sagittal slice from its own slab midpoint", {
    # A sagittal slab at an explicit position must get its cortex reference
    # from the same plane; a fixed fallback would draw the silhouette
    # somewhere other than where the tracts were projected.
    views <- data.frame(
      name = "sagittal",
      type = "sagittal",
      start = 116,
      end = 126,
      stringsAsFactors = FALSE
    )

    result <- create_cortex_slices(views, c(256, 256, 256))

    expect_identical(result$x, 121)
    expect_true(is.na(result$y))
    expect_true(is.na(result$z))
  })

  it("still honours an explicit cortex_x over the slab midpoint", {
    views <- data.frame(
      name = "sagittal",
      type = "sagittal",
      start = 116,
      end = 126,
      stringsAsFactors = FALSE
    )

    result <- create_cortex_slices(views, c(256, 256, 256), cortex_x = 119)

    expect_identical(result$x, 119)
  })

  it("keeps hemisphere-named sagittal views at their lateral positions", {
    views <- data.frame(
      name = c("sagittal_left", "sagittal_right"),
      type = "sagittal",
      start = c(100, 150),
      end = c(110, 160),
      stringsAsFactors = FALSE
    )

    result <- create_cortex_slices(views, c(256, 256, 256))

    expect_identical(result$x, c(115, 141))
  })

  it("sets z for axial views", {
    views <- data.frame(
      name = "axial_1",
      type = "axial",
      start = 85,
      end = 95,
      stringsAsFactors = FALSE
    )
    dims <- c(256, 256, 256)

    result <- create_cortex_slices(views, dims)

    expect_true(is.na(result$x))
    expect_true(is.na(result$y))
    expect_identical(result$z, 90)
  })

  it("sets y for coronal views", {
    views <- data.frame(
      name = "coronal_1",
      type = "coronal",
      start = 110,
      end = 120,
      stringsAsFactors = FALSE
    )
    dims <- c(256, 256, 256)

    result <- create_cortex_slices(views, dims)

    expect_true(is.na(result$x))
    expect_identical(result$y, 115)
    expect_true(is.na(result$z))
  })

  it("puts the left view's slice on the low side of the first axis", {
    views <- data.frame(
      name = c("sagittal_left", "sagittal_right"),
      type = c("sagittal", "sagittal"),
      start = c(1, 128),
      end = c(128, 256),
      stringsAsFactors = FALSE
    )
    dims <- c(256, 256, 256)

    result <- create_cortex_slices(views, dims)

    expect_lt(result$x[1], 128)
    expect_gt(result$x[2], 128)
  })
})


describe("detect_cortex_labels", {
  it("detects aparc labels when present", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[1:5, , ] <- 1001L
    vol[6:10, , ] <- 2005L

    result <- detect_cortex_labels(vol)

    expect_type(result, "list")
    expect_named(result, c("left", "right"))
    expect_identical(result$left, 1001L)
    expect_identical(result$right, 2005L)
  })

  it("falls back to aseg labels when no aparc", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[1:5, , ] <- 3L
    vol[6:10, , ] <- 42L

    result <- detect_cortex_labels(vol)

    expect_identical(result$left, 3L)
    expect_identical(result$right, 42L)
  })

  it("keeps the aseg cortex when parcels also sit in the aparc range", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[1:4, , ] <- 3L
    vol[5:8, , ] <- 42L
    vol[9, , ] <- 1001L
    vol[10, , ] <- 1016L

    result <- detect_cortex_labels(vol)

    expect_identical(result$left, 3L)
    expect_identical(result$right, 42L)
  })

  it("still reads a single-hemisphere aparc as aparc", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[1:9, , ] <- 1001L

    result <- detect_cortex_labels(vol)

    expect_identical(result$left, 1001L)
    expect_identical(result$right, integer(0))
  })
})


describe("extract_hemi_from_view", {
  it("returns NULL for non-sagittal views", {
    expect_null(extract_hemi_from_view("axial", "axial_3"))
    expect_null(extract_hemi_from_view("coronal", "coronal_1"))
  })

  it("returns left for sagittal left views", {
    expect_identical(
      extract_hemi_from_view("sagittal", "sagittal_left"),
      "left"
    )
    expect_identical(
      extract_hemi_from_view("sagittal", "left_sagittal"),
      "left"
    )
  })

  it("returns right for sagittal right views", {
    expect_identical(
      extract_hemi_from_view("sagittal", "sagittal_right"),
      "right"
    )
    expect_identical(
      extract_hemi_from_view("sagittal", "right_sagittal"),
      "right"
    )
  })

  it("returns NULL for sagittal without hemisphere", {
    expect_null(extract_hemi_from_view("sagittal", "sagittal"))
  })
})

describe("run_cmd", {
  it("runs commands successfully", {
    skip_on_os("windows")
    local_mocked_bindings(
      get_fs = function() "",
      .package = "freesurfer"
    )

    result <- run_cmd("echo test", verbose = FALSE, no_ui = FALSE)
    expect_identical(result, 0L)
  })

  it("aborts on non-zero exit code", {
    skip_on_os("windows")
    local_mocked_bindings(
      get_fs = function() "",
      .package = "freesurfer"
    )

    expect_error(
      run_cmd("false", verbose = FALSE),
      "FreeSurfer command failed"
    )
  })

  it("reports what FreeSurfer said, at default verbosity", {
    skip_on_os("windows")
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")

    # verbose 1 is the default, and is where stderr used to be discarded
    expect_error(
      run_cmd("echo 'ERROR: no such file' >&2; exit 3", verbose = 1L),
      "ERROR: no such file",
      class = "ggseg_extra_fs_command_error"
    )
  })

  it("does not read braces in FreeSurfer output as cli markup", {
    skip_on_os("windows")
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")

    expect_error(
      run_cmd("echo 'bad {glue} here' >&2; exit 1", verbose = 1L),
      "bad {glue} here",
      fixed = TRUE
    )
  })

  it("says so when a failing command produced no error output", {
    skip_on_os("windows")
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")

    expect_error(
      run_cmd("exit 2", verbose = 1L),
      "produced no error output"
    )
  })
})


describe("fs_stderr_bullets", {
  it("shows only the tail of a chatty failure", {
    bullets <- fs_stderr_bullets(paste("line", 1:40), max_lines = 3L)

    expect_length(bullets, 4L)
    expect_identical(unname(bullets[-1]), c("line 38", "line 39", "line 40"))
  })
})


describe("get_contours", {
  it("returns NULL for a projection with nothing in it", {
    local_mocked_bindings(
      global = function(x, ...) data.frame(max = 0),
      .package = "terra"
    )

    result <- get_contours("fake_raster")

    expect_null(result)
  })

  it("returns NULL without erroring when the raster max is NA", {
    local_mocked_bindings(
      global = function(x, ...) data.frame(max = NA_real_),
      .package = "terra"
    )

    expect_null(get_contours("fake_raster"))
  })
})

describe("get_contours full processing path", {
  it("returns sf result when contours are non-empty", {
    mock_sf <- sf::st_sf(
      id = 1,
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )

    mock_result_sf <- sf::st_sf(
      geometry = sf::st_sfc(
        sf::st_multipolygon(list(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))))
      )
    )

    mock_coords <- data.frame(
      .long = c(0, 1, 1, 0, 0),
      .lat = c(0, 0, 1, 1, 0),
      .subid = rep(1, 5),
      .id = rep(1, 5),
      .poly = rep(1, 5),
      .order = 1:5
    )

    rast_obj <- structure(list(), class = "mock_rast2")
    assign("[<-.mock_rast2", function(x, i, value) x, envir = globalenv())
    assign("[.mock_rast2", function(x, i) x, envir = globalenv())
    withr::defer({
      rm("[<-.mock_rast2", envir = globalenv())
      rm("[.mock_rast2", envir = globalenv())
    })

    local_mocked_bindings(
      global = function(x, ...) data.frame(max = 255),
      as.polygons = function(...) mock_sf,
      .package = "terra"
    )
    local_mocked_bindings(
      st_as_sf = function(...) mock_sf,
      st_is_empty = function(...) FALSE,
      .package = "sf"
    )
    local_mocked_bindings(
      to_coords = function(coords, n) mock_coords,
      coords2sf = function(coords, limits) mock_result_sf
    )

    result <- get_contours(rast_obj)

    expect_s3_class(result, "sf")
  })

  it("keeps valid contours when only some geometries are empty", {
    mixed_sf <- sf::st_sf(
      id = c(1, 2),
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon()
      )
    )
    mock_result_sf <- sf::st_sf(
      geometry = sf::st_sfc(sf::st_multipolygon(list(list(matrix(
        c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
        ncol = 2,
        byrow = TRUE
      )))))
    )

    rast_obj <- structure(list(), class = "mock_rast4")
    assign("[<-.mock_rast4", function(x, i, value) x, envir = globalenv())
    assign("[.mock_rast4", function(x, i) x, envir = globalenv())
    withr::defer({
      rm("[<-.mock_rast4", envir = globalenv())
      rm("[.mock_rast4", envir = globalenv())
    })

    .cap$to_coords_nrow <- NULL
    local_mocked_bindings(
      global = function(x, ...) data.frame(max = 255),
      as.polygons = function(...) mixed_sf,
      .package = "terra"
    )
    local_mocked_bindings(
      st_as_sf = function(...) mixed_sf,
      .package = "sf"
    )
    local_mocked_bindings(
      to_coords = function(coords, n) {
        .cap$to_coords_nrow <- nrow(coords)
        coords
      },
      coords2sf = function(coords, limits) mock_result_sf
    )

    result <- get_contours(rast_obj)

    expect_s3_class(result, "sf")
    expect_identical(.cap$to_coords_nrow, 1L)
  })

  it("returns NULL when all contours are empty geometries", {
    nonempty_sf <- sf::st_sf(
      id = 1,
      geometry = sf::st_sfc(sf::st_polygon())
    )

    rast_obj <- structure(list(), class = "mock_rast3")
    assign("[<-.mock_rast3", function(x, i, value) x, envir = globalenv())
    assign("[.mock_rast3", function(x, i) x, envir = globalenv())
    withr::defer({
      rm("[<-.mock_rast3", envir = globalenv())
      rm("[.mock_rast3", envir = globalenv())
    })

    local_mocked_bindings(
      global = function(x, ...) data.frame(max = 255),
      as.polygons = function(...) nonempty_sf,
      .package = "terra"
    )
    local_mocked_bindings(
      st_as_sf = function(...) nonempty_sf,
      st_is_empty = function(...) TRUE,
      .package = "sf"
    )

    result <- get_contours(rast_obj)

    expect_null(result)
  })
})


describe("detect_context_labels", {
  it("returns the subcortical structures present in the volume", {
    vol <- array(c(16L, 10L, 49L, 0L), dim = c(2, 2, 1))
    expect_setequal(detect_context_labels(vol), c(16, 10, 49))
  })

  it("excludes cerebral white matter so tracts stay visible", {
    vol <- array(c(2L, 41L, 16L, 0L), dim = c(2, 2, 1))
    result <- detect_context_labels(vol)
    expect_false(any(c(2, 41) %in% result))
    expect_true(16 %in% result)
  })

  it("excludes cerebellar white matter but keeps cerebellar cortex", {
    # Including cerebellar WM would draw the cerebellum as a solid mass while
    # the cerebrum is a ribbon, and it merges with the occipital lobe in
    # sagittal views.
    vol <- array(c(7L, 8L, 46L, 47L), dim = c(2, 2, 1))
    result <- detect_context_labels(vol)
    expect_false(any(c(7, 46) %in% result))
    expect_setequal(result, c(8, 47))
  })

  it("returns nothing when no context structures are present", {
    vol <- array(c(0L, 3L, 42L, 1001L), dim = c(2, 2, 1))
    expect_length(detect_context_labels(vol), 0)
  })
})
describe("thinnest_cortex_slice", {
  # A sagittal slab across a hemisphere: cortex area peaks at both tangential
  # extremes and dips where the slice cuts the sheet properly.
  vol <- array(0L, dim = c(11, 6, 6))
  areas <- c(30, 26, 20, 14, 9, 6, 9, 14, 20, 26, 30)
  for (i in seq_along(areas)) {
    vol[i, , ][seq_len(areas[i])] <- 3L
  }

  it("takes the thinnest section, not the largest", {
    expect_identical(
      thinnest_cortex_slice(vol, 3L, dim(vol), 1L, 1L, 11L),
      6L
    )
  })

  it("ignores the tangential ends of the slab", {
    # Drop the true minimum to the edge: trimming must keep the search off it.
    vol[1, , ] <- 0L
    vol[1, 1, 1] <- 3L
    expect_gt(thinnest_cortex_slice(vol, 3L, dim(vol), 1L, 1L, 11L), 1L)
  })

  it("returns NULL when the slab holds no cortex", {
    expect_null(
      thinnest_cortex_slice(
        array(0L, dim = c(11, 6, 6)),
        3L,
        c(11, 6, 6),
        1L,
        1L,
        11L
      )
    )
  })
})


describe("projection_raster", {
  region_bbox <- function(proj) {
    r <- projection_raster(proj)
    r[r == 0] <- NA
    unname(as.vector(terra::ext(terra::as.polygons(r, na.rm = TRUE))))
  }

  it("keeps the voxel grid rather than rescaling onto a canvas", {
    # 40 voxels wide by 20 tall: a non-square region, so this also pins that
    # the true 2:1 survives rather than being quantised as the PNG path does.
    proj <- matrix(0L, nrow = 60, ncol = 30)
    proj[11:50, 6:25] <- 1L

    expect_identical(
      unname(as.vector(terra::ext(projection_raster(proj)))),
      c(0, 60, 0, 30)
    )
    expect_identical(region_bbox(proj), c(10, 50, 5, 25))
  })

  it("runs y upward, so a region high in the matrix lands high in y", {
    proj <- matrix(0L, nrow = 10, ncol = 10)
    proj[, 8:10] <- 1L

    expect_identical(region_bbox(proj)[3:4], c(7, 10))
  })
})

describe("split_stream_lines()", {
  # New with the processx change, and load-bearing: mri_info_matrix() takes
  # the last four lines of stdout, so a trailing blank would be parsed as
  # geometry and fail a perfectly good volume.
  it("drops blank lines, including a trailing one", {
    expect_identical(split_stream_lines("a\n\nb\n"), c("a", "b"))
  })

  it("splits on CRLF and on a lone carriage return", {
    # readLines() ended a line at a bare CR, and FreeSurfer tools draw
    # progress with them. Without this a whole progress log arrives as one
    # line and fills the error report as a single unreadable bullet.
    expect_identical(split_stream_lines("a\r\nb"), c("a", "b"))
    expect_identical(
      split_stream_lines("step 1\rstep 2\nERROR"),
      c(
        "step 1",
        "step 2",
        "ERROR"
      )
    )
  })

  it("returns nothing for empty or absent output", {
    expect_identical(split_stream_lines(""), character())
    expect_identical(split_stream_lines(NULL), character())
  })
})

describe("run_cmd() console output", {
  it("shows what FreeSurfer is saying at verbose 2", {
    # The live output is the only sign of life on a build that runs for
    # hours. Ownership of it moved from this package's own cat() to
    # processx's echo, and nothing followed it across.
    skip_on_os("windows")
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")
    expect_output(
      run_cmd("echo to-stdout; echo to-stderr >&2", verbose = 2L),
      "to-stderr"
    )
  })

  it("stays quiet below verbose 2", {
    skip_on_os("windows")
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")
    expect_silent(run_cmd("echo to-stdout; echo to-stderr >&2", verbose = 1L))
  })

  it("puts a tool's stdout in the failure report, not just its stderr", {
    # Several FreeSurfer tools print their fatal ERROR: line to stdout, which
    # system() discarded; processx captures it for free.
    skip_on_os("windows")
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")
    expect_error(
      run_cmd("echo 'ERROR: boom on stdout'; exit 1", verbose = 1L),
      "boom on stdout"
    )
  })
})


describe("run_cmd() failure reporting", {
  it("reports a signal as 128 + signal, the number system() gave", {
    # processx returns the negated signal. 137 is what an OOM-killed mris_*
    # tool has always reported here, and what a user would search for.
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")
    local_mocked_bindings(
      run = function(...) list(status = -9L, stdout = "", stderr = ""),
      .package = "processx"
    )
    expect_error(run_cmd("mris_sphere", verbose = 1L), "exit 137")
  })

  it("keeps its condition class when the shell cannot be started", {
    # Callers catch ggseg_extra_fs_command_error; a spawn failure throwing
    # straight from C would slip past every one of them.
    local_mocked_bindings(get_fs = function() "", .package = "freesurfer")
    local_mocked_bindings(
      run = function(...) stop("cannot start processx process"),
      .package = "processx"
    )
    expect_error(
      run_cmd("anything", verbose = 1L),
      class = "ggseg_extra_fs_command_error"
    )
  })
})
