.cap <- new.env()

# Minimal mesh list in the shape tract_build_core() consumes
tract_mesh_list <- function(names) {
  stats::setNames(
    lapply(seq_along(names), function(i) {
      pts <- matrix(
        seq_len(9) + (i - 1) * 9,
        ncol = 3,
        dimnames = list(NULL, c("x", "y", "z"))
      )
      list(metadata = list(centerline = pts, tangents = pts))
    }),
    names
  )
}

describe("tract_read_input", {
  it("reads from named list", {
    tracts <- list(
      cst = matrix(1:9, ncol = 3),
      af = matrix(10:18, ncol = 3)
    )

    result <- tract_read_input(tracts, NULL)

    expect_identical(result$tract_names, c("cst", "af"))
    expect_length(result$streamlines_data, 2)
  })

  it("generates default names for unnamed list", {
    tracts <- list(
      matrix(1:9, ncol = 3),
      matrix(10:18, ncol = 3)
    )

    result <- tract_read_input(tracts, NULL)

    expect_identical(result$tract_names, c("tract_1", "tract_2"))
  })

  it("errors when files not found", {
    expect_error(
      tract_read_input("nonexistent.trk", NULL),
      "not found"
    )
  })

  it("errors when no data provided", {
    expect_error(
      tract_read_input(list(), NULL),
      "No tract data"
    )
  })
})


describe("tract_build_core", {
  it("builds core, palette, and centerlines", {
    meshes_list <- list(
      cst_left = list(
        metadata = list(
          centerline = matrix(
            1:9,
            ncol = 3,
            dimnames = list(NULL, c("x", "y", "z"))
          ),
          tangents = matrix(1:9, ncol = 3)
        )
      ),
      cst_right = list(
        metadata = list(
          centerline = matrix(
            10:18,
            ncol = 3,
            dimnames = list(NULL, c("x", "y", "z"))
          ),
          tangents = matrix(10:18, ncol = 3)
        )
      )
    )
    colours <- c(cst_left = "#FF0000", cst_right = "#00FF00")

    result <- tract_build_core(
      meshes_list,
      colours,
      c("cst_left", "cst_right")
    )

    expect_identical(nrow(result$core), 2L)
    expect_length(result$palette, 2)
    expect_identical(nrow(result$centerlines_df), 2L)
    expect_identical(result$atlas_name, "tracts")
  })

  it("uses single tract name as atlas_name", {
    meshes_list <- list(
      cst = list(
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

    result <- tract_build_core(meshes_list, c(cst = "#FF0000"), "cst")

    expect_identical(result$atlas_name, "cst")
  })

  it("returns no palette when no colours are supplied", {
    meshes_list <- tract_mesh_list(c("cst_left", "cst_right"))

    result <- tract_build_core(
      meshes_list,
      stats::setNames(rep(NA_character_, 2), names(meshes_list)),
      names(meshes_list)
    )

    expect_null(result$palette)
  })

  it("keeps supplied colours, leaving unsupplied ones NA", {
    meshes_list <- tract_mesh_list(c("cst_left", "cst_right"))

    result <- tract_build_core(
      meshes_list,
      c(cst_left = "#FF0000", cst_right = NA_character_),
      names(meshes_list)
    )

    expect_identical(unname(result$palette[["cst_left"]]), "#FF0000")
    expect_true(is.na(result$palette[["cst_right"]]))
  })
})


describe("tract_read_input file path branch", {
  it("reads from file paths and derives names from filenames", {
    local_mocked_bindings(
      read_tractography = function(f) list(matrix(1:9, ncol = 3)),
      future_map = function(.x, .f, ...) lapply(.x, .f)
    )

    tract_file <- withr::local_tempfile(fileext = ".trk")
    file.create(tract_file)

    result <- tract_read_input(tract_file, NULL)

    expect_length(result$streamlines_data, 1)
    expect_identical(
      result$tract_names,
      tools::file_path_sans_ext(basename(tract_file))
    )
  })

  it("uses provided tract_names for files", {
    local_mocked_bindings(
      read_tractography = function(f) list(matrix(1:9, ncol = 3)),
      future_map = function(.x, .f, ...) lapply(.x, .f)
    )

    tract_file <- withr::local_tempfile(fileext = ".trk")
    file.create(tract_file)

    result <- tract_read_input(tract_file, "custom_name")

    expect_identical(result$tract_names, "custom_name")
  })
})


describe("tract_tube_mesh", {
  it("builds a tube from ggseg3d with the requested segment count", {
    streamlines <- lapply(1:5, function(k) {
      t <- seq(0, 4, length.out = 12)
      cbind(t, sin(t) + k / 100, 0)
    })

    mesh <- tract_tube_mesh(
      streamlines = streamlines,
      centerline_method = "mean",
      n_points = 12,
      tube_radius = 2,
      tube_segments = 6,
      density_radius_range = c(0.2, 1.0)
    )

    expect_identical(nrow(mesh$vertices), 12L * 6L)
    expect_identical(nrow(mesh$faces), (12L - 1L) * 6L * 2L)
    expect_equal(
      max(abs(mesh$vertices$z)),
      2,
      tolerance = 1e-6
    )
  })
})


describe("tract_create_meshes", {
  it("creates meshes and filters out NULL results", {
    .cap$call_count <- 0L
    local_mocked_bindings(
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list(),
      tract_tube_mesh = function(...) {
        .cap$call_count <- .cap$call_count + 1L
        if (.cap$call_count == 1L) {
          list(
            vertices = list(x = 1:3, y = 1:3, z = 1:3),
            faces = list(i = 1, j = 2, k = 3)
          )
        } else {
          NULL
        }
      }
    )

    streamlines_data <- list(
      t1 = list(matrix(1:9, ncol = 3)),
      t2 = list(matrix(10:18, ncol = 3))
    )

    # The filtered-out tract is now named rather than silently absent.
    expect_warning(
      result <- tract_create_meshes(
        streamlines_data,
        c("t1", "t2"),
        "mean",
        50,
        5,
        8,
        c(0.2, 1.0)
      ),
      "produced no mesh"
    )

    expect_length(result, 1)
    expect_named(result, "t1")
  })

  it("skips tracts with NULL or too-short centerlines", {
    local_mocked_bindings(
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list(),
      extract_centerline = function(streamlines, ...) NULL
    )

    streamlines_data <- list(t1 = list(matrix(1:9, ncol = 3)))

    expect_error(
      tract_create_meshes(
        streamlines_data,
        "t1",
        "mean",
        50,
        5,
        8,
        c(0.2, 1.0)
      ),
      "No meshes"
    )
  })

  it("errors when all meshes fail", {
    local_mocked_bindings(
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list(),
      tract_tube_mesh = function(...) NULL
    )

    streamlines_data <- list(t1 = list(matrix(1:9, ncol = 3)))

    expect_error(
      tract_create_meshes(
        streamlines_data,
        "t1",
        "mean",
        50,
        5,
        8,
        c(0.2, 1.0)
      ),
      "No meshes"
    )
  })
})


describe("tract_create_snapshots", {
  it("creates snapshots for tracts and cortex slices", {
    .cap$snapshot_calls <- 0L
    .cap$cortex_calls <- 0L
    .cap$cortex_ranges <- list()

    local_mocked_bindings(
      read_volume = function(f) {
        vol <- array(0L, dim = c(10, 10, 10))
        vol[3, 3, 3] <- 3L
        vol
      },
      default_tract_slabs = function(vol) {
        data.frame(
          name = "ax_1",
          type = "axial",
          start = 1,
          end = 10,
          stringsAsFactors = FALSE
        )
      },
      create_cortex_slices = function(
        slabs,
        dims,
        cortex_x = NULL,
        vol = NULL
      ) {
        data.frame(
          x = c(NA, 20),
          y = c(NA, NA),
          z = c(5, NA),
          start = c(NA_integer_, 10L),
          end = c(NA_integer_, 30L),
          view = c("axial", "sagittal"),
          name = c("ax_1", "sagittal_left"),
          stringsAsFactors = FALSE
        )
      },
      detect_cortex_labels = function(vol) list(left = 3L, right = integer(0)),
      extract_hemi_from_view = function(...) "left",
      extract_centerline = function(streamlines, ...) {
        matrix(1:9, ncol = 3, dimnames = list(NULL, c("x", "y", "z")))
      },
      streamlines_to_volume = function(...) array(1L, dim = c(10, 10, 10)),
      progressor = function(...) function(...) NULL,
      future_pmap = mock_future_pmap,
      furrr_options = function(...) list(),
      snapshot_partial_projection = function(...) {
        .cap$snapshot_calls <- .cap$snapshot_calls + 1L
        invisible(NULL)
      },
      snapshot_cortex_slice = function(
        ...,
        start = NA_integer_,
        end = NA_integer_
      ) {
        .cap$cortex_calls <- .cap$cortex_calls + 1L
        .cap$cortex_ranges <- c(.cap$cortex_ranges, list(c(start, end)))
        invisible(NULL)
      }
    )

    centerlines_df <- data.frame(label = "t1", stringsAsFactors = FALSE)
    centerlines_df$points <- list(matrix(1:9, ncol = 3))
    dirs <- list(snapshots = withr::local_tempdir())

    expect_message(
      result <- tract_create_snapshots(
        centerlines_df,
        "fake_aseg.mgz",
        NULL,
        dirs,
        TRUE,
        FALSE,
        3,
        TRUE
      ),
      "Creating cortex reference slices"
    )

    expect_type(result, "list")
    expect_true("slabs" %in% names(result))
    expect_true("cortex_slices" %in% names(result))
    expect_gt(.cap$snapshot_calls, 0)
    expect_gt(.cap$cortex_calls, 0)
    # The forwarding is the feature: without the range reaching
    # snapshot_cortex_slice(), every sagittal context silently reverts to a
    # single cut plane and nothing else in the suite notices.
    ranges <- .cap$cortex_ranges
    expect_true(any(vapply(
      ranges,
      function(r) identical(as.integer(r), c(10L, 30L)),
      logical(1)
    )))
  })

  it("uses provided slabs instead of defaults", {
    custom_slabs <- data.frame(
      name = "cor_1",
      type = "coronal",
      start = 50,
      end = 60,
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      read_volume = function(f) array(0L, dim = c(10, 10, 10)),
      create_cortex_slices = function(
        slabs,
        dims,
        cortex_x = NULL,
        vol = NULL
      ) {
        data.frame(
          x = NA,
          y = 5,
          z = NA,
          view = "coronal",
          name = "cor_1",
          stringsAsFactors = FALSE
        )
      },
      detect_cortex_labels = function(vol) {
        list(left = integer(0), right = integer(0))
      },
      extract_hemi_from_view = function(...) "left",
      extract_centerline = function(streamlines, ...) {
        matrix(1:9, ncol = 3, dimnames = list(NULL, c("x", "y", "z")))
      },
      streamlines_to_volume = function(...) array(0L, dim = c(10, 10, 10)),
      progressor = function(...) function(...) NULL,
      future_pmap = mock_future_pmap,
      furrr_options = function(...) list(),
      snapshot_partial_projection = function(...) invisible(NULL),
      snapshot_cortex_slice = function(...) invisible(NULL)
    )

    centerlines_df <- data.frame(label = "t1", stringsAsFactors = FALSE)
    centerlines_df$points <- list(matrix(1:9, ncol = 3))
    dirs <- list(snapshots = withr::local_tempdir())

    result <- tract_create_snapshots(
      centerlines_df,
      "fake_aseg.mgz",
      custom_slabs,
      dirs,
      TRUE,
      FALSE,
      3,
      FALSE
    )

    expect_identical(result$slabs$name, "cor_1")
    expect_identical(result$slabs$type, "coronal")
  })

  it("handles streamlines as list of lists", {
    local_mocked_bindings(
      read_volume = function(f) array(0L, dim = c(10, 10, 10)),
      default_tract_slabs = function(vol) {
        data.frame(
          name = "ax_1",
          type = "axial",
          start = 1,
          end = 10,
          stringsAsFactors = FALSE
        )
      },
      create_cortex_slices = function(
        slabs,
        dims,
        cortex_x = NULL,
        vol = NULL
      ) {
        data.frame(
          x = NA,
          y = NA,
          z = 5,
          view = "axial",
          name = "ax_1",
          stringsAsFactors = FALSE
        )
      },
      detect_cortex_labels = function(vol) {
        list(left = integer(0), right = integer(0))
      },
      extract_hemi_from_view = function(...) "left",
      extract_centerline = function(streamlines, ...) {
        matrix(1:9, ncol = 3, dimnames = list(NULL, c("x", "y", "z")))
      },
      streamlines_to_volume = function(...) array(0L, dim = c(10, 10, 10)),
      progressor = function(...) function(...) NULL,
      future_pmap = mock_future_pmap,
      furrr_options = function(...) list(),
      snapshot_partial_projection = function(...) invisible(NULL),
      snapshot_cortex_slice = function(...) invisible(NULL)
    )

    centerlines_df <- data.frame(label = "t1", stringsAsFactors = FALSE)
    centerlines_df$points <- list(matrix(1:9, ncol = 3))
    dirs <- list(snapshots = withr::local_tempdir())

    result <- tract_create_snapshots(
      centerlines_df,
      "fake_aseg.mgz",
      NULL,
      dirs,
      TRUE,
      FALSE,
      3,
      FALSE
    )

    expect_type(result, "list")
  })
})


describe("resolve_tube_radius", {
  it("returns uniform radius when given scalar", {
    centerline <- matrix(c(1:10, rep(0, 20)), ncol = 3)
    streamlines <- list(centerline)

    result <- resolve_tube_radius(0.5, streamlines, centerline, c(0.2, 1.0))

    expect_length(result, 10)
    expect_true(all(result == 0.5))
  })

  it("returns input when given vector of correct length", {
    centerline <- matrix(c(1:5, rep(0, 10)), ncol = 3)
    streamlines <- list(centerline)
    radii <- c(0.1, 0.2, 0.3, 0.4, 0.5)

    result <- resolve_tube_radius(radii, streamlines, centerline, c(0.2, 1.0))

    expect_identical(result, radii)
  })

  it("errors when vector has wrong length", {
    centerline <- matrix(c(1:10, rep(0, 20)), ncol = 3)
    streamlines <- list(centerline)

    expect_error(
      resolve_tube_radius(c(0.1, 0.2), streamlines, centerline, c(0.2, 1.0)),
      "length 1 or 10"
    )
  })

  it("computes density-based radius", {
    # Both streamlines used to span the whole centerline.
    centerline <- matrix(c(1:5, rep(0, 10)), ncol = 3)
    streamlines <- list(
      matrix(c(1:5, rep(0, 10)), ncol = 3),
      matrix(c(1:3, rep(0.5, 6)), ncol = 3)
    )

    result <- resolve_tube_radius(
      "density",
      streamlines,
      centerline,
      c(0.2, 1.0)
    )

    expect_length(result, 5)
    expect_gt(length(unique(result)), 1L)
    expect_true(all(result >= 0.2))
    expect_true(all(result <= 1.0))
  })

  it("returns mean density_range when all density is zero", {
    centerline <- matrix(c(1:5, rep(0, 10)), ncol = 3)
    streamlines <- list(
      matrix(c(100:104, rep(100, 10)), ncol = 3)
    )

    # No streamline comes near the centerline, so there is no density to
    # follow and that is now said rather than assumed.
    expect_warning(
      result <- resolve_tube_radius(
        "density",
        streamlines,
        centerline,
        c(0.2, 1.0)
      ),
      "no density to follow"
    )

    expect_length(result, 5)
    expect_true(all(result == 0.6))
  })

  it("errors for unknown string", {
    centerline <- matrix(c(1:5, rep(0, 10)), ncol = 3)
    streamlines <- list(centerline)

    expect_error(
      resolve_tube_radius("unknown", streamlines, centerline, c(0.2, 1.0)),
      "must be numeric"
    )
  })
})


describe("default_tract_slabs", {
  brain_volume <- function() {
    vol <- array(0L, dim = c(60L, 80L, 70L))
    vol[11:30, 21:60, 16:55] <- 2L
    vol[31:50, 21:60, 16:55] <- 41L
    vol
  }

  it("places the left view over the left hemisphere and the right over the right", {
    slabs <- default_tract_slabs(brain_volume())
    sagittal <- slabs[slabs$type == "sagittal", ]
    left <- sagittal[sagittal$name == "sagittal_left", ]
    right <- sagittal[sagittal$name == "sagittal_right", ]
    midline <- sagittal[sagittal$name == "sagittal_midline", ]

    expect_identical(
      unique(c(brain_volume()[left$start:left$end, , ])),
      c(0L, 2L)
    )
    expect_identical(
      unique(c(brain_volume()[right$start:right$end, , ])),
      c(0L, 41L)
    )
    expect_lt(left$end, midline$start)
    expect_gt(right$start, midline$end)
  })

  it("tiles the labelled extent, not the grid", {
    slabs <- default_tract_slabs(brain_volume())
    axial <- slabs[slabs$type == "axial", ]
    coronal <- slabs[slabs$type == "coronal", ]

    expect_identical(c(min(axial$start), max(axial$end)), c(16, 55))
    expect_identical(c(min(coronal$start), max(coronal$end)), c(21, 60))
    expect_identical(c(nrow(axial), nrow(coronal)), c(3L, 3L))
  })

  it("uses the same axial and coronal count as the subcortical default", {
    # Twelve panels where the subcortical default makes seven drew every
    # tract thinner for no extra information.
    slabs <- default_tract_slabs(brain_volume())

    expect_identical(sum(slabs$type == "axial"), 3L)
    expect_identical(sum(slabs$type == "coronal"), 3L)
    expect_identical(sum(slabs$type == "sagittal"), 3L)
  })

  it("keeps all three sagittal slabs", {
    # Unlike the subcortical default, which takes one hemisphere slab: the
    # commissural tracts are only properly seen at the midline.
    slabs <- default_tract_slabs(brain_volume())

    expect_setequal(
      slabs$name[slabs$type == "sagittal"],
      c("sagittal_midline", "sagittal_left", "sagittal_right")
    )
  })

  it("drops a slab no label reaches", {
    # A band of empty grid between two blocks: the middle coronal slab has
    # nothing in it and should not become a panel.
    gapped <- array(0L, dim = c(60L, 120L, 70L))
    gapped[11:50, 1:20, 16:55] <- 2L
    gapped[11:50, 101:120, 16:55] <- 41L

    slabs <- default_tract_slabs(gapped)
    coronal <- slabs[slabs$type == "coronal", ]

    expect_lt(nrow(coronal), 3L)
    for (i in seq_len(nrow(coronal))) {
      rng <- seq(coronal$start[i], coronal$end[i])
      expect_true(any(gapped[, rng, ] != 0L))
    }
  })

  it("follows the brain when it sits off-centre in the grid", {
    shifted <- array(0L, dim = c(60L, 80L, 70L))
    shifted[31:50, 21:60, 16:55] <- 2L
    sagittal <- default_tract_slabs(shifted)
    sagittal <- sagittal[sagittal$type == "sagittal", ]

    expect_true(all(sagittal$start >= 31 & sagittal$end <= 50))
  })

  it("aborts when the reference volume has nothing labelled", {
    expect_error(
      default_tract_slabs(array(0L, dim = c(4L, 4L, 4L))),
      "no labelled voxels"
    )
  })
})


describe("validate_tract_config", {
  it("returns list with all expected fields", {
    withr::local_options(ggseg.extra.output_dir = tempdir())

    result <- validate_tract_config(
      output_dir = NULL,
      verbose = FALSE,
      cleanup = FALSE,
      skip_existing = FALSE,
      steps = NULL,
      centerline_method = "mean",
      tube_radius = 5,
      tube_segments = 8,
      n_points = 50
    )

    expected_fields <- c(
      "output_dir",
      "verbose",
      "cleanup",
      "skip_existing",
      "steps",
      "centerline_method",
      "tube_radius",
      "tube_segments",
      "n_points",
      "density_radius_range",
      "tract_radius"
    )
    expect_true(all(expected_fields %in% names(result)))
    expect_type(result, "list")
  })

  it("defaults steps to the whole pipeline", {
    withr::local_options(ggseg.extra.output_dir = tempdir())

    result <- validate_tract_config(
      output_dir = NULL,
      verbose = FALSE,
      cleanup = FALSE,
      skip_existing = FALSE,
      steps = NULL,
      centerline_method = "mean",
      tube_radius = 5,
      tube_segments = 8,
      n_points = 50
    )

    expect_identical(result$steps, seq_len(tract_total_steps()))
  })

  it("validates centerline_method via match.arg", {
    withr::local_options(ggseg.extra.output_dir = tempdir())

    expect_no_error(
      validate_tract_config(
        output_dir = NULL,
        verbose = FALSE,
        cleanup = FALSE,
        skip_existing = FALSE,
        steps = NULL,
        centerline_method = "medoid",
        tube_radius = 5,
        tube_segments = 8,
        n_points = 50
      )
    )

    expect_error(
      validate_tract_config(
        output_dir = NULL,
        verbose = FALSE,
        cleanup = FALSE,
        skip_existing = FALSE,
        steps = NULL,
        centerline_method = "invalid",
        tube_radius = 5,
        tube_segments = 8,
        n_points = 50
      ),
      "arg"
    )
  })

  it("sets density_radius_range and tract_radius defaults", {
    withr::local_options(ggseg.extra.output_dir = tempdir())

    result <- validate_tract_config(
      output_dir = NULL,
      verbose = FALSE,
      cleanup = FALSE,
      skip_existing = FALSE,
      steps = NULL,
      centerline_method = "mean",
      tube_radius = 5,
      tube_segments = 8,
      n_points = 50
    )

    expect_identical(result$density_radius_range, c(0.2, 1.0))
    expect_identical(result$tract_radius, 3)
  })
})


describe("tract_log_header", {
  it("prints info when verbose", {
    config <- list(verbose = TRUE)

    expect_snapshot(tract_log_header(config, "tract.trk", "aseg.mgz"))
  })

  it("is silent when verbose is FALSE", {
    config <- list(verbose = FALSE)

    expect_silent(
      tract_log_header(config, "tract.trk", "aseg.mgz")
    )
  })
})


describe("tract_resolve_step1", {
  it("returns cached data when skip_existing", {
    test_dir <- withr::local_tempdir()
    cached_step1 <- list(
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
      tube_segments = 8,
      coords_are_voxels = TRUE
    )

    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(run = FALSE, data = list("step1_data.rds" = cached_step1))
      }
    )

    config <- list(
      steps = 2L:4L,
      skip_existing = TRUE,
      verbose = FALSE,
      centerline_method = "mean",
      n_points = 50,
      tube_radius = 5,
      tube_segments = 8,
      density_radius_range = c(0.2, 1.0)
    )
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    result <- tract_resolve_step1(config, dirs, list(), NULL, NULL)

    expect_identical(result$atlas_name, "t1")
    expect_identical(result$tube_radius, 5)
    expect_true(result$coords_are_voxels)
  })

  it("returns structure with expected fields when run", {
    test_dir <- withr::local_tempdir()

    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(run = TRUE, data = list())
      },
      tract_read_input = function(input_tracts, tract_names) {
        list(
          streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
          tract_names = "t1"
        )
      },
      detect_coords_are_voxels = function(...) FALSE,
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
          palette = NULL,
          centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
          atlas_name = "t1"
        )
      }
    )

    config <- list(
      steps = 1L:4L,
      skip_existing = FALSE,
      verbose = FALSE,
      centerline_method = "mean",
      n_points = 50,
      tube_radius = 5,
      tube_segments = 8,
      density_radius_range = c(0.2, 1.0)
    )
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    result <- tract_resolve_step1(
      config,
      dirs,
      list(t1 = matrix(1:30, ncol = 3)),
      NULL,
      NULL
    )

    expected_fields <- c(
      "streamlines_data",
      "centerlines_df",
      "core",
      "palette",
      "atlas_name",
      "tube_radius",
      "tube_segments",
      "coords_are_voxels"
    )
    expect_true(all(expected_fields %in% names(result)))
  })
})


describe("resolve_tract_coord_space", {
  it("detects voxel coordinates", {
    local_mocked_bindings(
      detect_coords_are_voxels = function(...) TRUE
    )

    streamlines_data <- list(t1 = list(matrix(1:9, ncol = 3)))

    result <- resolve_tract_coord_space(streamlines_data, FALSE)

    expect_true(result)
  })

  it("detects RAS coordinates", {
    local_mocked_bindings(
      detect_coords_are_voxels = function(...) FALSE
    )

    streamlines_data <- list(t1 = list(matrix(1:9, ncol = 3)))

    result <- resolve_tract_coord_space(streamlines_data, FALSE)

    expect_false(result)
  })
})


describe("tract_check_aseg", {
  it("aborts when a 2D step is asked for without a segmentation", {
    expect_snapshot(tract_check_aseg(NULL, 1L:4L), error = TRUE)
  })

  it("aborts when the segmentation file does not exist", {
    expect_error(tract_check_aseg("absent_aseg.mgz", 2L:4L), "not found")
  })

  it("passes when the segmentation exists", {
    aseg <- withr::local_tempfile(fileext = ".mgz")
    file.create(aseg)

    expect_no_error(tract_check_aseg(aseg, 2L:4L))
  })

  it("needs no segmentation for a 3D-only build", {
    expect_no_error(tract_check_aseg(NULL, 1L))
  })
})


describe("default_tract_atlas_name", {
  it("names the atlas after its one tract", {
    expect_identical(
      default_tract_atlas_name("bundles/cst_left.trk"),
      "cst_left"
    )
    expect_identical(
      default_tract_atlas_name(list(cst_left = matrix(0, 2, 3))),
      "cst_left"
    )
  })

  it("falls back to a fixed name for several tracts or none named", {
    expect_identical(default_tract_atlas_name(c("a.trk", "b.trk")), "tracts")
    expect_identical(default_tract_atlas_name(list(matrix(0, 2, 3))), "tracts")
  })
})


describe("tract_resolve_snapshots", {
  it("returns cached data when not running", {
    test_dir <- withr::local_tempdir()
    cached_slabs <- data.frame(
      name = "ax_1",
      type = "axial",
      start = 1,
      end = 10,
      stringsAsFactors = FALSE
    )
    cached_cortex <- data.frame(
      x = NA,
      y = NA,
      z = 5,
      view = "axial",
      name = "ax_1",
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(
          run = FALSE,
          data = list(
            "slabs.rds" = cached_slabs,
            "cortex_slices.rds" = cached_cortex
          )
        )
      }
    )

    config <- list(
      steps = 3L:4L,
      skip_existing = TRUE,
      verbose = FALSE,
      tract_radius = 3
    )
    dirs <- list(base = test_dir, snapshots = test_dir)
    step1 <- list(
      streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      coords_are_voxels = TRUE
    )

    result <- tract_resolve_snapshots(config, dirs, step1, "aseg.mgz", NULL)

    expect_identical(result$slabs$name, "ax_1")
    expect_identical(result$cortex_slices$name, "ax_1")
  })

  it("returns expected structure when run", {
    test_dir <- withr::local_tempdir()

    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(run = TRUE, data = list())
      },
      tract_create_snapshots = function(...) {
        list(
          slabs = data.frame(
            name = "ax_1",
            type = "axial",
            start = 1,
            end = 10,
            stringsAsFactors = FALSE
          ),
          cortex_slices = data.frame(
            x = NA,
            y = NA,
            z = 5,
            view = "axial",
            name = "ax_1",
            stringsAsFactors = FALSE
          )
        )
      }
    )

    config <- list(
      steps = 2L:4L,
      skip_existing = FALSE,
      verbose = FALSE,
      tract_radius = 3
    )
    dirs <- list(base = test_dir, snapshots = test_dir)
    step1 <- list(
      streamlines_data = list(t1 = matrix(1:30, ncol = 3)),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      coords_are_voxels = TRUE
    )

    result <- tract_resolve_snapshots(
      config,
      dirs,
      step1,
      "aseg.mgz",
      NULL
    )

    expect_true("slabs" %in% names(result))
    expect_true("cortex_slices" %in% names(result))
    expect_identical(result$slabs$type, "axial")
  })
})


describe("tract_extract_contours", {
  it("extracts contours when step 3 is requested", {
    .cap$extract_called <- FALSE
    local_mocked_bindings(
      extract_contours = function(...) {
        .cap$extract_called <- TRUE
        invisible(NULL)
      }
    )

    config <- list(steps = 3L, verbose = FALSE)

    tract_extract_contours(config, local_atlas_dirs(), NULL)

    expect_true(.cap$extract_called)
  })

  it("skips extraction when step 3 is not requested", {
    .cap$extract_called <- FALSE
    local_mocked_bindings(
      extract_contours = function(...) {
        .cap$extract_called <- TRUE
        invisible(NULL)
      }
    )

    config <- list(steps = 4L, verbose = FALSE)

    tract_extract_contours(config, local_atlas_dirs(), NULL)

    expect_false(.cap$extract_called)
  })
})


describe("tract_assemble_3d", {
  it("returns ggseg_atlas", {
    local_mocked_bindings(
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_tract = function(...) list(...)
    )

    step1 <- list(
      atlas_name = "test_tract",
      core = data.frame(
        hemi = "midline",
        region = "t1",
        label = "t1",
        stringsAsFactors = FALSE
      ),
      palette = c(t1 = "#FF0000"),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      tube_radius = 5,
      tube_segments = 8
    )

    result <- tract_assemble_3d(step1)

    expect_s3_class(result, "ggseg_atlas")
    expect_identical(atlas_type(result), "tract")
  })
})


describe("tract_assemble_full", {
  it("errors when contours.rda is missing", {
    test_dir <- withr::local_tempdir()
    dirs <- list(base = test_dir)
    step1 <- list(
      atlas_name = "t1",
      core = data.frame(
        hemi = "midline",
        region = "t1",
        label = "t1",
        stringsAsFactors = FALSE
      ),
      palette = c(t1 = "#FF0000"),
      centerlines_df = data.frame(stringsAsFactors = FALSE, label = "t1"),
      tube_radius = 5,
      tube_segments = 8
    )

    expect_error(
      tract_assemble_full(step1, dirs, NULL, NULL),
      "contours.rda"
    )
  })
})


describe("finalize_atlas (tract parameters)", {
  it("deletes dir when cleanup is TRUE", {
    test_dir <- withr::local_tempdir()
    sub_dir <- file.path(test_dir, "atlas_work")
    mark_working_dir(sub_dir)
    file.create(file.path(sub_dir, "temp.rds"))

    config <- list(verbose = FALSE, cleanup = TRUE, steps = 1L)
    dirs <- list(base = sub_dir)

    finalize_atlas(
      NULL,
      config,
      dirs,
      Sys.time(),
      type_label = "Tract",
      unit = "tracts",
      early_step = 1L
    )

    expect_false(dir.exists(sub_dir))
  })

  it("logs when verbose is TRUE", {
    test_dir <- withr::local_tempdir()
    config <- list(verbose = TRUE, cleanup = FALSE, steps = 3L:5L)
    dirs <- list(base = test_dir)

    local_mocked_bindings(
      log_elapsed = function(...) invisible(NULL)
    )

    expect_message(
      finalize_atlas(
        NULL,
        config,
        dirs,
        Sys.time(),
        type_label = "Tract",
        unit = "tracts",
        early_step = 1L
      ),
      "Completed steps"
    )
  })

  it("returns invisible NULL when atlas is NULL", {
    test_dir <- withr::local_tempdir()
    config <- list(verbose = FALSE, cleanup = FALSE, steps = 3L:5L)
    dirs <- list(base = test_dir)

    result <- finalize_atlas(
      NULL,
      config,
      dirs,
      Sys.time(),
      type_label = "Tract",
      unit = "tracts",
      early_step = 1L
    )

    expect_null(result)
  })

  it("returns atlas when atlas is not NULL", {
    test_dir <- withr::local_tempdir()
    mock_atlas <- structure(
      list(
        core = data.frame(
          hemi = "midline",
          region = "t1",
          label = "t1",
          stringsAsFactors = FALSE
        )
      ),
      class = "ggseg_atlas"
    )
    config <- list(verbose = FALSE, cleanup = FALSE, steps = 1L)
    dirs <- list(base = test_dir)

    result <- finalize_atlas(
      mock_atlas,
      config,
      dirs,
      Sys.time(),
      type_label = "Tract",
      unit = "tracts",
      early_step = 1L
    )

    expect_s3_class(result, "ggseg_atlas")
  })
})


describe("tract loss reporting", {
  it("names the tracts that produced no mesh", {
    # Previously filtered away with Filter(Negate(is.null), ...), leaving a
    # tract count lower than the input's as the only trace.
    expect_warning(
      warn_tracts_without_mesh(c("cst_left", "unc_right")),
      "cst_left"
    )
  })

  it("stays quiet when every tract produced a mesh", {
    expect_no_warning(warn_tracts_without_mesh(character(0)))
  })

  it("names a tract_names length mismatch instead of leaving it to furrr", {
    # furrr reports this as "Can't recycle length 3 and length 2".
    expect_error(
      check_tract_names_length(list(1, 2), c("a", "b", "c")),
      "3 names for 2 tracts"
    )
  })

  it("accepts exactly one name per tract", {
    expect_null(check_tract_names_length(list(1, 2), c("a", "b")))
  })
})


describe("tube_radius = density", {
  centerline <- function() cbind(1:10, 0, 0)

  it("reports that a lone centerline has no density to follow", {
    # A volume-derived tract has no streamlines.
    expect_warning(
      radii <- resolve_tube_radius(
        "density",
        centerline(),
        centerline(),
        c(0.2, 1.0)
      ),
      "no density to follow"
    )
    # expect_equal, not identical: mean(c(0.4, 0.8)) is not bit-equal to 0.6
    expect_equal(unique(radii), 0.6)
  })

  it("uses the middle of the range rather than either end", {
    # Uniform density carries no information, which is what the existing
    # all-zero branch already answers with the midpoint.
    suppressWarnings(
      radii <- resolve_tube_radius(
        "density",
        centerline(),
        centerline(),
        c(0.4, 0.8)
      )
    )
    # expect_equal, not identical: mean(c(0.4, 0.8)) is not bit-equal to 0.6
    expect_equal(unique(radii), 0.6)
  })

  it("follows the density of a bundle that actually fans out", {
    # Streamlines covering different stretches of the centerline, which is
    # what a real bundle looks like.
    bundle <- list(
      cbind(1:10, 0, 0),
      cbind(1:10, 0.1, 0),
      cbind(1:6, 0, 0),
      cbind(1:4, 0.1, 0),
      cbind(7:10, 0, 0)
    )

    expect_no_warning(
      radii <- resolve_tube_radius(
        "density",
        bundle,
        centerline(),
        c(0.2, 1.0)
      )
    )
    expect_gt(length(unique(radii)), 1L)
    expect_true(all(radii >= 0.2 & radii <= 1.0))
  })

  it("still takes a numeric radius without complaint", {
    expect_no_warning(
      radii <- resolve_tube_radius(5, centerline(), centerline(), c(0.2, 1))
    )
    expect_identical(unique(radii), 5)
  })
})


describe("tract geometry keeps its world coordinates", {
  it("does not translate the meshes it was handed", {
    # The pipeline used to subtract the collective centroid here, which put
    # every tract atlas in a frame of its own and made it impossible to draw
    # one beside a subcortical atlas or a reference surface. The offset was
    # not even kept, so it could not be undone.
    offset_mesh <- function(shift) {
      list(
        vertices = data.frame(
          x = c(10, 11, 12) + shift,
          y = c(20, 21, 22) + shift,
          z = c(30, 31, 32) + shift
        ),
        faces = data.frame(i = 1, j = 2, k = 3)
      )
    }
    local_mocked_bindings(
      progressor = function(...) function(...) NULL,
      safe_future_map2 = function(.x, .y, .f, ...) {
        list(offset_mesh(0), offset_mesh(60))
      }
    )

    result <- tract_create_meshes(
      list(t1 = NULL, t2 = NULL),
      c("t1", "t2"),
      "mean",
      50,
      5,
      8,
      NULL
    )

    verts <- do.call(rbind, lapply(result, function(m) m$vertices))
    expect_identical(mean(verts$x), 41)
    expect_identical(mean(verts$y), 51)
    expect_identical(mean(verts$z), 61)
  })
})
