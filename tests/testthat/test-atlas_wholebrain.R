describe("wholebrain_classify_labels", {
  make_atlas_data <- function(labels, vertex_counts) {
    rows <- mapply(
      function(lbl, n) {
        tibble(
          hemi = "left",
          region = lbl,
          label = paste0("lh_", lbl),
          colour = "#FF0000",
          vertices = list(seq_len(n) - 1L),
          source_label = lbl,
          source_idx = match(lbl, labels)
        )
      },
      labels,
      vertex_counts,
      SIMPLIFY = FALSE
    )
    bind_rows(rows)
  }

  it("withholds a label the table declares as context", {
    ad <- make_atlas_data(c("parcel_a", "mantle"), c(100, 100))
    ct <- data.frame(
      idx = 1:2,
      label = c("parcel_a", "mantle"),
      R = 1L,
      G = 1L,
      B = 1L,
      A = 0L,
      context = c(NA, "cortex")
    )

    result <- suppressWarnings(
      wholebrain_classify_labels(ad, min_vertices = 50L, colortable = ct)
    )

    expect_identical(result$context_labels, "mantle")
    expect_false(
      "mantle" %in%
        c(
          result$cortical_labels,
          result$subcortical_labels,
          result$cerebellar_labels
        )
    )
    expect_true("parcel_a" %in% result$cortical_labels)
  })

  it("classifies every label when the table declares nothing", {
    ad <- make_atlas_data(c("parcel_a", "mantle"), c(100, 100))
    ct <- data.frame(
      idx = 1:2,
      label = c("parcel_a", "mantle"),
      R = 1L,
      G = 1L,
      B = 1L,
      A = 0L,
      context = NA_character_
    )

    result <- suppressWarnings(
      wholebrain_classify_labels(ad, min_vertices = 50L, colortable = ct)
    )

    expect_length(result$context_labels, 0)
    expect_true("mantle" %in% result$cortical_labels)
  })

  it("classifies labels above threshold as cortical", {
    ad <- make_atlas_data(
      c("region_a", "region_b"),
      c(100, 200)
    )
    expect_warning(
      result <- wholebrain_classify_labels(ad, min_vertices = 50L),
      "by surface vertex count"
    )
    expect_true("region_a" %in% result$cortical_labels)
    expect_true("region_b" %in% result$cortical_labels)
    expect_length(result$subcortical_labels, 0)
  })

  it("classifies labels below threshold as subcortical", {
    ad <- make_atlas_data(
      c("region_a", "region_b"),
      c(10, 20)
    )
    expect_warning(
      result <- wholebrain_classify_labels(ad, min_vertices = 50L),
      "by surface vertex count"
    )
    expect_length(result$cortical_labels, 0)
    expect_true("region_a" %in% result$subcortical_labels)
    expect_true("region_b" %in% result$subcortical_labels)
  })

  it("splits labels correctly at threshold boundary", {
    ad <- make_atlas_data(
      c("big", "small", "exact"),
      c(100, 10, 50)
    )
    expect_warning(
      result <- wholebrain_classify_labels(ad, min_vertices = 50L),
      "by surface vertex count"
    )
    expect_true("big" %in% result$cortical_labels)
    expect_true("exact" %in% result$cortical_labels)
    expect_true("small" %in% result$subcortical_labels)
  })

  it("respects manual cortical_labels override", {
    ad <- make_atlas_data(
      c("region_a", "region_b"),
      c(10, 200)
    )
    expect_warning(
      result <- wholebrain_classify_labels(
        ad,
        min_vertices = 50L,
        cortical_labels = "region_a"
      ),
      "by surface vertex count"
    )
    expect_true("region_a" %in% result$cortical_labels)
    expect_true("region_b" %in% result$cortical_labels)
    expect_length(result$subcortical_labels, 0)
  })

  it("respects manual subcortical_labels override", {
    ad <- make_atlas_data(
      c("region_a", "region_b"),
      c(100, 200)
    )
    expect_warning(
      result <- wholebrain_classify_labels(
        ad,
        min_vertices = 50L,
        subcortical_labels = "region_a"
      ),
      "by surface vertex count"
    )
    expect_true("region_a" %in% result$subcortical_labels)
    expect_true("region_b" %in% result$cortical_labels)
  })

  it("manual overrides take precedence over auto-classification", {
    ad <- make_atlas_data(
      c("region_a", "region_b", "region_c"),
      c(100, 200, 5)
    )
    expect_warning(
      result <- wholebrain_classify_labels(
        ad,
        min_vertices = 50L,
        cortical_labels = "region_c",
        subcortical_labels = "region_a"
      ),
      "by surface vertex count"
    )
    expect_setequal(result$cortical_labels, c("region_b", "region_c"))
    expect_identical(result$subcortical_labels, "region_a")
  })

  it("sums vertex counts across hemispheres", {
    ad <- bind_rows(
      tibble(
        hemi = "left",
        region = "r",
        label = "lh_r",
        colour = "#FF0000",
        vertices = list(seq_len(30) - 1L),
        source_label = "r",
        source_idx = 1L
      ),
      tibble(
        hemi = "right",
        region = "r",
        label = "rh_r",
        colour = "#FF0000",
        vertices = list(seq_len(30) - 1L),
        source_label = "r",
        source_idx = 1L
      )
    )
    expect_warning(
      result <- wholebrain_classify_labels(ad, min_vertices = 50L),
      "by surface vertex count"
    )
    expect_true("r" %in% result$cortical_labels)
  })

  it("returns vertex_counts in result", {
    ad <- make_atlas_data(c("a", "b"), c(100, 10))
    expect_warning(
      result <- wholebrain_classify_labels(ad, min_vertices = 50L),
      "by surface vertex count"
    )
    expect_true("vertex_counts" %in% names(result))
    expect_identical(as.integer(result$vertex_counts["a"]), 100L)
    expect_identical(as.integer(result$vertex_counts["b"]), 10L)
  })

  it("handles empty atlas data", {
    ad <- tibble(
      hemi = character(),
      region = character(),
      label = character(),
      colour = character(),
      vertices = list(),
      source_label = character(),
      source_idx = integer()
    )
    result <- wholebrain_classify_labels(ad, min_vertices = 50L)
    expect_length(result$cortical_labels, 0)
    expect_length(result$subcortical_labels, 0)
    expect_length(result$cerebellar_labels, 0)
  })

  it("respects manual cerebellar_labels override", {
    ad <- make_atlas_data(
      c("cortex_a", "cerebellum_left", "cerebellum_right"),
      c(100, 80, 80)
    )
    expect_warning(
      result <- wholebrain_classify_labels(
        ad,
        min_vertices = 50L,
        cerebellar_labels = c("cerebellum_left", "cerebellum_right")
      ),
      "by surface vertex count"
    )
    expect_true("cortex_a" %in% result$cortical_labels)
    expect_setequal(
      result$cerebellar_labels,
      c("cerebellum_left", "cerebellum_right")
    )
    expect_length(result$subcortical_labels, 0)
  })

  it("uses LUT type column for cerebellar classification", {
    ad <- make_atlas_data(
      c("cortex_a", "thalamus", "lobule_I"),
      c(100, 10, 60)
    )
    ct <- data.frame(
      idx = 1:3,
      label = c("cortex_a", "thalamus", "lobule_I"),
      type = c("cortical", "subcortical", "cerebellar"),
      stringsAsFactors = FALSE
    )
    result <- wholebrain_classify_labels(
      ad,
      colortable = ct,
      min_vertices = 50L
    )
    expect_identical(result$cortical_labels, "cortex_a")
    expect_identical(result$subcortical_labels, "thalamus")
    expect_identical(result$cerebellar_labels, "lobule_I")
  })

  it("cerebellar_labels override takes precedence over LUT type", {
    ad <- make_atlas_data(c("lobule_I", "lobule_II"), c(100, 100))
    ct <- data.frame(
      idx = 1:2,
      label = c("lobule_I", "lobule_II"),
      type = c("cortical", "cortical"),
      stringsAsFactors = FALSE
    )
    result <- wholebrain_classify_labels(
      ad,
      colortable = ct,
      min_vertices = 50L,
      cerebellar_labels = c("lobule_I", "lobule_II")
    )
    expect_length(result$cortical_labels, 0)
    expect_setequal(
      result$cerebellar_labels,
      c("lobule_I", "lobule_II")
    )
  })

  it("returns cerebellar_labels in result", {
    ad <- make_atlas_data(c("a", "b"), c(100, 10))
    expect_warning(
      result <- wholebrain_classify_labels(
        ad,
        min_vertices = 50L,
        cerebellar_labels = "b"
      ),
      "by surface vertex count"
    )
    expect_true("cerebellar_labels" %in% names(result))
    expect_identical(result$cerebellar_labels, "b")
  })

  it("finds volume-only labels via LUT type column", {
    ad <- make_atlas_data("cortex_a", 100)
    ct <- data.frame(
      idx = 1:3,
      label = c("cortex_a", "thalamus", "lobule_I"),
      type = c("cortical", "subcortical", "cerebellar"),
      stringsAsFactors = FALSE
    )
    result <- wholebrain_classify_labels(
      ad,
      colortable = ct,
      min_vertices = 50L
    )
    expect_identical(result$cortical_labels, "cortex_a")
    expect_identical(result$subcortical_labels, "thalamus")
    expect_identical(result$cerebellar_labels, "lobule_I")
  })

  it("rejects an unrecognised type in a colortable it did not validate", {
    atlas_data <- tibble(source_label = "A", vertices = list(1:100))
    stale_colortable <- data.frame(idx = 1L, label = "A", type = "cortex")
    expect_error(
      wholebrain_classify_labels(atlas_data, colortable = stale_colortable),
      "unrecognised"
    )
  })

  it("defaults volume-only labels without type to subcortical", {
    ad <- make_atlas_data("cortex_a", 100)
    ct <- data.frame(
      idx = 1:2,
      label = c("cortex_a", "deep_nucleus"),
      stringsAsFactors = FALSE
    )
    # Both warnings: the test is named for the volume-only default, which
    # until now it did not actually assert.
    expect_warning(
      expect_warning(
        result <- wholebrain_classify_labels(
          ad,
          colortable = ct,
          min_vertices = 50L
        ),
        "not on the cortical surface"
      ),
      "by surface vertex count"
    )
    expect_identical(result$cortical_labels, "cortex_a")
    expect_true("deep_nucleus" %in% result$subcortical_labels)
    expect_length(result$cerebellar_labels, 0)
  })

  it("manual cerebellar override works for volume-only labels", {
    ad <- make_atlas_data("cortex_a", 100)
    ct <- data.frame(
      idx = 1:3,
      label = c("cortex_a", "lobule_I", "lobule_II"),
      stringsAsFactors = FALSE
    )
    expect_warning(
      result <- wholebrain_classify_labels(
        ad,
        colortable = ct,
        min_vertices = 50L,
        cerebellar_labels = c("lobule_I", "lobule_II")
      ),
      "by surface vertex count"
    )
    expect_identical(result$cortical_labels, "cortex_a")
    expect_setequal(result$cerebellar_labels, c("lobule_I", "lobule_II"))
    expect_length(result$subcortical_labels, 0)
  })
})


describe("create_wholebrain_from_volume validation", {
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
      create_wholebrain_from_volume("test.nii.gz", verbose = FALSE),
      "FreeSurfer"
    )
  })

  it("errors when volume file not found", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    expect_error(
      create_wholebrain_from_volume(
        input_volume = "nonexistent.nii.gz",
        verbose = FALSE
      ),
      "not found"
    )
  })

  it("errors when LUT file not found", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)
    expect_error(
      create_wholebrain_from_volume(
        input_volume = vol_file,
        input_lut = "nonexistent_lut.txt",
        verbose = FALSE
      ),
      "not found"
    )
  })

  it("rejects an unrecognised LUT type before doing any work", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)
    lut <- data.frame(
      idx = 1:2,
      label = c("A", "B"),
      type = c(lut_types()[1], "Cortical")
    )
    expect_error(
      create_wholebrain_from_volume(
        input_volume = vol_file,
        input_lut = lut,
        verbose = FALSE
      ),
      "unrecognised"
    )
  })

  it("rejects an unrecognised LUT hemi before doing any work", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)
    lut <- data.frame(idx = 1:2, label = c("A", "B"), hemi = c("left", "rigth"))
    expect_error(
      create_wholebrain_from_volume(
        input_volume = vol_file,
        input_lut = lut,
        verbose = FALSE
      ),
      "unrecognised"
    )
  })

  it("derives atlas_name from volume filename", {
    .cap$captured_name <- NULL
    test_dir <- withr::local_tempdir()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(output_dir, atlas_name, ...) {
        .cap$captured_name <- atlas_name
        list(
          base = test_dir,
          snapshots = test_dir,
          processed = test_dir,
          masks = test_dir,
          snapshots = test_dir # nolint
        )
      },
      load_or_run_step = function(step, steps, ...) {
        list(run = TRUE, data = list())
      },
      generate_colortable_from_volume = function(...) {
        data.frame(
          idx = 1L,
          label = "a",
          R = 255L,
          G = 0L,
          B = 0L,
          A = 0L,
          roi = "0001",
          color = "#FF0000",
          stringsAsFactors = FALSE
        )
      },
      wholebrain_project_to_surface = function(...) {
        tibble(
          hemi = character(),
          region = character(),
          label = character(),
          colour = character(),
          vertices = list(),
          source_label = character(),
          source_idx = integer()
        )
      },
      wholebrain_classify_labels = function(...) {
        list(
          cortical_labels = character(),
          subcortical_labels = character(),
          cerebellar_labels = character(),
          vertex_counts = integer()
        )
      }
    )

    vol_file <- file.path(withr::local_tempdir(), "test_vol.nii.gz")
    file.create(vol_file)

    expect_warning(
      {
        result <- create_wholebrain_from_volume(
          input_volume = vol_file,
          steps = 1:2,
          verbose = FALSE
        )
      },
      "No color lookup table"
    )
    expect_identical(.cap$captured_name, "test_vol")
  })
})


describe("create_wholebrain_from_volume pipeline flow", {
  it("returns split data for steps 1:2", {
    test_dir <- withr::local_tempdir()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = test_dir,
          snapshots = test_dir,
          processed = test_dir,
          masks = test_dir,
          snapshots = test_dir # nolint
        )
      },
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      },
      generate_colortable_from_volume = function(...) {
        data.frame(
          idx = c(1, 2),
          label = c("a", "b"),
          R = c(255, 0),
          G = c(0, 255),
          B = c(0, 0),
          A = c(0, 0),
          roi = c("0001", "0002"),
          color = c("#FF0000", "#00FF00"),
          stringsAsFactors = FALSE
        )
      },
      wholebrain_project_to_surface = function(...) {
        bind_rows(
          tibble(
            hemi = "left",
            region = "a",
            label = "lh_a",
            colour = "#FF0000",
            vertices = list(seq_len(100) - 1L),
            source_label = "a",
            source_idx = 1L
          ),
          tibble(
            hemi = "left",
            region = "b",
            label = "lh_b",
            colour = "#00FF00",
            vertices = list(seq_len(10) - 1L),
            source_label = "b",
            source_idx = 2L
          )
        )
      }
    )

    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)

    expect_warning(
      expect_warning(
        {
          result <- create_wholebrain_from_volume(
            input_volume = vol_file,
            steps = 1:2,
            verbose = FALSE
          )
        },
        "No color lookup table"
      ),
      "by surface vertex count"
    )

    expect_true("cortical_labels" %in% names(result))
    expect_true("subcortical_labels" %in% names(result))
    expect_true("cerebellar_labels" %in% names(result))
    expect_true("a" %in% result$cortical_labels)
    expect_true("b" %in% result$subcortical_labels)
  })

  it("passes cortical labels to cortical pipeline for step 3", {
    test_dir <- withr::local_tempdir()
    .cap$captured_step1_args <- NULL

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = test_dir,
          snapshots = test_dir,
          processed = test_dir,
          masks = test_dir
        )
      },
      load_or_run_step = function(step, steps, ...) {
        if (step %in% steps) {
          list(run = TRUE, data = list())
        } else {
          list(
            run = FALSE,
            data = list(
              "atlas_data.rds" = tibble(
                hemi = "left",
                region = "a",
                label = "lh_a",
                colour = "#FF0000",
                vertices = list(seq_len(100) - 1L),
                source_label = "a",
                source_idx = 1L
              ),
              "colortable.rds" = data.frame(
                idx = 1,
                label = "a",
                color = "#FF0000",
                stringsAsFactors = FALSE
              ),
              "label_split.rds" = list(
                cortical_labels = "a",
                subcortical_labels = character(),
                vertex_counts = c(a = 100L)
              )
            )
          )
        }
      },
      validate_surface_config = function(...) {
        list(
          output_dir = test_dir,
          verbose = FALSE,
          cleanup = FALSE,
          skip_existing = FALSE,
          tolerance = 1
        )
      },
      cortical_read_data = function(...) {
        .cap$captured_step1_args <- list(...)
        list(
          atlas_3d = structure(
            list(
              core = data.frame(
                stringsAsFactors = FALSE,
                hemi = "left",
                region = "a",
                label = "lh_a"
              ),
              type = "cortical"
            ),
            class = "ggseg_atlas"
          ),
          components = list(
            core = data.frame(
              stringsAsFactors = FALSE,
              hemi = "left",
              region = "a",
              label = "lh_a"
            ),
            palette = c(lh_a = "#FF0000"),
            vertices_df = data.frame(stringsAsFactors = FALSE, label = "lh_a")
          )
        )
      },
      cortical_project_and_build = function(...) {
        structure(list(), class = "ggseg_atlas")
      }
    )

    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)

    result <- create_wholebrain_from_volume(
      input_volume = vol_file,
      steps = 3,
      verbose = FALSE,
      cleanup = FALSE
    )

    expect_false(is.null(result$cortical))
    expect_null(result$subcortical)
    expect_false(is.null(.cap$captured_step1_args))
  })

  it("passes subcortical labels to subcortical pipeline for step 4", {
    test_dir <- withr::local_tempdir()
    .cap$captured_subcort_args <- NULL

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = test_dir,
          snapshots = test_dir,
          processed = test_dir,
          masks = test_dir
        )
      },
      load_or_run_step = function(step, steps, ...) {
        if (step %in% steps) {
          list(run = TRUE, data = list())
        } else {
          list(
            run = FALSE,
            data = list(
              "atlas_data.rds" = tibble(
                hemi = "left",
                region = "b",
                label = "lh_b",
                colour = "#00FF00",
                vertices = list(seq_len(10) - 1L),
                source_label = "b",
                source_idx = 2L
              ),
              "colortable.rds" = data.frame(
                idx = 2,
                label = "b",
                R = 0,
                G = 255,
                B = 0,
                A = 0,
                roi = "0002",
                color = "#00FF00",
                stringsAsFactors = FALSE
              ),
              "label_split.rds" = list(
                cortical_labels = character(),
                subcortical_labels = "b",
                vertex_counts = c(b = 10L)
              )
            )
          )
        }
      },
      write_lut = function(...) invisible(NULL),
      wholebrain_prepare_subcortical_volume = function(...) {
        invisible(list(file = "filtered.nii.gz", context_idx = integer(0)))
      },
      create_subcortical_from_volume = function(...) {
        .cap$captured_subcort_args <- list(...)
        stub_atlas(regions = "b")
      }
    )

    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)

    result <- create_wholebrain_from_volume(
      input_volume = vol_file,
      steps = 4,
      verbose = FALSE,
      cleanup = FALSE
    )

    expect_null(result$cortical)
    expect_false(is.null(result$subcortical))
    expect_false(is.null(.cap$captured_subcort_args))
    expect_false(is.null(.cap$captured_subcort_args$input_volume))
  })

  it("skips cortical when no cortical labels", {
    test_dir <- withr::local_tempdir()

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = test_dir,
          snapshots = test_dir,
          processed = test_dir,
          masks = test_dir,
          snapshots = test_dir # nolint
        )
      },
      load_or_run_step = function(step, steps, ...) {
        list(
          run = FALSE,
          data = list(
            "atlas_data.rds" = tibble(
              hemi = "left",
              region = "b",
              label = "lh_b",
              colour = "#00FF00",
              vertices = list(seq_len(10) - 1L),
              source_label = "b",
              source_idx = 2L
            ),
            "colortable.rds" = data.frame(
              idx = 2,
              label = "b",
              R = 0,
              G = 255,
              B = 0,
              A = 0,
              roi = "0002",
              color = "#00FF00",
              stringsAsFactors = FALSE
            ),
            "label_split.rds" = list(
              cortical_labels = character(),
              subcortical_labels = "b",
              vertex_counts = c(b = 10L)
            )
          )
        )
      },
      write_lut = function(...) invisible(NULL),
      wholebrain_prepare_subcortical_volume = function(...) {
        invisible(list(file = "filtered.nii.gz", context_idx = integer(0)))
      },
      create_subcortical_from_volume = function(...) stub_atlas(regions = "b")
    )

    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)

    result <- create_wholebrain_from_volume(
      input_volume = vol_file,
      steps = 3:4,
      verbose = FALSE,
      cleanup = FALSE
    )

    expect_null(result$cortical)
    expect_false(is.null(result$subcortical))
  })
})


describe("wholebrain_classify_labels verbose output", {
  make_atlas_data_v <- function(labels, vertex_counts) {
    rows <- mapply(
      function(lbl, n) {
        tibble(
          hemi = "left",
          region = lbl,
          label = paste0("lh_", lbl),
          colour = "#FF0000",
          vertices = list(seq_len(n) - 1L),
          source_label = lbl,
          source_idx = match(lbl, labels)
        )
      },
      labels,
      vertex_counts,
      SIMPLIFY = FALSE
    )
    bind_rows(rows)
  }

  it("prints classification summary when verbose", {
    ad <- make_atlas_data_v(c("big", "small"), c(100, 10))
    expect_snapshot(
      wholebrain_classify_labels(ad, min_vertices = 50L, verbose = TRUE)
    )
  })

  it("prints subcortical detail when subcortical labels exist", {
    ad <- make_atlas_data_v(c("big", "tiny"), c(200, 5))
    expect_snapshot(
      wholebrain_classify_labels(ad, min_vertices = 50L, verbose = TRUE)
    )
  })

  it("does not print subcortical detail when all cortical", {
    ad <- make_atlas_data_v(c("big", "bigger"), c(200, 300))
    expect_snapshot(
      wholebrain_classify_labels(ad, min_vertices = 50L, verbose = TRUE)
    )
  })
})


describe("create_wholebrain_from_volume verbose and cleanup", {
  it("logs verbose output, cleans up temp files, and removes directory", {
    local_test_workdir()
    sub_dir <- "wb_atlas"
    dir.create(sub_dir)

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = sub_dir,
          snapshots = sub_dir,
          processed = sub_dir,
          masks = sub_dir
        )
      },
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      },
      generate_colortable_from_volume = function(...) {
        data.frame(
          idx = 1L,
          label = "a",
          R = 255L,
          G = 0L,
          B = 0L,
          A = 0L,
          roi = "0001",
          color = "#FF0000",
          stringsAsFactors = FALSE
        )
      },
      wholebrain_project_to_surface = function(...) {
        tibble(
          hemi = "left",
          region = "a",
          label = "lh_a",
          colour = "#FF0000",
          vertices = list(seq_len(100) - 1L),
          source_label = "a",
          source_idx = 1L
        )
      },
      wholebrain_run_cortical = function(...) {
        stub_atlas(regions = "a", hemi = "left", type = "cortical")
      },
      wholebrain_run_subcortical = function(...) NULL,
      log_elapsed = function(...) NULL
    )

    vol_file <- "wb.nii.gz"
    file.create(vol_file)

    expect_snapshot(
      invisible(create_wholebrain_from_volume(
        input_volume = vol_file,
        steps = 1:4,
        verbose = TRUE,
        cleanup = TRUE
      )),
      transform = scrub_workdir
    )

    expect_false(dir.exists(sub_dir))
  })

  it("logs elapsed time for early return at step 2", {
    local_test_workdir()
    sub_dir <- "wb_early"
    dir.create(sub_dir)

    .cap$elapsed_called <- FALSE

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = sub_dir,
          snapshots = sub_dir,
          processed = sub_dir,
          masks = sub_dir
        )
      },
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      },
      generate_colortable_from_volume = function(...) {
        data.frame(
          idx = 1L,
          label = "a",
          R = 255L,
          G = 0L,
          B = 0L,
          A = 0L,
          roi = "0001",
          color = "#FF0000",
          stringsAsFactors = FALSE
        )
      },
      wholebrain_project_to_surface = function(...) {
        tibble(
          hemi = "left",
          region = "a",
          label = "lh_a",
          colour = "#FF0000",
          vertices = list(seq_len(100) - 1L),
          source_label = "a",
          source_idx = 1L
        )
      },
      log_elapsed = function(...) {
        .cap$elapsed_called <- TRUE
      }
    )

    vol_file <- "wb.nii.gz"
    file.create(vol_file)

    expect_snapshot(
      invisible(create_wholebrain_from_volume(
        input_volume = vol_file,
        steps = 1:2,
        verbose = TRUE,
        cleanup = FALSE
      )),
      transform = scrub_workdir
    )

    expect_true(.cap$elapsed_called)
  })
})


describe("wholebrain_resolve_projection cached path", {
  it("returns cached data and logs when verbose", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    cached_atlas <- tibble(
      hemi = "left",
      region = "a",
      label = "lh_a",
      colour = "#FF0000",
      vertices = list(seq_len(50) - 1L),
      source_label = "a",
      source_idx = 1L
    )
    cached_ct <- data.frame(
      idx = 1L,
      label = "a",
      R = 255L,
      G = 0L,
      B = 0L,
      A = 0L,
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      load_or_run_step = function(...) {
        list(
          run = FALSE,
          data = list(
            "atlas_data.rds" = cached_atlas,
            "colortable.rds" = cached_ct
          )
        )
      }
    )

    config <- list(steps = 1L, skip_existing = TRUE, verbose = TRUE)

    expect_snapshot(
      result <- wholebrain_resolve_projection(config, dirs)
    )

    expect_identical(result$atlas_data, cached_atlas)
    expect_identical(result$colortable, cached_ct)
  })
})


describe("wholebrain_resolve_split cached path", {
  it("returns cached split and logs when verbose", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    cached_split <- list(
      cortical_labels = "a",
      subcortical_labels = "b",
      vertex_counts = c(a = 100L, b = 10L)
    )

    local_mocked_bindings(
      load_or_run_step = function(...) {
        list(
          run = FALSE,
          data = list("label_split.rds" = cached_split)
        )
      }
    )

    config <- list(
      steps = 2L,
      skip_existing = TRUE,
      verbose = TRUE,
      min_vertices = 50L
    )
    projection <- list(
      atlas_data = tibble(),
      colortable = data.frame()
    )

    expect_snapshot(
      result <- wholebrain_resolve_split(config, dirs, projection)
    )

    expect_identical(result, cached_split)
  })
})


describe("wholebrain_run_cortical verbose logging", {
  it("logs progress step and validates cortical config", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    cortical_data <- tibble(
      hemi = "left",
      region = "a",
      label = "lh_a",
      colour = "#FF0000",
      vertices = list(seq_len(100) - 1L),
      source_label = "a",
      source_idx = 1L
    )

    local_mocked_bindings(
      setup_atlas_dirs = function(...) dirs,
      validate_surface_config = function(...) {
        list(
          output_dir = test_dir,
          verbose = TRUE,
          cleanup = FALSE,
          skip_existing = FALSE,
          tolerance = 1
        )
      },
      cortical_read_data = function(...) {
        list(
          atlas_3d = structure(
            list(
              core = data.frame(
                stringsAsFactors = FALSE,
                hemi = "left",
                region = "a"
              )
            ),
            class = "ggseg_atlas"
          ),
          components = list()
        )
      },
      cortical_project_and_build = function(...) {
        structure(list(), class = "ggseg_atlas")
      }
    )

    config <- list(
      atlas_name = "test",
      verbose = TRUE,
      output_dir = test_dir,
      skip_existing = FALSE,
      tolerance = 1,
      smoothness = 5
    )
    projection <- list(atlas_data = cortical_data)
    split <- list(cortical_labels = "a")

    expect_snapshot(
      result <- wholebrain_run_cortical(config, dirs, projection, split)
    )
    expect_s3_class(result, "ggseg_atlas")
  })
})


describe("wholebrain_run_subcortical backdrop options", {
  it("hands the volume writer the context options the caller chose", {
    test_dir <- withr::local_tempdir()
    seen <- new.env()
    local_mocked_bindings(
      wholebrain_prepare_subcortical_volume = function(...) {
        seen$args <- list(...)
        invisible(list(file = "filtered.nii.gz", context_idx = integer(0)))
      },
      create_subcortical_from_volume = function(...) stub_atlas(regions = "b")
    )

    config <- list(
      atlas_name = "test",
      verbose = FALSE,
      input_volume = "fake.nii.gz",
      output_dir = test_dir,
      skip_existing = FALSE,
      context = list(silhouette = "aseg", subject = "fsaverage5")
    )
    wholebrain_run_subcortical(
      config,
      dirs = list(base = test_dir),
      split = list(subcortical_labels = "b"),
      colortable = data.frame(
        idx = 1L,
        label = "b",
        R = 1L,
        G = 1L,
        B = 1L,
        A = 0L,
        stringsAsFactors = FALSE
      )
    )

    expect_identical(seen$args$silhouette, "aseg")
    expect_identical(seen$args$cortex_subject, "fsaverage5")
  })
})


describe("wholebrain_run_subcortical verbose logging", {
  it("logs progress step and filters subcortical data", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    colortable <- data.frame(
      idx = c(1L, 2L),
      label = c("a", "b"),
      R = c(255L, 0L),
      G = c(0L, 255L),
      B = c(0L, 0L),
      A = c(0L, 0L),
      roi = c("0001", "0002"),
      color = c("#FF0000", "#00FF00"),
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      write_lut = function(...) invisible(NULL),
      wholebrain_prepare_subcortical_volume = function(...) {
        invisible(list(file = "filtered.nii.gz", context_idx = integer(0)))
      },
      create_subcortical_from_volume = function(...) stub_atlas(regions = "b")
    )

    config <- list(
      atlas_name = "test",
      verbose = TRUE,
      input_volume = "fake.nii.gz",
      output_dir = test_dir,
      skip_existing = FALSE,
      tolerance = 1,
      smoothness = 5
    )
    split <- list(subcortical_labels = "b")

    expect_snapshot(
      result <- wholebrain_run_subcortical(
        config,
        dirs,
        split,
        colortable = colortable
      )
    )
    expect_s3_class(result, "ggseg_atlas")
  })

  it("filters colortable to subcortical labels only", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    .cap$captured_lut <- NULL
    colortable <- data.frame(
      idx = c(1L, 2L, 3L),
      label = c("cortical_a", "subcort_b", "subcort_c"),
      R = c(255L, 0L, 0L),
      G = c(0L, 255L, 0L),
      B = c(0L, 0L, 255L),
      A = c(0L, 0L, 0L),
      roi = c("0001", "0002", "0003"),
      color = c("#FF0000", "#00FF00", "#0000FF"),
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      wholebrain_prepare_subcortical_volume = function(...) {
        invisible(list(file = "filtered.nii.gz", context_idx = integer(0)))
      },
      create_subcortical_from_volume = function(input_lut, ...) {
        .cap$captured_lut <- input_lut
        stub_atlas(regions = "subcort_b")
      }
    )

    config <- list(
      atlas_name = "test",
      verbose = FALSE,
      input_volume = "fake.nii.gz",
      output_dir = test_dir,
      skip_existing = FALSE,
      tolerance = 1,
      smoothness = 5
    )
    split <- list(subcortical_labels = c("subcort_b", "subcort_c"))

    wholebrain_run_subcortical(
      config,
      dirs,
      split,
      colortable = colortable
    )

    expect_identical(
      sort(.cap$captured_lut$label),
      sort(c("subcort_b", "subcort_c"))
    )
    expect_false("cortical_a" %in% .cap$captured_lut$label)
  })

  it("keeps subcortical labels off the brain-outline indices", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    .cap$captured_lut <- NULL
    .cap$captured <- NULL
    colortable <- data.frame(
      idx = c(3L, 42L, 60L),
      label = c("amygdala", "pallidum", "cortical_a"),
      R = c(255L, 0L, 0L),
      G = c(0L, 255L, 0L),
      B = c(0L, 0L, 255L),
      A = c(0L, 0L, 0L),
      roi = c("0003", "0042", "0060"),
      color = c("#FF0000", "#00FF00", "#0000FF"),
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      wholebrain_prepare_subcortical_volume = function(...) {
        .cap$captured <- list(...)
        invisible(list(file = "filtered.nii.gz", context_idx = integer(0)))
      },
      create_subcortical_from_volume = function(input_lut, ...) {
        .cap$captured_lut <- input_lut
        stub_atlas(regions = "amygdala")
      }
    )

    config <- list(
      atlas_name = "test",
      verbose = FALSE,
      input_volume = "fake.nii.gz",
      output_dir = test_dir,
      skip_existing = FALSE,
      tolerance = 1,
      smoothness = 5
    )
    split <- list(subcortical_labels = c("amygdala", "pallidum"))

    wholebrain_run_subcortical(config, dirs, split, colortable = colortable)

    expect_false(any(.cap$captured_lut$idx %in% SUBCORT_RESERVED_IDX))
    expect_identical(.cap$captured$subcortical_idx, c(3L, 42L))
    expect_identical(.cap$captured$target_idx, .cap$captured_lut$idx)
  })
})


describe("create_wholebrain_from_volume integration", {
  it("projects native-space volume and classifies labels", {
    skip_if_no_freesurfer()

    vol_file <- test_mgz_file()
    skip_if(!file.exists(vol_file), "Test volume file not found")
    lut_file <- test_lut_file()
    skip_if(!file.exists(lut_file), "Test LUT file not found")

    # Two warnings, for two different claims: labels that were sized and
    # found small, and labels that were never on the surface to size.
    expect_warning(
      expect_warning(
        result <- create_wholebrain_from_volume(
          input_volume = vol_file,
          input_lut = lut_file,
          projection_opts = list(registration = "header"),
          steps = 1:2,
          verbose = FALSE
        ),
        "not on the cortical surface"
      ),
      "by surface vertex count"
    )

    expect_true("cortical_labels" %in% names(result))
    expect_true("subcortical_labels" %in% names(result))
    expect_true("cerebellar_labels" %in% names(result))
    expect_gt(
      length(result$cortical_labels) +
        length(result$subcortical_labels) +
        length(result$cerebellar_labels),
      0
    )
  })
})


describe("create_wholebrain_from_volume oversight warning", {
  it("warns about manual validation when verbose", {
    local_test_workdir()
    sub_dir <- "wb_warn"
    dir.create(sub_dir)

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = sub_dir,
          snapshots = sub_dir,
          processed = sub_dir,
          masks = sub_dir
        )
      },
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      },
      generate_colortable_from_volume = function(...) {
        data.frame(
          idx = 1L,
          label = "a",
          R = 255L,
          G = 0L,
          B = 0L,
          A = 0L,
          roi = "0001",
          color = "#FF0000",
          stringsAsFactors = FALSE
        )
      },
      wholebrain_project_to_surface = function(...) {
        tibble(
          hemi = "left",
          region = "a",
          label = "lh_a",
          colour = "#FF0000",
          vertices = list(seq_len(100) - 1L),
          source_label = "a",
          source_idx = 1L
        )
      },
      log_elapsed = function(...) NULL
    )

    vol_file <- "wb.nii.gz"
    file.create(vol_file)

    expect_snapshot(
      invisible(create_wholebrain_from_volume(
        input_volume = vol_file,
        steps = 1:2,
        verbose = TRUE
      )),
      transform = scrub_snapshot
    )
  })
})


describe("create_wholebrain_from_volume verbose LUT path", {
  it("prints LUT path when verbose and input_lut is not NULL", {
    local_test_workdir()
    sub_dir <- "wb_lut_verbose"
    dir.create(sub_dir)

    vol_file <- "wb.nii.gz"
    file.create(vol_file)
    lut_file <- "lut.txt"
    writeLines("1 a 255 0 0 0", lut_file)

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = sub_dir,
          snapshots = sub_dir,
          processed = sub_dir,
          masks = sub_dir
        )
      },
      load_or_run_step = function(step, steps, ...) {
        list(run = step %in% steps, data = list())
      },
      get_lut = function(...) {
        data.frame(
          idx = 1L,
          label = "a",
          R = 255L,
          G = 0L,
          B = 0L,
          A = 0L,
          roi = "0001",
          color = "#FF0000",
          stringsAsFactors = FALSE
        )
      },
      volume_label_ids = function(...) 1L,
      wholebrain_project_to_surface = function(...) {
        tibble(
          hemi = "left",
          region = "a",
          label = "lh_a",
          colour = "#FF0000",
          vertices = list(seq_len(100) - 1L),
          source_label = "a",
          source_idx = 1L
        )
      },
      log_elapsed = function(...) NULL
    )

    expect_snapshot(
      invisible(create_wholebrain_from_volume(
        input_volume = vol_file,
        input_lut = lut_file,
        steps = 1:2,
        verbose = TRUE
      )),
      transform = scrub_workdir
    )
  })
})


describe("keep_labels_in_volume", {
  lut <- data.frame(
    idx = c(10L, 17L, 49L, 2000L),
    label = c("Left-Thalamus", "Left-Hippocampus", "Right-Thalamus", "Absent"),
    stringsAsFactors = FALSE
  )

  it("drops colour table entries the volume never carries", {
    kept <- keep_labels_in_volume(lut, c(10L, 49L))

    expect_identical(kept$idx, c(10L, 49L))
  })

  it("reports how many entries were dropped when verbose", {
    expect_message(
      keep_labels_in_volume(lut, c(10L, 49L), verbose = TRUE),
      "Dropped 2 colour table entries"
    )
  })

  it("errors when no colour table entry matches the volume", {
    expect_error(
      keep_labels_in_volume(lut, 3L),
      "No matching labels"
    )
  })
})


describe("load_volume_colortable", {
  it("reads the volume once and returns its labels with the filtered table", {
    local_mocked_bindings(
      read_volume = function(...) array(c(0L, 49L, 10L, 49L), dim = c(2, 2, 1))
    )
    lut <- data.frame(
      idx = c(10L, 49L, 2000L),
      label = c("a", "b", "absent"),
      R = 0L,
      G = 0L,
      B = 0L,
      A = 0L,
      stringsAsFactors = FALSE
    )

    loaded <- load_volume_colortable(lut, "vol.mgz")

    expect_identical(loaded$vol_labels, c(10L, 49L))
    expect_identical(loaded$colortable$idx, c(10L, 49L))
  })

  it("generates a colour table from the volume when none is given", {
    local_mocked_bindings(
      read_volume = function(...) array(c(0L, 49L, 10L, 49L), dim = c(2, 2, 1))
    )

    expect_warning(
      loaded <- load_volume_colortable(NULL, "vol.mgz"),
      "No color lookup table"
    )

    expect_identical(loaded$vol_labels, c(10L, 49L))
    expect_identical(loaded$colortable$label, c("region_0010", "region_0049"))
  })
})


describe("wholebrain_project_to_surface", {
  it("errors when mri_vol2surf output file does not exist", {
    tmp_dir <- withr::local_tempdir()
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)

    colortable <- data.frame(
      idx = 1L,
      label = "a",
      R = 255L,
      G = 0L,
      B = 0L,
      A = 0L,
      roi = "0001",
      color = "#FF0000",
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      write_projection_volume = function(input_volume, ...) input_volume,
      mri_vol2surf = function(...) invisible(NULL),
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) overlay
    )

    expect_error(
      wholebrain_project_to_surface(
        input_volume = vol_file,
        colortable = colortable,
        subject = "fsaverage5",
        projfrac = 0.5,
        projfrac_range = NULL,
        registration = "header",
        output_dir = tmp_dir,
        verbose = FALSE
      ),
      "mri_vol2surf failed"
    )
  })

  it("prints verbose fill_surface_labels message", {
    tmp_dir <- withr::local_tempdir()
    surf_dir <- file.path(tmp_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    colortable <- data.frame(
      idx = 1L,
      label = "a",
      R = 255L,
      G = 0L,
      B = 0L,
      A = 0L,
      roi = "0001",
      color = "#FF0000",
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      write_projection_volume = function(input_volume, ...) input_volume,
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        values <- c(rep(1L, 5), rep(0L, 5))
        RNifti::writeNifti(array(values, dim = c(10, 1, 1)), output_file)
      },
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) {
        overlay[overlay == 0L] <- 1L
        overlay
      }
    )

    expect_snapshot(
      result <- wholebrain_project_to_surface(
        input_volume = "fake.nii.gz",
        colortable = colortable,
        subject = "fsaverage5",
        projfrac = 0.5,
        projfrac_range = NULL,
        registration = "header",
        output_dir = tmp_dir,
        verbose = TRUE
      )
    )
    expect_identical(result$hemi, c("left", "right"))
  })

  it("skips label not in colortable", {
    tmp_dir <- withr::local_tempdir()
    surf_dir <- file.path(tmp_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    colortable <- data.frame(
      idx = 1L,
      label = "a",
      R = 255L,
      G = 0L,
      B = 0L,
      A = 0L,
      roi = "0001",
      color = "#FF0000",
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      write_projection_volume = function(input_volume, ...) input_volume,
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        values <- c(rep(1L, 3), rep(99L, 2), rep(0L, 5))
        RNifti::writeNifti(array(values, dim = c(10, 1, 1)), output_file)
      },
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) overlay
    )

    result <- wholebrain_project_to_surface(
      input_volume = "fake.nii.gz",
      colortable = colortable,
      subject = "fsaverage5",
      projfrac = 0.5,
      projfrac_range = NULL,
      registration = "header",
      output_dir = tmp_dir,
      verbose = FALSE
    )

    expect_false(any(result$source_idx == 99L))
    labeled <- result[result$source_idx != 0L, ]
    expect_true(all(labeled$source_idx == 1L))
  })

  it("uses RGB columns for colour when color column missing", {
    tmp_dir <- withr::local_tempdir()
    surf_dir <- file.path(tmp_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    colortable <- data.frame(
      idx = 1L,
      label = "a",
      R = 255L,
      G = 0L,
      B = 0L,
      A = 0L,
      roi = "0001",
      stringsAsFactors = FALSE
    )

    local_mocked_bindings(
      write_projection_volume = function(input_volume, ...) input_volume,
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        values <- c(rep(1L, 5), rep(0L, 5))
        RNifti::writeNifti(array(values, dim = c(10, 1, 1)), output_file)
      },
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) overlay
    )

    result <- wholebrain_project_to_surface(
      input_volume = "fake.nii.gz",
      colortable = colortable,
      subject = "fsaverage5",
      projfrac = 0.5,
      projfrac_range = NULL,
      registration = "header",
      output_dir = tmp_dir,
      verbose = FALSE
    )

    expect_true(all(grepl("^#", result$colour)))
    expect_identical(result$colour[1], "#FF0000")
  })
})


describe("wholebrain_run_cortical verbose progress_done", {
  it("calls cli_progress_done when verbose", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )

    cortical_data <- tibble(
      hemi = "left",
      region = "a",
      label = "lh_a",
      colour = "#FF0000",
      vertices = list(seq_len(100) - 1L),
      source_label = "a",
      source_idx = 1L
    )

    mock_atlas <- structure(
      list(
        core = data.frame(
          stringsAsFactors = FALSE,
          hemi = "left",
          region = "a",
          label = "lh_a"
        )
      ),
      class = "ggseg_atlas"
    )

    local_mocked_bindings(
      setup_atlas_dirs = function(...) dirs,
      validate_surface_config = function(...) {
        list(
          output_dir = test_dir,
          verbose = TRUE,
          cleanup = FALSE,
          skip_existing = FALSE,
          tolerance = 1
        )
      },
      cortical_read_data = function(...) {
        list(
          atlas_3d = mock_atlas,
          components = list(
            core = data.frame(
              stringsAsFactors = FALSE,
              hemi = "left",
              region = "a",
              label = "lh_a"
            ),
            palette = c(lh_a = "#FF0000"),
            vertices_df = data.frame(stringsAsFactors = FALSE, label = "lh_a")
          )
        )
      },
      cortical_project_and_build = function(...) {
        structure(list(), class = "ggseg_atlas")
      }
    )

    config <- list(
      atlas_name = "test",
      verbose = TRUE,
      output_dir = test_dir,
      skip_existing = FALSE,
      tolerance = 1,
      smoothness = 5
    )
    projection <- list(atlas_data = cortical_data)
    split <- list(cortical_labels = "a")

    expect_snapshot(
      result <- wholebrain_run_cortical(config, dirs, projection, split)
    )

    expect_s3_class(result, "ggseg_atlas")
  })
})


describe("validate_pipeline_opts", {
  it("returns empty list for NULL opts", {
    expect_identical(validate_pipeline_opts(NULL, "cortical", "views"), list())
  })

  it("returns empty list for empty list opts", {
    expect_identical(
      validate_pipeline_opts(list(), "cortical", "views"),
      list()
    )
  })

  it("errors when opts is not a list", {
    expect_error(
      validate_pipeline_opts("bad", "cortical", "views"),
      "must be a named list"
    )
  })

  it("errors on unnamed entries", {
    expect_error(
      validate_pipeline_opts(list(1, 2), "cortical", "views"),
      "must be named"
    )
  })

  it("errors on partially unnamed entries", {
    expect_error(
      validate_pipeline_opts(
        list(views = "lat", 2),
        "cortical",
        "views"
      ),
      "must be named"
    )
  })

  it("errors on duplicate names", {
    expect_error(
      validate_pipeline_opts(
        list(views = "lat", views = "med"), # nolint
        "cortical",
        "views"
      ),
      "Duplicate"
    )
  })

  it("errors on unknown option names", {
    expect_error(
      validate_pipeline_opts(
        list(unknown_opt = TRUE),
        "cortical_opts",
        c("views", "tolerance")
      ),
      "Unknown .*cortical_opts.* entr"
    )
  })

  it("returns validated list for valid named opts", {
    result <- validate_pipeline_opts(
      list(views = c("lateral", "medial")),
      "cortical",
      c("views", "tolerance")
    )
    expect_identical(result$views, c("lateral", "medial"))
  })
})


describe("validate_context_opts", {
  it("accepts both silhouette sources and keeps the subject", {
    out <- validate_context_opts(list(
      silhouette = "aseg",
      subject = "fsaverage5"
    ))
    expect_identical(out$silhouette, "aseg")
    expect_identical(out$subject, "fsaverage5")
    expect_identical(
      validate_context_opts(WHOLEBRAIN_CONTEXT_DEFAULTS)$silhouette,
      "atlas"
    )
  })

  it("rejects a silhouette source it cannot draw", {
    expect_error(
      validate_context_opts(list(
        silhouette = "ribbon",
        subject = "fsaverage5"
      )),
      "context_opts\\$silhouette"
    )
  })

  it("rejects a subject that is not a single name", {
    expect_error(
      validate_context_opts(list(silhouette = "aseg", subject = c("a", "b"))),
      "single FreeSurfer subject"
    )
  })
})


describe("validate_wholebrain_opts", {
  it("accepts views, the one cortical entry the pipeline reads", {
    result <- validate_wholebrain_opts(
      cortical_opts = list(views = c("lateral", "medial")),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list()
    )
    expect_identical(result$cortical$views, c("lateral", "medial"))
  })

  it("rejects cortical_opts entries that would be silently discarded", {
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(dilate = 2),
        subcortical_opts = list(),
        cerebellar_opts = list()
      ),
      "cortical_opts"
    )
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(input_lut = "lut.txt"),
        subcortical_opts = list(),
        cerebellar_opts = list()
      ),
      "cortical_opts"
    )
  })

  it("rejects cortical_opts entries managed by the wholebrain pipeline", {
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(atlas_name = "custom"),
        subcortical_opts = list(),
        cerebellar_opts = list()
      ),
      "Unknown .*cortical_opts.* entr"
    )
  })

  it("rejects unknown cortical_opts entries", {
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(bogus = TRUE),
        subcortical_opts = list(),
        cerebellar_opts = list()
      ),
      "Unknown .*cortical_opts.* entr"
    )
  })

  it("validates white_matter_opts like its siblings", {
    result <- validate_wholebrain_opts(
      cortical_opts = list(),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list(decimate = 0.25)
    )
    expect_identical(result$white_matter$decimate, 0.25)

    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(),
        subcortical_opts = list(),
        cerebellar_opts = list(),
        white_matter_opts = list(bogus = TRUE)
      ),
      "Unknown .*white_matter_opts.* entr"
    )
  })

  it("refuses an anatomical space set per sub-pipeline", {
    # One volume is in one space, so the pipeline manages it. Allowing it
    # here would let the subcortical and white matter atlases from a single
    # build disagree, and ggseg3d would then refuse to draw them together.
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(),
        subcortical_opts = list(anatomical_space = "mni152"),
        cerebellar_opts = list(),
        white_matter_opts = list()
      ),
      "subcortical_opts"
    )
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(),
        subcortical_opts = list(),
        cerebellar_opts = list(),
        white_matter_opts = list(anatomical_space = "mni152")
      ),
      "white_matter_opts"
    )
  })

  it("still validates subcortical and cerebellar opts", {
    result <- validate_wholebrain_opts(
      cortical_opts = list(),
      subcortical_opts = list(decimate = 0.4),
      cerebellar_opts = list(decimate = 0.3),
      white_matter_opts = list()
    )
    expect_identical(result$subcortical$decimate, 0.4)
    expect_identical(result$cerebellar$decimate, 0.3)
  })

  it("no longer accepts the retired post-creation tweaks", {
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(),
        subcortical_opts = list(dilate = 2),
        cerebellar_opts = list()
      ),
      "subcortical_opts"
    )
  })
})


describe("wholebrain_classify_labels additional verbose branches", {
  make_atlas_data_v <- function(labels, vertex_counts) {
    rows <- mapply(
      function(lbl, n) {
        tibble(
          hemi = "left",
          region = lbl,
          label = paste0("lh_", lbl),
          colour = "#FF0000",
          vertices = list(seq_len(n) - 1L),
          source_label = lbl,
          source_idx = match(lbl, labels)
        )
      },
      labels,
      vertex_counts,
      SIMPLIFY = FALSE
    )
    bind_rows(rows)
  }

  it("warns for an override label the atlas does not have", {
    ad <- make_atlas_data_v("region_a", 10)
    expect_warning(
      wholebrain_classify_labels(
        ad,
        min_vertices = 50L,
        subcortical_labels = c("region_a", "nonexistent")
      ),
      "nonexistent"
    )
  })

  it("checks cortical_labels and cerebellar_labels too", {
    # Only subcortical_labels used to be checked.
    ad <- make_atlas_data_v("region_a", 10)

    # The second warning is the harm itself.
    expect_warning(
      expect_warning(
        wholebrain_classify_labels(
          ad,
          min_vertices = 50L,
          cortical_labels = "cortical_typo"
        ),
        "cortical_typo"
      ),
      "by surface vertex count"
    )
    expect_warning(
      expect_warning(
        wholebrain_classify_labels(
          ad,
          min_vertices = 50L,
          cerebellar_labels = "cerebellar_typo"
        ),
        "cerebellar_typo"
      ),
      "by surface vertex count"
    )
  })

  it("prints cerebellar detail when cerebellar labels exist and verbose", {
    ad <- make_atlas_data_v(c("cortex_a", "lobule_I"), c(100, 80))
    expect_snapshot(
      wholebrain_classify_labels(
        ad,
        min_vertices = 50L,
        cerebellar_labels = "lobule_I",
        verbose = TRUE
      )
    )
  })

  it("warns loudly when it falls back to the vertex count", {
    ad <- make_atlas_data_v(c("big", "small"), c(100, 10))
    expect_warning(
      wholebrain_classify_labels(ad, min_vertices = 50L),
      "Classified 2 labels by surface vertex count"
    )
  })
})


describe("wholebrain_refine_cortical_projection", {
  it("returns projection unchanged when no non-cortical labels", {
    config <- list(verbose = FALSE, subject = "fsaverage5")
    dirs <- list(base = withr::local_tempdir())
    projection <- list(
      # A real projection has the columns overlay_to_atlas_data() emits. An
      # empty tibble let report_projection_losses() read a missing column.
      atlas_data = tibble(
        hemi = "left",
        source_label = "a",
        vertices = list(0:9)
      ),
      colortable = data.frame(stringsAsFactors = FALSE, idx = 1L, label = "a")
    )
    split <- list(
      subcortical_labels = character(),
      cerebellar_labels = character(),
      cortical_labels = "a"
    )
    result <- wholebrain_refine_cortical_projection(
      config,
      dirs,
      projection,
      split
    )
    expect_identical(result, projection)
  })

  it("returns projection unchanged when no idx matches non-cortical", {
    config <- list(verbose = FALSE, subject = "fsaverage5")
    dirs <- list(base = withr::local_tempdir())
    projection <- list(
      atlas_data = tibble(
        hemi = "left",
        source_label = "cortical_only",
        vertices = list(0:9)
      ),
      colortable = data.frame(
        idx = 1L,
        label = "cortical_only",
        stringsAsFactors = FALSE
      )
    )
    split <- list(
      subcortical_labels = "nonexistent",
      cerebellar_labels = character(),
      cortical_labels = "cortical_only"
    )
    result <- wholebrain_refine_cortical_projection(
      config,
      dirs,
      projection,
      split
    )
    expect_identical(result, projection)
  })

  it("errors when overlay file is missing", {
    config <- list(verbose = FALSE, subject = "fsaverage5")
    tmp <- withr::local_tempdir()
    dirs <- list(base = tmp)
    projection <- list(
      atlas_data = tibble(),
      colortable = data.frame(
        idx = c(1L, 2L),
        label = c("cort", "subcort"),
        stringsAsFactors = FALSE
      )
    )
    split <- list(
      subcortical_labels = "subcort",
      cerebellar_labels = character(),
      cortical_labels = "cort"
    )
    expect_error(
      wholebrain_refine_cortical_projection(
        config,
        dirs,
        projection,
        split
      ),
      "Overlay file missing"
    )
  })

  it("removes subcortical labels and refills surface", {
    tmp <- withr::local_tempdir()
    surf_dir <- file.path(tmp, "surface_overlays")
    dir.create(surf_dir)
    for (h in c("lh", "rh")) {
      vals <- c(rep(1L, 3), rep(2L, 2), rep(0L, 5))
      RNifti::writeNifti(
        array(vals, dim = c(10, 1, 1)),
        file.path(surf_dir, paste0(h, "_overlay.nii.gz"))
      )
    }
    config <- list(verbose = FALSE, subject = "fsaverage5")
    dirs <- list(base = tmp)
    projection <- list(
      atlas_data = tibble(),
      colortable = data.frame(
        idx = c(1L, 2L),
        label = c("cortex", "thalamus"),
        stringsAsFactors = FALSE
      )
    )
    split <- list(
      subcortical_labels = "thalamus",
      cerebellar_labels = character(),
      cortical_labels = "cortex"
    )
    local_mocked_bindings(
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) overlay,
      overlay_to_atlas_data = function(overlay, hemi_short, ct, ...) {
        tibble(
          hemi = "left",
          region = "cortex",
          label = "lh_cortex",
          colour = "#FF0000",
          vertices = list(which(overlay == 1L) - 1L),
          source_label = "cortex",
          source_idx = 1L
        )
      }
    )
    result <- wholebrain_refine_cortical_projection(
      config,
      dirs,
      projection,
      split
    )
    expect_true(all(result$atlas_data$source_label == "cortex"))
    expect_false("thalamus" %in% result$colortable$label)
  })
})


describe("fill_missing_rgb", {
  it("adds missing R/G/B/A columns without inventing colours", {
    # A table with no colour columns carries no colours.
    ct <- data.frame(
      idx = 1:2,
      label = c("a", "b"),
      stringsAsFactors = FALSE
    )
    result <- fill_missing_rgb(ct, "test")

    expect_true(all(c("R", "G", "B", "A") %in% names(result)))
    expect_true(all(is.na(result$R)))
    expect_identical(result$A, c(0L, 0L))
  })

  it("preserves existing colours and only fills NAs", {
    ct <- data.frame(
      idx = 1:3,
      label = c("a", "b", "c"),
      R = c(255L, NA_integer_, NA_integer_),
      G = c(0L, NA_integer_, NA_integer_),
      B = c(0L, NA_integer_, NA_integer_),
      A = c(0L, NA_integer_, NA_integer_),
      stringsAsFactors = FALSE
    )
    expect_message(
      result <- fill_missing_rgb(ct, "test"),
      "Auto-generating colours for 2 test regions"
    )
    expect_identical(result$R[1], 255L)
    expect_false(is.na(result$R[2]))
    expect_identical(result$A, c(0L, 0L, 0L))
  })

  it("returns unchanged when no missing RGB", {
    ct <- data.frame(
      idx = 1L,
      label = "a",
      R = 100L,
      G = 150L,
      B = 200L,
      A = 0L,
      stringsAsFactors = FALSE
    )
    result <- fill_missing_rgb(ct, "test")
    expect_identical(result$R, 100L)
    expect_identical(result$G, 150L)
    expect_identical(result$B, 200L)
  })
})


describe("wholebrain_filter_volume", {
  it("keeps only cerebellar indices in output", {
    vol <- array(0L, dim = c(5, 5, 5))
    vol[1, 1, 1] <- 1L
    vol[2, 2, 2] <- 2L
    vol[3, 3, 3] <- 3L
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(as_oriented_nifti(vol), vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    wholebrain_filter_volume(
      input_volume = vol_file,
      keep_idx = c(1L, 3L),
      output_file = out_file
    )

    result <- drop(as.array(RNifti::readNifti(out_file)))
    expect_identical(result[1, 1, 1], 1L)
    expect_identical(result[2, 2, 2], 0L)
    expect_identical(result[3, 3, 3], 3L)
  })

  it("returns output_file invisibly", {
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(
      RNifti::asNifti(array(0L, dim = c(3, 3, 3))),
      vol_file
    )
    out_file <- withr::local_tempfile(fileext = ".nii.gz")
    result <- wholebrain_filter_volume(
      input_volume = vol_file,
      keep_idx = integer(0),
      output_file = out_file
    )
    expect_identical(result, out_file)
  })
})


describe("wholebrain_prepare_subcortical_volume", {
  it("zeros non-subcortical non-cortical voxels", {
    local_no_aseg_ribbon()
    vol <- array(0L, dim = c(6, 3, 3))
    vol[1, 1, 1] <- 10L
    vol[3, 1, 1] <- 20L
    vol[5, 1, 1] <- 99L
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(as_oriented_nifti(vol), vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = 10L,
      cortical_idx = 20L,
      output_file = out_file
    )

    result <- drop(as.array(RNifti::readNifti(out_file)))
    expect_identical(result[1, 1, 1], 10L)
    expect_identical(result[5, 1, 1], 0L)
    expect_true(result[3, 1, 1] %in% c(3, 42))
  })

  it("writes subcortical voxels under their target index", {
    local_no_aseg_ribbon()
    vol <- array(0L, dim = c(6, 3, 3))
    vol[1, 1, 1] <- 3L
    vol[3, 1, 1] <- 20L
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(as_oriented_nifti(vol), vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = 3L,
      cortical_idx = 20L,
      output_file = out_file,
      target_idx = 101L
    )

    result <- drop(as.array(RNifti::readNifti(out_file)))
    expect_identical(result[1, 1, 1], 101L)
    expect_true(result[3, 1, 1] %in% c(3L, 42L))
  })
})


describe("reindex_reserved_subcort_idx", {
  it("leaves a colliding-free colortable untouched", {
    ct <- data.frame(
      idx = c(10L, 20L, 30L),
      label = c("a", "b", "c"),
      stringsAsFactors = FALSE
    )
    result <- reindex_reserved_subcort_idx(ct, verbose = FALSE)
    expect_identical(result$idx, ct$idx)
    expect_identical(result$source_idx, ct$idx)
  })

  it("moves indices reserved for the brain outline", {
    ct <- data.frame(
      idx = c(3L, 10L, 42L, 16L),
      label = c("amygdala", "putamen", "pallidum", "thalamus"),
      stringsAsFactors = FALSE
    )
    result <- reindex_reserved_subcort_idx(ct, verbose = FALSE)
    expect_false(any(result$idx %in% SUBCORT_RESERVED_IDX))
    expect_identical(result$source_idx, ct$idx)
    expect_identical(result$idx[2], 10L)
    expect_identical(anyDuplicated(result$idx), 0L)
    expect_identical(result$label, ct$label)
  })

  it("never reuses an index the colortable already holds", {
    ct <- data.frame(
      idx = c(3L, 1L, 2L, 4L, 5L),
      label = letters[1:5],
      stringsAsFactors = FALSE
    )
    result <- reindex_reserved_subcort_idx(ct, verbose = FALSE)
    expect_identical(anyDuplicated(result$idx), 0L)
    expect_false(result$idx[1] %in% SUBCORT_RESERVED_IDX)
    expect_identical(result$idx[-1], ct$idx[-1])
  })

  it("reports the reindexed labels when verbose", {
    ct <- data.frame(
      idx = c(3L, 10L),
      label = c("amygdala", "putamen"),
      stringsAsFactors = FALSE
    )
    expect_message(
      reindex_reserved_subcort_idx(ct, verbose = TRUE),
      "amygdala"
    )
  })
})


describe("wholebrain_run_cerebellar", {
  it("calls create_cerebellar_from_volume with filtered colortable", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )
    colortable <- data.frame(
      idx = c(1L, 2L, 3L),
      label = c("cortex_a", "lobule_I", "lobule_II"),
      R = c(255L, 128L, 64L),
      G = c(0L, 200L, 100L),
      B = c(0L, 50L, 25L),
      A = c(0L, 0L, 0L),
      stringsAsFactors = FALSE
    )
    split <- list(cerebellar_labels = c("lobule_I", "lobule_II"))
    config <- list(
      atlas_name = "test",
      verbose = FALSE,
      input_volume = "fake.nii.gz",
      skip_existing = FALSE,
      cleanup = FALSE
    )
    .cap$captured <- NULL
    local_mocked_bindings(
      wholebrain_filter_volume = function(...) {
        invisible("cer_vol.nii.gz")
      },
      create_cerebellar_from_volume = function(...) {
        .cap$captured <- list(...)
        structure(list(), class = "ggseg_atlas")
      }
    )
    wholebrain_run_cerebellar(config, dirs, split, colortable)
    expect_false(is.null(.cap$captured))
    expect_identical(
      sort(.cap$captured$input_lut$label),
      c("lobule_I", "lobule_II")
    )
    expect_null(.cap$captured$smooth_refinements)
  })

  it("passes opts overriding defaults", {
    test_dir <- withr::local_tempdir()
    dirs <- list(base = test_dir)
    colortable <- data.frame(
      idx = 1L,
      label = "lobule_I",
      R = 128L,
      G = 200L,
      B = 50L,
      A = 0L,
      stringsAsFactors = FALSE
    )
    split <- list(cerebellar_labels = "lobule_I")
    config <- list(
      atlas_name = "test",
      verbose = FALSE,
      input_volume = "fake.nii.gz",
      skip_existing = FALSE,
      cleanup = FALSE
    )
    .cap$captured <- NULL
    local_mocked_bindings(
      wholebrain_filter_volume = function(...) {
        invisible("cer_vol.nii.gz")
      },
      create_cerebellar_from_volume = function(...) {
        .cap$captured <- list(...)
        structure(list(), class = "ggseg_atlas")
      }
    )
    wholebrain_run_cerebellar(
      config,
      dirs,
      split,
      colortable,
      opts = list(smooth_refinements = 5L)
    )
    expect_identical(.cap$captured$smooth_refinements, 5L)
  })

  it("prints verbose header", {
    test_dir <- withr::local_tempdir()
    dirs <- list(base = test_dir)
    colortable <- data.frame(
      idx = 1L,
      label = "lobule_I",
      R = 128L,
      G = 200L,
      B = 50L,
      A = 0L,
      stringsAsFactors = FALSE
    )
    split <- list(cerebellar_labels = "lobule_I")
    config <- list(
      atlas_name = "test",
      verbose = TRUE,
      input_volume = "fake.nii.gz",
      skip_existing = FALSE,
      cleanup = FALSE
    )
    local_mocked_bindings(
      wholebrain_filter_volume = function(...) {
        invisible("cer_vol.nii.gz")
      },
      create_cerebellar_from_volume = function(...) {
        structure(list(), class = "ggseg_atlas")
      }
    )
    expect_snapshot(
      result <- wholebrain_run_cerebellar(config, dirs, split, colortable)
    )
    expect_s3_class(result, "ggseg_atlas")
  })
})


describe("create_wholebrain_from_volume step 5 cerebellar", {
  it("runs cerebellar pipeline for step 5", {
    test_dir <- withr::local_tempdir()

    local_mocked_bindings(
      check_fs = function(...) TRUE,
      setup_atlas_dirs = function(...) {
        list(
          base = test_dir,
          snapshots = test_dir,
          processed = test_dir,
          masks = test_dir
        )
      },
      load_or_run_step = function(step, steps, ...) {
        if (step %in% steps) {
          list(run = TRUE, data = list())
        } else {
          list(
            run = FALSE,
            data = list(
              "atlas_data.rds" = tibble(
                hemi = "left",
                region = "lobule_I",
                label = "lh_lobule_I",
                colour = "#00FF00",
                vertices = list(seq_len(10) - 1L),
                source_label = "lobule_I",
                source_idx = 1L
              ),
              "colortable.rds" = data.frame(
                idx = 1L,
                label = "lobule_I",
                R = 0L,
                G = 255L,
                B = 0L,
                A = 0L,
                roi = "0001",
                color = "#00FF00",
                stringsAsFactors = FALSE
              ),
              "label_split.rds" = list(
                cortical_labels = character(),
                subcortical_labels = character(),
                cerebellar_labels = "lobule_I",
                vertex_counts = c(lobule_I = 10L)
              )
            )
          )
        }
      },
      wholebrain_run_cerebellar = function(...) {
        structure(
          list(
            core = data.frame(
              stringsAsFactors = FALSE,
              hemi = NA,
              region = "lobule_I",
              label = "lobule_I"
            )
          ),
          class = "ggseg_atlas"
        )
      },
      log_elapsed = function(...) NULL
    )

    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol_file)

    result <- create_wholebrain_from_volume(
      input_volume = vol_file,
      steps = 5,
      verbose = FALSE,
      cleanup = FALSE
    )

    expect_null(result$cortical)
    expect_null(result$subcortical)
    expect_false(is.null(result$cerebellar))
  })
})


describe("wholebrain_log_summary", {
  it("counts present atlases and reports absent ones as zero", {
    withr::local_options(width = 200)
    subcortical <- stub_atlas(regions = c("thalamus", "putamen"))
    cerebellar <- stub_atlas(regions = "lobule_I", type = "cerebellar")
    white <- stub_atlas(regions = "cerebral white matter")

    expect_snapshot(
      result <- wholebrain_log_summary(
        cortical_atlas = NULL,
        subcortical_atlas = subcortical,
        cerebellar_atlas = cerebellar,
        white_matter_atlas = white,
        start_time = Sys.time()
      )
    )
    expect_null(result)
  })
})


describe("wholebrain_refine_cortical_projection verbose", {
  it("logs progress steps when verbose is enabled", {
    tmp <- withr::local_tempdir()
    surf_dir <- file.path(tmp, "surface_overlays")
    dir.create(surf_dir)
    for (h in c("lh", "rh")) {
      vals <- c(rep(1L, 3), rep(2L, 2), rep(0L, 5))
      RNifti::writeNifti(
        array(vals, dim = c(10, 1, 1)),
        file.path(surf_dir, paste0(h, "_overlay.nii.gz"))
      )
    }
    config <- list(verbose = TRUE, subject = "fsaverage5")
    dirs <- list(base = tmp)
    projection <- list(
      atlas_data = tibble(),
      colortable = data.frame(
        idx = c(1L, 2L),
        label = c("cortex", "thalamus"),
        stringsAsFactors = FALSE
      )
    )
    split <- list(
      subcortical_labels = "thalamus",
      cerebellar_labels = character(),
      cortical_labels = "cortex"
    )
    local_mocked_bindings(
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) overlay,
      overlay_to_atlas_data = function(overlay, hemi_short, ct, ...) {
        tibble(
          hemi = "left",
          region = "cortex",
          label = "lh_cortex",
          colour = "#FF0000",
          vertices = list(which(overlay == 1L) - 1L),
          source_label = "cortex",
          source_idx = 1L
        )
      }
    )
    expect_snapshot(
      result <- wholebrain_refine_cortical_projection(
        config,
        dirs,
        projection,
        split
      )
    )
    expect_true(all(result$atlas_data$source_label == "cortex"))
  })
})


describe("wholebrain_cerebellar_to_suit", {
  cer_config <- function(space) {
    list(verbose = FALSE, cerebellar_space = space)
  }

  it("leaves a volume already in SUIT space alone", {
    dirs <- list(base = withr::local_tempdir())

    expect_identical(
      wholebrain_cerebellar_to_suit("cer.nii.gz", cer_config("suit"), dirs),
      "cer.nii.gz"
    )
  })

  it("does not transform when the config never set a space", {
    dirs <- list(base = withr::local_tempdir())

    expect_identical(
      wholebrain_cerebellar_to_suit("cer.nii.gz", list(verbose = FALSE), dirs),
      "cer.nii.gz"
    )
  })

  it("transforms an MNI volume with the matching deformation field", {
    dirs <- list(base = withr::local_tempdir())
    .cap$captured <- NULL
    .cap$template <- NULL
    # transform_mni_to_suit() forces its own arguments.
    local_mocked_bindings(
      suit_deformation_field = function(template, ...) {
        .cap$template <- template
        "xfm.nii"
      },
      transform_mni_to_suit = function(...) {
        .cap$captured <- list(...)
        invisible(list(...)$output_file)
      }
    )

    out <- wholebrain_cerebellar_to_suit(
      "cer.nii.gz",
      cer_config("MNI152NLin6AsymC"),
      dirs
    )

    expect_identical(.cap$template, "MNI152NLin6AsymC")
    expect_identical(.cap$captured$deformation_field, "xfm.nii")
    expect_identical(.cap$captured$input_volume, "cer.nii.gz")
    expect_identical(out, .cap$captured$output_file)
    expect_match(out, "cerebellar_volume_suit\\.nii\\.gz$")
  })

  it("resamples a label volume by nearest neighbour, never by blending", {
    dirs <- list(base = withr::local_tempdir())
    .cap$captured <- NULL
    local_mocked_bindings(
      suit_deformation_field = function(...) "xfm.nii",
      transform_mni_to_suit = function(...) {
        .cap$captured <- list(...)
        invisible(list(...)$output_file)
      }
    )

    wholebrain_cerebellar_to_suit(
      "cer.nii.gz",
      cer_config("MNI152NLin2009cSymC"),
      dirs
    )

    expect_identical(.cap$captured$interpolation, "nearest")
  })

  it("says which space it is assuming when verbose", {
    dirs <- list(base = withr::local_tempdir())

    expect_message(
      wholebrain_cerebellar_to_suit(
        "cer.nii.gz",
        list(verbose = TRUE, cerebellar_space = "suit"),
        dirs
      ),
      "already in SUIT space"
    )
  })
})

describe("wholebrain_run_cerebellar space handling", {
  it("hands the transformed volume to create_cerebellar_from_volume", {
    test_dir <- withr::local_tempdir()
    dirs <- list(
      base = test_dir,
      snapshots = test_dir,
      processed = test_dir,
      masks = test_dir
    )
    colortable <- data.frame(
      idx = 2L,
      label = "lobule_I",
      R = 128L,
      G = 200L,
      B = 50L,
      A = 0L,
      stringsAsFactors = FALSE
    )
    split <- list(cerebellar_labels = "lobule_I")
    config <- list(
      atlas_name = "test",
      verbose = FALSE,
      input_volume = "fake.nii.gz",
      skip_existing = FALSE,
      cleanup = FALSE,
      cerebellar_space = "MNI152NLin6AsymC"
    )
    .cap$captured <- NULL
    local_mocked_bindings(
      wholebrain_filter_volume = function(...) {
        invisible("cer_vol.nii.gz")
      },
      wholebrain_cerebellar_to_suit = function(...) "cer_vol_suit.nii.gz",
      create_cerebellar_from_volume = function(...) {
        .cap$captured <- list(...)
        structure(list(), class = "ggseg_atlas")
      }
    )

    wholebrain_run_cerebellar(config, dirs, split, colortable)

    expect_identical(.cap$captured$input_volume, "cer_vol_suit.nii.gz")
  })
})

describe("wholebrain_filter_volume orientation", {
  it("reorients non-RAS output to RAS", {
    vol <- array(0L, dim = c(5, 5, 5))
    vol[1, 1, 1] <- 1L
    nii <- RNifti::asNifti(vol)
    m <- diag(c(-1, 1, 1, 1))
    m[1, 4] <- 4
    RNifti::sform(nii) <- structure(m, code = 2L)
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(nii, vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    wholebrain_filter_volume(
      input_volume = vol_file,
      keep_idx = 1L,
      output_file = out_file
    )

    out <- RNifti::readNifti(out_file)
    expect_identical(RNifti::orientation(out), "RAS")
    expect_true(1L %in% as.array(out))
  })
})


describe("wholebrain_prepare_subcortical_volume left-high", {
  it("handles a negative x-axis xform and reorients output to RAS", {
    local_no_aseg_ribbon()
    vol <- array(0L, dim = c(6, 3, 3))
    vol[1, 1, 1] <- 10L
    vol[6, 1, 1] <- 20L
    nii <- RNifti::asNifti(vol)
    m <- diag(c(-1, 1, 1, 1))
    m[1, 4] <- 5
    RNifti::sform(nii) <- structure(m, code = 2L)
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(nii, vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = 10L,
      cortical_idx = 20L,
      output_file = out_file
    )

    out <- RNifti::readNifti(out_file)
    expect_identical(RNifti::orientation(out), "RAS")
    arr <- as.array(out)
    expect_true(10L %in% arr)
    expect_true(any(arr %in% c(3L, 42L)))
  })

  it("splits cortex at the 1-based midline voxel", {
    local_no_aseg_ribbon()
    # 5 cortical voxels along x, 3x3 in y/z so read_volume keeps it 3D.
    arr <- array(1000L, dim = c(5, 3, 3))
    nii <- RNifti::asNifti(arr)
    m <- diag(4)
    m[1, 4] <- -2
    RNifti::sform(nii) <- structure(m, code = 2L)
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(nii, vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = integer(0),
      cortical_idx = 1000L,
      output_file = out_file
    )

    arr_out <- as.array(RNifti::readNifti(out_file))
    # Midline is 1-based voxel 3.
    expect_identical(sum(arr_out == 3L), 27L)
    expect_identical(sum(arr_out == 42L), 18L)
  })
})


describe("zero_unlisted_labels", {
  it("zeros ids missing from the lookup table and keeps listed ones", {
    expect_identical(
      zero_unlisted_labels(c(0L, 1L, 45L, 2L), 1:2),
      c(0L, 1L, 0L, 2L)
    )
  })

  it("keeps array dimensions", {
    labels <- array(c(1L, 45L, 2L, 45L), dim = c(2, 2, 1))
    result <- zero_unlisted_labels(labels, 1:2)
    expect_identical(dim(result), c(2L, 2L, 1L))
    expect_identical(sum(result == 0L), 2L)
  })
})


describe("write_projection_volume", {
  labels <- array(c(1L, 45L, 2L, 0L, 45L, 1L, 2L, 2L), dim = c(2, 2, 2))
  expected <- c(1L, 0L, 2L, 0L, 0L, 1L, 2L, 2L)

  it("returns the input and writes nothing when every id is listed", {
    source_dir <- withr::local_tempdir()
    output_dir <- withr::local_tempdir()
    listed <- zero_unlisted_labels(labels, 1:2)
    nifti_file <- file.path(source_dir, "labels.nii.gz")
    RNifti::writeNifti(RNifti::asNifti(listed), nifti_file)
    mgz_file <- file.path(source_dir, "labels.mgz")
    freesurferformats::write.fs.mgh(mgz_file, listed)

    expect_identical(
      write_projection_volume(nifti_file, 1:2, output_dir),
      nifti_file
    )
    expect_identical(
      write_projection_volume(mgz_file, 1:2, output_dir),
      mgz_file
    )
    expect_length(list.files(output_dir), 0L)
  })

  it("writes a NIfTI copy with unlisted ids zeroed and the transform kept", {
    tmp <- withr::local_tempdir()
    source_image <- RNifti::asNifti(labels)
    RNifti::pixdim(source_image) <- c(1.5, 1.5, 1.5)
    source_file <- file.path(tmp, "labels.nii.gz")
    RNifti::writeNifti(source_image, source_file)

    output <- write_projection_volume(source_file, 1:2, tmp)
    result <- RNifti::readNifti(output)

    expect_identical(basename(output), "projection_volume.nii")
    expect_identical(as.integer(result), expected)
    expect_equal(
      RNifti::xform(result),
      RNifti::xform(RNifti::readNifti(source_file)),
      ignore_attr = TRUE
    )
  })

  it("writes an MGZ copy with the voxel-to-world transform kept", {
    tmp <- withr::local_tempdir()
    vox2ras <- matrix(
      c(-1.5, 0, 0, 0, 0, 1.5, 0, 0, 0, 0, 1.5, 0, 90, -126, -72, 1),
      nrow = 4
    )
    source_file <- file.path(tmp, "labels.mgz")
    freesurferformats::write.fs.mgh(
      source_file,
      labels,
      vox2ras_matrix = vox2ras
    )

    output <- write_projection_volume(source_file, 1:2, tmp)
    result <- freesurferformats::read.fs.mgh(output, with_header = TRUE)

    expect_identical(basename(output), "projection_volume.mgh")
    expect_identical(as.integer(result$data), expected)
    expect_equal(
      freesurferformats::mghheader.vox2ras(result$header),
      vox2ras,
      ignore_attr = TRUE
    )
  })

  it("leaves an MGZ without RAS information without it", {
    tmp <- withr::local_tempdir()
    source_file <- file.path(tmp, "labels.mgz")
    freesurferformats::write.fs.mgh(source_file, labels)

    output <- write_projection_volume(source_file, 1:2, tmp)
    result <- freesurferformats::read.fs.mgh(output, with_header = TRUE)

    expect_identical(as.integer(result$data), expected)
    expect_false(freesurferformats::mghheader.is.ras.valid(result$header))
  })

  it("keeps a non-RAS NIfTI orientation and its header codes", {
    tmp <- withr::local_tempdir()
    xform <- structure(
      matrix(
        c(-1.5, 0, 0, 0, 0, 1.5, 0, 0, 0, 0, 1.5, 0, 90, -126, -72, 1),
        nrow = 4
      ),
      code = 4L
    )
    source_image <- RNifti::asNifti(labels)
    RNifti::qform(source_image) <- xform
    RNifti::sform(source_image) <- xform
    source_file <- file.path(tmp, "labels.nii.gz")
    RNifti::writeNifti(source_image, source_file)

    output <- write_projection_volume(source_file, 1:2, tmp)
    source_header <- RNifti::niftiHeader(RNifti::readNifti(source_file))
    result <- RNifti::readNifti(output)
    result_header <- RNifti::niftiHeader(result)

    expect_identical(RNifti::orientation(result), "LAS")
    expect_identical(as.integer(result), expected)
    for (field in c("qform_code", "sform_code", "srow_x", "srow_y", "srow_z")) {
      expect_identical(result_header[[field]], source_header[[field]])
    }
  })
})


describe("wholebrain_project_to_surface unlisted labels", {
  colortable <- data.frame(
    idx = 1:2,
    label = c("a", "b"),
    color = c("#FF0000", "#00FF00"),
    stringsAsFactors = FALSE
  )

  it("projects the lookup-table-only copy of the volume", {
    tmp_dir <- withr::local_tempdir()
    .cap$kept_idx <- NULL
    .cap$projected <- NULL

    local_mocked_bindings(
      write_projection_volume = function(input_volume, keep_idx, output_dir) {
        .cap$kept_idx <- keep_idx
        file.path(output_dir, "projection_volume.nii")
      },
      mri_vol2surf = function(input_file, output_file, ...) {
        .cap$projected <- c(.cap$projected, input_file)
        RNifti::writeNifti(array(c(1L, 2L), dim = c(2, 1, 1)), output_file)
      },
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) overlay
    )

    wholebrain_project_to_surface(
      input_volume = "labels.nii.gz",
      colortable = colortable,
      subject = "fsaverage5",
      projfrac = 0.5,
      projfrac_range = NULL,
      registration = "header",
      output_dir = tmp_dir,
      verbose = FALSE
    )

    expect_identical(.cap$kept_idx, 1:2)
    expect_identical(
      unique(basename(.cap$projected)),
      "projection_volume.nii"
    )
  })

  it("fills vertices carrying unlisted ids from their neighbours", {
    output_dir <- withr::local_tempdir()
    local_fake_fsaverage(
      n_vertices = 4L,
      faces = matrix(c(1L, 2L, 3L, 2L, 3L, 4L), nrow = 2, byrow = TRUE),
      cortex = 0:3
    )
    local_mocked_bindings(
      write_projection_volume = function(input_volume, ...) input_volume
    )
    local_mock_mri_vol2surf(overlay = c(1L, 45L, 1L, 2L))

    result <- wholebrain_project_to_surface(
      input_volume = "labels.nii.gz",
      colortable = colortable,
      subject = "fsaverage5",
      projfrac = 0.5,
      projfrac_range = NULL,
      registration = "header",
      output_dir = output_dir,
      verbose = FALSE
    )

    left <- result[result$hemi == "left", ]
    expect_setequal(unlist(left$vertices), 0:3)
    expect_identical(left$vertices[[which(left$label == "lh_a")]], 0:2)
    expect_false("lh_unknown" %in% left$label)
  })
})


describe("refine_cortical_overlays unlisted labels", {
  it("zeros ids outside the cortical lookup table before refilling", {
    tmp <- withr::local_tempdir()
    surf_dir <- file.path(tmp, "surface_overlays")
    dir.create(surf_dir)
    for (hemi in c("lh", "rh")) {
      RNifti::writeNifti(
        array(c(1L, 2L, 45L, 0L), dim = c(4, 1, 1)),
        file.path(surf_dir, paste0(hemi, "_overlay.nii.gz"))
      )
    }
    .cap$fill_input <- list()
    local_mocked_bindings(
      mask_to_cortex = function(overlay, ...) overlay,
      fill_surface_labels = function(overlay, ...) {
        .cap$fill_input <- c(.cap$fill_input, list(overlay))
        overlay
      }
    )

    wholebrain_refine_cortical_projection(
      config = list(verbose = FALSE, subject = "fsaverage5"),
      dirs = list(base = tmp),
      projection = list(
        atlas_data = tibble(),
        colortable = data.frame(
          idx = 1:2,
          label = c("cortex", "thalamus"),
          stringsAsFactors = FALSE
        )
      ),
      split = list(
        subcortical_labels = "thalamus",
        cerebellar_labels = character(),
        cortical_labels = "cortex"
      )
    )

    expect_length(.cap$fill_input, 2L)
    expect_identical(.cap$fill_input[[1]], c(1L, 0L, 0L, 0L))
  })
})


describe("unknown context through the wholebrain split", {
  atlas_data <- tibble(
    hemi = "left",
    region = c("a", "unknown"),
    label = c("lh_a", "lh_unknown"),
    colour = c("#FF0000", "#BEBEBE"),
    vertices = list(0:99, 100:109),
    source_label = c("a", "unknown"),
    source_idx = c(1L, 0L)
  )
  colortable <- data.frame(
    idx = 1:2,
    label = c("a", "thalamus"),
    type = c("cortical", "subcortical"),
    color = c("#FF0000", "#0000FF"),
    stringsAsFactors = FALSE
  )

  it("is not classified as a region", {
    expect_warning(
      split <- wholebrain_classify_labels(atlas_data, min_vertices = 50L),
      "by surface vertex count"
    )

    expect_false(
      "unknown" %in%
        c(
          split$cortical_labels,
          split$subcortical_labels,
          split$cerebellar_labels
        )
    )
    expect_false("unknown" %in% names(split$vertex_counts))
  })

  it("reaches the cortical inputs when the LUT has a type column", {
    split <- wholebrain_classify_labels(
      atlas_data,
      colortable = colortable,
      min_vertices = 50L
    )

    prep <- wholebrain_cortical_inputs(
      config = list(
        atlas_name = "test",
        verbose = FALSE,
        skip_existing = FALSE
      ),
      dirs = list(base = withr::local_tempdir()),
      projection = list(atlas_data = atlas_data),
      split = split,
      opts = list()
    )

    expect_setequal(prep$data$label, c("lh_a", "lh_unknown"))
  })

  it("ends up as context geometry in the cortical atlas", {
    local_mocked_bindings(
      cortical_build_sf_projected = function(components, ...) {
        mock_context_sf(components$vertices_df$label)
      },
      warn_if_large_atlas = function(...) NULL,
      preview_atlas = function(...) NULL
    )

    atlas <- wholebrain_run_cortical(
      config = list(
        atlas_name = "test",
        verbose = FALSE,
        skip_existing = FALSE
      ),
      dirs = list(base = withr::local_tempdir()),
      projection = list(atlas_data = atlas_data),
      split = list(cortical_labels = "a")
    )

    expect_unknown_is_context(atlas, "lh_unknown")
    expect_identical(atlas_labels(atlas), "lh_a")
  })
})


describe("wholebrain_vol2surf_overlay", {
  forward_to_vol2surf <- function(registration_args) {
    caller <- parent.frame()
    cap <- local_mock_mri_vol2surf(env = caller)

    wholebrain_vol2surf_overlay(
      input_volume = "labels.nii.gz",
      hemi_short = "lh",
      subject = "fsaverage5",
      projfrac = 0.5,
      projfrac_range = NULL,
      registration_args = registration_args,
      surf_dir = withr::local_tempdir(.local_envir = caller),
      verbose = FALSE
    )
    cap
  }

  it("passes a registration through with its source subject", {
    reg_file <- withr::local_tempfile(fileext = ".dat")
    file.create(reg_file)

    cap <- forward_to_vol2surf(resolve_vol2surf_registration(
      reg_file,
      "fsaverage5"
    ))

    expect_identical(cap$args$reg, reg_file)
    expect_identical(cap$args$srcsubject, "fsaverage5")
    expect_null(cap$args$regheader)
  })

  it("passes a header registration through", {
    cap <- forward_to_vol2surf(resolve_vol2surf_registration(
      "header",
      "fsaverage5"
    ))

    expect_null(cap$args$reg)
    expect_null(cap$args$srcsubject)
    expect_identical(cap$args$regheader, "fsaverage5")
  })

  it("keeps labels integer and listed when registering a real volume", {
    skip_if_no_freesurfer()

    vol_file <- test_mgz_file()
    skip_if(!file.exists(vol_file), "Test volume file not found")
    lut_file <- test_lut_file()
    skip_if(!file.exists(lut_file), "Test LUT file not found")
    colortable <- get_lut(lut_file)

    project <- function(registration) {
      wholebrain_vol2surf_overlay(
        input_volume = vol_file,
        hemi_short = "lh",
        subject = "fsaverage5",
        projfrac = 0.5,
        projfrac_range = c(0, 1, 0.1),
        registration_args = resolve_vol2surf_registration(
          registration,
          "fsaverage5"
        ),
        surf_dir = withr::local_tempdir(),
        verbose = FALSE
      )
    }

    overlay <- project("mni152")

    expect_true(all(setdiff(unique(overlay), 0L) %in% colortable$idx))
    expect_false(identical(overlay, project("header")))
  })
})


describe("write_registration_record", {
  it("records the registration the overlays were built with", {
    dir <- withr::local_tempdir()

    write_registration_record(
      dir,
      registration = "mni152",
      subject = "fsaverage5",
      args = list(
        reg = "/opt/freesurfer/average/mni152.register.dat",
        srcsubject = "fsaverage5",
        regheader = NULL
      )
    )
    record <- readLines(file.path(dir, "registration.txt"))

    expect_true(any(grepl("^registration: mni152$", record)))
    expect_true(any(grepl("^srcsubject: fsaverage5$", record)))
    expect_true(any(grepl("mni152.register.dat", record, fixed = TRUE)))
    expect_false(any(grepl("^regheader:", record)))
  })

  it("records a header registration without a source subject", {
    dir <- withr::local_tempdir()

    write_registration_record(
      dir,
      registration = "header",
      subject = "fsaverage5",
      args = list(reg = NULL, srcsubject = NULL, regheader = "fsaverage5")
    )
    record <- readLines(file.path(dir, "registration.txt"))

    expect_true(any(grepl("^registration: header$", record)))
    expect_true(any(grepl("^regheader: fsaverage5$", record)))
    expect_false(any(grepl("^reg:", record)))
  })
})


describe("create_wholebrain_from_volume without FreeSurfer", {
  it("does not need FreeSurfer's transform when it never projects", {
    captured <- new.env()
    local_mocked_bindings(
      fs_dir = function(...) NA_character_,
      have_fs = function(...) FALSE,
      .package = "freesurfer"
    )
    local_mocked_bindings(
      check_fs = function(abort = FALSE) invisible(TRUE),
      wholebrain_project_to_surface = function(...) {
        captured$projected <- TRUE
        dplyr::tibble(
          hemi = character(),
          region = character(),
          label = character(),
          colour = character(),
          vertices = list(),
          source_label = character(),
          source_idx = integer()
        )
      },
      wholebrain_classify_labels = function(...) {
        list(
          cortical_labels = character(),
          subcortical_labels = character(),
          cerebellar_labels = character(),
          vertex_counts = integer()
        )
      }
    )

    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    vol <- RNifti::asNifti(array(1L, dim = c(2, 2, 2)))
    RNifti::qform(vol) <- structure(diag(c(-1, 1, 1, 1)), code = 4L)
    RNifti::writeNifti(vol, vol_file)

    expect_warning(
      result <- create_wholebrain_from_volume(
        input_volume = vol_file,
        output_dir = withr::local_tempdir(),
        steps = 1:2,
        verbose = FALSE
      ),
      "No color lookup table"
    )

    expect_true(captured$projected)
    expect_true("cortical_labels" %in% names(result))
  })
})


describe("wholebrain cortex context on a coarse grid", {
  it("keeps the atlas's own labels when it cannot regrid", {
    arr <- array(1000L, dim = c(12, 5, 5))
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(as_oriented_nifti(arr), vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    # A solid mantle six times the ribbon, one voxel thick.
    left <- right <- array(FALSE, dim = dim(arr))
    left[1, , ] <- TRUE
    right[12, , ] <- TRUE
    local_mocked_bindings(
      aseg_context_volume = function(...) mock_cortex_ribbon(left, right),
      regrid_onto_aseg = function(...) NULL
    )

    wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = integer(0),
      cortical_idx = 1000L,
      silhouette = "aseg",
      output_file = out_file
    )

    result <- as.array(RNifti::readNifti(out_file))
    expect_identical(sum(result %in% c(3L, 42L)), 300L)
    expect_identical(sum(result == 0L), 0L)
  })

  it("writes on the finer grid when it can regrid", {
    arr <- array(1000L, dim = c(12, 5, 5))
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(as_oriented_nifti(arr), vol_file)

    # The grid the regrid moves to: twice as fine, so the ribbon has an
    # interior and the silhouette keeps its sulci.
    fine <- array(1000L, dim = c(24, 10, 10))
    fine_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(as_oriented_nifti(fine), fine_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")

    ribbon_for <- function(dims) {
      left <- right <- array(FALSE, dim = dims)
      left[1, , ] <- TRUE
      right[dims[1], , ] <- TRUE
      mock_cortex_ribbon(left, right)
    }
    local_mocked_bindings(
      aseg_context_volume = function(dims, ...) ribbon_for(dims),
      regrid_onto_aseg = function(...) fine_file
    )

    prepared <- wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = integer(0),
      cortical_idx = 1000L,
      silhouette = "aseg",
      output_file = out_file
    )

    result <- as.array(RNifti::readNifti(out_file))
    expect_identical(dim(result), c(24L, 10L, 10L))
    expect_identical(prepared$context_idx, c(3L, 42L))
  })
})


describe("aseg_fossa_idx", {
  it("is cerebellar cortex and brain stem, not cerebellar white matter", {
    expect_identical(
      aseg_fossa_idx(),
      c(cerebellum_left = 8L, cerebellum_right = 47L, brainstem = 16L)
    )
    # 7 and 46 fill the cerebellum into a solid lump that merges with the
    # occipital lobe; without them it stays a foliated shell.
    expect_false(any(c(7L, 46L) %in% aseg_fossa_idx()))
  })

  it("is part of the context volume alongside the cortical ribbon", {
    expect_identical(
      aseg_context_idx(),
      c(aseg_cortex_idx(), aseg_fossa_idx())
    )
  })
})


describe("posterior fossa context", {
  fossa_volume <- function(structure_slice = NULL) {
    arr <- array(1000L, dim = c(12, 5, 5))
    if (!is.null(structure_slice)) {
      arr[structure_slice, , ] <- 10L
    }
    arr
  }

  # Cortex three voxels thick on the outer x-slices, so the grid can carry
  # it, with cerebellum and brain stem in the middle.
  fossa_aseg <- function(dims = c(12, 5, 5)) {
    aseg <- array(0L, dim = dims)
    aseg[1:3, , ] <- 3L
    aseg[10:12, , ] <- 42L
    aseg[5, , ] <- 8L
    aseg[6, , ] <- 16L
    aseg
  }

  write_context <- function(arr, aseg, env = parent.frame()) {
    vol_file <- withr::local_tempfile(fileext = ".nii.gz", .local_envir = env)
    RNifti::writeNifti(as_oriented_nifti(arr), vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz", .local_envir = env)
    local_mocked_bindings(
      aseg_context_volume = function(...) aseg,
      .env = env
    )
    wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = 10L,
      cortical_idx = 1000L,
      silhouette = "aseg",
      output_file = out_file,
      target_idx = 101L
    )
    as.array(RNifti::readNifti(out_file))
  }

  it("fills the fossa behind a solid mantle", {
    result <- write_context(fossa_volume(), fossa_aseg())

    expect_identical(sum(result == 8L), 25L)
    expect_identical(sum(result == 16L), 25L)
    expect_identical(sum(result == 3L), 75L)
    expect_identical(sum(result == 42L), 75L)
  })

  it("fills the fossa even when the atlas keeps its own cortical ribbon", {
    # Cortex on three x-slices only: a ribbon, not a mantle.
    arr <- array(0L, dim = c(12, 5, 5))
    arr[1:3, , ] <- 1000L
    result <- write_context(arr, fossa_aseg())

    expect_identical(sum(result == 8L), 25L)
    expect_identical(sum(result == 16L), 25L)
    # The atlas's own cortical slices, split at the midline.
    expect_identical(sum(result %in% c(3L, 42L)), 75L)
  })

  it("never writes fossa context over a structure", {
    result <- write_context(fossa_volume(structure_slice = 5), fossa_aseg())

    # The whole x = 5 slice is a structure, so the cerebellum there is not
    # drawn over it.
    expect_identical(sum(result == 101L), 25L)
    expect_identical(sum(result == 8L), 0L)
    expect_identical(sum(result == 16L), 25L)
  })

  it("is skipped entirely when no aseg can be had", {
    arr <- fossa_volume()
    vol_file <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(as_oriented_nifti(arr), vol_file)
    out_file <- withr::local_tempfile(fileext = ".nii.gz")
    local_no_aseg_ribbon()

    wholebrain_prepare_subcortical_volume(
      input_volume = vol_file,
      subcortical_idx = integer(0),
      cortical_idx = 1000L,
      silhouette = "aseg",
      output_file = out_file
    )

    result <- as.array(RNifti::readNifti(out_file))
    expect_identical(sum(result %in% aseg_fossa_idx()), 0L)
  })
})


describe("create_wholebrain_from_volume argument groups", {
  # The retired arguments are only observable at the point the pipeline is
  # handed them, so stop there rather than building an atlas.
  capture_setup <- function(args) {
    seen <- NULL
    local_mocked_bindings(
      wholebrain_setup = function(...) list(config = list(...), dirs = NULL),
      wholebrain_run_pipeline = function(setup, opts, force_type, start_time) {
        list(config = setup$config, opts = opts, force_type = force_type)
      }
    )
    do.call(
      create_wholebrain_from_volume,
      c(list(input_volume = "v.nii"), args)
    )
  }

  # Four wires reach step 6 from the public signature, and each can be cut
  # without any mocked unit test noticing: the force_type route, the opts
  # list, the step ceiling, and the step list itself.
  it("records one anatomical space on every atlas the volume produces", {
    seen <- capture_setup(list(anatomical_space = "mni152"))

    expect_identical(seen$config$anatomical_space, "mni152")
  })

  it("accepts white_matter in force_type", {
    seen <- capture_setup(list(
      force_type = list(white_matter = "Left-Cerebral-White-Matter")
    ))

    expect_identical(
      seen$force_type$white_matter,
      "Left-Cerebral-White-Matter"
    )
  })

  it("carries white_matter_opts through to the white matter pipeline", {
    seen <- capture_setup(list(white_matter_opts = list(decimate = 0.25)))

    expect_identical(seen$opts$white_matter$decimate, 0.25)
  })

  # `steps` is resolved inside validate_wholebrain_config(), which the mock
  # above skips, so the step ceiling is pinned there instead.
  it("resolves the steps a white matter build needs", {
    vol <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(vol)
    local_mocked_bindings(check_fs = function(...) TRUE)

    resolve <- function(steps) {
      validate_wholebrain_config(
        input_volume = vol,
        input_lut = NULL,
        atlas_name = "t",
        output_dir = withr::local_tempdir(),
        projfrac = 0.5,
        projfrac_range = c(0, 1, 0.1),
        subject = "fsaverage5",
        registration = "header",
        min_vertices = 50L,
        verbose = FALSE,
        cleanup = FALSE,
        skip_existing = FALSE,
        steps = steps
      )$steps
    }

    expect_true(6L %in% resolve(NULL))
    expect_identical(resolve(1:6), 1:6)
  })

  it("fills projection_opts out with its defaults", {
    seen <- capture_setup(list())

    expect_identical(seen$config$subject, "fsaverage5")
    expect_identical(seen$config$projfrac, 0.5)
    expect_identical(seen$config$min_vertices, 50L)
  })

  it("takes projection settings from projection_opts", {
    seen <- capture_setup(list(
      projection_opts = list(projfrac = 0.7, subject = "fsaverage6")
    ))

    expect_identical(seen$config$projfrac, 0.7)
    expect_identical(seen$config$subject, "fsaverage6")
    # untouched entries keep their defaults
    expect_identical(seen$config$min_vertices, 50L)
  })

  it("routes the force_type list to the pipeline", {
    seen <- capture_setup(list(
      force_type = list(cortical = c("a", "b"), subcortical = "c")
    ))

    expect_identical(seen$force_type$cortical, c("a", "b"))
    expect_identical(seen$force_type$subcortical, "c")
    expect_null(seen$force_type$cerebellar)
  })

  it("takes the old `labels` spelling, with a warning", {
    spec <- list(cortical = c("a", "b"), subcortical = "c")
    # `class =` is load-bearing: expect_no_warning() misses lifecycle.
    expect_warning(
      old <- capture_setup(list(labels = spec)),
      class = "lifecycle_warning_deprecated"
    )
    expect_no_warning(
      new <- capture_setup(list(force_type = spec)),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(old$force_type, new$force_type)
    expect_identical(old$force_type$cortical, c("a", "b"))
  })

  it("refuses both spellings at once", {
    expect_error(
      capture_setup(list(force_type = list(cortical = "a"), labels = list())),
      "not both"
    )
  })

  it("rejects the retired flat arguments the lists replaced", {
    for (arg in c(
      "cortical_labels",
      "subcortical_labels",
      "cerebellar_labels",
      "projfrac",
      "projfrac_range",
      "subject",
      "registration",
      "min_vertices",
      "regheader"
    )) {
      expect_error(
        capture_setup(stats::setNames(list("x"), arg)),
        "`...` must be empty",
        info = arg
      )
    }
  })

  it("rejects an unknown projection_opts entry by name", {
    expect_error(
      capture_setup(list(projection_opts = list(nope = 1))),
      "Unknown .*projection_opts.* entr"
    )
  })

  it("says which list a sub-pipeline option belongs in", {
    expect_error(
      capture_setup(list(decimate = 0.5)),
      "subcortical_opts"
    )
  })

  it("defaults the cortical backdrop to the atlas's own geometry", {
    seen <- capture_setup(list())

    expect_identical(seen$config$context$silhouette, "atlas")
    # fsaverage5 ships with FreeSurfer, so the opt-in needs no download.
    expect_identical(seen$config$context$subject, "fsaverage5")
  })

  it("takes the aseg silhouette from context_opts", {
    seen <- capture_setup(list(
      context_opts = list(silhouette = "aseg", subject = "cvs_avg35_inMNI152")
    ))

    expect_identical(seen$config$context$silhouette, "aseg")
    expect_identical(seen$config$context$subject, "cvs_avg35_inMNI152")
  })

  it("rejects an unknown context_opts entry by name", {
    expect_error(
      capture_setup(list(context_opts = list(ribbon = TRUE))),
      "Unknown .*context_opts.* entr"
    )
  })

  it("defaults cerebellar_space to suit", {
    seen <- capture_setup(list())

    expect_identical(
      match.arg(seen$config$cerebellar_space, WHOLEBRAIN_CEREBELLAR_SPACES),
      "suit"
    )
  })

  it("takes cerebellar_space from its own argument", {
    seen <- capture_setup(list(cerebellar_space = "MNI152NLin6AsymC"))

    expect_identical(seen$config$cerebellar_space, "MNI152NLin6AsymC")
    # and is not forwarded to the cerebellar builder, which has no such argument
    expect_false("cerebellar_space" %in% names(seen$opts$cerebellar))
  })

  it("still takes a deprecated cerebellar_space from cerebellar_opts", {
    expect_warning(
      seen <- capture_setup(list(
        cerebellar_opts = list(cerebellar_space = "MNI152NLin6AsymC")
      )),
      class = "lifecycle_warning_deprecated"
    )

    expect_identical(seen$config$cerebellar_space, "MNI152NLin6AsymC")
    expect_false("cerebellar_space" %in% names(seen$opts$cerebellar))
  })

  it("errors, without warning, when both routes are used", {
    expect_no_warning(
      expect_error(
        capture_setup(list(
          cerebellar_space = "MNI152NLin6AsymC",
          cerebellar_opts = list(cerebellar_space = "suit")
        )),
        "not both"
      )
    )
  })
})


describe("wholebrain label stamping", {
  write_vol <- function(arr) {
    path <- withr::local_tempfile(
      fileext = ".nii.gz",
      .local_envir = parent.frame()
    )
    RNifti::writeNifti(RNifti::asNifti(arr), path)
    path
  }

  it("keeps only the cerebellar labels, each as its own value", {
    arr <- array(0L, dim = c(4, 4, 2))
    arr[1, 1, 1] <- 7L
    arr[2, 2, 1] <- 8L
    arr[3, 3, 1] <- 17L

    out <- withr::local_tempfile(fileext = ".nii.gz")
    wholebrain_filter_volume(
      write_vol(arr),
      keep_idx = c(7L, 8L),
      output_file = out
    )

    got <- as.array(RNifti::readNifti(out))
    expect_identical(sum(got == 7L), 1L)
    expect_identical(sum(got == 8L), 1L)
    expect_identical(sum(got == 17L), 0L)
  })

  it("remaps each subcortical label onto its target index", {
    arr <- array(0L, dim = c(4, 4, 2))
    arr[1, 1, 1] <- 10L
    arr[2, 2, 1] <- 11L
    arr[3, 3, 1] <- 99L

    local_mocked_bindings(
      wholebrain_write_cortex_context = function(result, ...) result
    )

    out <- withr::local_tempfile(fileext = ".nii.gz")
    wholebrain_prepare_subcortical_volume(
      write_vol(arr),
      subcortical_idx = c(10L, 11L),
      cortical_idx = integer(0),
      output_file = out,
      target_idx = c(500L, 501L),
      verbose = 0
    )

    got <- as.array(RNifti::readNifti(out))
    expect_identical(sum(got == 500L), 1L)
    expect_identical(sum(got == 501L), 1L)
    # A label absent from subcortical_idx is dropped, not carried through.
    expect_identical(sum(got == 99L), 0L)
  })
})


describe("sub_pipeline_lut", {
  it("carries the author's context declaration to the sub-pipeline", {
    ct <- data.frame(
      idx = c(10L, 3L),
      label = c("Left-Thalamus", "mantle"),
      R = 1L,
      G = 1L,
      B = 1L,
      A = 0L,
      context = c(NA, "cortex")
    )

    out <- sub_pipeline_lut(ct)

    expect_true("context" %in% names(out))
    expect_identical(split_lut_context(out)$context$label, "mantle")
    expect_identical(split_lut_context(out)$regions$label, "Left-Thalamus")
  })

  miccai_style <- function() {
    data.frame(
      stringsAsFactors = FALSE,
      idx = c(23L, 30L),
      label = c("Right Accumbens Area", "Left Basal Forebrain"),
      R = c(219L, 100L),
      G = c(157L, 120L),
      B = c(133L, 140L),
      A = c(0L, 0L)
    )
  }

  it("hands over a label with spaces and its colours as they are", {
    # A LUT file cannot hold these labels; a data frame can, and the
    # subcortical pipeline sanitises them itself when it loads the table.
    expect_identical(sub_pipeline_lut(miccai_style()), miccai_style())
  })

  it("carries the author's display names to the sub-pipeline", {
    # lut_display() falls back to a mechanical name when the column is absent.
    ct <- miccai_style()
    ct$display <- c("Right accumbens area", "Left basal forebrain")

    handed_over <- sub_pipeline_lut(ct)

    expect_true("display" %in% names(handed_over))
    expect_identical(handed_over$display, ct$display)
    expect_identical(
      lut_display(handed_over[1, ], "fallback"),
      "Right accumbens area"
    )
  })

  it("still derives a display when the author declared none", {
    expect_identical(
      lut_display(sub_pipeline_lut(miccai_style())[1, ], "fallback"),
      "Fallback"
    )
  })

  it("carries a declared hemisphere and nothing else the pipeline added", {
    ct <- miccai_style()
    ct$hemi <- c("right", "left")
    ct$type <- lut_types()[2]
    ct$source_idx <- ct$idx

    handed_over <- sub_pipeline_lut(ct)

    expect_identical(handed_over$hemi, ct$hemi)
    expect_named(handed_over, c(names(miccai_style()), "hemi"))
  })
})


describe("report_projection_losses", {
  one_sided <- function() {
    tibble(
      hemi = c("left", "left", "right", "right", "left", "right"),
      source_label = c(
        "Region_174",
        "Region_002",
        "Region_174",
        "Region_003",
        "Region_004",
        "unknown"
      ),
      vertices = list(1:826, 1:500, 1:30, 1:410, 1:390, 1:9)
    )
  }
  declared <- function() {
    data.frame(
      stringsAsFactors = FALSE,
      label = c(
        "Region_101",
        "Region_174",
        "Region_002",
        "Region_003",
        "Region_004"
      )
    )
  }

  it("names what the projection dropped and what it split in two", {
    # Both losses at once, which is what a real run hits: Shen declares 214
    # cortical parcels, 12 reach no vertex, and one lands on both surfaces.
    expect_snapshot(
      report_projection_losses(declared(), one_sided())
    )
  })

  it("reports the vertex split so the smaller side is recognisable as spill", {
    expect_warning(
      report_projection_losses(
        declared()[declared()$label != "Region_101", , drop = FALSE],
        one_sided()
      ),
      "lh 826 / rh 30"
    )
  })

  it("stays quiet for a table that names each structure once for both", {
    bilateral <- tibble(
      hemi = c("left", "right", "left", "right"),
      source_label = c("bankssts", "bankssts", "cuneus", "cuneus"),
      vertices = list(1:100, 1:98, 1:50, 1:52)
    )

    expect_no_warning(
      report_projection_losses(
        data.frame(stringsAsFactors = FALSE, label = c("bankssts", "cuneus")),
        bilateral
      )
    )
  })

  it("stays quiet when every declared label arrived on one surface", {
    expect_no_warning(
      report_projection_losses(
        data.frame(stringsAsFactors = FALSE, label = c("a", "b")),
        tibble(
          hemi = c("left", "right"),
          source_label = c("a", "b"),
          vertices = list(1:10, 1:12)
        )
      )
    )
  })

  it("does not count the backdrop as a dropped cortical label", {
    # overlay_to_atlas_data() adds an "unknown" row that is in no lookup
    # table; counting it would report a loss on every atlas ever built.
    expect_no_warning(
      report_projection_losses(
        data.frame(stringsAsFactors = FALSE, label = "a"),
        tibble(
          hemi = c("left", "left"),
          source_label = c("a", "unknown"),
          vertices = list(1:10, 1:9)
        )
      )
    )
  })
})


describe("warn_unmatched_overrides", {
  it("names every argument that has an unmatched label, in one warning", {
    expect_snapshot(
      warn_unmatched_overrides(
        list(
          cortical = c("real", "cortical_typo"),
          subcortical = "subcortical_typo",
          cerebellar = c("cerebellar_typo", "another_typo")
        ),
        all_labels = "real"
      )
    )
  })

  it("stays silent when every named label exists", {
    expect_no_warning(
      warn_unmatched_overrides(
        list(cortical = "a", subcortical = "b", cerebellar = NULL),
        all_labels = c("a", "b")
      )
    )
  })

  it("ignores the arguments that were not supplied", {
    expect_no_warning(
      warn_unmatched_overrides(
        list(cortical = NULL, subcortical = NULL, cerebellar = NULL),
        all_labels = character(0)
      )
    )
  })
})


describe("classify_labels_manual", {
  it("returns character(0) per group rather than NULL", {
    # Callers c() these together and take their length; a NULL where a
    # character(0) belongs is a type that works by accident.
    expect_identical(
      classify_labels_manual(c("a", "b"), NULL, NULL, NULL, NULL),
      list(
        cortical = character(0),
        subcortical = character(0),
        cerebellar = character(0),
        white_matter = character(0)
      )
    )
  })

  it("keeps the labels the atlas has and drops the ones it does not", {
    expect_warning(
      result <- classify_labels_manual(
        all_labels = c("a", "b"),
        cortical_labels = c("a", "nope"),
        subcortical_labels = "b",
        cerebellar_labels = NULL
      )
    )

    expect_identical(result$cortical, "a")
    expect_identical(result$subcortical, "b")
    expect_identical(result$cerebellar, character(0))
  })
})


describe("declared cortical hemisphere", {
  ct <- function(label, ...) {
    data.frame(stringsAsFactors = FALSE, idx = 1L, label = label, ...)
  }

  it("confines a parcel to the hemisphere its lookup table declares", {
    # Without this, a parcel whose voxels cross the midline is sampled onto
    # both surfaces and becomes two regions the parcellation never had.
    row <- ct("Region_174", hemi = "left")

    expect_true(label_belongs_to_hemi(row, "Region_174", "left"))
    expect_false(label_belongs_to_hemi(row, "Region_174", "right"))
  })

  it("keeps a parcel that declares nothing on both surfaces", {
    # A table naming each structure once for both hemispheres.
    row <- ct("bankssts")

    expect_true(label_belongs_to_hemi(row, "bankssts", "left"))
    expect_true(label_belongs_to_hemi(row, "bankssts", "right"))
  })

  it("lets the column override what the name says", {
    row <- ct("Left-Thing", hemi = "right")

    expect_false(label_belongs_to_hemi(row, "Left-Thing", "left"))
    expect_true(label_belongs_to_hemi(row, "Left-Thing", "right"))
  })

  it("rejects an unrecognised column value rather than ignoring it", {
    row <- ct("Region_1", hemi = "banana")

    expect_error(
      label_belongs_to_hemi(row, "Region_1", "left"),
      "unrecognised"
    )
  })

  it("reads a hemisphere the label declares in its own name", {
    row <- ct("Left-Thalamus")

    expect_true(label_belongs_to_hemi(row, "Left-Thalamus", "left"))
    expect_false(label_belongs_to_hemi(row, "Left-Thalamus", "right"))
  })

  it("reads FreeSurfer's embedded lh/rh token", {
    # ctx-lh-* is the commonest declared form the volume path sees, and
    # detect_hemi()'s prefix and suffix patterns both miss it.
    expect_false(label_belongs_to_hemi(
      ct("ctx-lh-superiorfrontal"),
      "ctx-lh-superiorfrontal",
      "right"
    ))
    expect_true(label_belongs_to_hemi(
      ct("ctx-rh-precuneus"),
      "ctx-rh-precuneus",
      "right"
    ))
  })

  it("keeps a parcel declared midline or vermis on both surfaces", {
    for (declared in c("midline", "vermis")) {
      row <- ct("Region_1", hemi = declared)
      expect_true(label_belongs_to_hemi(row, "Region_1", "left"))
      expect_true(label_belongs_to_hemi(row, "Region_1", "right"))
    }
  })

  it("does not read a token out of a label that merely contains it", {
    # One bilateral label containing those letters would lose half itself.
    for (label in c("Thalamus", "Cerebellum-Cortex", "bankssts")) {
      expect_true(
        label_belongs_to_hemi(ct(label), label, "right"),
        info = label
      )
    }
  })

  it("drops the wrong-hemisphere row when building the atlas data", {
    # The end the user sees: one lookup table entry, one region, not two.
    colortable <- data.frame(
      stringsAsFactors = FALSE,
      idx = c(1L, 2L),
      label = c("Region_174", "bilateral_thing"),
      hemi = c("left", NA),
      R = 1L,
      G = 2L,
      B = 3L
    )
    overlay <- c(1L, 1L, 2L, 2L, 0L)

    left <- overlay_to_atlas_data(overlay, "lh", colortable)
    right <- overlay_to_atlas_data(overlay, "rh", colortable)

    expect_setequal(left$source_label, c("Region_174", "bilateral_thing"))
    expect_setequal(right$source_label, "bilateral_thing")
  })
})


describe("warn_volume_only_subcortical", {
  it("names labels that were never on the surface to be measured", {
    # Separate from the vertex-count warning: the claims differ.
    expect_warning(
      warn_volume_only_subcortical(c("Brain-Stem", "4th-Ventricle")),
      "Brain-Stem"
    )
  })

  it("says it assumed rather than measured", {
    expect_warning(
      warn_volume_only_subcortical("Brain-Stem"),
      "Assumed subcortical"
    )
  })

  it("stays quiet when every label reached the surface", {
    expect_no_warning(warn_volume_only_subcortical(character(0)))
  })
})


describe("colortable_is_unpainted()", {
  it("is true for a table written with zero colours", {
    ct <- data.frame(idx = 1:3, label = letters[1:3], R = 0L, G = 0L, B = 0L)
    expect_true(colortable_is_unpainted(ct))
  })

  it("is true when every colour is missing", {
    ct <- data.frame(
      idx = 1:3,
      label = letters[1:3],
      R = NA_integer_,
      G = NA_integer_,
      B = NA_integer_
    )
    expect_true(colortable_is_unpainted(ct))
  })

  it("is false when one row among many is black", {
    ct <- data.frame(
      idx = 1:3,
      label = letters[1:3],
      R = c(0L, 120L, 30L),
      G = c(0L, 18L, 200L),
      B = c(0L, 134L, 90L)
    )
    expect_false(colortable_is_unpainted(ct))
  })

  it("is false for a table with no colour columns at all", {
    expect_false(colortable_is_unpainted(data.frame(idx = 1L, label = "a")))
    expect_false(colortable_is_unpainted(NULL))
  })
})


describe("fill_missing_rgb() and the unpainted table", {
  it("leaves a table with no colour anywhere exactly as it is", {
    # Colours are never invented. The atlas says it has no palette and
    # plotting supplies one, knowing which labels are backdrop.
    ct <- data.frame(idx = 1:3, label = letters[1:3], R = 0L, G = 0L, B = 0L)
    out <- fill_missing_rgb(ct)

    expect_identical(out$R, rep(0L, 3))
    expect_identical(out$G, rep(0L, 3))
    expect_identical(out$B, rep(0L, 3))
  })

  it("leaves an all-NA table alone too", {
    ct <- data.frame(
      idx = 1:3,
      label = letters[1:3],
      R = NA_integer_,
      G = NA_integer_,
      B = NA_integer_
    )
    expect_true(all(is.na(fill_missing_rgb(ct)$R)))
  })

  it("fills the gaps in a table that carries some colours", {
    # Here the author chose, so a row left blank is an omission.
    ct <- data.frame(
      idx = 1:3,
      label = letters[1:3],
      R = c(120L, NA, 30L),
      G = c(18L, NA, 200L),
      B = c(134L, NA, 90L)
    )
    expect_message(out <- fill_missing_rgb(ct), "Auto-generating")

    expect_false(any(is.na(out$R)))
    expect_identical(out$R[1], 120L)
  })
})


describe("white matter in a whole-brain volume", {
  lut <- function(type = NULL) {
    out <- data.frame(
      idx = c(2L, 41L, 10L, 1001L),
      label = c("wm_left", "wm_right", "thalamus", "bankssts"),
      stringsAsFactors = FALSE
    )
    if (!is.null(type)) {
      out$type <- type
    }
    out
  }

  # White matter sits directly under the ribbon.
  atlas_data <- function() {
    out <- data.frame(
      source_label = c("wm_left", "wm_right", "thalamus", "bankssts"),
      stringsAsFactors = FALSE
    )
    out$vertices <- list(1:4000, 1:4000, 1:3, 1:900)
    out
  }

  classify <- function(...) {
    wholebrain_classify_labels(
      atlas_data = atlas_data(),
      min_vertices = 50L,
      ...
    )
  }

  it("keeps a declared white-matter label out of all three grey classes", {
    split <- classify(
      colortable = lut(c(
        "white_matter",
        "white_matter",
        "subcortical",
        "cortical"
      ))
    )

    expect_identical(split$white_matter_labels, c("wm_left", "wm_right"))
    expect_identical(split$cortical_labels, "bankssts")
    expect_identical(split$subcortical_labels, "thalamus")
    expect_false(any(c("wm_left", "wm_right") %in% split$cortical_labels))
  })

  it("does not put white matter in the cortical mantle", {
    # White matter is the interior the mantle encloses.
    split <- classify(
      colortable = lut(c(
        "white_matter",
        "white_matter",
        "subcortical",
        "cortical"
      ))
    )

    expect_false(any(split$white_matter_labels %in% split$cortical_labels))
  })

  it("still calls an undeclared white-matter label cortical", {
    # The gap the type exists to close: with no `type` column there is
    # nothing but the vertex count to go on, and white matter wins it.
    expect_warning(
      split <- classify(colortable = lut()),
      "vertex count"
    )

    expect_identical(split$white_matter_labels, character(0))
    expect_true(all(c("wm_left", "wm_right") %in% split$cortical_labels))
  })

  it("says which labels it is leaving undrawn", {
    expect_message(
      classify(
        colortable = lut(
          c("white_matter", "white_matter", "subcortical", "cortical")
        ),
        verbose = TRUE
      ),
      "white matter label"
    )
  })
})

describe("volumes derived from a source keep the source's geometry", {
  # read_volume() drops the affine even for NIfTI.
  source_volume <- test_path("testdata", "volumetric", "aseg.mgz")

  world_x <- function(array, xform, label) {
    idx <- which(array == label, arr.ind = TRUE)
    world <- cbind(idx[, 1] - 1, idx[, 2] - 1, idx[, 3] - 1, 1) %*% t(xform)
    mean(world[, 1])
  }
  source_world_x <- function(label) {
    mgh <- freesurferformats::read.fs.mgh(source_volume, with_header = TRUE)
    world_x(
      mgh$data,
      freesurferformats::mghheader.vox2ras(mgh$header),
      label
    )
  }

  it("puts each structure where the source volume has it", {
    arr <- read_volume(source_volume, reorient = FALSE)
    out <- nifti_with_source_geometry(arr, source_volume, arr)
    expect_equal(
      world_x(as.array(out), RNifti::xform(out), 10),
      source_world_x(10),
      tolerance = 1e-6
    )
  })

  it("keeps left negative and right positive, as the contract wants", {
    arr <- read_volume(source_volume, reorient = FALSE)
    out <- nifti_with_source_geometry(arr, source_volume, arr)
    left <- world_x(as.array(out), RNifti::xform(out), 10)
    right <- world_x(as.array(out), RNifti::xform(out), 49)
    expect_lt(left, 0)
    expect_gt(right, 0)
  })

  it("leaves a reference that already carries geometry alone", {
    # A NIfTI source keeps its own orientation, codes and voxel sizes: only
    # an MGZ read arrives without them.
    tmp <- withr::local_tempfile(fileext = ".nii.gz")
    xform <- structure(
      matrix(
        c(-1.5, 0, 0, 0, 0, 1.5, 0, 0, 0, 0, 1.5, 0, 90, -126, -72, 1),
        nrow = 4
      ),
      code = 4L
    )
    img <- RNifti::asNifti(array(1L, c(4, 4, 4)))
    RNifti::qform(img) <- xform
    RNifti::sform(img) <- xform
    RNifti::writeNifti(img, tmp)
    ref <- read_volume(tmp, reorient = FALSE)
    out <- nifti_with_source_geometry(array(1L, c(4, 4, 4)), tmp, ref)
    for (field in c("qform_code", "sform_code", "srow_x", "srow_y", "srow_z")) {
      expect_identical(
        RNifti::niftiHeader(out)[[field]],
        RNifti::niftiHeader(ref)[[field]],
        label = field
      )
    }
  })

  it("takes the voxel sizes from the source affine", {
    arr <- read_volume(source_volume, reorient = FALSE)
    out <- nifti_with_source_geometry(arr, source_volume, arr)
    v2r <- volume_vox2ras(source_volume)
    expect_equal(
      RNifti::pixdim(out)[1:3],
      sqrt(colSums(v2r[1:3, 1:3]^2)),
      tolerance = 1e-6
    )
  })

  it("gives the affine an xform code", {
    # RNifti treats an affine set without a code as unknown and silently
    # keeps the identity, which is how the first attempt at this fix failed.
    arr <- read_volume(source_volume, reorient = FALSE)
    out <- nifti_with_source_geometry(arr, source_volume, arr)
    expect_gt(attr(RNifti::xform(out), "code"), 0L)
    expect_false(isTRUE(all.equal(
      unname(RNifti::xform(out)[1:3, 1:4]),
      cbind(diag(3), 0)
    )))
  })

  it("keeps world coordinates on a volume that is not 1 mm", {
    # The shipped fixture is 1 mm, which makes pixdim<- a no-op.
    vox2ras <- matrix(
      c(-2, 0, 0, 40, 0, 0, 2, -40, 0, -2, 0, 30, 0, 0, 0, 1),
      nrow = 4,
      byrow = TRUE
    )
    arr <- array(0L, c(40, 30, 25))
    arr[10:12, 10:12, 10:12] <- 10L
    f <- withr::local_tempfile(fileext = ".mgz")
    freesurferformats::write.fs.mgh(f, arr, vox2ras_matrix = vox2ras)

    out <- nifti_with_source_geometry(arr, f, arr)
    expect_equal(
      world_x(as.array(out), RNifti::xform(out), 10),
      world_x(arr, vox2ras, 10),
      tolerance = 1e-6
    )
    expect_equal(RNifti::pixdim(out)[1:3], c(2, 2, 2), tolerance = 1e-6)
  })

  it("refuses to write a volume whose affine it cannot read", {
    local_mocked_bindings(volume_vox2ras = function(...) NULL)
    expect_error(
      nifti_with_source_geometry(
        array(0L, c(2, 2, 2)),
        source_volume,
        array(0L, c(2, 2, 2))
      ),
      "voxel-to-world affine"
    )
  })

  it("carries the geometry through the subcortical volume it prepares", {
    out_file <- withr::local_tempfile(fileext = ".nii.gz")
    wholebrain_prepare_subcortical_volume(
      input_volume = source_volume,
      subcortical_idx = c(10, 18, 49, 54),
      cortical_idx = integer(),
      output_file = out_file,
      target_idx = c(10, 18, 49, 54),
      silhouette = "atlas",
      verbose = FALSE
    )
    written <- RNifti::readNifti(out_file)
    expect_equal(
      world_x(as.array(written), RNifti::xform(written), 10),
      source_world_x(10),
      tolerance = 1e-6
    )
    expect_lt(world_x(as.array(written), RNifti::xform(written), 10), 0)
    expect_gt(world_x(as.array(written), RNifti::xform(written), 49), 0)
  })
})


describe("wholebrain_run_white_matter", {
  it("sends only the white matter labels to create_white_matter_atlas", {
    test_dir <- withr::local_tempdir()
    dirs <- list(base = test_dir)
    colortable <- data.frame(
      idx = c(1L, 2L, 12L),
      label = c("cortex_a", "Left_WM", "Right_WM"),
      R = c(255L, 245L, 245L),
      G = c(0L, 245L, 245L),
      B = c(0L, 245L, 245L),
      A = c(255L, 255L, 255L),
      stringsAsFactors = FALSE
    )
    split <- list(
      white_matter_labels = c("Left_WM", "Right_WM"),
      cortical_labels = "cortex_a",
      context_labels = character(0)
    )
    config <- list(
      atlas_name = "test",
      verbose = FALSE,
      input_volume = "fake.nii.gz",
      skip_existing = FALSE,
      cleanup = FALSE,
      min_coverage = NULL,
      context = list(silhouette = "cortex", subject = NULL)
    )
    .cap$captured <- NULL
    prep_args <- NULL
    local_mocked_bindings(
      wholebrain_prepare_subcortical_volume = function(...) {
        prep_args <<- list(...)
        list(context_idx = 3L)
      },
      create_white_matter_atlas = function(...) {
        .cap$captured <- list(...)
        structure(list(), class = "ggseg_atlas")
      }
    )
    wholebrain_run_white_matter(
      config,
      dirs,
      split,
      colortable,
      opts = list(decimate = 0.25)
    )

    expect_identical(.cap$captured$decimate, 0.25)
    lut <- .cap$captured$input_lut
    # "only": the cortical label must not leak in as a parcel. The context row
    # declare_wholebrain_context() adds is the one legitimate extra.
    expect_setequal(
      lut$label[is.na(lut$context)],
      c("Left_WM", "Right_WM")
    )
    # The cortical labels become the brain outline drawn behind it, and that
    # outline is declared as context rather than shipped as a parcel.
    expect_identical(prep_args$cortical_idx, 1L)
    expect_identical(sort(prep_args$subcortical_idx), c(2L, 12L))
    expect_true(3L %in% lut$idx)
    expect_false(any(is.na(lut$context[lut$idx == 3L])))
    # Step 6 must draw the backdrop step 4 draws, from the same options.
    expect_identical(prep_args$silhouette, "cortex")
    expect_null(prep_args$cortex_subject)
    expect_identical(.cap$captured$atlas_name, "test_white_matter")
  })
})


describe("wholebrain_run_white_matter reserved indices", {
  it("reindexes a white matter label off the brain outline's values", {
    withr::local_options(width = 200)
    test_dir <- withr::local_tempdir()
    # FreeSurfer puts cerebellar white matter at 7 and 46, both reserved for
    # the silhouette, so this is the ordinary case rather than a contrived one.
    colortable <- data.frame(
      idx = c(1L, 7L, 46L),
      label = c("cortex_a", "Left_Cerebellum_WM", "Right_Cerebellum_WM"),
      R = c(255L, 245L, 245L),
      G = c(0L, 245L, 245L),
      B = c(0L, 245L, 245L),
      A = c(255L, 255L, 255L),
      stringsAsFactors = FALSE
    )
    split <- list(
      white_matter_labels = c("Left_Cerebellum_WM", "Right_Cerebellum_WM"),
      cortical_labels = "cortex_a",
      context_labels = character(0)
    )
    config <- list(
      atlas_name = "test",
      verbose = TRUE,
      input_volume = "fake.nii.gz",
      skip_existing = FALSE,
      cleanup = FALSE,
      min_coverage = NULL,
      anatomical_space = NULL,
      context = list(silhouette = "cortex", subject = NULL)
    )
    prep_args <- NULL
    local_mocked_bindings(
      wholebrain_prepare_subcortical_volume = function(...) {
        prep_args <<- list(...)
        list(context_idx = integer(0))
      },
      create_white_matter_atlas = function(...) {
        structure(list(), class = "ggseg_atlas")
      }
    )

    # The report must name white matter, not "subcortical".
    expect_snapshot(
      invisible(wholebrain_run_white_matter(
        config,
        list(base = test_dir),
        split,
        colortable
      ))
    )
    # The volume still reads the original indices; only the atlas moves.
    expect_identical(sort(prep_args$subcortical_idx), c(7L, 46L))
    expect_false(any(prep_args$target_idx %in% c(7L, 46L)))
  })
})


describe("wholebrain_run_pipeline opts forwarding", {
  it("hands each validated opts list to the step that uses it", {
    seen <- NULL
    local_mocked_bindings(
      wholebrain_resolve_projection = function(...) list(colortable = NULL),
      wholebrain_resolve_split = function(...) {
        list(
          cortical_labels = character(0),
          subcortical_labels = character(0),
          cerebellar_labels = character(0),
          white_matter_labels = character(0)
        )
      },
      wholebrain_build_atlases = function(...) {
        seen <<- list(...)
        list(
          cortical = NULL,
          subcortical = NULL,
          cerebellar = NULL,
          white_matter = NULL
        )
      },
      wholebrain_finalize = function(...) invisible(NULL)
    )

    wholebrain_run_pipeline(
      setup = list(config = list(steps = 1:6, verbose = FALSE), dirs = NULL),
      opts = list(
        cortical = list(views = "lateral"),
        subcortical = list(decimate = 0.4),
        cerebellar = list(decimate = 0.3),
        white_matter = list(decimate = 0.25)
      ),
      force_type = list(),
      start_time = Sys.time()
    )

    expect_identical(seen$white_matter_opts, list(decimate = 0.25))
    expect_identical(seen$subcortical_opts, list(decimate = 0.4))
  })
})


describe("wholebrain_run_white_matter verbose logging", {
  it("announces the step like every other pipeline does", {
    withr::local_options(width = 200)
    test_dir <- withr::local_tempdir()
    colortable <- data.frame(
      idx = c(1L, 2L),
      label = c("cortex_a", "Left_WM"),
      R = c(255L, 245L),
      G = c(0L, 245L),
      B = c(0L, 245L),
      A = c(255L, 255L),
      stringsAsFactors = FALSE
    )
    split <- list(
      white_matter_labels = "Left_WM",
      cortical_labels = "cortex_a",
      context_labels = character(0)
    )
    config <- list(
      atlas_name = "test",
      verbose = TRUE,
      input_volume = "fake.nii.gz",
      skip_existing = FALSE,
      cleanup = FALSE,
      min_coverage = NULL,
      context = list(silhouette = "cortex", subject = NULL)
    )
    local_mocked_bindings(
      wholebrain_prepare_subcortical_volume = function(...) {
        list(context_idx = integer(0))
      },
      create_white_matter_atlas = function(...) {
        structure(list(), class = "ggseg_atlas")
      }
    )

    expect_snapshot(
      invisible(wholebrain_run_white_matter(
        config,
        list(base = test_dir),
        split,
        colortable
      ))
    )
  })
})


describe("wholebrain_build_atlases white matter step", {
  it("runs step 6 and returns the atlas in $white_matter", {
    config <- list(steps = 1:6)
    split <- list(
      cortical_labels = character(0),
      subcortical_labels = character(0),
      cerebellar_labels = character(0),
      white_matter_labels = "Left_WM"
    )
    local_mocked_bindings(
      wholebrain_run_white_matter = function(..., opts) {
        structure(list(tag = "wm", opts = opts), class = "ggseg_atlas")
      }
    )
    result <- wholebrain_build_atlases(
      config,
      dirs = list(base = "."),
      projection = list(colortable = NULL),
      split = split,
      cortical_opts = list(),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list(decimate = 0.25)
    )
    expect_identical(result$white_matter$tag, "wm")
    # The validated list must reach the step, not a fresh empty one.
    expect_identical(result$white_matter$opts$decimate, 0.25)
  })

  it("leaves $white_matter NULL when step 6 is not requested", {
    config <- list(steps = 1:5)
    split <- list(
      cortical_labels = character(0),
      subcortical_labels = character(0),
      cerebellar_labels = character(0),
      white_matter_labels = "Left_WM"
    )
    local_mocked_bindings(
      wholebrain_run_white_matter = function(...) {
        stop("step 6 must not run")
      }
    )
    result <- wholebrain_build_atlases(
      config,
      dirs = list(base = "."),
      projection = list(colortable = NULL),
      split = split,
      cortical_opts = list(),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list()
    )
    expect_null(result$white_matter)
  })

  it("leaves $white_matter NULL when no label is white matter", {
    config <- list(steps = 1:6)
    split <- list(
      cortical_labels = character(0),
      subcortical_labels = character(0),
      cerebellar_labels = character(0),
      white_matter_labels = character(0)
    )
    local_mocked_bindings(
      wholebrain_run_white_matter = function(...) {
        stop("step 6 must not run")
      }
    )
    result <- wholebrain_build_atlases(
      config,
      dirs = list(base = "."),
      projection = list(colortable = NULL),
      split = split,
      cortical_opts = list(),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list()
    )
    expect_null(result$white_matter)
  })
})


describe("force_type white_matter override", {
  it("routes a named label to white matter ahead of the type column", {
    prep <- list(all_labels = c("a", "b"))
    colortable <- data.frame(
      label = c("a", "b"),
      type = c("cortical", "cortical"),
      stringsAsFactors = FALSE
    )
    assigned <- classify_labels_assign(
      prep,
      colortable,
      cortical_labels = NULL,
      subcortical_labels = NULL,
      cerebellar_labels = NULL,
      white_matter_labels = "b"
    )
    expect_identical(assigned$white_matter, "b")
    expect_false("b" %in% assigned$cortical)
  })
})


describe("wholebrain_run_cortical cache key", {
  # The helper tests prove the signature covers whatever it is handed; this
  # proves the step hands it anything at all.
  it("keys the cortical step on the projected data", {
    seen <- NULL
    local_mocked_bindings(
      wholebrain_cortical_inputs = function(...) {
        list(
          config = list(verbose = FALSE),
          dirs = list(base = "."),
          name = "wb",
          data = data.frame(
            hemi = "left",
            label = "lh_r",
            stringsAsFactors = FALSE
          )
        )
      },
      cortical_read_data = function(..., inputs = NULL) {
        seen <<- inputs
        stop("stop here: the key is all this test is about")
      }
    )

    try(
      wholebrain_run_cortical(
        list(verbose = FALSE),
        list(base = "."),
        projection = NULL,
        split = list(cortical_labels = "r")
      ),
      silent = TRUE
    )

    expect_false(is.null(seen))
    expect_identical(seen$label, "lh_r")
  })
})


# Hippocampal step ----

wholebrain_hipp_config <- function(steps, dir, volume = "wb.nii.gz") {
  list(
    steps = steps,
    verbose = FALSE,
    input_volume = volume,
    atlas_name = "wb",
    skip_existing = FALSE,
    min_coverage = NULL,
    context = list(silhouette = "atlas", subject = "fsaverage5"),
    anatomical_space = NULL
  )
}

wholebrain_hipp_colortable <- function() {
  data.frame(
    idx = 1:2,
    label = c("CA1", "cortex"),
    R = c(255L, 0L),
    G = c(0L, 255L),
    B = 0L,
    A = 0L,
    context = c(FALSE, TRUE),
    stringsAsFactors = FALSE
  )
}

empty_split <- function() {
  list(
    cortical_labels = character(),
    subcortical_labels = character(),
    cerebellar_labels = character(),
    white_matter_labels = character(),
    context_labels = character()
  )
}


describe("the wholebrain hippocampal step", {
  it("is skipped when no template is named", {
    dir <- withr::local_tempdir()
    called <- FALSE
    local_mocked_bindings(
      wholebrain_run_hippocampal = function(...) {
        called <<- TRUE
        "sheet"
      }
    )

    result <- wholebrain_build_atlases(
      config = wholebrain_hipp_config(7L, dir),
      dirs = list(base = dir),
      projection = list(colortable = wholebrain_hipp_colortable()),
      split = empty_split(),
      cortical_opts = list(),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list(),
      hippocampal_opts = list()
    )

    expect_false(called)
    expect_null(result$hippocampal)
    expect_true("hippocampal" %in% names(result))
  })

  it("runs and returns the sheet when a template is named", {
    dir <- withr::local_tempdir()
    local_mocked_bindings(
      wholebrain_run_hippocampal = function(...) "sheet"
    )

    result <- wholebrain_build_atlases(
      config = wholebrain_hipp_config(7L, dir),
      dirs = list(base = dir),
      projection = list(colortable = wholebrain_hipp_colortable()),
      split = empty_split(),
      cortical_opts = list(),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list(),
      hippocampal_opts = list(template = "MNI152NLin6Asym")
    )

    expect_identical(result$hippocampal, "sheet")
  })
})


describe("the hippocampal step is reachable from the public entry point", {
  it("forwards hippocampal_opts all the way from the creator", {
    # Every other step-7 test enters at wholebrain_build_atlases(); nothing
    # proved the creator forwards the option at all.
    dir <- withr::local_tempdir()
    seen <- NULL
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      wholebrain_setup = function(...) {
        list(
          config = wholebrain_hipp_config(1:6, dir),
          dirs = list(base = dir)
        )
      },
      wholebrain_resolve_projection = function(...) {
        list(colortable = wholebrain_hipp_colortable())
      },
      wholebrain_resolve_split = function(...) empty_split(),
      wholebrain_finalize = function(...) invisible(NULL),
      wholebrain_run_hippocampal = function(config, dirs, colortable, opts) {
        seen <<- opts
        "sheet"
      }
    )

    volume <- withr::local_tempfile(fileext = ".nii.gz")
    file.create(volume)

    result <- create_wholebrain_from_volume(
      input_volume = volume,
      hippocampal_opts = list(template = "MNI152NLin6Asym", pattern = "^HIP"),
      verbose = FALSE
    )

    expect_identical(result$hippocampal, "sheet")
    expect_identical(seen$template, "MNI152NLin6Asym")
    expect_identical(seen$pattern, "^HIP")
  })
})


describe("wholebrain_run_hippocampal", {
  it("reads the whole volume, not a filtered copy, and withholds context", {
    dir <- withr::local_tempdir()
    seen <- NULL
    local_mocked_bindings(
      create_hippocampal_from_volume = function(...) {
        seen <<- list(...)
        "sheet"
      }
    )

    out <- wholebrain_run_hippocampal(
      config = wholebrain_hipp_config(7L, dir),
      dirs = list(base = dir),
      colortable = wholebrain_hipp_colortable(),
      opts = list(template = "MNI152NLin6Asym", pattern = "CA")
    )

    expect_identical(out, "sheet")
    expect_identical(seen$input_volume, "wb.nii.gz")
    expect_identical(seen$atlas_name, "wb_hippocampal")
    expect_identical(seen$template, "MNI152NLin6Asym")
    expect_identical(seen$pattern, "CA")
    # The context row stays in the table; the builder is what skips it, so
    # dropping it here would only leave the backdrop unnamed.
    expect_setequal(seen$input_lut$label, c("CA1", "cortex"))
  })
})


describe("hippocampal_opts validation", {
  it("accepts the arguments the builder takes", {
    opts <- validate_wholebrain_opts(
      cortical_opts = list(),
      subcortical_opts = list(),
      cerebellar_opts = list(),
      white_matter_opts = list(),
      hippocampal_opts = list(template = "MNI152NLin6Asym", pattern = "CA")
    )
    expect_identical(opts$hippocampal$template, "MNI152NLin6Asym")
  })

  it("rejects an entry the builder does not take", {
    expect_error(
      validate_wholebrain_opts(
        cortical_opts = list(),
        subcortical_opts = list(),
        cerebellar_opts = list(),
        white_matter_opts = list(),
        hippocampal_opts = list(nonsense = 1)
      ),
      "nonsense"
    )
  })

  it("names the list a misplaced top-level option belongs in", {
    expect_error(
      redirect_sub_pipeline_args("template"),
      "hippocampal_opts"
    )
  })
})


describe("the wholebrain step vocabulary", {
  it("has grown to seven steps", {
    expect_identical(validate_steps(NULL, 7L), 1:7)
    expect_error(validate_steps(8L, 7L), "between 1 and 7")
  })
})


describe("wholebrain_log_summary with a hippocampal sheet", {
  it("names it only when one was built", {
    quiet <- function(atlas) {
      paste(
        cli::cli_fmt(wholebrain_log_summary(
          cortical_atlas = NULL,
          subcortical_atlas = NULL,
          cerebellar_atlas = NULL,
          white_matter_atlas = NULL,
          hippocampal_atlas = atlas,
          start_time = Sys.time()
        )),
        collapse = " "
      )
    }
    local_mocked_bindings(
      n_atlas_regions = function(...) 5L,
      log_elapsed = function(...) invisible(NULL)
    )

    expect_match(quiet(structure(list(), class = "x")), "5 hippocampal")
    expect_no_match(quiet(NULL), "hippocampal")
  })
})


describe("the hippocampal step end to end", {
  it("hands the builder a lookup table it accepts", {
    dir <- withr::local_tempdir()
    volume <- local_hippocampal_volume(split_front_back)
    colortable <- data.frame(
      idx = 1:2,
      label = c("anterior", "posterior"),
      R = c(255L, 0L),
      G = c(0L, 255L),
      B = 0L,
      A = 0L,
      stringsAsFactors = FALSE
    )

    atlas <- wholebrain_run_hippocampal(
      config = wholebrain_hipp_config(7L, dir, volume = volume),
      dirs = list(base = dir),
      colortable = colortable,
      opts = list(template = "MNI152NLin2009cAsym")
    )

    expect_s3_class(atlas, "hippocampal_atlas")
    expect_identical(ggseg.formats::atlas_name(atlas), "wb_hippocampal")
    expect_setequal(ggseg.formats::atlas_hemi(atlas), c("left", "right"))
    expect_setequal(
      ggseg.formats::atlas_labels(atlas),
      c(
        "left_anterior",
        "left_posterior",
        "right_anterior",
        "right_posterior"
      )
    )
    expect_setequal(
      unname(ggseg.formats::atlas_palette(atlas)),
      c("#FF0000", "#00FF00")
    )
  })
})
