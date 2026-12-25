.cap <- new.env()

save_contours_fixture <- function(path, y_axis = "up", contours = NULL) {
  square <- function(x0) {
    sf::st_polygon(list(matrix(
      c(x0, 0, x0 + 1, 0, x0 + 1, 1, x0, 1, x0, 0),
      ncol = 2,
      byrow = TRUE
    )))
  }
  if (is.null(contours)) {
    contours <- sf::st_sf(
      filenm = c("region1", "region1", "region2"),
      geometry = sf::st_sfc(square(0), square(2), square(4))
    )
    contours$y_axis <- y_axis
  }
  save(contours, file = path)
  stamp_cache_files(path)
  path
}

# A projection is indexed (x, y): low x is left, high y is up.
write_projection_fixture <- function(path, x, y, size = 20L) {
  projection <- matrix(0L, size, size)
  projection[x, y] <- 1L
  save(projection, file = path)
  stamp_cache_files(path)
  path
}

contour_centres <- function(projections) {
  output_dir <- withr::local_tempdir("contours_")
  extract_contours(projections, output_dir, verbose = FALSE)
  views <- data.frame(name = "coronal_1", stringsAsFactors = FALSE)
  contour_sf <- build_contour_sf(file.path(output_dir, "contours.rda"), views)
  lapply(split(contour_sf, contour_sf$label), function(region) {
    colMeans(sf::st_coordinates(region)[, c("X", "Y")])
  })
}

describe("build_contour_sf", {
  it("produces sf with label and view columns", {
    contours_file <- withr::local_tempfile(fileext = ".rda")

    contours <- sf::st_sf(
      filenm = c("axial_1_regionA", "coronal_1_regionB"),
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon(list(matrix(
          c(2, 0, 3, 0, 3, 1, 2, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )
    save_contours_fixture(contours_file, contours = contours)

    slabs <- data.frame(
      name = c("axial_1", "coronal_1"),
      type = c("axial", "coronal"),
      start = c(85, 110),
      end = c(95, 120),
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      make_multipolygon = function(f) {
        env <- new.env()
        load(f, envir = env)
        env$contours
      },
      layout_volumetric_views = function(df) df
    )

    result <- build_contour_sf(contours_file, slabs)

    expect_s3_class(result, "sf")
    expect_true(all(c("label", "view") %in% names(result)))
    expect_identical(nrow(result), 2L)
  })

  it("assigns slabs from filename prefix", {
    contours_file <- withr::local_tempfile(fileext = ".rda")

    contours <- sf::st_sf(
      filenm = c("axial_1_regionA", "axial_1_regionB", "coronal_1_regionC"),
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon(list(matrix(
          c(2, 0, 3, 0, 3, 1, 2, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon(list(matrix(
          c(4, 0, 5, 0, 5, 1, 4, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )
    save_contours_fixture(contours_file, contours = contours)

    slabs <- data.frame(
      name = c("axial_1", "coronal_1"),
      type = c("axial", "coronal"),
      start = c(85, 110),
      end = c(95, 120),
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      make_multipolygon = function(f) {
        env <- new.env()
        load(f, envir = env)
        env$contours
      },
      layout_volumetric_views = function(df) df
    )

    result <- build_contour_sf(contours_file, slabs)

    expect_identical(sort(unique(result$view)), c("axial_1", "coronal_1"))
  })

  it("strips view prefix from label", {
    contours_file <- withr::local_tempfile(fileext = ".rda")

    contours <- sf::st_sf(
      filenm = "axial_1_Left-Putamen",
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )
    save_contours_fixture(contours_file, contours = contours)

    slabs <- data.frame(
      name = "axial_1",
      type = "axial",
      start = 85,
      end = 95,
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      make_multipolygon = function(f) {
        env <- new.env()
        load(f, envir = env)
        env$contours
      },
      layout_volumetric_views = function(df) df
    )

    result <- build_contour_sf(contours_file, slabs)

    expect_identical(result$label, "Left-Putamen")
  })

  it("appends cortex_slices view names when provided", {
    contours_file <- withr::local_tempfile(fileext = ".rda")

    contours <- sf::st_sf(
      filenm = c("axial_1_regionA", "cortex_1_cortex"),
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon(list(matrix(
          c(2, 0, 3, 0, 3, 1, 2, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )
    save_contours_fixture(contours_file, contours = contours)

    slabs <- data.frame(
      name = "axial_1",
      type = "axial",
      start = 85,
      end = 95,
      stringsAsFactors = FALSE
    )
    cortex_slices <- data.frame(
      name = "cortex_1",
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      make_multipolygon = function(f) {
        env <- new.env()
        load(f, envir = env)
        env$contours
      },
      layout_volumetric_views = function(df) df
    )

    result <- build_contour_sf(contours_file, slabs, cortex_slices)

    expect_s3_class(result, "sf")
    expect_true("cortex_1" %in% result$view)
  })

  it("aborts when a contour matches none of the atlas's views", {
    contours_file <- withr::local_tempfile(fileext = ".rda")

    contours <- sf::st_sf(
      filenm = "unmatched_region",
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )
    save_contours_fixture(contours_file, contours = contours)

    slabs <- data.frame(
      name = "axial_1",
      type = "axial",
      start = 85,
      end = 95,
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      make_multipolygon = function(f) {
        env <- new.env()
        load(f, envir = env)
        env$contours
      },
      layout_volumetric_views = function(df) df
    )

    expect_error(
      build_contour_sf(contours_file, slabs),
      "match.*none of the atlas's views"
    )
  })

  it("names the unmatched contours and the views it knows about", {
    contours_file <- withr::local_tempfile(fileext = ".rda")

    square <- function(x) {
      sf::st_polygon(list(matrix(
        c(x, 0, x + 1, 0, x + 1, 1, x, 0),
        ncol = 2,
        byrow = TRUE
      )))
    }
    contours <- sf::st_sf(
      filenm = c("axial_1_regionA", "axial_9_stale", "coronal_7_stale"),
      geometry = sf::st_sfc(square(0), square(2), square(4))
    )
    save_contours_fixture(contours_file, contours = contours)

    slabs <- data.frame(
      name = "axial_1",
      type = "axial",
      start = 85,
      end = 95,
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      make_multipolygon = function(f) {
        env <- new.env()
        load(f, envir = env)
        env$contours
      },
      layout_volumetric_views = function(df) df
    )

    expect_error(build_contour_sf(contours_file, slabs), "axial_9_stale")
    expect_error(build_contour_sf(contours_file, slabs), "coronal_7_stale")
    expect_error(build_contour_sf(contours_file, slabs), "axial_1")
  })

  it("keeps the top of a projection up and its left side left", {
    projections <- withr::local_tempdir("projections_")
    d <- function(n) file.path(projections, paste0("coronal_1_", n, ".rda"))
    write_projection_fixture(d("top"), 8:12, 15:18)
    write_projection_fixture(d("bottom"), 8:12, 2:5)
    write_projection_fixture(d("left"), 2:5, 8:12)
    write_projection_fixture(d("right"), 15:18, 8:12)

    centres <- contour_centres(projections)

    expect_gt(centres$top[["Y"]], centres$bottom[["Y"]])
    expect_lt(centres$left[["X"]], centres$right[["X"]])
  })
})


describe("arrange_contour_sf", {
  contour_table <- function(labels, view = "sagittal_left") {
    square <- function(x0) {
      sf::st_polygon(list(matrix(
        c(x0, 0, x0 + 1, 0, x0 + 1, 1, x0, 1, x0, 0),
        ncol = 2,
        byrow = TRUE
      )))
    }
    sf::st_sf(
      label = labels,
      view = view,
      geometry = sf::st_sfc(lapply(seq_along(labels) - 1, square))
    )
  }

  it("sorts the hemisphere-suffixed sagittal outline to the bottom layer", {
    sorted <- arrange_contour_sf(contour_table(c("thalamus", "cortex_left")))

    expect_identical(sorted$label[1], "cortex_left")
  })

  it("sorts every spelling of the outline first", {
    for (outline in c("cortex_", "cortex", "cortex_left", "cortex_right")) {
      sorted <- arrange_contour_sf(contour_table(c("thalamus", outline)))

      expect_identical(sorted$label[1], outline)
    }
  })

  it("leaves Cerebellar_Cortex above the outline", {
    sorted <- arrange_contour_sf(
      contour_table(c("Cerebellar_Cortex_left", "cortex_left"))
    )

    expect_identical(sorted$label, c("cortex_left", "Cerebellar_Cortex_left"))
  })

  it("sorts an outline to the bottom of each view separately", {
    conts <- rbind(
      contour_table(c("thalamus", "cortex_left"), view = "sagittal_left"),
      contour_table(c("thalamus", "cortex_"), view = "coronal_1")
    )

    sorted <- arrange_contour_sf(conts)
    first_of_view <- vapply(
      split(sorted$label, sorted$view),
      function(labels) labels[1],
      character(1)
    )

    expect_identical(
      first_of_view,
      c(coronal_1 = "cortex_", sagittal_left = "cortex_left")
    )
  })

  it("keeps only the label, view and geometry columns", {
    conts <- contour_table(c("thalamus", "cortex_left"))
    conts$filenm <- c("sagittal_left_thalamus", "sagittal_left_cortex_left")

    expect_named(arrange_contour_sf(conts), c("label", "view", "geometry"))
  })
})


describe("extract_contours", {
  it("scans for max value and processes regions", {
    input_dir <- withr::local_tempdir("masks_")
    output_dir <- withr::local_tempdir("output_")
    write_projection_fixture(file.path(input_dir, "region1.rda"), 2:5, 2:5)
    write_projection_fixture(file.path(input_dir, "region2.rda"), 8:12, 8:12)

    local_mocked_bindings(
      global = function(r, ...) data.frame(max = 255),
      .package = "terra"
    )
    local_mocked_bindings(
      get_contours = function(r, ...) {
        sf::st_sf(
          geometry = sf::st_sfc(sf::st_polygon(list(matrix(
            c(0, 0, 1, 0, 1, 1, 0, 0),
            ncol = 2,
            byrow = TRUE
          ))))
        )
      },
      progressor = function(...) function(...) NULL
    )
    local_mocked_bindings(
      future_map = function(.x, .f, ...) lapply(.x, .f),
      .package = "furrr"
    )

    result <- extract_contours(input_dir, output_dir, verbose = FALSE)

    expect_s3_class(result, "sf")
    saved <- new.env()
    load(file.path(output_dir, "contours.rda"), envir = saved)
    expect_identical(saved$contours$y_axis, rep("up", nrow(saved$contours)))
  })

  it("aborts when every contour is invalid, leaving no cache", {
    input_dir <- withr::local_tempdir("masks_")
    output_dir <- withr::local_tempdir("output_")
    write_projection_fixture(file.path(input_dir, "region1.rda"), 2:5, 2:5)

    local_mocked_bindings(
      global = function(r, ...) data.frame(max = 255),
      .package = "terra"
    )
    local_mocked_bindings(
      get_contours = function(...) {
        sf::st_sf(
          geometry = sf::st_sfc(sf::st_polygon(list(matrix(
            c(0, 0, 1, 0, 1, 1, 0, 0),
            ncol = 2,
            byrow = TRUE
          ))))
        )
      },
      progressor = function(...) function(...) NULL,
      filter_valid_geometries = function(sf_obj) sf_obj[0, ]
    )
    local_mocked_bindings(
      future_map = function(.x, .f, ...) lapply(.x, .f),
      .package = "furrr"
    )

    # It used to warn, write an empty contours.rda and return 0 rows.
    expect_error(
      extract_contours(input_dir, output_dir, verbose = FALSE),
      "No valid contours were extracted"
    )
    expect_false(file.exists(file.path(output_dir, "contours.rda")))
  })

  it("points at vertex_size_limits, the usual cause of an empty set", {
    # c(3e6, 3e7) shipped in an example and excludes every real polygon,
    # since the limits count vertices and regions have tens to thousands.
    input_dir <- withr::local_tempdir("masks_")
    output_dir <- withr::local_tempdir("output_")
    write_projection_fixture(file.path(input_dir, "region1.rda"), 2:5, 2:5)

    local_mocked_bindings(
      global = function(r, ...) data.frame(max = 255),
      .package = "terra"
    )
    local_mocked_bindings(
      get_contours = function(...) {
        sf::st_sf(
          geometry = sf::st_sfc(sf::st_polygon(list(matrix(
            c(0, 0, 1, 0, 1, 1, 0, 0),
            ncol = 2,
            byrow = TRUE
          ))))
        )
      },
      progressor = function(...) function(...) NULL,
      filter_valid_geometries = function(sf_obj) sf_obj[0, ]
    )
    local_mocked_bindings(
      future_map = function(.x, .f, ...) lapply(.x, .f),
      .package = "furrr"
    )

    expect_error(
      extract_contours(
        input_dir,
        output_dir,
        verbose = FALSE,
        vertex_size_limits = c(3e6, 3e7)
      ),
      "vertices per polygon"
    )
  })

  it("logs progress when verbose is TRUE", {
    input_dir <- withr::local_tempdir("masks_")
    output_dir <- withr::local_tempdir("output_")
    write_projection_fixture(file.path(input_dir, "region1.rda"), 2:5, 2:5)

    local_mocked_bindings(
      global = function(r, ...) data.frame(max = 255),
      .package = "terra"
    )
    local_mocked_bindings(
      get_contours = function(...) {
        sf::st_sf(
          geometry = sf::st_sfc(sf::st_polygon(list(matrix(
            c(0, 0, 1, 0, 1, 1, 0, 0),
            ncol = 2,
            byrow = TRUE
          ))))
        )
      },
      progressor = function(...) function(...) NULL
    )
    local_mocked_bindings(
      future_map = function(.x, .f, ...) lapply(.x, .f),
      .package = "furrr"
    )

    expect_snapshot(
      invisible(extract_contours(input_dir, output_dir, verbose = TRUE))
    )
  })
})


describe("filter_valid_geometries", {
  it("removes empty geometries", {
    sf_obj <- sf::st_sf(
      id = c("a", "b"),
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon()
      )
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 1L)
    expect_identical(result$id, "a")
  })

  it("returns empty sf for all-invalid input", {
    sf_obj <- sf::st_sf(
      id = "a",
      geometry = sf::st_sfc(sf::st_polygon())
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 0L)
  })

  it("handles already empty sf object", {
    sf_obj <- sf::st_sf(
      id = character(0),
      geometry = sf::st_sfc()
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 0L)
  })

  it("preserves valid geometries", {
    sf_obj <- sf::st_sf(
      id = c("a", "b"),
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon(list(matrix(
          c(2, 0, 3, 0, 3, 1, 2, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 2L)
    expect_identical(result$id, c("a", "b"))
  })

  it("removes geometries with non-finite coordinates", {
    sf_obj <- sf::st_sf(
      id = c("good", "bad"),
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        ))),
        sf::st_polygon(list(matrix(
          c(2, 0, 3, 0, 3, 1, 2, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )

    .cap$call_count <- 0L
    orig_st_coordinates <- sf::st_coordinates
    local_mocked_bindings(
      st_coordinates = function(...) {
        .cap$call_count <- .cap$call_count + 1L
        if (.cap$call_count == 2L) {
          res <- orig_st_coordinates(...)
          res[1, 1] <- Inf
          return(res)
        }
        orig_st_coordinates(...)
      }
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 1L)
    expect_identical(result$id, "good")
  })

  it("removes geometries where st_coordinates errors", {
    sf_obj <- sf::st_sf(
      id = "a",
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )

    local_mocked_bindings(
      st_coordinates = function(...) stop("coords error")
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 0L)
  })

  it("removes geometries where st_bbox errors", {
    sf_obj <- sf::st_sf(
      id = "a",
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )

    local_mocked_bindings(
      st_bbox = function(...) stop("bbox error")
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 0L)
  })

  it("removes geometries where st_bbox has non-finite values", {
    sf_obj <- sf::st_sf(
      id = "a",
      geometry = sf::st_sfc(
        sf::st_polygon(list(matrix(
          c(0, 0, 1, 0, 1, 1, 0, 0),
          ncol = 2,
          byrow = TRUE
        )))
      )
    )

    local_mocked_bindings(
      st_bbox = function(...) c(xmin = 0, ymin = 0, xmax = Inf, ymax = 1)
    )

    result <- filter_valid_geometries(sf_obj)

    expect_identical(nrow(result), 0L)
  })
})


describe("combine_region_contours", {
  it("aborts clearly when no region produced contours", {
    expect_error(
      combine_region_contours(list(a = NULL, b = NULL)),
      "No contours were extracted"
    )
  })
})

describe("make_multipolygon", {
  it("combines contours into multipolygons", {
    contourfile <- save_contours_fixture(
      withr::local_tempfile(fileext = ".rda")
    )

    result <- make_multipolygon(contourfile)

    expect_s3_class(result, "sf")
    expect_identical(nrow(result), 2L)
    expect_identical(result$filenm, c("region1", "region2"))
  })

  # The fixture is stamped, so the manifest check passes.
  it("aborts on contours cached before the y-up convention", {
    contourfile <- save_contours_fixture(
      withr::local_tempfile(fileext = ".rda"),
      y_axis = NULL
    )

    expect_error(make_multipolygon(contourfile), "older ggseg.extra")
  })

  it("aborts on contours cached by an older cache format version", {
    contourfile <- save_contours_fixture(
      withr::local_tempfile(fileext = ".rda")
    )
    local_mocked_bindings(cache_format_version = function() 9999L)

    expect_error(make_multipolygon(contourfile), "written by cache format")
  })
})


describe("simplify_sf_topology", {
  it("reduces vertices while preserving shared boundaries", {
    angles_a <- seq(0, 2 * pi, length.out = 21)[-21]
    coords_a <- cbind(cos(angles_a), sin(angles_a))
    coords_a <- rbind(coords_a, coords_a[1, ])
    poly_a <- sf::st_polygon(list(coords_a))

    coords_b <- coords_a
    coords_b[, 1] <- coords_b[, 1] + 2
    poly_b <- sf::st_polygon(list(coords_b))

    sf_data <- sf::st_sf(
      label = c("a", "b"),
      geometry = sf::st_sfc(poly_a, poly_b)
    )

    result <- simplify_sf_topology(sf_data, keep = 0.3)

    expect_s3_class(result, "sf")
    expect_identical(nrow(result), 2L)
    expect_true(all(sf::st_is_valid(result)))

    n_before <- nrow(sf::st_coordinates(sf_data))
    n_after <- nrow(sf::st_coordinates(result))
    expect_lt(n_after, n_before)
  })

  it("simplifies per-view group when view column exists", {
    poly_a <- sf::st_polygon(list(matrix(
      c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    poly_b <- sf::st_polygon(list(matrix(
      c(10, 10, 11, 10, 11, 11, 10, 11, 10, 10),
      ncol = 2,
      byrow = TRUE
    )))
    sf_data <- sf::st_sf(
      label = c("a", "b"),
      view = c("lateral", "medial"),
      geometry = sf::st_sfc(poly_a, poly_b)
    )

    result <- simplify_sf_topology(sf_data, keep = 0.5)

    expect_s3_class(result, "sf")
    expect_identical(nrow(result), 2L)
    expect_true(all(c("lateral", "medial") %in% result$view))
  })

  it("handles single-view data without grouping", {
    poly <- sf::st_polygon(list(matrix(
      c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_data <- sf::st_sf(
      label = "a",
      view = "flatmap",
      geometry = sf::st_sfc(poly)
    )

    result <- simplify_sf_topology(sf_data, keep = 0.5)

    expect_s3_class(result, "sf")
    expect_identical(nrow(result), 1L)
  })

  it("groups by filenm prefix when no view column exists", {
    poly_a <- sf::st_polygon(list(matrix(
      c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    poly_b <- sf::st_polygon(list(matrix(
      c(10, 10, 11, 10, 11, 11, 10, 11, 10, 10),
      ncol = 2,
      byrow = TRUE
    )))
    poly_c <- sf::st_polygon(list(matrix(
      c(20, 20, 21, 20, 21, 21, 20, 21, 20, 20),
      ncol = 2,
      byrow = TRUE
    )))
    sf_data <- sf::st_sf(
      label = c("a", "b", "c"),
      filenm = c("lateral_1", "lateral_2", "medial_1"),
      geometry = sf::st_sfc(poly_a, poly_b, poly_c)
    )

    result <- simplify_sf_topology(sf_data, keep = 0.5)

    expect_s3_class(result, "sf")
    expect_identical(nrow(result), 3L)
    expect_false(".view_group" %in% names(result))
  })

  it("does not leak .view_group when filenm data forms a single group", {
    poly_a <- sf::st_polygon(list(matrix(
      c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    poly_b <- sf::st_polygon(list(matrix(
      c(10, 10, 11, 10, 11, 11, 10, 11, 10, 10),
      ncol = 2,
      byrow = TRUE
    )))
    sf_data <- sf::st_sf(
      label = c("a", "b"),
      filenm = c("lateral_1", "lateral_2"),
      geometry = sf::st_sfc(poly_a, poly_b)
    )

    result <- simplify_sf_topology(sf_data, keep = 0.5)

    expect_false(".view_group" %in% names(result))
  })
})


describe("smooth_sf_light", {
  it("returns the input unchanged when smoothness is zero or negative", {
    poly <- sf::st_polygon(list(matrix(
      c(0, 0, 1, 0, 1, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_data <- sf::st_sf(label = "a", geometry = sf::st_sfc(poly))

    expect_identical(smooth_sf_light(sf_data, smoothness = 0), sf_data)
    expect_identical(smooth_sf_light(sf_data, smoothness = -1), sf_data)
  })

  it("rounds polygon edges when smoothness is positive", {
    poly <- sf::st_polygon(list(matrix(
      c(0, 0, 4, 0, 4, 4, 0, 4, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_data <- sf::st_sf(label = "a", geometry = sf::st_sfc(poly))

    result <- smooth_sf_light(sf_data, smoothness = 0.5)

    expect_s3_class(result, "sf")
    expect_true(all(sf::st_is_valid(result)))
  })
})


two_region_atlas <- function(label_order = c("region_a", "region_b")) {
  jagged <- sf::st_polygon(list(matrix(
    c(0, 0, 0.5, 0.01, 1, 0, 1, 1, 0.5, 0.99, 0, 1, 0, 0),
    ncol = 2,
    byrow = TRUE
  )))
  square <- sf::st_polygon(list(matrix(
    c(10, 10, 11, 10, 11, 11, 10, 11, 10, 10),
    ncol = 2,
    byrow = TRUE
  )))
  polys <- list(region_a = jagged, region_b = square)[label_order]

  sf_obj <- sf::st_sf(
    label = label_order,
    view = "v1",
    geometry = sf::st_sfc(polys[[1]], polys[[2]])
  )
  ggseg.formats::ggseg_atlas(
    atlas = "t",
    type = "subcortical",
    palette = c(region_a = "#000000", region_b = "#111111"),
    core = data.frame(
      label = label_order,
      region = label_order,
      stringsAsFactors = FALSE
    ),
    data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
  )
}

describe("atlas_smooth", {
  it("warns when atlas has no 2D geometry", {
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "cortical",
      palette = c(a = "#000000"),
      core = data.frame(label = "a", region = "a", stringsAsFactors = FALSE),
      data = ggseg.formats::ggseg_data_cortical(
        vertices = data.frame(
          stringsAsFactors = FALSE,
          label = "a",
          vertices = I(list(1:3))
        )
      )
    )

    expect_warning(
      {
        result <- atlas_smooth(atlas)
      },
      "no 2D geometry"
    )
    expect_null(ggseg.formats::atlas_geom(result))
  })

  it("simplifies atlas sf data", {
    poly <- sf::st_polygon(list(matrix(
      c(0, 0, 0.5, 0.01, 1, 0, 1, 1, 0.5, 0.99, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_obj <- sf::st_sf(
      label = "a",
      view = "v1",
      geometry = sf::st_sfc(poly)
    )
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = c(a = "#000000"),
      core = data.frame(label = "a", region = "a", stringsAsFactors = FALSE),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )

    result <- atlas_simplify(atlas, keep = 0.5)

    expect_s3_class(ggseg.formats::atlas_geom(result), "sf")
    expect_true(all(sf::st_is_valid(ggseg.formats::atlas_geom(result))))
  })

  it("simplifies a polygon-backed atlas and preserves the representation", {
    poly <- sf::st_polygon(list(matrix(
      c(0, 0, 0.5, 0.01, 1, 0, 1, 1, 0.5, 0.99, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_obj <- sf::st_sf(label = "a", view = "v1", geometry = sf::st_sfc(poly))
    atlas <- ggseg.formats::as_polygon_atlas(
      ggseg.formats::ggseg_atlas(
        atlas = "t",
        type = "subcortical",
        palette = c(a = "#000000"),
        core = data.frame(label = "a", region = "a", stringsAsFactors = FALSE),
        data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
      )
    )
    expect_true(ggseg.formats::is_atlas_polygon(atlas))

    result <- atlas_simplify(atlas, keep = 0.5)

    # representation round-trips back to polygons, not sf
    expect_true(ggseg.formats::is_atlas_polygon(result))
    expect_true(all(sf::st_is_valid(ggseg.formats::atlas_sf(result))))
    expect_identical(ggseg.formats::atlas_geom(result)$label, "a")
  })

  it("simplifies a legacy sf-slot atlas into a compliant sf atlas", {
    poly <- sf::st_polygon(list(matrix(
      c(0, 0, 0.5, 0.01, 1, 0, 1, 1, 0.5, 0.99, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_obj <- sf::st_sf(label = "a", view = "v1", geometry = sf::st_sfc(poly))
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = c(a = "#000000"),
      core = data.frame(label = "a", region = "a", stringsAsFactors = FALSE),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )
    # simulate a released atlas whose geometry lives in the legacy $sf slot
    atlas@data$sf <- atlas_geom(atlas)
    atlas@data$geom <- NULL

    result <- atlas_simplify(atlas, keep = 0.5)

    expect_true(ggseg.formats::is_ggseg_atlas(result))
    expect_true(ggseg.formats::is_atlas_sf(result))
    expect_identical(ggseg.formats::atlas_geom(result)$label, "a")
    expect_true(all(sf::st_is_valid(ggseg.formats::atlas_sf(result))))
  })

  it("errors when both labels and exclude are specified", {
    atlas <- two_region_atlas()
    expect_error(
      atlas_smooth(atlas, pattern = "region_a", exclude = "region_b"),
      "only one of"
    )
  })

  it("closes jagged edges", {
    atlas <- two_region_atlas()
    before <- ggseg.formats::atlas_geom(atlas)
    region_a <- function(geom) geom$geometry[geom$label == "region_a"]

    result <- atlas_smooth(atlas, smoothness = 0.6)
    geom <- ggseg.formats::atlas_geom(result)

    expect_true(all(sf::st_is_valid(geom)))
    # The outline moves. The vertex count need not: rounding a corner adds
    # arc vertices and the trim takes them back off again.
    expect_false(identical(
      sf::st_coordinates(region_a(geom)),
      sf::st_coordinates(region_a(before))
    ))
  })

  it("only simplifies labels matched by `labels`, leaving the rest untouched", {
    atlas <- two_region_atlas()
    before <- ggseg.formats::atlas_geom(atlas)

    result <- atlas_simplify(atlas, keep = 0.3, pattern = "region_a")
    geom <- ggseg.formats::atlas_geom(result)

    n_before_a <- nrow(sf::st_coordinates(
      before$geometry[before$label == "region_a"]
    ))
    n_after_a <- nrow(sf::st_coordinates(
      geom$geometry[geom$label == "region_a"]
    ))
    expect_lt(n_after_a, n_before_a)

    expect_true(isTRUE(sf::st_equals(
      geom$geometry[geom$label == "region_b"][[1]],
      before$geometry[before$label == "region_b"][[1]],
      sparse = FALSE
    )[1, 1]))
  })

  it("only simplifies labels not matched by `exclude`", {
    atlas <- two_region_atlas()
    before <- ggseg.formats::atlas_geom(atlas)

    result <- atlas_simplify(atlas, keep = 0.3, exclude = "region_b")
    geom <- ggseg.formats::atlas_geom(result)

    n_before_a <- nrow(sf::st_coordinates(
      before$geometry[before$label == "region_a"]
    ))
    n_after_a <- nrow(sf::st_coordinates(
      geom$geometry[geom$label == "region_a"]
    ))
    expect_lt(n_after_a, n_before_a)

    expect_true(isTRUE(sf::st_equals(
      geom$geometry[geom$label == "region_b"][[1]],
      before$geometry[before$label == "region_b"][[1]],
      sparse = FALSE
    )[1, 1]))
  })

  it("preserves the caller's row order when subsetting by label", {
    atlas <- two_region_atlas(label_order = c("region_b", "region_a"))

    result <- atlas_simplify(atlas, keep = 0.3, exclude = "region_a")
    geom <- ggseg.formats::atlas_geom(result)

    expect_identical(geom$label, c("region_b", "region_a"))
  })

  it("returns the atlas unchanged when smoothness is 0", {
    atlas <- two_region_atlas()
    result <- atlas_smooth(atlas, smoothness = 0)
    expect_identical(result, atlas)
  })

  it("warns rather than silently doing nothing when no label matches", {
    atlas <- two_region_atlas()

    expect_warning(
      result <- atlas_smooth(atlas, pattern = "no_such_region"),
      "No labels matched"
    )
    expect_identical(
      ggseg.formats::atlas_geom(result),
      ggseg.formats::atlas_geom(atlas)
    )
  })
})


describe("count_vertices", {
  it("reports one count per label, named, in the atlas's order", {
    counts <- count_vertices(two_region_atlas())

    # The jagged polygon is a 7-row ring, the square a 5-row one.
    expect_identical(counts, c(region_a = 7L, region_b = 5L))
  })

  it("sums a label that is drawn on more than one view", {
    square <- sf::st_polygon(list(matrix(
      c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_obj <- sf::st_sf(
      label = c("region_a", "region_a"),
      view = c("lateral", "medial"),
      geometry = sf::st_sfc(square, square)
    )
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = c(region_a = "#000000"),
      core = data.frame(label = "region_a", region = "region_a"),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )

    expect_identical(count_vertices(atlas), c(region_a = 10L))
  })

  it("counts geometry under a missing label rather than dropping it", {
    # The total is documented to agree with the large-atlas warning, which
    # counts every row. Dropping an NA level would quietly under-report.
    square <- sf::st_polygon(list(matrix(
      c(0, 0, 1, 0, 1, 1, 0, 1, 0, 0),
      ncol = 2,
      byrow = TRUE
    )))
    sf_obj <- sf::st_sf(
      label = c("region_a", NA),
      view = "lateral",
      geometry = sf::st_sfc(square, square)
    )
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = c(region_a = "#000000"),
      core = data.frame(label = "region_a", region = "region_a"),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )

    expect_identical(
      sum(count_vertices(atlas)),
      sum(vertices_per_row(ggseg.formats::atlas_sf(atlas)))
    )
  })

  it("falls when simplification drops geometry", {
    atlas <- two_region_atlas()
    before <- sum(count_vertices(atlas))

    after <- sum(count_vertices(atlas_simplify(atlas, keep = 0.5)))

    expect_lt(after, before)
  })
})


describe("atlas_simplify", {
  it("rejects a keep outside 0-1", {
    atlas <- two_region_atlas()
    expect_error(atlas_simplify(atlas, keep = 0), "between 0 and 1")
    expect_error(atlas_simplify(atlas, keep = 1.5), "between 0 and 1")
    expect_error(atlas_simplify(atlas, keep = "half"), "single number")
  })

  it("rejects labels and exclude together", {
    atlas <- two_region_atlas()
    expect_error(
      atlas_simplify(atlas, keep = 0.3, pattern = "a", exclude = "b"),
      "only one of"
    )
  })

  it("warns rather than silently doing nothing when no label matches", {
    atlas <- two_region_atlas()

    expect_warning(
      result <- atlas_simplify(atlas, keep = 0.3, pattern = "no_such_region"),
      "No labels matched"
    )
    expect_identical(
      ggseg.formats::atlas_geom(result),
      ggseg.formats::atlas_geom(atlas)
    )
  })
})


describe("atlas_smooth(method =)", {
  # A square ring: a solid square with a square hole. Morphological closing
  # fills holes narrower than `smoothness`; corner-rounding methods do not.
  ring_atlas <- function() {
    outer <- list(cbind(
      c(0, 40, 40, 0, 0),
      c(0, 0, 40, 40, 0)
    ))
    hole <- list(cbind(
      c(18, 22, 22, 18, 18),
      c(18, 18, 22, 22, 18)
    ))
    geom <- sf::st_sf(
      label = "ring",
      view = "axial",
      geometry = sf::st_sfc(sf::st_polygon(c(outer, hole)))
    )
    ggseg.formats::ggseg_atlas(
      atlas = "test",
      type = "subcortical",
      core = data.frame(
        hemi = "midline",
        region = "ring",
        label = "ring",
        stringsAsFactors = FALSE
      ),
      data = ggseg.formats::ggseg_data_subcortical(geom = geom)
    )
  }

  hole_open <- function(atlas) {
    area <- sum(as.numeric(sf::st_area(
      ggseg.formats::atlas_geom(ggseg.formats::as_sf_atlas(atlas))
    )))
    # 40x40 outer minus 4x4 hole = 1584; a filled hole gives ~1600
    area < 1595
  }

  it("keeps narrow holes open with the default method", {
    # The default has to preserve sulci: a brain's shape is largely its
    # holes, so a default that fills them is wrong on unseen geometry.
    result <- atlas_smooth(ring_atlas(), smoothness = 0.6)
    expect_true(hole_open(result))
  })

  it("closes narrow holes when close is asked for", {
    result <- atlas_smooth(ring_atlas(), smoothness = 0.6, method = "close")
    expect_false(hole_open(result))
  })

  it("keeps holes open with chaikin", {
    result <- atlas_smooth(
      ring_atlas(),
      smoothness = 0.6,
      method = "chaikin"
    )
    expect_true(hole_open(result))
  })

  it("keeps holes open with ksmooth", {
    result <- atlas_smooth(
      ring_atlas(),
      smoothness = 0.4,
      method = "ksmooth"
    )
    expect_true(hole_open(result))
  })

  it("defaults to chaikin", {
    expect_identical(
      atlas_smooth(ring_atlas(), smoothness = 0.6),
      atlas_smooth(
        ring_atlas(),
        smoothness = 0.6,
        method = "chaikin"
      )
    )
  })

  it("rejects an unknown method", {
    expect_error(
      atlas_smooth(ring_atlas(), smoothness = 0.6, method = "wibble"),
      "should be one of"
    )
  })

  it("is a no-op when smoothness is 0 regardless of method", {
    a <- ring_atlas()
    expect_identical(
      atlas_smooth(a, smoothness = 0, method = "chaikin"),
      a
    )
  })
})


describe("smoothness scale", {
  it("rejects values outside 0-1 with conversion guidance", {
    a <- ggseg.formats::as_sf_atlas(ggseg.formats::aseg())
    expect_error(atlas_smooth(a, smoothness = 3), "between 0 and 1")
    expect_error(atlas_smooth(a, smoothness = -1), "between 0 and 1")
  })

  it("maps the same strength to each method's native units", {
    expect_identical(native_smoothness(0.4, "chaikin"), 2L)
    expect_equal(
      native_smoothness(0.4, "close"),
      2,
      tolerance = testthat_tolerance()
    )
    expect_equal(
      native_smoothness(0.4, "ksmooth"),
      2,
      tolerance = testthat_tolerance()
    )
  })

  it("never gives chaikin fewer than one refinement", {
    expect_identical(native_smoothness(0.01, "chaikin"), 1L)
  })

  it("keeps spline at or above its meaningful floor", {
    expect_gte(native_smoothness(0.01, "spline"), 2)
  })
})


# A 3x3 grid of parcels sharing every interior edge.
grid_atlas <- function(n = 3L, cell = 10, steps = 8L) {
  edge <- function(from, to) {
    t <- seq(0, 1, length.out = steps + 1L)[-(steps + 1L)]
    cbind(
      from[1L] + t * (to[1L] - from[1L]),
      from[2L] + t * (to[2L] - from[2L])
    )
  }
  cells <- expand.grid(col = seq_len(n), row = seq_len(n))
  squares <- lapply(seq_len(nrow(cells)), function(i) {
    x0 <- (cells$col[i] - 1L) * cell
    y0 <- (cells$row[i] - 1L) * cell
    corners <- list(
      c(x0, y0),
      c(x0 + cell, y0),
      c(x0 + cell, y0 + cell),
      c(x0, y0 + cell)
    )
    ring <- rbind(
      edge(corners[[1L]], corners[[2L]]),
      edge(corners[[2L]], corners[[3L]]),
      edge(corners[[3L]], corners[[4L]]),
      edge(corners[[4L]], corners[[1L]])
    )
    sf::st_polygon(list(rbind(ring, ring[1L, ])))
  })
  labels <- paste0("r", seq_len(nrow(cells)))
  sf_obj <- sf::st_sf(
    label = labels,
    view = "v1",
    geometry = sf::st_sfc(squares)
  )
  sf_obj <- sf::st_cast(sf::st_make_valid(sf_obj), "MULTIPOLYGON")
  palette <- stats::setNames(rep("#000000", length(labels)), labels)
  ggseg.formats::ggseg_atlas(
    atlas = "grid",
    type = "subcortical",
    palette = palette,
    core = data.frame(
      label = labels,
      region = labels,
      stringsAsFactors = FALSE
    ),
    data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
  )
}

gap_area <- function(atlas) {
  geom <- ggseg.formats::atlas_geom(ggseg.formats::as_sf_atlas(atlas))
  union <- sf::st_union(sf::st_make_valid(sf::st_geometry(geom)))
  polys <- sf::st_cast(sf::st_cast(union, "MULTIPOLYGON"), "POLYGON")
  total <- 0
  for (poly in polys) {
    if (length(poly) < 2L) {
      next
    }
    for (ring in poly[-1L]) {
      total <- total + as.numeric(sf::st_area(sf::st_polygon(list(ring))))
    }
  }
  total
}

n_vertices <- function(atlas) {
  sum(vertices_per_row(ggseg.formats::atlas_sf(atlas)))
}

describe("close_gaps", {
  it("closes the slivers smoothing opens", {
    atlas <- grid_atlas()

    unrepaired <- atlas_smooth(atlas, smoothness = 0.4, close_gaps = FALSE)
    repaired <- atlas_smooth(atlas, smoothness = 0.4)

    expect_gt(gap_area(unrepaired), 0)
    expect_identical(gap_area(repaired), 0)
  })

  it("closes the slivers simplification opens", {
    atlas <- atlas_smooth(grid_atlas(n = 4L), smoothness = 0.4)

    unrepaired <- atlas_simplify(atlas, keep = 0.3, close_gaps = FALSE)
    repaired <- atlas_simplify(atlas, keep = 0.3)

    expect_lte(gap_area(repaired), gap_area(unrepaired))
  })

  it("leaves space between separate structures alone", {
    islands <- sf::st_sf(
      label = c("a", "b"),
      view = "v1",
      geometry = sf::st_sfc(
        sf::st_buffer(sf::st_point(c(0, 0)), 1),
        sf::st_buffer(sf::st_point(c(10, 0)), 1)
      )
    )

    result <- close_coverage_gaps(islands, islands)

    expect_equal(
      as.numeric(sf::st_area(sf::st_union(sf::st_geometry(result)))),
      as.numeric(sf::st_area(sf::st_union(sf::st_geometry(islands)))),
      tolerance = 1e-9
    )
  })

  it("repairs a row that simplification left as a geometry collection", {
    square <- function(x0, y0, x1 = x0 + 1, y1 = y0 + 1) {
      sf::st_polygon(list(rbind(
        c(x0, y0),
        c(x1, y0),
        c(x1, y1),
        c(x0, y1),
        c(x0, y0)
      )))
    }
    cells <- expand.grid(x = 0:2, y = 0:2)
    before <- sf::st_sf(
      label = paste0("r", seq_len(nrow(cells))),
      view = "v1",
      geometry = sf::st_sfc(Map(square, cells$x, cells$y))
    )
    centre <- which(cells$x == 1 & cells$y == 1)
    shaved <- sf::st_geometrycollection(list(
      square(1, 1, x1 = 1.9),
      sf::st_linestring(rbind(c(1.9, 1), c(1.9, 2)))
    ))
    after <- before
    sf::st_geometry(after)[centre] <- sf::st_sfc(shaved)

    result <- close_coverage_gaps(after, before)

    expect_equal(
      as.numeric(sf::st_area(sf::st_union(sf::st_geometry(result)))),
      9,
      tolerance = 1e-9
    )
    expect_false(any(sf::st_is(sf::st_geometry(result), "GEOMETRYCOLLECTION")))
  })

  it("ignores a backdrop that covers the parcellation", {
    atlas <- grid_atlas()
    geom <- ggseg.formats::atlas_geom(atlas)
    backdrop <- sf::st_sf(
      label = "cortex",
      view = "v1",
      geometry = sf::st_sfc(sf::st_union(sf::st_geometry(geom)))
    )
    backdrop <- sf::st_cast(backdrop, "MULTIPOLYGON")

    expect_identical(
      is_backdrop_row(rbind(backdrop, geom)),
      c(TRUE, rep(FALSE, nrow(geom)))
    )
  })
})

describe("simplify_sf_topology", {
  it("hands the rows back in the order they arrived in", {
    squares <- lapply(seq_len(6L), function(i) {
      sf::st_polygon(list(matrix(
        c(i, 0, i + 1, 0, i + 1, 1, i + 0.5, 0.4, i, 1, i, 0),
        ncol = 2,
        byrow = TRUE
      )))
    })
    sf_obj <- sf::st_sf(
      label = paste0("r", seq_len(6L)),
      view = rep(c("a", "b"), each = 3L),
      geometry = sf::st_sfc(squares)
    )
    sf_obj <- sf_obj[c(1L, 4L, 2L, 5L, 3L, 6L), ]

    result <- simplify_sf_topology(sf_obj, keep = 0.5)

    expect_identical(result$label, sf_obj$label)
    expect_identical(result$view, sf_obj$view)
  })
})

describe("atlas_smooth vertex budget", {
  it("does not leave the atlas larger than it found it, closing", {
    atlas <- grid_atlas(n = 4L)

    expect_lte(
      n_vertices(atlas_smooth(atlas, 0.4, method = "close")),
      n_vertices(atlas)
    )
  })

  it("holds a vertex-moving default near the size it found", {
    # Moving vertices cannot shrink geometry the way a close does.
    atlas <- grid_atlas(n = 4L)
    free <- n_vertices(atlas_smooth(atlas, 0.4, vertex_budget = "free"))
    preserved <- n_vertices(atlas_smooth(atlas, 0.4))

    expect_gt(free, 2 * n_vertices(atlas))
    expect_lt(preserved, 1.1 * n_vertices(atlas))
  })

  it("never hands back more than the rounding gave it", {
    # Closing its own gaps can cost more than the simplification saved.
    simplified <- ggseg.formats::atlas_geom(
      ggseg.formats::as_sf_atlas(atlas_simplify(grid_atlas(n = 4L), 0.25))
    )

    untrimmed <- smooth_sf_light(simplified, smoothness = 0.4, method = "close")
    trimmed <- trim_rounded_corners(
      untrimmed,
      simplified,
      pattern = NULL,
      exclude = NULL,
      close_gaps = TRUE
    )

    expect_gt(
      sum(vertices_per_row(untrimmed)),
      sum(vertices_per_row(simplified))
    )
    expect_lte(
      sum(vertices_per_row(trimmed)),
      sum(vertices_per_row(untrimmed))
    )
  })

  it("rounds the corners it was asked to round", {
    atlas <- grid_atlas()

    smoothed <- atlas_smooth(atlas, smoothness = 0.4)

    corner <- function(a) {
      geom <- ggseg.formats::atlas_geom(ggseg.formats::as_sf_atlas(a))
      as.numeric(sf::st_area(sf::st_union(sf::st_geometry(geom))))
    }
    expect_lt(corner(smoothed), corner(atlas))
  })

  it("still honours a preceding simplification", {
    atlas <- grid_atlas(n = 4L)

    simplified <- atlas_simplify(atlas, keep = 0.25)
    smoothed <- atlas_smooth(simplified, smoothness = 0.4)

    expect_lt(n_vertices(smoothed), n_vertices(atlas))
    expect_lte(n_vertices(smoothed), n_vertices(simplified) * 1.1)
  })

  it("trims only the labels it smoothed", {
    atlas <- grid_atlas()
    untouched <- ggseg.formats::atlas_geom(
      ggseg.formats::as_sf_atlas(atlas)
    )

    smoothed <- atlas_smooth(atlas, smoothness = 0.4, pattern = "^r1$")
    geom <- ggseg.formats::atlas_geom(ggseg.formats::as_sf_atlas(smoothed))

    others <- geom$label != "r1"
    expect_identical(
      vertices_per_row(geom[others, , drop = FALSE]),
      vertices_per_row(untouched[others, , drop = FALSE])
    )
  })
})

describe("atlas_polish", {
  # A staircase with enough corners that rounding has something to cost.
  staircase_atlas <- function() {
    step <- do.call(
      rbind,
      lapply(0:9, function(i) {
        matrix(c(i, i, i + 1, i, i + 1, i + 1), ncol = 2, byrow = TRUE)
      })
    )
    ring <- rbind(step, matrix(c(10, 20, 0, 20, 0, 0), ncol = 2, byrow = TRUE))
    sf_obj <- sf::st_sf(
      label = c("region1", "region2"),
      view = "v1",
      geometry = sf::st_sfc(
        sf::st_polygon(list(ring)),
        sf::st_polygon(list(ring + 40))
      )
    )
    ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = c(region1 = "#000000", region2 = "#111111"),
      core = data.frame(
        label = c("region1", "region2"),
        region = c("region1", "region2"),
        stringsAsFactors = FALSE
      ),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )
  }
  n_vertices <- function(atlas) {
    sum(vapply(
      sf::st_geometry(ggseg.formats::atlas_sf(atlas)),
      function(g) nrow(sf::st_coordinates(g)),
      integer(1)
    ))
  }

  it("rounds the corners a bare simplify would leave square", {
    atlas <- staircase_atlas()

    simplified <- atlas_simplify(atlas, keep = 0.8, close_gaps = FALSE)
    polished <- atlas_polish(
      atlas,
      keep = 0.8,
      smoothness = 0.6,
      close_gaps = FALSE
    )

    expect_false(identical(
      sf::st_geometry(ggseg.formats::atlas_sf(polished)),
      sf::st_geometry(ggseg.formats::atlas_sf(simplified))
    ))
  })

  it("spends fewer vertices on a smaller budget", {
    atlas <- staircase_atlas()

    expect_lt(
      n_vertices(atlas_polish(atlas, keep = 0.2, close_gaps = FALSE)),
      n_vertices(atlas_polish(atlas, keep = 0.9, close_gaps = FALSE))
    )
  })

  it("leaves the shape of labels the selection excludes alone", {
    atlas <- staircase_atlas()

    polished <- atlas_polish(
      atlas,
      keep = 0.3,
      exclude = "^region1",
      close_gaps = FALSE
    )

    before <- ggseg.formats::atlas_sf(atlas)
    after <- ggseg.formats::atlas_sf(polished)
    untouched <- before$label == "region1"

    # geometry_op_subset() runs st_make_valid() over the whole frame.
    expect_true(sf::st_equals(
      sf::st_geometry(after)[untouched],
      sf::st_geometry(before)[untouched],
      sparse = FALSE
    )[1, 1])
    expect_false(sf::st_equals(
      sf::st_geometry(after)[!untouched],
      sf::st_geometry(before)[!untouched],
      sparse = FALSE
    )[1, 1])
  })
})


describe("atlas_smooth(vertex_budget =)", {
  it("lets the rounding cost vertices only when told it may", {
    poly <- sf::st_polygon(list(rbind(
      do.call(
        rbind,
        lapply(0:9, function(i) {
          matrix(c(i, i, i + 1, i, i + 1, i + 1), ncol = 2, byrow = TRUE)
        })
      ),
      matrix(c(10, 20, 0, 20, 0, 0), ncol = 2, byrow = TRUE)
    )))
    sf_obj <- sf::st_sf(label = "a", view = "v1", geometry = sf::st_sfc(poly))
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = c(a = "#000000"),
      core = data.frame(label = "a", region = "a", stringsAsFactors = FALSE),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )
    n <- function(x) {
      nrow(sf::st_coordinates(ggseg.formats::atlas_sf(x)))
    }

    preserved <- atlas_smooth(atlas, smoothness = 0.6, close_gaps = FALSE)
    freed <- atlas_smooth(
      atlas,
      smoothness = 0.6,
      vertex_budget = "free",
      close_gaps = FALSE
    )

    expect_gt(n(freed), n(preserved))
  })

  it("takes only the budgets it offers", {
    expect_error(
      atlas_smooth(
        structure(list(), class = "ggseg_atlas"),
        vertex_budget = "cheap"
      ),
      "should be one of"
    )
  })
})


describe("check_smoothness", {
  it("accepts NULL and a single number in range", {
    expect_no_error(check_smoothness(NULL))
    expect_no_error(check_smoothness(0))
    expect_no_error(check_smoothness(0.4))
    expect_no_error(check_smoothness(1))
  })

  it("refuses NA rather than silently skipping the smoothing", {
    expect_error(check_smoothness(NA), "single number between 0 and 1")
  })

  it("refuses a character rather than failing later in the smoother", {
    expect_error(check_smoothness("0.5"), "single number between 0 and 1")
  })

  it("refuses input that is not length 1", {
    expect_error(check_smoothness(c(0.1, 0.2)), "single number between 0 and 1")
  })

  it("still refuses a number out of range", {
    expect_error(check_smoothness(2), "must be between 0 and 1")
  })
})


describe("label selection by function", {
  dk <- ggseg.formats::dk()

  it("asks a function given as labels or exclude about the atlas", {
    by_function <- atlas_simplify(dk, keep = 0.5, pattern = context_pattern)
    by_pattern <- atlas_simplify(dk, keep = 0.5, pattern = context_pattern(dk))

    expect_identical(by_function, by_pattern)
  })

  it("selects the context an earlier step in the same pipe created", {
    polished <- dk |>
      ggseg.formats::atlas_region_contextual("bankssts", match_on = "label") |>
      atlas_dilate(1, pattern = context_pattern)
    untouched <- dk |>
      ggseg.formats::atlas_region_contextual("bankssts", match_on = "label")

    changed <- function(atlas, label) {
      before <- atlas_sf(untouched)
      after <- atlas_sf(atlas)
      !identical(
        sf::st_area(before[before$label == label, ]),
        sf::st_area(after[after$label == label, ])
      )
    }
    expect_true(changed(polished, "lh_bankssts"))
    expect_false(changed(polished, "lh_precuneus"))
  })

  it("rejects a function that does not return one pattern", {
    expect_error(
      atlas_smooth(dk, pattern = function(atlas) c("a", "b")),
      "must return one pattern"
    )
  })
})


describe("labels and exclude leave everything else untouched", {
  # `exclude` has to mean untouched.
  geom_of <- function(atlas, label) {
    g <- ggseg.formats::atlas_geom(atlas)
    g$geometry[[which(g$label == label)]]
  }
  others <- function(atlas, label) {
    g <- ggseg.formats::atlas_geom(atlas)
    g$label[g$label != label]
  }
  all_identical <- function(a, b, labels) {
    all(vapply(
      labels,
      function(l) identical(geom_of(a, l), geom_of(b, l)),
      logical(1)
    ))
  }

  it("atlas_smooth() does not touch an excluded label", {
    a <- aseg()
    b <- atlas_smooth(a, smoothness = 1, exclude = "^cortex")
    expect_identical(geom_of(a, "cortex"), geom_of(b, "cortex"))
  })

  it("atlas_smooth() does not touch anything labels did not select", {
    a <- aseg()
    target <- ggseg.formats::atlas_geom(a)$label[[2]]
    b <- atlas_smooth(a, smoothness = 1, pattern = paste0("^", target, "$"))
    expect_true(all_identical(a, b, others(a, target)))
  })

  it("still changes what it was asked to change", {
    # Guards the obvious failure mode of the fix: restoring everything.
    a <- aseg()
    target <- ggseg.formats::atlas_geom(a)$label[[2]]
    b <- atlas_smooth(a, smoothness = 1, pattern = paste0("^", target, "$"))
    expect_false(identical(geom_of(a, target), geom_of(b, target)))
  })

  it("atlas_simplify() does not touch an excluded label", {
    a <- aseg()
    b <- atlas_simplify(a, keep = 0.3, exclude = "^cortex")
    expect_identical(geom_of(a, "cortex"), geom_of(b, "cortex"))
  })

  it("atlas_polish() does not touch an excluded label", {
    a <- aseg()
    b <- atlas_polish(a, keep = 0.3, smoothness = 0.4, exclude = "^cortex")
    expect_identical(geom_of(a, "cortex"), geom_of(b, "cortex"))
  })

  it("holds for an atlas whose coordinates are stored as arrays", {
    # tracula stores x/y as arrays rather than plain numerics. Restoring the
    # values but not the storage left the row equal and not identical.
    a <- tracula()
    target <- ggseg.formats::atlas_geom(a)$label[[1]]
    b <- atlas_smooth(a, smoothness = 1, pattern = paste0("^", target, "$"))
    expect_true(all_identical(a, b, others(a, target)))
    # Without this the assertion above is satisfied by doing nothing at all.
    expect_false(identical(geom_of(a, target), geom_of(b, target)))
  })

  it("keeps each view's geometry on its own row for a multi-view sf atlas", {
    # The match key carries `view` as well as `label`.
    a <- ggseg.formats::as_sf_atlas(aseg())
    g <- ggseg.formats::atlas_geom(a)
    b <- atlas_smooth(a, smoothness = 1, exclude = "^cortex")
    gb <- ggseg.formats::atlas_geom(b)

    excluded <- which(g$label == "cortex")
    expect_gt(length(excluded), 1L)
    expect_gt(length(unique(g$view[excluded])), 1L)

    moved <- excluded[
      !vapply(
        excluded,
        function(i) {
          identical(sf::st_geometry(g)[[i]], sf::st_geometry(gb)[[i]])
        },
        logical(1)
      )
    ]
    expect_identical(moved, integer(0))
  })

  it("restores an sf atlas byte-identically, not merely to the same shape", {
    # The sf branch of the restore was reachable but only ever asserted with
    # st_equals(), which the unfixed code already satisfied.
    a <- ggseg.formats::as_sf_atlas(aseg())
    g <- ggseg.formats::atlas_geom(a)
    b <- atlas_smooth(a, smoothness = 1, exclude = "^cortex")
    gb <- ggseg.formats::atlas_geom(b)

    keep <- which(g$label == "cortex")
    expect_identical(sf::st_geometry(g)[keep], sf::st_geometry(gb)[keep])
    expect_false(identical(
      sf::st_geometry(g)[-keep],
      sf::st_geometry(gb)[-keep]
    ))
  })

  it("atlas_polish() honours labels, not only exclude", {
    a <- aseg()
    b <- atlas_polish(a, keep = 0.3, smoothness = 0.4, pattern = "^cortex$")
    expect_false(identical(geom_of(a, "cortex"), geom_of(b, "cortex")))
    expect_true(all_identical(a, b, others(a, "cortex")))
  })

  it("atlas_dilate() does not touch an excluded label", {
    # tracula stores coordinates as arrays, so the sf round-trip reclassed
    # them even though dilation only writes into the selected rows.
    a <- tracula()
    target <- ggseg.formats::atlas_geom(a)$label[[1]]
    b <- atlas_dilate(a, 0.2, exclude = paste0("^", target, "$"))
    expect_identical(geom_of(a, target), geom_of(b, target))
    expect_false(all_identical(a, b, others(a, target)))
  })

  it("close_gaps does not reach an excluded label", {
    # close_gaps ran atlas-wide, so it moved excluded geometry even when the
    # operation itself had skipped it.
    a <- aseg()
    b <- atlas_smooth(a, smoothness = 1, exclude = "^cortex", close_gaps = TRUE)
    expect_identical(geom_of(a, "cortex"), geom_of(b, "cortex"))
  })
})


describe("claim_pieces()", {
  square <- function(x0, y0, w = 1) {
    sf::st_polygon(list(cbind(
      c(x0, x0 + w, x0 + w, x0, x0),
      c(y0, y0, y0 + w, y0 + w, y0)
    )))
  }

  it("gives a sliver to a bordering row the operation selected", {
    # A sliver handed to an unselected row is thrown away.
    geom <- sf::st_sfc(square(0, 0), square(1, 0))
    sliver <- sf::st_sfc(square(0.9, 0.2, 0.2))

    expect_identical(claim_pieces(sliver, geom), 1L)
    expect_identical(claim_pieces(sliver, geom, c(FALSE, TRUE)), 2L)
    expect_identical(claim_pieces(sliver, geom, c(TRUE, FALSE)), 1L)
  })

  it("falls back to the first bordering row when none is selected", {
    geom <- sf::st_sfc(square(0, 0), square(1, 0))
    sliver <- sf::st_sfc(square(0.9, 0.2, 0.2))
    expect_identical(claim_pieces(sliver, geom, c(FALSE, FALSE)), 1L)
  })
})


describe("the labels/pattern rename", {
  # `class =` is load-bearing: expect_no_warning() misses lifecycle.
  expect_renamed <- function(old_call, new_call) {
    expect_warning(
      old <- old_call(),
      class = "lifecycle_warning_deprecated"
    )
    expect_no_warning(
      new <- new_call(),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(old, new)
  }

  it("blames the caller, not the package", {
    atlas <- two_region_atlas()
    seen <- new.env(parent = emptyenv())
    seen$msg <- character()
    withCallingHandlers(
      atlas_simplify(atlas, keep = 0.3, labels = "region_a"),
      lifecycle_warning_deprecated = function(w) {
        seen$msg <- c(seen$msg, rlang::cnd_message(w, inherit = TRUE))
        invokeRestart("muffleWarning")
      }
    )

    expect_length(seen$msg, 1L)
    expect_false(grepl("report the issue", seen$msg, fixed = TRUE))
  })

  it("treats an explicit NULL as not supplied", {
    atlas <- two_region_atlas()
    expect_no_warning(
      null_labels <- atlas_simplify(atlas, keep = 0.3, labels = NULL),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(null_labels, atlas_simplify(atlas, keep = 0.3))
  })

  it("accepts pattern alongside an explicit NULL labels", {
    atlas <- two_region_atlas()
    expect_no_warning(
      both <- atlas_simplify(
        atlas,
        keep = 0.3,
        pattern = "region_a",
        labels = NULL
      ),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(
      both,
      atlas_simplify(atlas, keep = 0.3, pattern = "region_a")
    )
  })

  it("atlas_simplify() takes the old `labels` spelling", {
    atlas <- two_region_atlas()
    expect_renamed(
      function() atlas_simplify(atlas, keep = 0.3, labels = "region_a"),
      function() atlas_simplify(atlas, keep = 0.3, pattern = "region_a")
    )
  })

  it("atlas_smooth() takes the old `labels` spelling", {
    skip_if_not_installed("smoothr")
    atlas <- two_region_atlas()
    expect_renamed(
      function() atlas_smooth(atlas, smoothness = 0.6, labels = "region_a"),
      function() atlas_smooth(atlas, smoothness = 0.6, pattern = "region_a")
    )
  })

  it("atlas_polish() takes the old `labels` spelling", {
    skip_if_not_installed("smoothr")
    atlas <- two_region_atlas()
    expect_renamed(
      function() atlas_polish(atlas, keep = 0.3, labels = "region_a"),
      function() atlas_polish(atlas, keep = 0.3, pattern = "region_a")
    )
  })

  it("atlas_dilate() takes the old `labels` spelling", {
    atlas <- two_region_atlas()
    expect_renamed(
      function() atlas_dilate(atlas, 0.1, labels = "region_a"),
      function() atlas_dilate(atlas, 0.1, pattern = "region_a")
    )
  })

  it("refuses both spellings at once", {
    atlas <- two_region_atlas()
    for (verb in list(
      function(...) atlas_simplify(atlas, keep = 0.3, ...),
      function(...) atlas_smooth(atlas, ...),
      function(...) atlas_polish(atlas, keep = 0.3, ...),
      function(...) atlas_dilate(atlas, 0.1, ...)
    )) {
      expect_error(
        verb(pattern = "region_a", labels = "region_a"),
        "not both"
      )
    }
  })
})

describe("warn_if_parcel_spans_context", {
  rect <- function(x0, x1, y0, y1) {
    sf::st_polygon(list(matrix(
      c(x0, y0, x1, y0, x1, y1, x0, y1, x0, y0),
      ncol = 2,
      byrow = TRUE
    )))
  }

  contour_fixture <- function(parcel) {
    contours <- sf::st_sf(
      filenm = c("axial_1_cortex", "axial_1_Amygdala_r"),
      geometry = sf::st_sfc(
        sf::st_multipolygon(list(rect(0, 100, 0, 100))),
        parcel
      )
    )
    file <- withr::local_tempfile(
      fileext = ".rda",
      .local_envir = parent.frame()
    )
    save_contours_fixture(file, contours = contours)
    file
  }

  slabs <- data.frame(
    name = "axial_1",
    type = "axial",
    start = 85,
    end = 95,
    stringsAsFactors = FALSE
  )

  mock_loader <- function() {
    local_mocked_bindings(
      make_multipolygon = function(f) {
        env <- new.env()
        load(f, envir = env)
        env$contours
      },
      layout_volumetric_views = function(df) df,
      .env = parent.frame()
    )
  }

  it("warns when a parcel piece spans most of the backdrop", {
    leaked <- sf::st_multipolygon(list(
      rect(40, 55, 40, 55),
      rect(1, 50, 1, 99)
    ))
    file <- contour_fixture(leaked)
    mock_loader()

    expect_warning(
      build_contour_sf(file, slabs),
      class = "ggseg_parcel_spans_context"
    )
  })

  it("stays silent for a structure that is merely large", {
    big <- sf::st_multipolygon(list(rect(20, 60, 20, 50)))
    file <- contour_fixture(big)
    mock_loader()

    expect_no_warning(build_contour_sf(file, slabs))
  })
})
