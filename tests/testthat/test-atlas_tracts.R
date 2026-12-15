.cap <- new.env()

describe("create_tract_from_tractography", {
  it("creates atlas from coordinate matrices", {
    tracts <- list(
      cst_left = matrix(c(-(1:20), rep(0, 40)), ncol = 3),
      cst_right = matrix(c(1:20, rep(1, 40)), ncol = 3)
    )

    atlas <- create_tract_from_tractography(
      input_tracts = tracts,
      steps = 1,
      verbose = FALSE
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_identical(atlas_type(atlas), "tract")
    expect_s3_class(atlas_centerlines(atlas), "ggseg_centerlines")
    expect_identical(nrow(atlas_centerlines(atlas)), 2L)
  })

  it("errors when tube_segments is less than 3", {
    tracts <- list(cst_left = matrix(c(-(1:20), rep(0, 40)), ncol = 3))

    expect_error(
      create_tract_from_tractography(
        input_tracts = tracts,
        tube_opts = list(tube_segments = 2),
        steps = 1,
        verbose = FALSE
      ),
      "must be a single integer"
    )
  })

  it("assigns correct labels", {
    tracts <- list(
      cst_left = matrix(c(-(1:20), rep(0, 40)), ncol = 3),
      cst_right = matrix(c(1:20, rep(1, 40)), ncol = 3)
    )

    atlas <- create_tract_from_tractography(
      input_tracts = tracts,
      steps = 1,
      verbose = FALSE
    )

    expect_true("cst_left" %in% atlas_labels(atlas))
    expect_true("cst_right" %in% atlas_labels(atlas))
  })

  it("accepts custom names and colours via input_lut", {
    tracts <- list(
      matrix(c(1:20, rep(0, 40)), ncol = 3),
      matrix(c(1:20, rep(1, 40)), ncol = 3)
    )

    custom_lut <- data.frame(
      stringsAsFactors = FALSE,
      region = c("Tract A", "Tract B"),
      hex = c("#FF0000", "#00FF00")
    )

    atlas <- create_tract_from_tractography(
      input_tracts = tracts,
      input_lut = custom_lut,
      steps = 1,
      verbose = FALSE
    )

    expect_true("Tract_A" %in% atlas_labels(atlas))
    expect_true("Tract_B" %in% atlas_labels(atlas))
    expect_true("#FF0000" %in% atlas_palette(atlas))
    expect_true("#00FF00" %in% atlas_palette(atlas))
  })

  it("creates valid centerline structure for each tract", {
    tracts <- list(
      tract1 = matrix(c(1:20, rep(0, 40)), ncol = 3)
    )

    atlas <- create_tract_from_tractography(
      input_tracts = tracts,
      steps = 1,
      verbose = FALSE
    )

    expect_true(all(c("label", "points") %in% names(atlas_centerlines(atlas))))
    points <- atlas_centerlines(atlas)$points[[1]]
    expect_true(all(c("x", "y", "z") %in% colnames(points)))
  })

  it("tube params are not stored on data object", {
    tract <- list(
      tract1 = matrix(c(1:10, rep(0, 20)), ncol = 3)
    )

    atlas <- create_tract_from_tractography(
      tract,
      tube_opts = list(tube_radius = 3.5, tube_segments = 12),
      steps = 1,
      verbose = FALSE
    )

    expect_null(atlas_data(atlas)$tube_radius)
    expect_null(atlas_data(atlas)$tube_segments)
  })

  it("can render with ggseg3d", {
    skip_render_on_windows()
    tracts <- list(
      cst_left = matrix(c(-(1:20), rep(0, 40)), ncol = 3),
      cst_right = matrix(c(1:20, rep(1, 40)), ncol = 3)
    )

    atlas <- create_tract_from_tractography(
      input_tracts = tracts,
      steps = 1,
      verbose = FALSE
    )

    expect_no_error({
      p <- ggseg3d::ggseg3d(atlas = atlas)
    })
  })
})


describe("create_tract_from_tractography pipeline flow", {
  it("passes correct args to tract_read_input and tract_create_meshes", {
    .cap$captured_read_args <- NULL
    .cap$captured_mesh_args <- NULL
    dirs <- local_atlas_dirs()
    local_mocked_bindings(
      tract_read_input = function(input_tracts, tract_names) {
        .cap$captured_read_args <- list(
          input_tracts = input_tracts,
          tract_names = tract_names
        )
        list(
          streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
          tract_names = "t1"
        )
      },
      detect_coords_are_voxels = function(...) TRUE,
      tract_create_meshes = function(...) {
        .cap$captured_mesh_args <- list(...)
        list(
          t1 = list(
            metadata = list(
              centerline = matrix(
                1:9,
                ncol = 3,
                dimnames = list(NULL, c("x", "y", "z"))
              ),
              tangents = matrix(1:9, ncol = 3)
            )
          )
        )
      },
      tract_build_core = function(...) {
        list(
          core = data.frame(
            hemi = "midline",
            region = "t1",
            label = "t1",
            stringsAsFactors = FALSE
          ),
          palette = c(t1 = "#FF0000"),
          centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
          atlas_name = "t1"
        )
      },
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_tract = function(...) list(...),
      preview_atlas = function(...) invisible(NULL),
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      }
    )

    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())
    input <- list(t1 = matrix(1:30, ncol = 3))

    atlas <- create_tract_from_tractography(
      input_tracts = input,
      steps = 1,
      verbose = FALSE
    )

    expect_identical(.cap$captured_read_args$input_tracts, input)
    expect_false(is.null(.cap$captured_mesh_args))
  })

  it("errors when input_aseg is NULL for steps beyond 1", {
    dirs <- local_atlas_dirs()
    cached <- list(
      streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      core = data.frame(
        hemi = "midline",
        region = "t1",
        label = "t1",
        stringsAsFactors = FALSE
      ),
      palette = c(t1 = "#FF0000"),
      atlas_name = "t1",
      tube_radius = 5,
      tube_segments = 8
    )

    local_mocked_bindings(
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        if (step == 1L) {
          list(run = FALSE, data = list("step1_data.rds" = cached))
        } else {
          list(run = step %in% steps, data = list())
        }
      }
    )

    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())

    expect_error(
      create_tract_from_tractography(
        input_tracts = list(t1 = matrix(1:30, ncol = 3)),
        input_aseg = NULL,
        steps = 2,
        verbose = FALSE
      ),
      "input_aseg.*required"
    )
  })

  it("reads LUT colours from RGB columns", {
    tracts <- list(
      matrix(c(1:20, rep(0, 40)), ncol = 3)
    )

    custom_lut <- data.frame(
      stringsAsFactors = FALSE,
      region = "Tract A",
      R = 255,
      G = 0,
      B = 128
    )

    atlas <- create_tract_from_tractography(
      input_tracts = tracts,
      input_lut = custom_lut,
      steps = 1,
      verbose = FALSE
    )

    expect_false(is.na(atlas_palette(atlas)[1]))
  })

  it("handles LUT without colour columns", {
    tracts <- list(
      matrix(c(1:20, rep(0, 40)), ncol = 3)
    )

    custom_lut <- data.frame(stringsAsFactors = FALSE, region = "Tract A")

    atlas <- create_tract_from_tractography(
      input_tracts = tracts,
      input_lut = custom_lut,
      steps = 1,
      verbose = FALSE
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_true("Tract_A" %in% atlas_labels(atlas))
  })

  it("loads cached data for skipped steps and proceeds", {
    local_test_workdir()
    dirs <- local_atlas_dirs()
    cached <- list(
      streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      core = data.frame(
        hemi = "midline",
        region = "t1",
        label = "t1",
        stringsAsFactors = FALSE
      ),
      palette = c(t1 = "#FF0000"),
      atlas_name = "t1",
      tube_radius = 5,
      tube_segments = 8
    )

    local_mocked_bindings(
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        if (step == 1L) {
          list(run = FALSE, data = list("step1_data.rds" = cached))
        } else if (step == 2L) {
          list(
            run = FALSE,
            data = list(
              "slabs.rds" = data.frame(
                stringsAsFactors = FALSE,
                name = "ax_1",
                type = "axial",
                start = 1,
                end = 10
              ),
              "cortex_slices.rds" = NULL
            )
          )
        } else {
          list(run = step %in% steps, data = list())
        }
      },
      extract_contours = function(...) invisible(NULL)
    )

    tract_file <- "tract.trk"
    file.create(tract_file)
    aseg_file <- "aseg.mgz"
    file.create(aseg_file)

    expect_snapshot(
      result <- create_tract_from_tractography(
        input_tracts = tract_file,
        input_aseg = aseg_file,
        steps = 3,
        verbose = TRUE
      )
    )

    expect_null(result)
  })

  it("step 1 returns 3D-only atlas with verbose and cleanup", {
    local_test_workdir()
    dirs <- local_atlas_dirs()
    tract_file <- "tract.trk"
    file.create(tract_file)

    local_mocked_bindings(
      tract_read_input = function(input_tracts, tract_names) {
        list(
          streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
          tract_names = "t1"
        )
      },
      detect_coords_are_voxels = function(...) TRUE,
      tract_create_meshes = function(...) {
        list(
          t1 = list(
            metadata = list(
              centerline = matrix(
                1:9,
                ncol = 3,
                dimnames = list(NULL, c("x", "y", "z"))
              ),
              tangents = matrix(1:9, ncol = 3)
            )
          )
        )
      },
      tract_build_core = function(...) {
        list(
          core = data.frame(
            hemi = "midline",
            region = "t1",
            label = "t1",
            stringsAsFactors = FALSE
          ),
          palette = c(t1 = "#FF0000"),
          centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
          atlas_name = "t1"
        )
      },
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_tract = function(...) list(...),
      preview_atlas = function(...) invisible(NULL),
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      }
    )

    expect_snapshot(
      atlas <- create_tract_from_tractography(
        input_tracts = tract_file,
        steps = 1,
        verbose = TRUE,
        cleanup = TRUE
      )
    )

    expect_s3_class(atlas, "ggseg_atlas")
  })

  it("step 4 builds final atlas with cleanup", {
    local_test_workdir()
    dirs <- local_atlas_dirs()
    tract_file <- "tract.trk"
    file.create(tract_file)

    cached <- list(
      streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      core = data.frame(
        hemi = "midline",
        region = "t1",
        label = "t1",
        stringsAsFactors = FALSE
      ),
      palette = c(t1 = "#FF0000"),
      atlas_name = "t1",
      tube_radius = 5,
      tube_segments = 8
    )

    contours_file <- file.path(dirs$base, "contours.rda")
    file.create(contours_file)

    local_mocked_bindings(
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        if (step == 1L) {
          list(run = FALSE, data = list("step1_data.rds" = cached))
        } else if (step == 2L) {
          list(
            run = FALSE,
            data = list(
              "slabs.rds" = data.frame(
                stringsAsFactors = FALSE,
                name = "ax_1",
                type = "axial",
                start = 1,
                end = 10
              ),
              "cortex_slices.rds" = NULL
            )
          )
        } else {
          list(run = step %in% steps, data = list())
        }
      },
      build_contour_sf = function(...) "mock_sf_data",
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_tract = function(...) list(...),
      warn_if_large_atlas = function(...) invisible(NULL),
      preview_atlas = function(...) invisible(NULL)
    )

    aseg_file <- "aseg.mgz"
    file.create(aseg_file)

    expect_snapshot(
      atlas <- create_tract_from_tractography(
        input_tracts = tract_file,
        input_aseg = aseg_file,
        steps = 4,
        verbose = TRUE,
        cleanup = TRUE
      )
    )

    expect_s3_class(atlas, "ggseg_atlas")
  })

  it("step 4 errors when contours.rda is missing", {
    dirs <- local_atlas_dirs()
    cached <- list(
      streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      core = data.frame(
        hemi = "midline",
        region = "t1",
        label = "t1",
        stringsAsFactors = FALSE
      ),
      palette = c(t1 = "#FF0000"),
      atlas_name = "t1",
      tube_radius = 5,
      tube_segments = 8
    )

    local_mocked_bindings(
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        if (step == 1L) {
          list(run = FALSE, data = list("step1_data.rds" = cached))
        } else if (step == 2L) {
          list(
            run = FALSE,
            data = list(
              "slabs.rds" = data.frame(
                stringsAsFactors = FALSE,
                name = "ax_1",
                type = "axial",
                start = 1,
                end = 10
              ),
              "cortex_slices.rds" = NULL
            )
          )
        } else {
          list(run = step %in% steps, data = list())
        }
      }
    )

    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())
    aseg_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(aseg_file)

    expect_error(
      create_tract_from_tractography(
        input_tracts = list(t1 = matrix(1:30, ncol = 3)),
        input_aseg = aseg_file,
        steps = 4,
        verbose = FALSE
      ),
      "contours.rda"
    )
  })
})


describe("extract_centerline", {
  it("returns NULL when all resampled streamlines are invalid", {
    bad_streamlines <- list(
      matrix(c(0, 0, 0), nrow = 1, ncol = 3),
      matrix(c(1, 1, 1), nrow = 1, ncol = 3)
    )

    result <- extract_centerline(
      bad_streamlines,
      method = "mean",
      n_points = 50
    )
    expect_null(result)
  })

  it("returns NULL for empty list input", {
    result <- extract_centerline(list(), method = "mean", n_points = 50)
    expect_null(result)
  })
})


describe("tract_resolve_snapshots early-return NULL", {
  it("returns NULL slabs and cortex_slices when step skipped", {
    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(
          run = FALSE,
          data = list("slabs.rds" = NULL, "cortex_slices.rds" = NULL)
        )
      }
    )

    config <- list(steps = 1L, verbose = FALSE)
    dirs <- list(base = withr::local_tempdir())

    result <- tract_resolve_snapshots(
      config,
      dirs,
      step1 = list(),
      input_aseg = NULL,
      slabs = "axial"
    )
    expect_null(result$slabs)
    expect_null(result$cortex_slices)
  })
})


describe("create_tract_from_tractography tube_opts", {
  capture_tube <- function(args) {
    local_mocked_bindings(
      tract_setup_pipeline = function(...) list(config = list(...)),
      tract_run_pipeline = function(
        setup,
        start_time,
        slabs,
        vertex_size_limits
      ) {
        c(setup$config, list(.slabs = slabs, .vsl = vertex_size_limits))
      }
    )
    do.call(
      create_tract_from_tractography,
      c(list(input_tracts = "t.trk"), args)
    )
  }

  it("fills tube_opts out with its defaults", {
    seen <- capture_tube(list())

    expect_identical(seen$tube_radius, 5)
    expect_identical(seen$tube_segments, 8)
    expect_identical(seen$n_points, 50)
    expect_identical(seen$centerline_method, c("mean", "medoid"))
  })

  it("keeps the other defaults when tube_opts sets only one entry", {
    seen <- capture_tube(list(tube_opts = list(tube_radius = 9)))

    expect_identical(seen$tube_radius, 9)
    expect_identical(seen$tube_segments, 8)
  })

  it("rejects the retired flat arguments that tube_opts replaced", {
    for (arg in names(TRACT_TUBE_DEFAULTS)) {
      expect_error(
        capture_tube(stats::setNames(list(1), arg)),
        "`...` must be empty",
        info = arg
      )
    }
  })

  it("rejects an unknown tube_opts entry by name", {
    expect_error(
      capture_tube(list(tube_opts = list(nope = 1))),
      "Unknown .*tube_opts.* entry"
    )
  })

  it("leaves views and vertex_size_limits as flat arguments", {
    # vertex_size_limits filters finished 2D polygons, so it belongs with
    # views rather than inside tube_opts whatever its name suggests.
    seen <- capture_tube(list(views = "VIEWS", vertex_size_limits = c(1, 2)))

    expect_identical(seen$.slabs, "VIEWS")
    expect_identical(seen$.vsl, c(1, 2))
  })

  it("still accepts the deprecated flat `slabs` spelling", {
    expect_snapshot(
      seen <- capture_tube(list(slabs = "SLABS", vertex_size_limits = c(1, 2)))
    )
    expect_identical(seen$.slabs, "SLABS")
  })
})


describe("create_tract_from_tractography segmentation check", {
  it("aborts before reading any tract when 2D steps lack a segmentation", {
    local_mocked_bindings(
      read_tractography = function(...) {
        cli::cli_abort("a tract was read before the segmentation check")
      }
    )
    tract <- withr::local_tempfile(fileext = ".trk")
    file.create(tract)

    expect_error(
      create_tract_from_tractography(
        input_tracts = tract,
        output_dir = withr::local_tempdir(),
        verbose = FALSE
      ),
      "input_aseg.*required for steps 2-4"
    )
  })
})


describe("coord_space_to_voxels", {
  it("maps each space onto the internal flag", {
    expect_true(coord_space_to_voxels("voxel"))
    expect_false(coord_space_to_voxels("mm"))
    expect_null(coord_space_to_voxels("infer"))
  })

  it("infers when given the untouched default", {
    expect_null(coord_space_to_voxels(c("infer", "voxel", "mm")))
  })

  it("rejects a space it does not know", {
    expect_snapshot(coord_space_to_voxels("ras"), error = TRUE)
  })

  it("treats tractography files as world millimetres", {
    expect_false(coord_space_to_voxels("infer", from_files = TRUE))
    expect_false(coord_space_to_voxels("mm", from_files = TRUE))
  })

  it("rejects voxel space for tractography files", {
    expect_snapshot(
      coord_space_to_voxels("voxel", from_files = TRUE),
      error = TRUE
    )
  })
})


describe("tract_snapshot_names", {
  it("names every tract against every slab", {
    slabs <- data.frame(
      name = c("axial_1", "coronal_1"),
      stringsAsFactors = FALSE
    )

    names <- tract_snapshot_names(c("L_CST", "R_CST"), slabs)

    expect_setequal(
      names,
      c(
        "axial_1_L_CST.rda",
        "axial_1_R_CST.rda",
        "coronal_1_L_CST.rda",
        "coronal_1_R_CST.rda"
      )
    )
  })

  it("names the cortex reference slices the run draws", {
    # `cortex_slice_label()` once emitted a trailing underscore, so an older
    # directory holds `axial_1_cortex_.rda` beside this run's spelling.
    slabs <- data.frame(name = "axial_1", stringsAsFactors = FALSE)
    cortex_slices <- data.frame(
      name = c("axial_1", "sagittal_left"),
      view = c("axial", "sagittal"),
      stringsAsFactors = FALSE
    )

    names <- tract_snapshot_names("L_CST", slabs, cortex_slices)

    expect_true("axial_1_cortex.rda" %in% names)
    expect_false("axial_1_cortex_.rda" %in% names)
  })

  it("errors rather than naming an empty set without slabs", {
    expect_error(tract_snapshot_names("L_CST", NULL), "slab table")
    expect_error(
      tract_snapshot_names("L_CST", data.frame(name = character())),
      "slab table"
    )
  })
})


describe("tract snapshot pruning", {
  it("removes a projection this run's slabs cannot name", {
    dir <- withr::local_tempdir()
    dirs <- list(snapshots = dir)
    file.create(file.path(dir, c("axial_1_L_CST.rda", "mid_axial_L_CST.rda")))
    stamp_cache_files(file.path(dir, "axial_1_L_CST.rda"))

    stale <- suppressMessages(
      prune_stale_snapshots(
        dirs,
        tract_snapshot_names(
          "L_CST",
          data.frame(name = "axial_1", stringsAsFactors = FALSE)
        )
      )
    )

    expect_identical(basename(stale), "mid_axial_L_CST.rda")
    expect_identical(list.files(dir, pattern = "\\.rda$"), "axial_1_L_CST.rda")
  })
})


describe("tract_resolve_step1 coord_space reuse", {
  # The helper below is only useful if step 1 actually consults it. Without
  # this, deleting the call keeps every other test green.
  it("rebuilds rather than returning a cache for the other space", {
    rebuilt <- FALSE
    local_mocked_bindings(
      load_or_run_step = function(...) {
        list(
          run = FALSE,
          data = list(
            step1_data.rds = list(
              coords_are_voxels = TRUE
            )
          )
        )
      },
      tract_prepare_inputs = function(...) {
        rebuilt <<- TRUE
        list(streamlines_data = NULL, tract_names = "t", colours = NULL)
      },
      tract_build_meshes = function(...) list(),
      tract_build_core = function(...) list(),
      tract_step1_data = function(...) list(coords_are_voxels = FALSE),
      save_cache_rds = function(...) invisible(NULL)
    )

    out <- suppressMessages(tract_resolve_step1(
      config = list(
        coords_are_voxels = FALSE,
        verbose = FALSE,
        steps = 1L,
        skip_existing = TRUE,
        input_tracts = "t.trk",
        input_lut = NULL,
        tube_radius = 1,
        tube_segments = 8L,
        n_points = 100L,
        centerline_method = "mean"
      ),
      dirs = list(base = withr::local_tempdir()),
      input_tracts = "t.trk",
      tract_names = "t",
      colours = NULL
    ))

    expect_true(rebuilt)
    expect_false(out$coords_are_voxels)
  })
})


describe("tract_cache_fits_coord_space", {
  # The documented recovery for mis-placed streamlines is to rerun with
  # `coord_space = "mm"`. Step 1's signature cannot carry the requested
  # value, so without this check that rerun loaded the very cache it was
  # run to replace.
  cached_as <- function(resolved) {
    list(data = list(step1_data.rds = list(coords_are_voxels = resolved)))
  }

  it("reuses a cache when the caller asks the pipeline to infer", {
    # `infer` resolves to NULL: no question asked, any answer accepted.
    expect_true(
      tract_cache_fits_coord_space(
        cached_as(TRUE),
        list(coords_are_voxels = NULL)
      )
    )
  })

  it("reuses a cache that resolved to what the caller asks for", {
    expect_true(
      tract_cache_fits_coord_space(
        cached_as(FALSE),
        list(coords_are_voxels = FALSE)
      )
    )
  })

  it("refuses a cache that resolved to the opposite", {
    expect_message(
      expect_false(
        tract_cache_fits_coord_space(
          cached_as(TRUE),
          list(coords_are_voxels = FALSE, steps = 1L)
        )
      ),
      "recomputing"
    )
  })

  it("reuses a cache that records no space at all", {
    # Not hypothetical: the package's own `steps = 3` pipeline tests run
    # against a step 1 cache with no recorded flag. Rebuilding every such
    # tree is a worse failure than the one this guards against.
    expect_true(
      tract_cache_fits_coord_space(
        cached_as(NULL),
        list(coords_are_voxels = TRUE, steps = 1L)
      )
    )
  })

  it("refuses a cache that resolved to the opposite, either way round", {
    # Both directions: an implementation that only caught one would pass a
    # single-direction test.
    expect_message(
      expect_false(
        tract_cache_fits_coord_space(
          cached_as(FALSE),
          list(coords_are_voxels = TRUE, steps = 1L)
        )
      ),
      "recomputing"
    )
  })

  it("refuses to rebuild a step the caller left out of `steps`", {
    # Every sibling cache check refuses this rather than silently running
    # work the caller excluded.
    expect_error(
      tract_cache_fits_coord_space(
        cached_as(TRUE),
        list(coords_are_voxels = FALSE, steps = 2:4)
      ),
      "include it in"
    )
  })
})
