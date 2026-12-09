.cap <- new.env()

describe("subcort_build_components", {
  it("builds components from colortable and meshes", {
    meshes_list <- list(
      "Left-Putamen" = list(
        vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
        faces = list(i = 1, j = 2, k = 3)
      ),
      "Right-Putamen" = list(
        vertices = data.frame(x = 4:6, y = 4:6, z = 4:6),
        faces = list(i = 1, j = 2, k = 3)
      )
    )
    colortable <- data.frame(
      idx = c(12, 51),
      label = c("Left-Putamen", "Right-Putamen"),
      color = c("#FF0000", "#00FF00"),
      stringsAsFactors = FALSE
    )

    result <- subcort_build_components(colortable, meshes_list)

    expect_type(result, "list")
    expect_true("core" %in% names(result))
    expect_true("palette" %in% names(result))
    expect_identical(nrow(result$core), 2L)
  })

  it("puts the hemisphere a lookup table declares into core", {
    mesh <- list(
      vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
      faces = list(i = 1, j = 2, k = 3)
    )
    colortable <- data.frame(
      idx = c(1, 2),
      label = c("Region_1", "Region_2"),
      color = c("#FF0000", "#00FF00"),
      hemi = c("left", "right")
    )

    result <- subcort_build_components(
      colortable,
      list(Region_1 = mesh, Region_2 = mesh)
    )

    expect_identical(result$core$hemi, colortable$hemi)
  })
})


describe("subcort_create_meshes", {
  it("errors when no meshes are created", {
    local_mocked_bindings(
      tessellate_label = function(...) NULL,
      get_tkras_to_world = function(...) diag(4),
      progressor = function(...) function(...) NULL
    )

    colortable <- data.frame(
      idx = 10,
      label = "test",
      stringsAsFactors = FALSE
    )
    dirs <- list(meshes = withr::local_tempdir())

    expect_error(
      subcort_create_meshes(
        "fake.mgz",
        colortable,
        dirs,
        FALSE,
        FALSE
      ),
      "No meshes"
    )
  })

  it("warns and skips when tessellation fails with verbose", {
    local_mocked_bindings(
      tessellate_label = function(...) stop("mesh error"),
      get_tkras_to_world = function(...) diag(4),
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list()
    )

    colortable <- data.frame(
      idx = c(10, 20),
      label = c("Left-Putamen", "Right-Putamen"),
      stringsAsFactors = FALSE
    )
    dirs <- list(meshes = withr::local_tempdir())

    expect_snapshot(
      subcort_create_meshes("fake.mgz", colortable, dirs, FALSE, TRUE),
      error = TRUE
    )
  })

  it("returns meshes and logs success with verbose", {
    mock_mesh <- list(
      vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
      faces = list(i = 1, j = 2, k = 3)
    )
    local_mocked_bindings(
      tessellate_label = function(...) mock_mesh,
      get_tkras_to_world = function(...) diag(4),
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list()
    )

    colortable <- data.frame(
      idx = 10,
      label = "Left-Putamen",
      stringsAsFactors = FALSE
    )
    dirs <- list(meshes = withr::local_tempdir())

    expect_message(
      result <- subcort_create_meshes(
        "fake.mgz",
        colortable,
        dirs,
        FALSE,
        TRUE,
        decimate = NULL
      ),
      "Created 1 meshes"
    )

    expect_length(result, 1)
    expect_named(result, "Left-Putamen")
  })

  it("filters out NULL meshes from failed tessellations", {
    .cap$call_count <- 0L
    mock_mesh <- list(
      vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
      faces = list(i = 1, j = 2, k = 3)
    )
    local_mocked_bindings(
      get_tkras_to_world = function(...) diag(4),
      tessellate_label = function(...) {
        .cap$call_count <- .cap$call_count + 1L
        if (.cap$call_count == 1L) stop("fail") else mock_mesh
      },
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list()
    )

    colortable <- data.frame(
      idx = c(10, 20),
      label = c("Left-Putamen", "Right-Putamen"),
      stringsAsFactors = FALSE
    )
    dirs <- list(meshes = withr::local_tempdir())

    # verbose = FALSE here, and the failure is still reported: the structure
    # is missing from the result, which is the very thing a silent run hid.
    expect_warning(
      result <- subcort_create_meshes(
        "fake.mgz",
        colortable,
        dirs,
        FALSE,
        FALSE,
        decimate = NULL
      ),
      "Left-Putamen"
    )

    expect_length(result, 1)
    expect_named(result, "Right-Putamen")
  })

  it("passes the requested verbose level through to tessellate_label", {
    .cap$tess_verbose <- NULL
    mock_mesh <- list(
      vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
      faces = list(i = 1, j = 2, k = 3)
    )
    local_mocked_bindings(
      get_tkras_to_world = function(...) diag(4),
      tessellate_label = function(..., verbose) {
        .cap$tess_verbose <- verbose
        mock_mesh
      },
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list()
    )

    colortable <- data.frame(
      idx = 10,
      label = "Left-Putamen",
      stringsAsFactors = FALSE
    )
    dirs <- list(meshes = withr::local_tempdir())

    expect_message(
      subcort_create_meshes("fake.mgz", colortable, dirs, FALSE, 2L, NULL),
      "Created 1 mesh"
    )
    expect_identical(.cap$tess_verbose, 2L)
  })
})


describe("subcort_decimate_meshes", {
  it("reports NA%, not NaN%, when all meshes have zero faces", {
    empty_meshes <- list(
      a = list(
        faces = data.frame(
          i = integer(0),
          j = integer(0),
          k = integer(0)
        )
      )
    )
    local_mocked_bindings(decimate_mesh = function(m, percent) m)

    expect_snapshot(
      result <- subcort_decimate_meshes(
        empty_meshes,
        decimate = 0.5,
        verbose = TRUE
      )
    )
    expect_named(result, "a")
  })
})


describe("subcort_create_snapshots", {
  it("creates snapshots for structures and cortex slices", {
    .cap$snapshot_calls <- 0L
    .cap$cortex_calls <- 0L

    local_mocked_bindings(
      read_volume = function(f) {
        vol <- array(0L, dim = c(10, 10, 10))
        vol[2, 2, 2] <- 10L
        vol[5, 5, 5] <- 3L
        vol
      },
      default_subcortical_slabs = function(vol, labels = NULL) {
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
        vol = NULL,
        ids = NULL
      ) {
        data.frame(
          x = NA,
          y = NA,
          z = 5,
          start = NA_integer_,
          end = NA_integer_,
          view = "axial",
          name = "ax_1",
          stringsAsFactors = FALSE
        )
      },
      extract_hemi_from_view = function(...) "left",
      progressor = function(...) function(...) NULL,
      future_pmap = mock_future_pmap,
      furrr_options = function(...) list(),
      snapshot_partial_projection = function(...) {
        .cap$snapshot_calls <- .cap$snapshot_calls + 1L
        invisible(NULL)
      },
      snapshot_cortex_slice = function(...) {
        .cap$cortex_calls <- .cap$cortex_calls + 1L
        invisible(NULL)
      }
    )

    colortable <- data.frame(
      idx = 10,
      label = "Left-Putamen",
      stringsAsFactors = FALSE
    )
    declared <- data.frame(
      idx = 3L,
      label = "cortex",
      group = NA_character_,
      stringsAsFactors = FALSE
    )
    dirs <- list(snapshots = withr::local_tempdir())

    result <- subcort_create_snapshots(
      "fake.mgz",
      colortable,
      NULL,
      dirs,
      FALSE,
      context = declared
    )

    expect_type(result, "list")
    expect_true("slabs" %in% names(result))
    expect_true("cortex_slices" %in% names(result))
    # Structures are projected through their slab.
    expect_gt(.cap$snapshot_calls, 0)
    expect_gt(.cap$cortex_calls, 0L)
  })

  it("uses provided slabs instead of defaults", {
    custom_slabs <- data.frame(
      name = "custom_view",
      type = "coronal",
      start = 50,
      end = 60,
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      read_volume = function(f) {
        vol <- array(0L, dim = c(10, 10, 10))
        vol[2, 2, 2] <- 10L
        vol
      },
      create_cortex_slices = function(
        slabs,
        dims,
        cortex_x = NULL,
        vol = NULL,
        ids = NULL
      ) {
        data.frame(
          x = NA,
          y = 5,
          z = NA,
          start = NA_integer_,
          end = NA_integer_,
          view = "coronal",
          name = "custom_view",
          stringsAsFactors = FALSE
        )
      },
      extract_hemi_from_view = function(...) "left",
      progressor = function(...) function(...) NULL,
      future_pmap = mock_future_pmap,
      furrr_options = function(...) list(),
      snapshot_partial_projection = function(...) invisible(NULL),
      snapshot_cortex_slice = function(...) invisible(NULL)
    )

    colortable <- data.frame(
      idx = 10,
      label = "Left-Putamen",
      stringsAsFactors = FALSE
    )
    dirs <- list(snapshots = withr::local_tempdir())

    result <- subcort_create_snapshots(
      "fake.mgz",
      colortable,
      custom_slabs,
      dirs,
      FALSE
    )

    expect_identical(result$slabs$name, "custom_view")
    expect_identical(result$slabs$type, "coronal")
  })

  it("skips structures with zero voxels in volume", {
    .cap$snapshot_calls <- 0L

    local_mocked_bindings(
      read_volume = function(f) {
        vol <- array(0L, dim = c(10, 10, 10))
        vol
      },
      default_subcortical_slabs = function(vol, labels = NULL) {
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
        vol = NULL,
        ids = NULL
      ) {
        data.frame(
          x = NA,
          y = NA,
          z = 5,
          start = NA_integer_,
          end = NA_integer_,
          view = "axial",
          name = "ax_1",
          stringsAsFactors = FALSE
        )
      },
      extract_hemi_from_view = function(...) "left",
      progressor = function(...) function(...) NULL,
      future_pmap = mock_future_pmap,
      furrr_options = function(...) list(),
      snapshot_partial_projection = function(...) {
        .cap$snapshot_calls <- .cap$snapshot_calls + 1L
        invisible(NULL)
      },
      snapshot_cortex_slice = function(...) invisible(NULL)
    )

    colortable <- data.frame(
      idx = 99,
      label = "Missing-Region",
      stringsAsFactors = FALSE
    )
    dirs <- list(snapshots = withr::local_tempdir())

    result <- subcort_create_snapshots(
      "fake.mgz",
      colortable,
      NULL,
      dirs,
      FALSE
    )

    expect_identical(.cap$snapshot_calls, 0L)
  })
})


describe("subcort_snapshot_context", {
  slices <- data.frame(
    x = c(NA, NA),
    y = c(NA, 3),
    z = c(3, NA),
    start = c(NA_integer_, NA_integer_),
    end = c(NA_integer_, NA_integer_),
    view = c("axial", "coronal"),
    name = c("ax_1", "cor_1"),
    stringsAsFactors = FALSE
  )
  context_volume <- function() {
    vol <- array(0L, dim = c(6L, 6L, 6L))
    vol[2:5, 2:5, 2:5] <- 2L
    vol[1, 1, 6] <- 9L
    vol
  }

  it("draws each context label as its own shape on each view's slice", {
    dirs <- local_subcort_dirs()

    context <- data.frame(
      idx = c(2L, 9L),
      label = c("white_matter", "context_0009")
    )

    subcort_snapshot_context(context_volume(), context, slices, dirs, FALSE)

    expect_setequal(
      list.files(dirs$snapshots, pattern = "[.]rda$"),
      c("ax_1_white_matter.rda", "cor_1_white_matter.rda")
    )
  })

  it("takes a single slice, not a projection through the slab", {
    dirs <- local_subcort_dirs()
    vol <- context_volume()
    vol[3, 3, 3] <- 0L

    context <- data.frame(idx = 2L, label = "context_0002")
    subcort_snapshot_context(vol, context, slices[1, ], dirs, FALSE)

    env <- new.env()
    load(file.path(dirs$snapshots, "ax_1_context_0002.rda"), envir = env)
    drawn <- get(ls(env)[1], envir = env)
    expect_identical(sum(drawn > 0), 15L)
  })
})


describe("default_subcortical_slabs", {
  sub_vol <- function(dims = c(40, 40, 40)) {
    vol <- array(0L, dim = dims)
    vol[10:30, 12:28, 8:24] <- 17L
    vol[14:26, 16:24, 12:20] <- 18L
    vol
  }

  it("frames the slabs on the label bounding box", {
    result <- default_subcortical_slabs(sub_vol())

    expect_s3_class(result, "data.frame")
    expect_true(all(c("name", "type", "start", "end") %in% names(result)))

    axial <- result[result$type == "axial", ]
    coronal <- result[result$type == "coronal", ]
    expect_identical(c(min(axial$start), max(axial$end)), c(8, 24))
    expect_identical(c(min(coronal$start), max(coronal$end)), c(12, 28))
  })

  it("follows the labels rather than the volume dimensions", {
    small <- default_subcortical_slabs(sub_vol(c(40, 40, 40)))
    big <- default_subcortical_slabs(sub_vol(c(200, 200, 200)))

    axial_small <- small[small$type == "axial", ]
    big_axial <- big[big$type == "axial", ]

    expect_identical(min(axial_small$start), min(big_axial$start))
    expect_identical(max(axial_small$end), max(big_axial$end))
  })

  it("frames the labels it is given however large the labels around them", {
    vol <- sub_vol()
    regions <- setdiff(unique(c(vol)), 0L)
    vol[2:38, 2:38, 2:38][vol[2:38, 2:38, 2:38] == 0L] <- 3L

    result <- default_subcortical_slabs(vol, labels = regions)
    axial <- result[result$type == "axial", ]

    expect_identical(c(min(axial$start), max(axial$end)), c(8, 24))
  })

  it("restricts the band to the labels it is given", {
    result <- default_subcortical_slabs(sub_vol(), labels = 18L)
    axial <- result[result$type == "axial", ]

    expect_identical(c(min(axial$start), max(axial$end)), c(12, 20))
  })

  it("errors when none of the labels asked for is in the volume", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[2:8, 2:8, 2:8] <- 3L

    expect_error(
      default_subcortical_slabs(vol, labels = 17L),
      "No subcortical labels"
    )
  })

  it("clips the sagittal slab to one side of the midline", {
    result <- default_subcortical_slabs(sub_vol())
    sagittal <- result[result$type == "sagittal", ]

    expect_identical(nrow(sagittal), 1L)
    expect_identical(sagittal$name, "sagittal_left")
    expect_identical(sagittal$start, 10)
    expect_lt(sagittal$end, 30)
  })

  it("names the slab for the hemisphere its structures are in", {
    # A right-only lookup table sits wholly right of the midline.
    vol <- array(0L, dim = c(40, 40, 40))
    vol[22:34, 12:28, 12:28] <- 53L

    sagittal <- sagittal_hemi_slab(vol, 53L)

    expect_identical(sagittal$name, "sagittal_right")
  })

  it("leaves no panel without a labelled voxel", {
    vol <- array(0L, dim = c(40, 40, 40))
    vol[10:30, 12:28, 8:10] <- 17L
    vol[10:30, 12:28, 22:24] <- 18L

    result <- default_subcortical_slabs(vol)
    axes <- c(sagittal = 1L, coronal = 2L, axial = 3L)

    filled <- vapply(
      seq_len(nrow(result)),
      function(i) {
        d <- axes[[result$type[i]]]
        rng <- seq(result$start[i], result$end[i])
        any(apply(vol > 0, d, any)[rng])
      },
      logical(1)
    )
    expect_true(all(filled))
  })

  it("leaves no structure out of every view", {
    vol <- sub_vol()
    result <- default_subcortical_slabs(vol)
    axes <- c(sagittal = 1L, coronal = 2L, axial = 3L)

    seen <- unique(unlist(lapply(seq_len(nrow(result)), function(i) {
      d <- axes[[result$type[i]]]
      rng <- seq(result$start[i], result$end[i])
      sub <- switch(
        result$type[i],
        sagittal = vol[rng, , , drop = FALSE],
        coronal = vol[, rng, , drop = FALSE],
        # nolint next: commas_linter. air formats empty subscripts unspaced.
        axial = vol[,, rng, drop = FALSE]
      )
      unique(as.vector(sub))
    })))

    expect_true(all(c(17L, 18L) %in% seen))
  })
})


# Orchestration helper tests ----

describe("validate_subcort_config", {
  it("returns a list with all expected fields", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    lut_file <- withr::local_tempfile(fileext = ".txt")
    writeLines("1 a 255 0 0 0", lut_file)
    withr::local_options(ggseg.extra.output_dir = tempdir())

    result <- validate_subcort_config(
      input_volume = vol_file,
      input_lut = lut_file,
      atlas_name = "test_atlas",
      output_dir = NULL,
      verbose = FALSE,
      cleanup = FALSE,
      skip_existing = FALSE,
      decimate = 0.5,
      steps = NULL
    )

    expect_type(result, "list")
    expected_fields <- c(
      "input_volume",
      "input_lut",
      "atlas_name",
      "output_dir",
      "verbose",
      "cleanup",
      "skip_existing",
      "decimate",
      "steps"
    )
    expect_true(all(expected_fields %in% names(result)))
    expect_identical(result$atlas_name, "test_atlas")
    expect_identical(result$decimate, 0.5)
  })

  it("aborts for invalid decimate values", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    withr::local_options(ggseg.extra.output_dir = tempdir())

    for (val in list(-0.5, 0, 1, 1.5, "half", c(0.3, 0.5))) {
      expect_error(
        validate_subcort_config(
          input_volume = vol_file,
          input_lut = NULL,
          atlas_name = NULL,
          output_dir = NULL,
          verbose = FALSE,
          cleanup = FALSE,
          skip_existing = FALSE,
          decimate = val,
          steps = NULL
        ),
        "decimate"
      )
    }
  })

  it("defaults steps to the whole pipeline when NULL", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    withr::local_options(ggseg.extra.output_dir = tempdir())

    result <- validate_subcort_config(
      input_volume = vol_file,
      input_lut = NULL,
      atlas_name = NULL,
      output_dir = NULL,
      verbose = FALSE,
      cleanup = FALSE,
      skip_existing = FALSE,
      decimate = 0.5,
      steps = NULL
    )

    expect_identical(result$steps, seq_len(subcort_total_steps()))
  })

  it("accepts a data.frame as input_lut", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    withr::local_options(ggseg.extra.output_dir = tempdir())

    lut_df <- data.frame(
      idx = c(10, 20),
      region = c("Region A", "Region B"),
      hex = c("#FF0000", "#00FF00"),
      stringsAsFactors = FALSE
    )

    result <- validate_subcort_config(
      input_volume = vol_file,
      input_lut = lut_df,
      atlas_name = NULL,
      output_dir = NULL,
      verbose = FALSE,
      cleanup = FALSE,
      skip_existing = FALSE,
      decimate = 0.5,
      steps = NULL
    )

    expect_s3_class(result$input_lut, "data.frame")
    expect_identical(nrow(result$input_lut), 2L)
  })
})


describe("subcort_log_header", {
  it("prints volume path when verbose", {
    config <- list(
      verbose = TRUE,
      atlas_name = "test_atlas",
      input_volume = "/path/to/volume.mgz",
      input_lut = "/path/to/lut.txt",
      output_dir = "/tmp/output"
    )

    expect_snapshot(subcort_log_header(config))
  })

  it("is silent when verbose is FALSE", {
    config <- list(
      verbose = FALSE,
      atlas_name = "test_atlas",
      input_volume = "/path/to/volume.mgz",
      input_lut = NULL,
      output_dir = "/tmp/output"
    )

    expect_silent(subcort_log_header(config))
  })
})


describe("subcort_resolve_labels", {
  it("loads cached labels when skip_existing", {
    cached_ct <- data.frame(
      idx = 10,
      label = "cached_label",
      color = "#FF0000",
      stringsAsFactors = FALSE
    )
    cached_vol <- 10L

    local_mocked_bindings(
      load_or_run_step = function(step, steps, files, skip_existing, ...) {
        list(
          run = FALSE,
          data = list(
            "colortable.rds" = cached_ct,
            "vol_labels.rds" = cached_vol
          )
        )
      }
    )

    config <- list(
      steps = 1L:3L,
      skip_existing = TRUE,
      verbose = FALSE,
      input_volume = "fake.mgz",
      input_lut = "fake.txt"
    )
    dirs <- list(base = withr::local_tempdir())

    result <- subcort_resolve_labels(config, dirs)

    expect_identical(result$colortable, cached_ct)
    expect_identical(result$vol_labels, cached_vol)
  })

  it("warns when no LUT provided", {
    local_mocked_bindings(
      load_or_run_step = function(...) list(run = TRUE, data = list()),
      generate_colortable_from_volume = function(vol) {
        data.frame(
          idx = 10,
          label = "region_0010",
          color = NA_character_,
          stringsAsFactors = FALSE
        )
      },
      read_volume = function(f) {
        vol <- array(0L, dim = c(3, 3, 3))
        vol[1, 1, 1] <- 10L
        vol
      }
    )

    config <- list(
      steps = 1L:3L,
      skip_existing = FALSE,
      verbose = FALSE,
      input_volume = "fake.mgz",
      input_lut = NULL
    )
    dirs <- list(base = withr::local_tempdir())

    expect_warning(
      subcort_resolve_labels(config, dirs),
      "No color lookup table"
    )
  })
})


describe("subcort_resolve_meshes", {
  it("loads cached meshes when skip_existing", {
    cached_meshes <- list(
      "Left-Putamen" = list(
        vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
        faces = list(i = 1, j = 2, k = 3)
      )
    )

    local_mocked_bindings(
      load_or_run_step = function(step, steps, files, skip_existing, ...) {
        list(
          run = FALSE,
          data = list("meshes_list.rds" = cached_meshes)
        )
      }
    )

    config <- list(
      steps = 1L:3L,
      skip_existing = TRUE,
      verbose = FALSE,
      input_volume = "fake.mgz",
      decimate = 0.5
    )
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(
      idx = 12,
      label = "Left-Putamen",
      stringsAsFactors = FALSE
    )

    result <- subcort_resolve_meshes(config, dirs, colortable)

    expect_identical(result, cached_meshes)
  })
})


describe("subcort_resolve_components", {
  it("loads cached components when skip_existing", {
    cached_components <- list(
      core = data.frame(
        hemi = "left",
        region = "Putamen",
        label = "Left-Putamen",
        stringsAsFactors = FALSE
      ),
      palette = c("Left-Putamen" = "#FF0000"),
      meshes_df = data.frame(stringsAsFactors = FALSE, label = "Left-Putamen")
    )

    local_mocked_bindings(
      load_or_run_step = function(step, steps, files, skip_existing, ...) {
        list(
          run = FALSE,
          data = list("components.rds" = cached_components)
        )
      }
    )

    config <- list(
      steps = 1L:8L,
      skip_existing = TRUE,
      verbose = FALSE
    )
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(
      idx = 12,
      label = "Left-Putamen",
      stringsAsFactors = FALSE
    )
    meshes_list <- list()

    result <- subcort_resolve_components(
      config,
      dirs,
      colortable,
      meshes_list
    )

    expect_identical(result, cached_components)
  })
})


describe("subcort_assemble_3d", {
  it("returns a ggseg_atlas", {
    mock_atlas <- structure(
      list(type = "subcortical"),
      class = "ggseg_atlas"
    )
    local_mocked_bindings(
      ggseg_atlas = mock_ggseg_atlas(returns = mock_atlas),
      ggseg_data_subcortical = function(...) list(...)
    )

    components <- list(
      palette = c(region = "#FF0000"),
      core = data.frame(
        hemi = NA,
        region = "r",
        label = "region",
        stringsAsFactors = FALSE
      ),
      meshes_df = data.frame(stringsAsFactors = FALSE, label = "region")
    )

    result <- subcort_assemble_3d("test_atlas", components)

    expect_s3_class(result, "ggseg_atlas")
  })
})


describe("finalize_atlas (subcort parameters)", {
  it("cleanup deletes directory", {
    test_dir <- withr::local_tempdir()
    sub_dir <- file.path(test_dir, "atlas_work")
    mark_working_dir(sub_dir)
    file.create(file.path(sub_dir, "temp.rds"))

    config <- list(
      cleanup = TRUE,
      verbose = FALSE,
      steps = 1L:3L
    )
    dirs <- list(base = sub_dir)

    finalize_atlas(
      NULL,
      config,
      dirs,
      Sys.time(),
      type_label = "Subcortical",
      unit = "structures",
      early_step = 3L
    )

    expect_false(dir.exists(sub_dir))
  })

  it("logs messages when verbose", {
    local_mocked_bindings(
      log_elapsed = function(...) invisible(NULL)
    )

    config <- list(
      cleanup = FALSE,
      verbose = TRUE,
      steps = 1L:3L
    )
    dirs <- list(base = withr::local_tempdir())
    mock_atlas <- structure(
      list(
        core = data.frame(
          stringsAsFactors = FALSE,
          hemi = NA,
          region = "r",
          label = "r"
        )
      ),
      class = "ggseg_atlas"
    )

    expect_message(
      finalize_atlas(
        mock_atlas,
        config,
        dirs,
        Sys.time(),
        type_label = "Subcortical",
        unit = "structures",
        early_step = 3L
      ),
      "atlas created"
    )
  })

  it("returns invisible NULL when atlas is NULL", {
    local_mocked_bindings(
      log_elapsed = function(...) invisible(NULL)
    )

    config <- list(
      cleanup = FALSE,
      verbose = FALSE,
      steps = 5L:8L
    )
    dirs <- list(base = withr::local_tempdir())

    result <- finalize_atlas(
      NULL,
      config,
      dirs,
      Sys.time(),
      type_label = "Subcortical",
      unit = "structures",
      early_step = 3L
    )

    expect_null(result)
  })
})


describe("subcort_extract_contours", {
  it("extracts contours when step 5 is requested", {
    .cap$extract_called <- FALSE

    local_mocked_bindings(
      extract_contours = function(...) {
        .cap$extract_called <- TRUE
        invisible(NULL)
      }
    )

    config <- list(steps = 5L:6L, verbose = FALSE, skip_existing = FALSE)

    subcort_extract_contours(config, local_atlas_dirs(), NULL)

    expect_true(.cap$extract_called)
  })

  it("skips extraction when step 5 is not requested", {
    .cap$extract_called <- FALSE

    local_mocked_bindings(
      extract_contours = function(...) {
        .cap$extract_called <- TRUE
        invisible(NULL)
      }
    )

    config <- list(steps = 6L, verbose = FALSE, skip_existing = FALSE)

    subcort_extract_contours(config, local_atlas_dirs(), NULL)

    expect_false(.cap$extract_called)
  })

  it("refuses a projection an older cache format wrote", {
    dirs <- local_atlas_dirs()
    outfile <- projection_file(dirs$snapshots, "ax_1", "thalamus")
    projection <- matrix(1L, 4, 4)
    save(projection, file = outfile)
    manifest <- read_cache_manifest(dirs$snapshots)
    manifest[basename(outfile)] <- "0"
    write_cache_manifest(dirs$snapshots, manifest)

    expect_error(read_projection(outfile), "cache format")
  })
})


describe("subcort_create_meshes", {
  it("logs decimation stats when verbose and decimate < 1", {
    mock_mesh <- list(
      vertices = data.frame(x = 1:10, y = 1:10, z = 1:10),
      faces = data.frame(i = 1:5, j = 2:6, k = 3:7)
    )
    local_mocked_bindings(
      tessellate_label = function(...) mock_mesh,
      get_tkras_to_world = function(...) diag(4),
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list(),
      decimate_mesh = function(mesh, ...) {
        list(
          vertices = data.frame(x = 1:8, y = 1:8, z = 1:8),
          faces = data.frame(i = 1:3, j = 2:4, k = 3:5)
        )
      }
    )

    colortable <- data.frame(
      idx = 10,
      label = "Left-Putamen",
      stringsAsFactors = FALSE
    )
    dirs <- list(meshes = withr::local_tempdir())

    expect_snapshot(
      result <- subcort_create_meshes(
        "fake.mgz",
        colortable,
        dirs,
        skip_existing = FALSE,
        verbose = TRUE,
        decimate = 0.5
      )
    )
    expect_named(result, "Left-Putamen")
  })
})


describe("subcort_snapshot_names", {
  it("names every structure x view combination", {
    colortable <- data.frame(
      idx = c(10, 11),
      label = c("Left Putamen", "Right-Putamen"),
      stringsAsFactors = FALSE
    )
    slabs <- data.frame(
      name = c("axial_1", "axial_2"),
      stringsAsFactors = FALSE
    )

    names <- subcort_snapshot_names(colortable, slabs)

    expect_length(names, 4L)
    expect_true("axial_1_Left_Putamen.rda" %in% names)
    expect_false(any(grepl("cortex", names, fixed = TRUE)))
  })

  it("adds a snapshot per context label and view", {
    colortable <- data.frame(idx = 10, label = "a", stringsAsFactors = FALSE)
    slabs <- data.frame(name = "axial_1", stringsAsFactors = FALSE)
    cortex_slices <- data.frame(
      view = "axial",
      name = "axial_1",
      stringsAsFactors = FALSE
    )

    names <- subcort_snapshot_names(
      colortable,
      slabs,
      cortex_slices,
      c("context_0002", "white_matter")
    )

    expect_setequal(
      names,
      c("axial_1_a.rda", "axial_1_context_0002.rda", "axial_1_white_matter.rda")
    )
  })
})


describe("prune_stale_snapshots", {
  it("removes projections no slab in this run can produce", {
    dirs <- local_subcort_dirs()
    kept <- file.path(dirs$snapshots, "axial_1_a.rda")
    file.create(c(kept, file.path(dirs$snapshots, "axial_9_a.rda")))
    stamp_cache_files(kept)

    expect_message(
      stale <- prune_stale_snapshots(dirs, "axial_1_a.rda"),
      "earlier slab configuration"
    )

    expect_length(stale, 1L)
    expect_true(file.exists(file.path(dirs$snapshots, "axial_1_a.rda")))
    expect_false(file.exists(file.path(dirs$snapshots, "axial_9_a.rda")))
    expect_true(file.exists(file.path(dirs$snapshots, "cache_manifest.rds")))
  })

  it("says nothing when every image belongs to this run", {
    dirs <- local_subcort_dirs()
    file.create(file.path(dirs$snapshots, "axial_1_a.rda"))
    stamp_cache_files(file.path(dirs$snapshots, "axial_1_a.rda"))

    expect_silent(stale <- prune_stale_snapshots(dirs, "axial_1_a.rda"))
    expect_length(stale, 0L)
  })

  it("prunes quietly when verbose is FALSE", {
    dirs <- local_subcort_dirs()
    file.create(file.path(dirs$snapshots, c("axial_1_a.rda", "axial_9_a.rda")))
    stamp_cache_files(file.path(dirs$snapshots, "axial_1_a.rda"))

    expect_silent(
      stale <- prune_stale_snapshots(dirs, "axial_1_a.rda", verbose = FALSE)
    )
    expect_length(stale, 1L)
    expect_false(file.exists(file.path(dirs$snapshots, "axial_9_a.rda")))
  })
})


describe("snapshot signatures", {
  it("changes when the voxels a label holds change", {
    a <- snapshot_signature(rlang::hash(1:10), c(4L, 4L, 4L), "axial", 1, 4)
    b <- snapshot_signature(rlang::hash(2:11), c(4L, 4L, 4L), "axial", 1, 4)
    expect_false(identical(a, b))
  })

  it("changes when the slab framing them changes", {
    voxels <- rlang::hash(1:10)
    a <- snapshot_signature(voxels, c(4L, 4L, 4L), "axial", 1, 4)
    b <- snapshot_signature(voxels, c(4L, 4L, 4L), "axial", 1, 5)
    expect_false(identical(a, b))
  })

  it("is stable for the same inputs", {
    expect_identical(
      snapshot_signature(rlang::hash(1:10), c(4L, 4L, 4L), "axial"),
      snapshot_signature(rlang::hash(1:10), c(4L, 4L, 4L), "axial")
    )
  })

  it("changes when the cache format version does", {
    before <- snapshot_signature("x")
    local_mocked_bindings(cache_format_version = function() 9999L)
    expect_false(identical(before, snapshot_signature("x")))
  })
})


describe("snapshot manifest", {
  it("reads as empty when there is none", {
    expect_identical(
      read_snapshot_manifest(withr::local_tempdir()),
      character()
    )
  })

  it("reads as empty when it holds the wrong kind of thing", {
    dir <- withr::local_tempdir()
    saveRDS(1:3, file.path(dir, "snapshot_manifest.rds"))
    expect_identical(read_snapshot_manifest(dir), character())
  })

  it("merges rather than replacing what a previous pass recorded", {
    dir <- withr::local_tempdir()
    record_snapshot_signatures(dir, c(a.rda = "sig-a"))
    record_snapshot_signatures(dir, c(b.rda = "sig-b"))

    manifest <- read_snapshot_manifest(dir)
    expect_identical(manifest[["a.rda"]], "sig-a")
    expect_identical(manifest[["b.rda"]], "sig-b")
  })

  it("writes nothing when there is nothing to record", {
    dir <- withr::local_tempdir()
    record_snapshot_signatures(dir, character())
    expect_false(file.exists(file.path(dir, "snapshot_manifest.rds")))
  })
})


describe("snapshot_is_current", {
  local_snapshot <- function(signature = NULL, env = parent.frame()) {
    dir <- withr::local_tempdir(.local_envir = env)
    file <- file.path(dir, "ax_1_r.rda")
    file.create(file)
    if (!is.null(signature)) {
      record_snapshot_signatures(
        dir,
        stats::setNames(signature, basename(file))
      )
    }
    file
  }

  it("rejects a snapshot from before signatures were recorded", {
    file <- local_snapshot()
    expect_false(
      snapshot_is_current(
        file,
        "sig",
        read_snapshot_manifest(dirname(file)),
        TRUE
      )
    )
  })

  it("rejects a snapshot recorded under a different signature", {
    file <- local_snapshot("old")
    expect_false(
      snapshot_is_current(
        file,
        "new",
        read_snapshot_manifest(dirname(file)),
        TRUE
      )
    )
  })

  it("accepts a snapshot recorded under this signature", {
    file <- local_snapshot("sig")
    expect_true(
      snapshot_is_current(
        file,
        "sig",
        read_snapshot_manifest(dirname(file)),
        TRUE
      )
    )
  })

  it("rejects everything when reuse was not asked for", {
    file <- local_snapshot("sig")
    expect_false(
      snapshot_is_current(
        file,
        "sig",
        read_snapshot_manifest(dirname(file)),
        FALSE
      )
    )
  })

  it("rejects a signature recorded for a file that is gone", {
    file <- local_snapshot("sig")
    unlink(file)
    expect_false(
      snapshot_is_current(
        file,
        "sig",
        read_snapshot_manifest(dirname(file)),
        TRUE
      )
    )
  })
})


describe("context snapshot staleness", {
  slice_row <- function() {
    data.frame(
      x = NA,
      y = NA,
      z = 2,
      start = NA_integer_,
      end = NA_integer_,
      view = "axial",
      name = "ax_1",
      stringsAsFactors = FALSE
    )
  }

  context <- data.frame(idx = 2L, label = "context_0002")

  local_counting_slice <- function(env = parent.frame()) {
    .cap$drawn <- 0L
    local_mocked_bindings(
      snapshot_cortex_slice = function(output_dir, view_name, label, ...) {
        .cap$drawn <- .cap$drawn + 1L
        outfile <- projection_file(output_dir, view_name, label)
        file.create(outfile)
        outfile
      },
      .env = env
    )
  }

  it("redraws an unrecorded snapshot", {
    dirs <- local_subcort_dirs()
    file.create(file.path(dirs$snapshots, "ax_1_context_0002.rda"))
    local_counting_slice()

    signatures <- subcort_snapshot_context(
      array(2L, dim = c(4, 4, 4)),
      context,
      slice_row(),
      dirs,
      skip_existing = TRUE
    )

    expect_identical(.cap$drawn, 1L)
    expect_named(signatures, "ax_1_context_0002.rda")
  })

  it("reuses a snapshot recorded for this label on this slice", {
    dirs <- local_subcort_dirs()
    local_counting_slice()
    vol <- array(2L, dim = c(4, 4, 4))

    signatures <- subcort_snapshot_context(
      vol,
      context,
      slice_row(),
      dirs,
      TRUE
    )
    record_snapshot_signatures(dirs$snapshots, signatures)
    .cap$drawn <- 0L

    subcort_snapshot_context(
      vol,
      context,
      slice_row(),
      dirs,
      skip_existing = TRUE,
      manifest = read_snapshot_manifest(dirs$snapshots)
    )

    expect_identical(.cap$drawn, 0L)
  })

  it("redraws when the label's voxels on the slice changed", {
    dirs <- local_subcort_dirs()
    local_counting_slice()

    signatures <- subcort_snapshot_context(
      array(2L, dim = c(4, 4, 4)),
      context,
      slice_row(),
      dirs,
      skip_existing = TRUE
    )
    record_snapshot_signatures(dirs$snapshots, signatures)
    .cap$drawn <- 0L

    # The same slice with a hole in the label is a different picture, and
    # the old one must not be kept.
    holed <- array(2L, dim = c(4, 4, 4))
    holed[2, 2, 2] <- 0L

    subcort_snapshot_context(
      holed,
      context,
      slice_row(),
      dirs,
      skip_existing = TRUE,
      manifest = read_snapshot_manifest(dirs$snapshots)
    )

    expect_identical(.cap$drawn, 1L)
  })
})


describe("structure snapshot staleness", {
  structure_vol <- function(idx_for_left = 42L) {
    vol <- array(0L, dim = c(4, 4, 4))
    vol[1, , ] <- idx_for_left
    vol
  }

  colortable_for <- function(idx) {
    data.frame(idx = idx, label = "Pallidum_l", stringsAsFactors = FALSE)
  }

  slabs_row <- function() {
    data.frame(
      name = "ax_1",
      type = "axial",
      start = 1,
      end = 4,
      stringsAsFactors = FALSE
    )
  }

  local_counting_projection <- function(env = parent.frame()) {
    .cap$drawn <- 0L
    local_mocked_bindings(
      extract_hemi_from_view = function(...) "left",
      progressor = function(...) function(...) NULL,
      future_pmap = mock_future_pmap,
      furrr_options = function(...) list(),
      snapshot_partial_projection = function(
        output_dir,
        view_name,
        label,
        ...
      ) {
        .cap$drawn <- .cap$drawn + 1L
        file.create(structure_snapshot_file(output_dir, view_name, label))
        invisible(NULL)
      },
      .env = env
    )
  }

  draw <- function(vol, colortable, dirs, manifest = character()) {
    subcort_snapshot_structures(
      vol,
      dim(vol),
      colortable,
      slabs_row(),
      dirs,
      skip_existing = TRUE,
      manifest = manifest
    )
  }

  it("stamps every projection it writes, so the contour step accepts them", {
    dirs <- local_subcort_dirs()
    vol <- array(0L, dim = c(10, 10, 10))
    vol[2:4, 2:4, 2:4] <- 10L
    vol[6:8, 6:8, 2:4] <- 11L
    colortable <- data.frame(
      idx = c(10L, 11L),
      label = c("Pallidum_l", "Pallidum_r"),
      stringsAsFactors = FALSE
    )

    subcort_snapshot_structures(
      vol,
      dim(vol),
      colortable,
      slabs_row(),
      dirs,
      skip_existing = FALSE
    )

    written <- list.files(
      dirs$snapshots,
      pattern = "\\.rda$",
      full.names = TRUE
    )
    expect_length(written, 2L)
    expect_identical(stale_cache_files(written), character())
    expect_no_error(lapply(written, read_projection))
  })

  it("reuses a snapshot whose voxels are unchanged", {
    dirs <- local_subcort_dirs()
    outfile <- file.path(dirs$snapshots, "ax_1_Pallidum_l.rda")
    file.create(outfile)
    local_counting_projection()
    vol <- structure_vol()

    signatures <- draw(vol, colortable_for(42L), dirs)
    record_snapshot_signatures(dirs$snapshots, signatures)
    .cap$drawn <- 0L

    draw(vol, colortable_for(42L), dirs, read_snapshot_manifest(dirs$snapshots))

    expect_identical(.cap$drawn, 0L)
  })

  it("redraws when reindexing hands the label different voxels", {
    dirs <- local_subcort_dirs()
    outfile <- file.path(dirs$snapshots, "ax_1_Pallidum_l.rda")
    file.create(outfile)
    local_counting_projection()

    # Drawn when 42 meant Pallidum_l.
    signatures <- draw(structure_vol(42L), colortable_for(42L), dirs)
    record_snapshot_signatures(dirs$snapshots, signatures)
    .cap$drawn <- 0L

    # Rebuilt volume: 42 is now the right cortical hemisphere.
    moved <- array(0L, dim = c(4, 4, 4))
    moved[2, , ] <- 6L
    draw(
      moved,
      colortable_for(6L),
      dirs,
      read_snapshot_manifest(dirs$snapshots)
    )

    expect_identical(.cap$drawn, 1L)
  })

  it("redraws when the slab framing the structure changes", {
    dirs <- local_subcort_dirs()
    file.create(file.path(dirs$snapshots, "ax_1_Pallidum_l.rda"))
    local_counting_projection()
    vol <- structure_vol()

    record_snapshot_signatures(
      dirs$snapshots,
      draw(vol, colortable_for(42L), dirs)
    )
    .cap$drawn <- 0L

    wider <- slabs_row()
    wider$end <- 3
    subcort_snapshot_structures(
      vol,
      dim(vol),
      colortable_for(42L),
      wider,
      dirs,
      skip_existing = TRUE,
      manifest = read_snapshot_manifest(dirs$snapshots)
    )

    expect_identical(.cap$drawn, 1L)
  })

  it("names every signature after the file it belongs to", {
    dirs <- local_subcort_dirs()
    local_counting_projection()

    signatures <- draw(structure_vol(), colortable_for(42L), dirs)

    expect_named(signatures, "ax_1_Pallidum_l.rda")
  })
})


describe("pipeline step ceilings", {
  # Removing a stage once lowered a ceiling without lowering the step.
  it("leaves the subcortical assembly step reachable by default", {
    config <- resolve_common_config(
      output_dir = withr::local_tempdir(),
      verbose = FALSE,
      cleanup = NULL,
      skip_existing = NULL,
      steps = NULL,
      max_step = subcort_total_steps()
    )

    expect_true(subcort_total_steps() %in% config$steps)
  })

  it("leaves the tract assembly step reachable by default", {
    config <- resolve_common_config(
      output_dir = withr::local_tempdir(),
      verbose = FALSE,
      cleanup = NULL,
      skip_existing = NULL,
      steps = NULL,
      max_step = tract_total_steps()
    )

    expect_true(tract_total_steps() %in% config$steps)
  })
})


describe("subcort_snapshot_names", {
  it("refuses a missing slab table rather than naming nothing", {
    colortable <- data.frame(idx = 1:2, label = c("a", "b"))

    expect_error(
      subcort_snapshot_names(colortable, NULL),
      "slab table is required"
    )
    expect_error(
      subcort_snapshot_names(colortable, data.frame(name = character())),
      "slab table is required"
    )
  })

  it("names one snapshot per label and slab", {
    colortable <- data.frame(idx = 1:2, label = c("a", "b"))
    slabs <- data.frame(name = c("x", "y"))

    expect_setequal(
      subcort_snapshot_names(colortable, slabs),
      c("x_a.rda", "x_b.rda", "y_a.rda", "y_b.rda")
    )
  })
})


describe("subcort_context_table", {
  regions <- data.frame(idx = c(17L, 18L), label = c("hippocampus", "amygdala"))

  it("does not draw a label no lookup table mentions", {
    # Drawing it anyway is a guess.
    vol <- array(c(0L, 17L, 18L, 2L, 41L, 3L, 0L, 17L), dim = c(2, 2, 2))

    expect_identical(nrow(subcort_context_table(vol, regions)), 0L)
  })

  it("keeps the name the lookup table gives a declared context label", {
    vol <- array(c(0L, 17L, 2L, 41L), dim = c(2, 2))
    declared <- data.frame(idx = 2L, label = "Left-Cerebral-White-Matter")

    out <- subcort_context_table(vol, regions, declared)

    expect_identical(out$label, "Left-Cerebral-White-Matter")
    expect_identical(out$idx, list(2L))
  })

  it("folds the rows of a group into one silhouette named after it", {
    vol <- array(c(0L, 17L, 1001L, 1002L, 8L, 17L), dim = c(3, 2))
    declared <- data.frame(
      idx = c(1001L, 1002L, 8L),
      label = c("ctx_a", "ctx_b", "cerebellum"),
      group = c("cortex", "cortex", NA),
      stringsAsFactors = FALSE
    )

    out <- subcort_context_table(vol, regions, declared)

    expect_setequal(out$label, c("cortex", "cerebellum"))
    expect_setequal(out$idx[[match("cortex", out$label)]], c(1001L, 1002L))
    expect_identical(out$idx[[match("cerebellum", out$label)]], 8L)
  })

  it("leaves out a declared label the volume does not hold", {
    vol <- array(c(0L, 17L, 18L, 17L), dim = c(2, 2))
    declared <- data.frame(idx = 2L, label = "Left-Cerebral-White-Matter")

    expect_identical(nrow(subcort_context_table(vol, regions, declared)), 0L)
  })

  it("goes by the lookup table alone, whatever the label's id", {
    cortex_as_region <- data.frame(idx = c(3L, 42L), label = c("lh", "rh"))
    vol <- array(c(3L, 42L, 17L, 0L), dim = c(2, 2))
    declared <- data.frame(idx = 17L, label = "hippocampus")

    out <- subcort_context_table(vol, cortex_as_region, declared)

    expect_identical(out$idx, list(17L))
  })

  it("ignores NA voxels", {
    vol <- array(c(17L, NA_integer_, 2L, 0L), dim = c(2, 2))
    declared <- data.frame(idx = 2L, label = "wm")

    expect_identical(
      subcort_context_table(vol, regions, declared)$idx,
      list(2L)
    )
  })
})


describe("subcort_mesh_one", {
  it("reports a structure lost to tessellation even when not verbose", {
    # `verbose` silences progress chatter, not data loss.
    local_mocked_bindings(
      tessellate_label = function(...) stop("tessellation blew up")
    )

    expect_warning(
      result <- subcort_mesh_one(
        input_volume = "volume.nii.gz",
        label_id = 17L,
        label_name = "Left-Hippocampus",
        dirs = list(meshes = withr::local_tempdir()),
        skip_existing = FALSE,
        verbose = FALSE
      ),
      "Left-Hippocampus"
    )
    expect_null(result)
  })
})


describe("prune_stale_snapshots cache format", {
  it("removes a correctly named snapshot that cannot be read", {
    # A structure with nothing in a slab is skipped, so an unreadable file
    # with an expected name can survive.
    dir <- withr::local_tempdir()
    dirs <- list(snapshots = dir)
    current <- file.path(dir, "axial_1_a.rda")
    unreadable <- file.path(dir, "axial_1_b.rda")
    saveRDS(1, current)
    saveRDS(1, unreadable)
    stamp_cache_files(current)
    manifest <- read_cache_manifest(dir)
    manifest[["axial_1_b.rda"]] <- 0L
    write_cache_manifest(dir, manifest)

    stale <- suppressMessages(
      prune_stale_snapshots(dirs, c("axial_1_a.rda", "axial_1_b.rda"))
    )

    expect_identical(basename(stale), "axial_1_b.rda")
    expect_identical(list.files(dir, pattern = "\\.rda$"), "axial_1_a.rda")
  })

  it("keeps an expected snapshot this ggseg.extra can read", {
    dir <- withr::local_tempdir()
    dirs <- list(snapshots = dir)
    file <- file.path(dir, "axial_1_a.rda")
    saveRDS(1, file)
    stamp_cache_files(file)

    expect_silent(stale <- prune_stale_snapshots(dirs, "axial_1_a.rda"))
    expect_length(stale, 0L)
    expect_identical(list.files(dir, pattern = "\\.rda$"), "axial_1_a.rda")
  })
})


describe("subcort_create_meshes() converts the volume before fanning out", {
  it("converts once and hands every worker the converted path", {
    # tessellate_label() converts an incompatible volume once.
    seen <- new.env()
    seen$converted <- 0L
    seen$volumes <- character()
    mock_mesh <- list(
      vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
      faces = list(i = 1, j = 2, k = 3)
    )
    local_mocked_bindings(
      ensure_fs_compatible_nifti = function(volume_file, output_dir) {
        seen$converted <- seen$converted + 1L
        "converted.nii.gz"
      },
      tessellate_label = function(volume_file, ...) {
        seen$volumes <- c(seen$volumes, volume_file)
        mock_mesh
      },
      get_tkras_to_world = function(...) diag(4),
      progressor = function(...) function(...) NULL,
      future_map2 = mock_future_map2,
      furrr_options = function(...) list()
    )

    colortable <- data.frame(
      idx = c(10, 11, 12),
      label = c("Left-Putamen", "Right-Putamen", "Left-Thalamus"),
      stringsAsFactors = FALSE
    )

    subcort_create_meshes(
      "incompatible.nii.gz",
      colortable,
      list(meshes = withr::local_tempdir()),
      skip_existing = FALSE,
      verbose = FALSE,
      decimate = 1
    )

    expect_identical(seen$converted, 1L)
    expect_identical(seen$volumes, rep("converted.nii.gz", 3L))
  })
})


describe("subcort_meshes_in_space", {
  mesh_at <- function(x) {
    list(
      vertices = data.frame(x = x + c(0, 1, 0), y = c(0, 0, 1), z = c(0, 0, 0)),
      faces = data.frame(i = 1, j = 2, k = 3)
    )
  }

  it("is a no-op without a transform", {
    meshes_df <- data.frame(label = "a", stringsAsFactors = FALSE)
    meshes_df$mesh <- list(mesh_at(-20))

    expect_identical(subcort_meshes_in_space(meshes_df, NULL), meshes_df)
  })

  it("passes a frame carrying no meshes at all", {
    # A subcortical build stopped before step 2 has none.
    meshes_df <- data.frame(label = "a", stringsAsFactors = FALSE)

    expect_identical(subcort_meshes_in_space(meshes_df, diag(4)), meshes_df)
  })

  it("moves every mesh and keeps a missing one missing", {
    transform <- diag(4)
    transform[1:3, 4] <- c(1, 2, 3)
    meshes_df <- data.frame(
      label = c("a", "b"),
      stringsAsFactors = FALSE
    )
    meshes_df$mesh <- list(mesh_at(-20), NULL)

    result <- subcort_meshes_in_space(meshes_df, transform)

    expect_identical(
      result$mesh[[1]]$vertices$x,
      mesh_at(-20)$vertices$x + 1
    )
    expect_identical(result$mesh[[1]]$faces, mesh_at(-20)$faces)
    expect_null(result$mesh[[2]])
  })
})


describe("the anatomical space a subcortical build lands in", {
  # Driven through the real assembly function: what `space` has to survive is
  # the trip into `ggseg_atlas()`.
  mesh_at <- function(x) {
    list(
      vertices = data.frame(x = x + c(0, 1, 0), y = c(0, 0, 1), z = c(0, 0, 0)),
      faces = data.frame(i = 1, j = 2, k = 3)
    )
  }
  components <- function() {
    d <- data.frame(
      label = c("Left-Caudate", "Right-Caudate"),
      hemi = c("left", "right"),
      region = c("caudate", "caudate"),
      colour = c("#FF0000", "#00FF00"),
      stringsAsFactors = FALSE
    )
    d$mesh <- list(mesh_at(-20), mesh_at(20))
    build_atlas_components(d)
  }
  vertex_x <- function(atlas) {
    ggseg.formats::atlas_meshes(atlas)$mesh[[1]]$vertices$x
  }

  it("records nothing when the build declares no space", {
    atlas <- subcort_assemble_3d("test", components())

    expect_null(ggseg.formats::atlas_space(atlas))
  })

  it("records mni305 without moving the vertices", {
    space <- resolve_anatomical_space("mni305")

    atlas <- subcort_assemble_3d("test", components(), "subcortical", space)

    expect_identical(ggseg.formats::atlas_space(atlas), "mni305")
    expect_identical(vertex_x(atlas), mesh_at(-20)$vertices$x)
  })

  it("records mni305 and moves the vertices when converting", {
    # The shape `resolve_anatomical_space("mni152")` returns, with a
    # stand-in transform: the real registration is checked in test-mni305.R.
    transform <- diag(4)
    transform[1:3, 4] <- c(1, 2, 3)
    space <- list(transform = transform, space = "mni305")

    atlas <- subcort_assemble_3d("test", components(), "subcortical", space)

    expect_identical(ggseg.formats::atlas_space(atlas), "mni305")
    expect_identical(vertex_x(atlas), mesh_at(-20)$vertices$x + 1)
  })
})
