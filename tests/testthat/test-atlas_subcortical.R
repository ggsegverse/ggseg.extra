.cap <- new.env()

describe("default_atlas_name_from_volume", {
  it("strips the full .nii.gz compression suffix", {
    expect_identical(
      default_atlas_name_from_volume("path/to/aseg.nii.gz"),
      "aseg"
    )
  })

  it("strips single extensions too", {
    expect_identical(default_atlas_name_from_volume("aseg.mgz"), "aseg")
    expect_identical(
      default_atlas_name_from_volume("dir/thalamus.nii"),
      "thalamus"
    )
  })
})

describe("create_subcortical_from_volume decimate validation", {
  it("errors for values outside (0, 1)", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)

    for (val in list(-0.5, 0, 1, 1.5, 2)) {
      expect_error(
        create_subcortical_from_volume(
          vol_file,
          decimate = val,
          verbose = FALSE
        ),
        "decimate.*must be a single number between 0 and 1"
      )
    }
  })

  it("errors for non-numeric values", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)

    expect_error(
      create_subcortical_from_volume(
        vol_file,
        decimate = "half",
        verbose = FALSE
      ),
      "decimate.*must be a single number"
    )
  })

  it("errors for vectors of length > 1", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)

    expect_error(
      create_subcortical_from_volume(
        vol_file,
        decimate = c(0.3, 0.5),
        verbose = FALSE
      ),
      "decimate.*must be a single number"
    )
  })

  it("accepts NULL to skip decimation", {
    local_mocked_bindings(check_fs = function(...) TRUE)

    expect_error(
      create_subcortical_from_volume(
        "/nonexistent/volume.mgz",
        decimate = NULL,
        verbose = FALSE
      ),
      "not found"
    )
  })

  it("accepts valid values in (0, 1)", {
    local_mocked_bindings(check_fs = function(...) TRUE)

    for (val in c(0.1, 0.25, 0.5, 0.75, 0.99)) {
      expect_error(
        create_subcortical_from_volume(
          "/nonexistent/volume.mgz",
          decimate = val,
          verbose = FALSE
        ),
        "not found"
      )
    }
  })
})


describe("create_subcortical_from_volume", {
  it("requires FreeSurfer to be available", {
    local_mocked_bindings(
      check_fs = function(abort = FALSE) {
        if (abort) {
          cli::cli_abort("FreeSurfer not found")
        }
        FALSE
      }
    )

    expect_error(
      create_subcortical_from_volume(
        input_volume = "test.mgz",
        verbose = FALSE
      ),
      "FreeSurfer"
    )
  })

  it("takes display from the lookup table, and from the label without one", {
    skip_if_no_freesurfer()

    lut <- read_lut(test_path("testdata", "volumetric", "lut.txt"))
    lut$display <- ifelse(lut$idx == 10L, "Thalamus (left)", NA)

    atlas <- create_subcortical_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = lut,
      atlas_name = "named",
      output_dir = withr::local_tempdir(),
      steps = 1:3,
      verbose = FALSE
    )

    core <- atlas_core(atlas)
    expect_identical(
      core$display[core$label == "Left-Thalamus"],
      "Thalamus (left)"
    )
    expect_identical(core$display[core$label == "Right-Thalamus"], "Thalamus")
  })

  it("draws the labels the lookup table lists and nothing else", {
    # A label the table does not mention is one nobody has said anything
    # about, so it is left undrawn rather than guessed into a backdrop.
    skip_if_no_freesurfer()

    lut <- read_lut(test_path("testdata", "volumetric", "lut.txt"))
    thalamus_only <- lut[lut$idx %in% c(10L, 49L), ]

    atlas <- create_subcortical_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = thalamus_only,
      atlas_name = "thalamus",
      output_dir = withr::local_tempdir(),
      verbose = FALSE
    )

    drawn <- unique(atlas_sf(atlas)$label)
    expect_setequal(atlas_labels(atlas), c("Left-Thalamus", "Right-Thalamus"))
    expect_identical(setdiff(drawn, atlas_labels(atlas)), character())
    expect_setequal(atlas_meshes(atlas)$label, atlas_labels(atlas))
  })

  it("draws a label the lookup table declares context under its own name", {
    skip_if_no_freesurfer()

    lut <- read_lut(test_path("testdata", "volumetric", "lut.txt"))
    lut$context <- lut$idx %in% c(18L, 54L)

    atlas <- create_subcortical_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = lut,
      atlas_name = "declared",
      output_dir = withr::local_tempdir(),
      verbose = FALSE
    )

    drawn <- unique(atlas_sf(atlas)$label)
    expect_setequal(atlas_labels(atlas), c("Left-Thalamus", "Right-Thalamus"))
    expect_setequal(
      setdiff(drawn, atlas_labels(atlas)),
      c("Left-Amygdala", "Right-Amygdala")
    )
    expect_setequal(atlas_meshes(atlas)$label, atlas_labels(atlas))
    expect_match(context_pattern(atlas), "Left-Amygdala", fixed = TRUE)
  })

  it("draws no context when the lookup table lists every label", {
    skip_if_no_freesurfer()

    atlas <- create_subcortical_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = test_path("testdata", "volumetric", "lut.txt"),
      atlas_name = "everything",
      output_dir = withr::local_tempdir(),
      verbose = FALSE
    )

    expect_setequal(unique(atlas_sf(atlas)$label), atlas_labels(atlas))
  })

  it("errors when volume file not found", {
    skip_if_no_freesurfer()

    expect_error(
      create_subcortical_from_volume(
        input_volume = "nonexistent_file.mgz",
        verbose = FALSE
      ),
      "not found"
    )
  })

  it("errors when specified color table not found", {
    skip_if_no_freesurfer()

    vol_file <- test_mgz_file()
    skip_if(!file.exists(vol_file), "Test volume file not found")

    expect_error(
      create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = "nonexistent_lut.txt",
        verbose = FALSE
      ),
      "not found"
    )
  })

  it("generates colortable when input_lut is NULL", {
    skip_if_no_freesurfer()

    vol_file <- test_mgz_file()
    skip_if(!file.exists(vol_file), "Test volume file not found")

    expect_warning(
      atlas <- create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = NULL,
        steps = 1:3,
        verbose = FALSE
      ),
      "No color lookup table"
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_gt(length(atlas_labels(atlas)), 0)
    expect_true(all(grepl("^region_", atlas_labels(atlas))))
    expect_null(atlas_palette(atlas))
  })
})


describe("create_subcortical_from_volume with meshes", {
  skip_if_no_freesurfer()

  vol_file <- test_mgz_file()
  skip_if(!file.exists(vol_file), "Test volume file not found")

  lut_file <- test_lut_file()
  skip_if(!file.exists(lut_file), "Test LUT file not found")

  atlas <- create_subcortical_from_volume(
    input_volume = vol_file,
    input_lut = lut_file,
    steps = 1:3,
    verbose = FALSE
  )
  meshes <- atlas_meshes(atlas)

  it("creates atlas with meshes component", {
    expect_s3_class(atlas, "ggseg_atlas")
    expect_identical(atlas_type(atlas), "subcortical")
    expect_true("mesh" %in% names(meshes))
  })

  it("creates valid mesh structure", {
    for (i in seq_len(nrow(meshes))) {
      mesh <- meshes$mesh[[i]]
      if (!is.null(mesh)) {
        expect_true(all(c("vertices", "faces") %in% names(mesh)))
        expect_true(all(c("x", "y", "z") %in% names(mesh$vertices)))
        expect_true(all(c("i", "j", "k") %in% names(mesh$faces)))
      }
    }
  })

  it("assigns correct hemisphere", {
    labels <- atlas_labels(atlas)
    left_labels <- labels[grepl("Left|left|lh", labels)]
    right_labels <- labels[grepl("Right|right|rh", labels)]

    left_hemis <- atlas_hemi(atlas)[labels %in% left_labels]
    right_hemis <- atlas_hemi(atlas)[labels %in% right_labels]

    if (length(left_hemis) > 0) {
      expect_true(all(left_hemis == "left" | is.na(left_hemis)))
    }
    if (length(right_hemis) > 0) {
      expect_true(all(right_hemis == "right" | is.na(right_hemis)))
    }
  })

  it("can render with ggseg3d", {
    skip_render_on_windows()
    expect_no_error({
      p <- ggseg3d::ggseg3d(atlas = atlas)
    })
  })
})


describe("create_subcortical_from_volume pipeline flow", {
  it("passes correct volume path to generate_colortable_from_volume", {
    .cap$captured_gen_args <- NULL
    dirs <- local_subcort_dirs()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      generate_colortable_from_volume = function(vol) {
        .cap$captured_gen_args <- list(vol = vol)
        data.frame(
          idx = 10,
          label = "test_region",
          color = NA_character_,
          stringsAsFactors = FALSE
        )
      },
      read_volume = function(f) {
        vol <- array(0L, dim = c(3, 3, 3))
        vol[1, 1, 1] <- 10L
        vol
      },
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      },
      subcort_create_meshes = function(...) {
        list(
          test_region = list(
            vertices = list(x = 1, y = 1, z = 1),
            faces = list(i = 1, j = 1, k = 1)
          )
        )
      },
      subcort_build_components = function(...) {
        list(
          core = data.frame(
            hemi = NA,
            region = "test",
            label = "test_region",
            stringsAsFactors = FALSE
          ),
          palette = c(test_region = "#E78AC3"),
          meshes_df = data.frame(
            stringsAsFactors = FALSE,
            label = "test_region"
          )
        )
      },
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_subcortical = function(...) list(...)
    )

    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)

    expect_warning(
      {
        atlas <- create_subcortical_from_volume(
          input_volume = vol_file,
          input_lut = NULL,
          steps = 1:3,
          verbose = FALSE
        )
      },
      "No color lookup table"
    )

    expect_identical(.cap$captured_gen_args$vol, vol_file)
    expect_false(is.null(atlas_palette(atlas)))
  })

  it("returns 3D-only atlas with correct structure count", {
    local_test_workdir()
    dirs <- local_subcort_dirs()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      get_lut = function(f) {
        data.frame(
          idx = c(10, 20),
          label = c("region_a", "region_b"),
          color = c("#FF0000", "#00FF00"),
          stringsAsFactors = FALSE
        )
      },
      read_volume = function(f) {
        vol <- array(0L, dim = c(3, 3, 3))
        vol[1, 1, 1] <- 10L
        vol[2, 2, 2] <- 20L
        vol
      },
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      },
      subcort_create_meshes = function(...) {
        list(
          region_a = list(
            vertices = list(x = 1, y = 1, z = 1),
            faces = list(i = 1, j = 1, k = 1)
          ),
          region_b = list(
            vertices = list(x = 2, y = 2, z = 2),
            faces = list(i = 1, j = 1, k = 1)
          )
        )
      },
      subcort_build_components = function(...) {
        list(
          core = data.frame(
            hemi = NA,
            region = c("a", "b"),
            label = c("region_a", "region_b"),
            stringsAsFactors = FALSE
          ),
          palette = c(region_a = "#FF0000", region_b = "#00FF00"),
          meshes_df = data.frame(
            stringsAsFactors = FALSE,
            label = c("region_a", "region_b")
          )
        )
      },
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_subcortical = function(...) list(...)
    )

    vol_file <- "aseg.mgz"
    file.create(vol_file)
    lut_file <- "lut.txt"
    writeLines("1 a 255 0 0 0", lut_file)

    expect_snapshot(
      atlas <- create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 1:3,
        verbose = TRUE
      ),
      transform = scrub_workdir
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_identical(length(atlas_labels(atlas)), 2L)
  })

  it("errors when no matching labels found", {
    dirs <- local_subcort_dirs()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      get_lut = function(f) {
        data.frame(
          idx = 999,
          label = "nonexistent",
          color = "#FF0000",
          stringsAsFactors = FALSE
        )
      },
      read_volume = function(f) {
        vol <- array(0L, dim = c(3, 3, 3))
        vol[1, 1, 1] <- 10L
        vol
      },
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      }
    )

    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    lut_file <- withr::local_tempfile(fileext = ".txt")
    writeLines("1 a 255 0 0 0", lut_file)
    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())

    expect_error(
      create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 1,
        verbose = FALSE
      ),
      "No matching labels"
    )
  })

  it("loads cached data for skipped steps and proceeds", {
    local_test_workdir()
    dirs <- local_subcort_dirs()
    cached_colortable <- data.frame(
      idx = 10,
      label = "cached_r",
      color = "#AABBCC",
      stringsAsFactors = FALSE
    )
    cached_meshes <- list(
      cached_r = list(
        vertices = list(x = 1, y = 1, z = 1),
        faces = list(i = 1, j = 1, k = 1)
      )
    )
    cached_components <- list(
      core = data.frame(
        hemi = NA,
        region = "cached",
        label = "cached_r",
        stringsAsFactors = FALSE
      ),
      palette = c(cached_r = "#AABBCC"),
      meshes_df = data.frame(stringsAsFactors = FALSE, label = "cached_r")
    )
    cached_slabs <- data.frame(
      name = "ax_1",
      type = "axial",
      start = 1,
      end = 10,
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        if (step == 1L) {
          list(
            run = FALSE,
            data = list(
              "colortable.rds" = cached_colortable,
              "vol_labels.rds" = 10
            )
          )
        } else if (step == 2L) {
          list(run = FALSE, data = list("meshes_list.rds" = cached_meshes))
        } else if (step == 3L) {
          list(run = FALSE, data = list("components.rds" = cached_components))
        } else if (step == 4L) {
          list(
            run = FALSE,
            data = list(
              "slabs.rds" = cached_slabs,
              "cortex_slices.rds" = NULL
            )
          )
        } else {
          list(run = step %in% steps, data = list())
        }
      },
      extract_contours = function(...) invisible(NULL)
    )

    vol_file <- "aseg.mgz"
    file.create(vol_file)
    lut_file <- "lut.txt"
    writeLines("1 a 255 0 0 0", lut_file)

    expect_snapshot(
      result <- create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 5,
        verbose = TRUE
      ),
      transform = scrub_workdir
    )

    expect_null(result)
  })

  it("step 6 errors when contours.rda is missing", {
    dirs <- local_subcort_dirs()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        if (step %in% steps) {
          list(run = TRUE, data = list())
        } else {
          list(
            run = FALSE,
            data = list(
              "colortable.rds" = data.frame(
                stringsAsFactors = FALSE,
                idx = 10,
                label = "r"
              ),
              "vol_labels.rds" = 10,
              "meshes_list.rds" = list(),
              "components.rds" = list(
                core = data.frame(
                  stringsAsFactors = FALSE,
                  hemi = NA,
                  region = "r",
                  label = "r"
                ),
                palette = c(r = "#FF0000"),
                meshes_df = data.frame(stringsAsFactors = FALSE, label = "r")
              ),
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
        }
      },
      subcort_create_snapshots = function(...) {
        list(
          slabs = data.frame(
            stringsAsFactors = FALSE,
            name = "ax_1",
            type = "axial",
            start = 1,
            end = 10
          ),
          cortex_slices = NULL
        )
      },
      extract_contours = function(...) invisible(NULL)
    )

    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    lut_file <- withr::local_tempfile(fileext = ".txt")
    writeLines("1 a 255 0 0 0", lut_file)
    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())

    expect_error(
      create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 6,
        verbose = FALSE
      ),
      "contours.rda"
    )
  })

  it("passes correct args to snapshot and image step functions", {
    dirs <- local_subcort_dirs()
    .cap$captured_snapshot_args <- NULL

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        if (step %in% c(1L, 2L, 3L)) {
          list(
            run = FALSE,
            data = list(
              "colortable.rds" = data.frame(
                idx = 10,
                label = "region",
                color = "#FF0000",
                stringsAsFactors = FALSE
              ),
              "vol_labels.rds" = 10,
              "meshes_list.rds" = list(),
              "components.rds" = list(
                core = data.frame(
                  hemi = NA,
                  region = "r",
                  label = "region",
                  stringsAsFactors = FALSE
                ),
                palette = c(region = "#FF0000"),
                meshes_df = data.frame(
                  stringsAsFactors = FALSE,
                  label = "region"
                )
              )
            )
          )
        } else if (step == 4L) {
          list(run = TRUE, data = list())
        } else {
          list(run = step %in% steps, data = list())
        }
      },
      subcort_create_snapshots = function(...) {
        .cap$captured_snapshot_args <- list(...)
        list(
          slabs = data.frame(
            name = "ax_1",
            type = "axial",
            start = 1,
            end = 10,
            stringsAsFactors = FALSE
          ),
          cortex_slices = NULL
        )
      },
      extract_contours = function(...) invisible(NULL)
    )

    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    lut_file <- withr::local_tempfile(fileext = ".txt")
    writeLines("1 a 255 0 0 0", lut_file)
    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())

    result <- create_subcortical_from_volume(
      input_volume = vol_file,
      input_lut = lut_file,
      steps = 4:5,
      verbose = FALSE
    )

    expect_false(is.null(.cap$captured_snapshot_args))
    expect_null(result)
  })

  it("step 6 builds final atlas with cleanup", {
    local_test_workdir()
    dirs <- local_subcort_dirs()
    cached_components <- list(
      core = data.frame(
        hemi = NA,
        region = "r",
        label = "region",
        stringsAsFactors = FALSE
      ),
      palette = c(region = "#FF0000"),
      meshes_df = data.frame(stringsAsFactors = FALSE, label = "region")
    )
    cached_slabs <- data.frame(
      name = "ax_1",
      type = "axial",
      start = 1,
      end = 10,
      stringsAsFactors = FALSE
    )

    contours_file <- file.path(dirs$base, "contours.rda")
    file.create(contours_file)

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(
          run = FALSE,
          data = list(
            "colortable.rds" = data.frame(
              stringsAsFactors = FALSE,
              idx = 10,
              label = "region"
            ),
            "vol_labels.rds" = 10,
            "meshes_list.rds" = list(),
            "components.rds" = cached_components,
            "slabs.rds" = cached_slabs,
            "cortex_slices.rds" = NULL
          )
        )
      },
      build_contour_sf = function(...) {
        data.frame(label = "region", stringsAsFactors = FALSE)
      },
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_subcortical = function(...) list(...),
      warn_if_large_atlas = function(...) invisible(NULL),
      preview_atlas = function(...) invisible(NULL)
    )

    vol_file <- "aseg.mgz"
    file.create(vol_file)
    lut_file <- "lut.txt"
    writeLines("1 a 255 0 0 0", lut_file)

    expect_snapshot(
      atlas <- create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 6,
        verbose = TRUE,
        cleanup = TRUE
      ),
      transform = scrub_workdir
    )

    expect_s3_class(atlas, "ggseg_atlas")
  })

  it("returns invisible NULL for partial steps", {
    local_test_workdir()
    dirs <- local_subcort_dirs()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(
          run = FALSE,
          data = list(
            "colortable.rds" = data.frame(
              stringsAsFactors = FALSE,
              idx = 10,
              label = "r"
            ),
            "vol_labels.rds" = 10,
            "meshes_list.rds" = list(),
            "components.rds" = list(
              core = data.frame(
                stringsAsFactors = FALSE,
                hemi = NA,
                region = "r",
                label = "r"
              ),
              palette = c(r = "#FF0000"),
              meshes_df = data.frame(stringsAsFactors = FALSE, label = "r")
            ),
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
      },
      extract_contours = function(...) invisible(NULL)
    )

    vol_file <- "aseg.mgz"
    file.create(vol_file)
    lut_file <- "lut.txt"
    writeLines("1 a 255 0 0 0", lut_file)

    expect_snapshot(
      result <- create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 5L,
        verbose = TRUE
      ),
      transform = scrub_workdir
    )

    expect_null(result)
  })
})


describe("subcort_resolve_meshes early-return NULL", {
  it("returns NULL when step not run and no future steps", {
    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(run = FALSE, data = list("meshes_list.rds" = list()))
      }
    )

    config <- list(steps = 1L, verbose = FALSE)
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")

    result <- subcort_resolve_meshes(config, dirs, colortable)
    expect_null(result)
  })
})


describe("subcort_resolve_components early-return NULL", {
  it("returns NULL when step not run and no future steps", {
    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(run = FALSE, data = list("components.rds" = list()))
      }
    )

    config <- list(steps = 1:2, verbose = FALSE)
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")
    meshes_list <- list()

    result <- subcort_resolve_components(config, dirs, colortable, meshes_list)
    expect_null(result)
  })
})


describe("subcort_assemble_full sf_data as data.frame", {
  it("extracts labels from sf_data when build_contour_sf returns a df", {
    test_dir <- withr::local_tempdir()
    save(
      list = character(0),
      file = file.path(test_dir, "contours.rda")
    )

    sf_df <- data.frame(
      stringsAsFactors = FALSE,
      label = c("lh_region1", "rh_region2", NA)
    )

    local_mocked_bindings(
      build_contour_sf = function(...) sf_df,
      ggseg_atlas = mock_ggseg_atlas(),
      ggseg_data_subcortical = function(...) list(...),
      warn_if_large_atlas = function(...) invisible(NULL),
      preview_atlas = function(...) invisible(NULL)
    )

    components <- list(
      core = dplyr::tibble(
        hemi = "left",
        region = "region1",
        label = "lh_region1",
        colour = "#FF0000"
      ),
      palette = c(lh_region1 = "#FF0000"),
      meshes_df = dplyr::tibble(label = "lh_region1", mesh = list(NULL))
    )

    expect_warning(
      result <- subcort_assemble_full(
        "test",
        components,
        list(base = test_dir),
        "axial",
        NULL
      ),
      "no 2D geometry"
    )
    expect_s3_class(result, "ggseg_atlas")
  })
})


describe("split_lut_context", {
  lut <- data.frame(
    idx = c(10L, 18L, 2L),
    label = c("Left-Thalamus", "Left-Amygdala", "Left-Cerebral-White-Matter"),
    context = c(FALSE, NA, TRUE)
  )

  it("makes context of the rows the table marks and regions of the rest", {
    split <- split_lut_context(lut)

    expect_identical(split$regions$idx, c(10L, 18L))
    expect_identical(split$context$idx, 2L)
    expect_identical(split$context$label, "Left-Cerebral-White-Matter")
    expect_identical(split$context$group, NA_character_)
  })

  it("treats a table without the column as all regions", {
    split <- split_lut_context(lut[c("idx", "label")])

    expect_identical(nrow(split$regions), 3L)
    expect_identical(nrow(split$context), 0L)
  })

  it("aborts when the table leaves no region", {
    all_context <- transform(lut, context = TRUE)

    expect_error(split_lut_context(all_context), "marks every label")
  })
})


describe("subcort_resolve_snapshots", {
  it("returns NULL slabs and cortex_slices when step skipped", {
    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(
          run = FALSE,
          data = list("slabs.rds" = NULL, "cortex_slices.rds" = NULL)
        )
      }
    )

    config <- list(steps = 1:3, verbose = FALSE)
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")
    slabs <- c("axial", "coronal", "sagittal")

    result <- subcort_resolve_snapshots(config, dirs, colortable, slabs)
    expect_null(result$slabs)
    expect_null(result$cortex_slices)
  })

  cached_slabs <- function() {
    data.frame(
      name = "ax_1",
      type = "axial",
      start = 1,
      end = 10,
      stringsAsFactors = FALSE
    )
  }
  cached_cortex <- function() {
    data.frame(
      x = NA,
      y = NA,
      z = 5,
      view = "axial",
      name = "ax_1",
      stringsAsFactors = FALSE
    )
  }
  reuse <- function(step, steps, ...) {
    list(
      run = FALSE,
      data = list(
        "slabs.rds" = cached_slabs(),
        "cortex_slices.rds" = cached_cortex()
      )
    )
  }

  it("returns cached slabs untouched when step 4 was excluded on purpose", {
    local_mocked_bindings(load_or_run_step = reuse)

    config <- list(steps = 5L:6L, verbose = TRUE)
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")

    expect_message(
      result <- subcort_resolve_snapshots(config, dirs, colortable, NULL),
      "Loaded existing slabs"
    )
    expect_identical(result$slabs, cached_slabs())
    expect_identical(result$cortex_slices, cached_cortex())
  })

  it("still verifies the snapshots when step 4 was requested", {
    # The wholebrain volume is not cache-stamped.
    seen <- new.env(parent = emptyenv())
    local_mocked_bindings(
      load_or_run_step = reuse,
      subcort_create_snapshots = function(...) {
        seen$called <- TRUE
        list(slabs = cached_slabs(), cortex_slices = cached_cortex())
      }
    )

    config <- list(
      steps = 4L:6L,
      verbose = FALSE,
      input_volume = "fake.mgz",
      skip_existing = TRUE
    )
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")

    result <- subcort_resolve_snapshots(config, dirs, colortable, NULL)

    expect_true(seen$called)
    expect_identical(result$slabs, cached_slabs())
  })

  it("passes the requested slabs through, not the cached table", {
    # A changed `slabs` argument used to be silently ignored on a cached
    # rebuild, because the step that consumes it was never reached.
    seen <- new.env(parent = emptyenv())
    local_mocked_bindings(
      load_or_run_step = reuse,
      subcort_create_snapshots = function(volume, colortable, slabs, ...) {
        seen$slabs <- slabs
        list(slabs = cached_slabs(), cortex_slices = NULL)
      }
    )

    config <- list(
      steps = 4L:6L,
      verbose = FALSE,
      input_volume = "fake.mgz",
      skip_existing = TRUE
    )
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")
    requested <- data.frame(
      name = "cor_1",
      type = "coronal",
      start = 2,
      end = 7,
      stringsAsFactors = FALSE
    )

    subcort_resolve_snapshots(config, dirs, colortable, requested)

    expect_identical(seen$slabs, requested)
  })

  it("runs snapshots and logs progress when the step executes with verbose", {
    local_mocked_bindings(
      load_or_run_step = function(step, steps, ...) {
        list(run = TRUE, data = list())
      },
      subcort_create_snapshots = function(...) {
        list(
          slabs = data.frame(
            name = "ax_1",
            type = "axial",
            start = 1,
            end = 10,
            stringsAsFactors = FALSE
          ),
          cortex_slices = NULL
        )
      }
    )

    config <- list(
      steps = 4L:6L,
      verbose = TRUE,
      input_volume = "fake.mgz",
      skip_existing = FALSE
    )
    dirs <- list(base = withr::local_tempdir())
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")

    expect_snapshot(
      result <- subcort_resolve_snapshots(config, dirs, colortable, NULL)
    )
    expect_identical(result$slabs$name, "ax_1")
  })
})


describe("validate_subcort_inputs", {
  it("errors when the volume file does not exist", {
    expect_error(
      validate_subcort_inputs("/no/such/volume.mgz", NULL),
      "Volume file not found"
    )
  })

  it("errors when a character LUT path does not exist", {
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    expect_error(
      validate_subcort_inputs(vol_file, "/no/such/lut.txt"),
      "Color lookup table not found"
    )
  })

  it("is silent for an existing volume and a NULL or data.frame LUT", {
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    expect_null(validate_subcort_inputs(vol_file, NULL))
    expect_null(validate_subcort_inputs(vol_file, data.frame(idx = 1)))
  })

  it("rejects a LUT with an unrecognised hemi", {
    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    expect_error(
      validate_subcort_inputs(vol_file, data.frame(idx = 1, hemi = "rigth")),
      "unrecognised"
    )
  })
})


describe("subcortical pipeline snapshot pruning", {
  it("clears images left by an earlier slab configuration", {
    dirs <- local_subcort_dirs()
    slabs <- data.frame(
      stringsAsFactors = FALSE,
      name = "ax_1",
      type = "axial",
      start = 1,
      end = 10
    )
    colortable <- data.frame(stringsAsFactors = FALSE, idx = 10, label = "r")

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) dirs,
      load_or_run_step = function(step, steps, ...) {
        list(
          run = FALSE,
          data = list(
            "colortable.rds" = colortable,
            "vol_labels.rds" = 10,
            "meshes_list.rds" = list(),
            "components.rds" = list(
              core = data.frame(
                stringsAsFactors = FALSE,
                hemi = NA,
                region = "r",
                label = "r"
              ),
              palette = c(r = "#FF0000"),
              meshes_df = data.frame(stringsAsFactors = FALSE, label = "r")
            ),
            "slabs.rds" = slabs,
            "cortex_slices.rds" = NULL
          )
        )
      },
      extract_contours = function(...) invisible(NULL)
    )

    file.create(file.path(dirs$snapshots, c("ax_1_r.rda", "ax_9_r.rda")))
    stamp_cache_files(file.path(dirs$snapshots, "ax_1_r.rda"))

    vol_file <- withr::local_tempfile(fileext = ".mgz")
    file.create(vol_file)
    lut_file <- withr::local_tempfile(fileext = ".txt")
    writeLines("1 a 255 0 0 0", lut_file)
    withr::local_options(ggseg.extra.output_dir = withr::local_tempdir())

    expect_error(
      create_subcortical_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 6,
        verbose = FALSE
      ),
      "contours.rda"
    )

    # The stale projection is what st_coordinates() chokes on at assembly: it
    # traces into a view this configuration has no slab for.
    expect_true(file.exists(file.path(dirs$snapshots, "ax_1_r.rda")))
    expect_false(file.exists(file.path(dirs$snapshots, "ax_9_r.rda")))
  })
})


describe("create_wm_from_volume()", {
  it("is the subcortical pipeline under another name", {
    # One pipeline, two types.
    seen <- new.env()
    local_mocked_bindings(
      create_subcortical_from_volume = function(...) {
        seen$args <- list(...)
        invisible(NULL)
      }
    )

    create_wm_from_volume(
      input_volume = "vol.nii.gz",
      input_lut = "lut.txt",
      atlas_name = "jhu",
      decimate = 0.25
    )

    expect_identical(seen$args$type, "white_matter")
    expect_identical(seen$args$input_volume, "vol.nii.gz")
    expect_identical(seen$args$input_lut, "lut.txt")
    expect_identical(seen$args$atlas_name, "jhu")
    expect_identical(seen$args$decimate, 0.25)
  })

  it("builds an atlas the ecosystem reads as white matter", {
    atlas <- subcort_assemble_3d(
      "demo",
      list(
        palette = c(a = "#FFFFFF"),
        core = data.frame(
          hemi = "left",
          region = "a",
          label = "a",
          display = "a",
          stringsAsFactors = FALSE
        ),
        meshes_df = local({
          m <- data.frame(label = "a", hemi = "left", stringsAsFactors = FALSE)
          m$mesh <- list(list(
            vertices = data.frame(x = c(-2, -1), y = 1:2, z = 1:2),
            faces = data.frame(i = 1L, j = 2L, k = 1L)
          ))
          m
        })
      ),
      type = "white_matter"
    )

    expect_identical(ggseg.formats::atlas_type(atlas), "white_matter")
    expect_true(ggseg.formats::is_white_matter_atlas(atlas))
    # and still a subcortical atlas, so its methods apply
    expect_true(ggseg.formats::is_subcortical_atlas(atlas))
  })

  it("still builds a subcortical atlas by default", {
    atlas <- subcort_assemble_3d(
      "demo",
      list(
        palette = c(a = "#FFFFFF"),
        core = data.frame(
          hemi = "left",
          region = "a",
          label = "a",
          display = "a",
          stringsAsFactors = FALSE
        ),
        meshes_df = local({
          m <- data.frame(label = "a", hemi = "left", stringsAsFactors = FALSE)
          m$mesh <- list(list(
            vertices = data.frame(x = c(-2, -1), y = 1:2, z = 1:2),
            faces = data.frame(i = 1L, j = 2L, k = 1L)
          ))
          m
        })
      )
    )

    expect_identical(ggseg.formats::atlas_type(atlas), "subcortical")
    expect_false(ggseg.formats::is_white_matter_atlas(atlas))
  })
})

describe("the pre-0.1.0 `wm` spelling", {
  it("is accepted as the type, deprecated", {
    # arg_match0() would abort on a script written against the old spelling.
    expect_warning(
      out <- migrate_atlas_type_arg("wm"),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(out, "white_matter")
    expect_identical(migrate_atlas_type_arg("subcortical"), "subcortical")
  })

  it("keeps the old creator name working, deprecated", {
    expect_warning(
      try(create_wm_from_volume(input_volume = NULL), silent = TRUE),
      class = "lifecycle_warning_deprecated"
    )
  })

  it("builds the white-matter data payload for the new spelling", {
    meshes <- data.frame(label = "cst_left", stringsAsFactors = FALSE)
    meshes$mesh <- list(list(
      vertices = data.frame(x = 1:10, y = 1:10, z = 1:10),
      faces = data.frame(i = 1:3, j = 2:4, k = 3:5)
    ))

    data <- subcort_data_for("white_matter", meshes = meshes)
    expect_s3_class(data, "ggseg_data_white_matter")

    plain <- subcort_data_for("subcortical", meshes = meshes)
    expect_false(inherits(plain, "ggseg_data_white_matter"))
  })
})


describe("create_subcortical_from_volume() schematic views", {
  shape <- function(structure, side, x, y) {
    sprintf(
      paste0(
        '<path id="%s_%s" data-structure="%s" data-hemisphere="%s"',
        ' fill="#123456" d="M%d,%d h30 v30 h-30 z"/>'
      ),
      structure,
      side,
      structure,
      side,
      x,
      y
    )
  }

  local_drawing <- function(structures, env = parent.frame()) {
    path <- withr::local_tempfile(fileext = ".svg", .local_envir = env)
    shapes <- c(
      thalamus = paste0(
        shape("thalamus", "left", -40, -40),
        shape("thalamus", "right", 10, -40)
      ),
      amygdala = paste0(
        shape("amygdala", "left", -40, 10),
        shape("amygdala", "right", 10, 10)
      )
    )
    writeLines(
      c(
        paste0(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-100 -100 200 200"',
          ' data-viewed-from="superior">'
        ),
        paste0(
          '<g id="context"><path id="context_brain" data-structure="brain"',
          ' data-hemisphere="any" d="M-90,-90 h180 v180 h-180 z"/></g>'
        ),
        shapes[structures],
        "</svg>"
      ),
      path
    )
    path
  }

  schematic_lut <- function() {
    lut <- read_lut(test_path("testdata", "volumetric", "lut.txt"))
    lut$schematic <- c(NA, "thalamus", "amygdala", "thalamus", "amygdala")[
      match(lut$idx, c(0L, 10L, 18L, 49L, 54L))
    ]
    lut
  }

  build <- function(views) {
    create_subcortical_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = schematic_lut(),
      atlas_name = "schematic",
      views = views,
      output_dir = withr::local_tempdir(.local_envir = parent.frame(2)),
      verbose = FALSE
    )
  }

  it("draws schematic views alone, in millimetres", {
    skip_if_no_freesurfer()
    atlas <- build(
      schematic_views("superior", local_drawing(c("thalamus", "amygdala")))
    )
    expect_identical(atlas_views(atlas), "superior")
    drawn <- atlas_sf(atlas)
    expect_setequal(
      drawn$label[!grepl("^context", drawn$label)],
      atlas_labels(atlas)
    )
    box <- sf::st_bbox(drawn)
    expect_equal(box[["xmax"]] - box[["xmin"]], 18)
  })

  it("keeps the meshes of labels no schematic view draws", {
    skip_if_no_freesurfer()
    withr::local_options(ggseg.extra.min_coverage = 0)
    expect_warning(
      expect_message(
        atlas <- build(schematic_views("superior", local_drawing("thalamus"))),
        "drawn in no view"
      ),
      "covers only 50%"
    )
    expect_contains(
      atlas_meshes(atlas)$label,
      c("Left-Amygdala", "Right-Amygdala")
    )
  })

  it("mixes schematic and projected views in the order given", {
    skip_if_no_freesurfer()
    volume <- test_path("testdata", "volumetric", "aseg.mgz")
    projection <- subcortical_views(volume, idx = c(10L, 49L), axial = 1)
    atlas <- build(list(
      schematic_views("superior", local_drawing(c("thalamus", "amygdala"))),
      projection
    ))
    expect_identical(atlas_views(atlas)[1:2], c("superior", projection$name))
    drawn <- atlas_sf(atlas)
    expect_contains(drawn$label[drawn$view == "superior"], "Left-Thalamus")
  })

  it("fails on an unknown drawing before building anything", {
    skip_if_not_installed("ggseg.schematics")
    # FreeSurfer is part of "anything": a misspelt drawing has to be caught
    # without it, which is what CI has and a FreeSurfer machine hides.
    local_mocked_bindings(
      check_fs = function(...) stop("looked for FreeSurfer"),
      subcort_resolve_labels = function(...) stop("built labels")
    )
    expect_error(
      build(schematic_views("x", "no-such-drawing")),
      "Unknown"
    )
  })
})
