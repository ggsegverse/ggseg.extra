describe("detect_hemi", {
  it("returns the default for non-scalar input instead of erroring", {
    expect_identical(
      detect_hemi(c("Left-x", "Right-y")),
      NA_character_
    )
    expect_identical(detect_hemi(character(0)), NA_character_)
  })

  it("detects left from prefix", {
    expect_identical(detect_hemi("Left-Thalamus"), "left")
    expect_identical(detect_hemi("left_amygdala"), "left")
    expect_identical(detect_hemi("lh.aparc"), "left")
    expect_identical(detect_hemi("lh_region"), "left")
    expect_identical(detect_hemi("L_motor"), "left")
  })

  it("detects right from prefix", {
    expect_identical(detect_hemi("Right-Thalamus"), "right")
    expect_identical(detect_hemi("right_amygdala"), "right")
    expect_identical(detect_hemi("rh.aparc"), "right")
    expect_identical(detect_hemi("rh_region"), "right")
    expect_identical(detect_hemi("R_motor"), "right")
  })

  it("detects from suffix", {
    expect_identical(detect_hemi("cst_left"), "left")
    expect_identical(detect_hemi("cst_right"), "right")
    expect_identical(detect_hemi("tract_lh"), "left")
    expect_identical(detect_hemi("tract_rh"), "right")
  })

  it("detects from anywhere when not strict", {
    expect_identical(detect_hemi("motor_left_area"), "left")
    expect_identical(detect_hemi("rightHemisphere"), "right")
  })

  it("returns NA for ambiguous labels", {
    expect_true(is.na(detect_hemi("brainstem")))
    expect_true(is.na(detect_hemi("corpus_callosum")))
  })

  it("reads lh and rh as tokens, not as letters inside a word", {
    expect_identical(detect_hemi("ctx-lh-entorhinal"), "left")
    expect_identical(detect_hemi("7Networks_RH_Vis_1"), "right")
    expect_true(is.na(detect_hemi("Entorhinal")))
    expect_true(is.na(detect_hemi("Alhambra")))
  })

  it("handles NA and empty input", {
    expect_true(is.na(detect_hemi(NA)))
    expect_true(is.na(detect_hemi("")))
  })
})


describe("check_lut_hemi", {
  it("names the values that are not a hemisphere", {
    lut <- data.frame(
      idx = 1:5,
      label = c("A", "B", "C", "D", "E"),
      hemi = c("rigth", "both", "LH", NA, "")
    )
    expect_snapshot(check_lut_hemi(lut), error = TRUE)
  })

  it("checks a lookup table file as it does a data frame", {
    lut <- data.frame(
      idx = 1L,
      label = "A",
      R = 1L,
      G = 2L,
      B = 3L,
      A = 0L,
      hemi = "rigth"
    )
    path <- withr::local_tempfile(fileext = ".txt")
    write_lut(lut, path)

    expect_error(check_lut_hemi(path), "unrecognised")
  })

  it("accepts every spelling normalise_hemi() reads, and undeclared rows", {
    spellings <- c(
      "left",
      "lh",
      "L",
      "Right",
      "rh",
      "r",
      "midline",
      "vermis",
      "middle"
    )
    expect_identical(normalise_hemi("vermis"), "midline")
    expect_identical(normalise_hemi("middle"), "midline")
    lut <- data.frame(hemi = c(spellings, NA, ""))
    expect_no_error(check_lut_hemi(lut))
    expect_no_error(check_lut_hemi(data.frame(idx = 1L)))
    expect_false(anyNA(vapply(spellings, normalise_hemi, character(1))))
  })
})


describe("lut_hemi", {
  it("takes a declared hemisphere over what the name says", {
    row <- data.frame(label = "Left-Thalamus", hemi = "rh")
    expect_identical(lut_hemi(row, row$label), "right")
  })

  it("falls back to the name for a row that declares nothing", {
    row <- data.frame(label = "Left-Thalamus", hemi = NA_character_)
    expect_identical(lut_hemi(row, row$label), detect_hemi(row$label))
    expect_identical(
      lut_hemi(data.frame(label = "Left-Thalamus"), "Left-Thalamus"),
      detect_hemi("Left-Thalamus")
    )
  })

  it("reads the name with the reader it is given", {
    row <- data.frame(label = "Vermis_VI")
    expect_identical(
      lut_hemi(row, row$label, from_name = detect_cerebellar_hemi),
      detect_cerebellar_hemi(row$label)
    )
  })
})


describe("label_to_region", {
  it("flattens every separator a build script might key on", {
    # A script keying `name` on `region` keys on what the pipeline declares.
    expect_identical(
      label_to_region("Central_Lateral-Lateral_Posterior-Medial_Pulvinar_Left"),
      "central lateral lateral posterior medial pulvinar"
    )
    expect_identical(
      label_to_region("Ventral_Anterior_Right"),
      "ventral anterior"
    )
    expect_identical(label_to_region("SNc_PBP_VTA_Right"), "snc pbp vta")
  })

  it("is vectorised over labels", {
    expect_identical(
      label_to_region(c("Pu_Left", "Pu_Right", "AV_Left")),
      c("pu", "pu", "av")
    )
  })

  it("removes hemisphere prefix and normalizes", {
    expect_identical(label_to_region("Left-Thalamus"), "thalamus")
    expect_identical(label_to_region("right_Amygdala"), "amygdala")
    expect_identical(
      label_to_region("lh.superior_frontal"),
      "superior frontal"
    )
  })

  it("converts underscores and dashes to spaces", {
    expect_identical(label_to_region("superior_frontal"), "superior frontal")
    expect_identical(label_to_region("pre-central"), "pre central")
  })

  it("can skip hemisphere removal", {
    expect_identical(
      label_to_region("Left-Thalamus", remove_hemi = FALSE),
      "left thalamus"
    )
  })

  it("can skip normalization", {
    expect_identical(
      label_to_region("Left-Thalamus", normalize = FALSE),
      "Thalamus"
    )
  })

  it("strips every hemisphere affix detect_hemi() recognises", {
    # If the two disagree, the hemisphere lands in `region` as well as `hemi`
    # and the two sides of one structure stop pairing.
    labels <- c(
      "R_Fx",
      "L_Fx",
      "Left-Thalamus",
      "rh_atr",
      "Ch_123_Basal_Forebrain_right",
      "Area_5L_SPL_left",
      "Fx_L",
      "Fx_R",
      "Fx-r",
      "Cing_l",
      "tract_lh",
      "cst_right"
    )
    for (label in labels) {
      expect_false(
        is.na(detect_hemi(label)),
        info = paste("detect_hemi failed on", label)
      )
      expect_false(
        grepl("(^|\\s)(left|right|lh|rh|l|r)(\\s|$)", label_to_region(label)),
        info = paste("hemisphere left in region for", label)
      )
    }
  })

  it("pairs the hemispheres of a structure on region", {
    expect_identical(
      label_to_region("L_Fx"),
      label_to_region("R_Fx")
    )
    expect_identical(
      label_to_region("Fx_L"),
      label_to_region("Fx_R")
    )
    expect_identical(
      label_to_region("Area_5L_SPL_left"),
      label_to_region("Area_5L_SPL_right")
    )
  })

  it("keeps a name that is only a hemisphere word", {
    expect_identical(label_to_region("left"), "left")
  })

  it("does not strip a leading letter that is not an affix", {
    expect_identical(
      label_to_region("Rolandic_operculum"),
      "rolandic operculum"
    )
    expect_identical(label_to_region("Lingual"), "lingual")
  })
})


describe("normalise_hemi", {
  it("is the single gate every build path reads hemi through", {
    expect_identical(normalise_hemi("lh"), "left")
    expect_identical(normalise_hemi("rh"), "right")
    expect_identical(normalise_hemi("l"), "left")
    expect_identical(normalise_hemi("r"), "right")
    expect_identical(normalise_hemi("left"), "left")
    expect_identical(normalise_hemi("right"), "right")
  })

  it("reads every legacy midline spelling", {
    expect_identical(normalise_hemi("midline"), "midline")
    expect_identical(normalise_hemi("middle"), "midline")
    expect_identical(normalise_hemi("mid"), "midline")
    expect_identical(normalise_hemi("vermis"), "midline")
  })

  it("agrees with ggseg.formats on every spelling it repairs", {
    # Parsing source spellings is this package's job.
    geom <- ggseg.formats::atlas_geom(ggseg.formats::dk())[1, ]
    lab <- geom$label[[1]]
    legacy <- function(hemi) {
      structure(
        list(
          atlas = "t",
          type = "cortical",
          palette = stats::setNames("#FFFFFF", lab),
          core = data.frame(hemi = hemi, region = "a", label = lab),
          sf = geom
        ),
        class = c("ggseg_atlas", "list")
      )
    }

    spellings <- c(
      "l",
      "lh",
      "left",
      "r",
      "rh",
      "right",
      "mid",
      "middle",
      "midline",
      "vermis"
    )
    for (spelling in spellings) {
      converted <- suppressMessages(
        ggseg.formats::convert_legacy_brain_atlas(legacy(spelling))
      )
      repaired <- as.character(ggseg.formats::atlas_core(converted)$hemi)
      expect_identical(normalise_hemi(spelling), repaired)
    }
  })

  it("is case- and whitespace-insensitive", {
    expect_identical(normalise_hemi("LH"), "left")
    expect_identical(normalise_hemi(" Right "), "right")
  })

  it("returns NA for anything outside the vocabulary", {
    expect_identical(normalise_hemi("subcort"), NA_character_)
    expect_identical(normalise_hemi("both"), NA_character_)
    expect_identical(normalise_hemi(NA), NA_character_)
    expect_identical(normalise_hemi(""), NA_character_)
  })

  it("only ever returns a value ggseg_atlas() accepts", {
    spellings <- c(
      "lh",
      "rh",
      "l",
      "r",
      "left",
      "right",
      "midline",
      "middle",
      "vermis",
      "subcort",
      "both",
      ""
    )
    out <- vapply(spellings, normalise_hemi, character(1))
    expect_true(all(out %in% c("left", "right", "midline", NA_character_)))
  })
})


describe("hemi_to_short", {
  it("converts long to short form", {
    expect_identical(hemi_to_short("left"), "lh")
    expect_identical(hemi_to_short("right"), "rh")
  })

  it("returns unchanged for non-long forms", {
    expect_identical(hemi_to_short("lh"), "lh")
    expect_identical(hemi_to_short("subcort"), "subcort")
  })
})


describe("setup_atlas_dirs", {
  it("creates standard directory structure", {
    tmp <- withr::local_tempdir()
    dirs <- setup_atlas_dirs(tmp, atlas_name = "test_atlas", type = "cortical")

    expect_true(dir.exists(dirs$base))
    expect_true(dir.exists(dirs$snapshots))
    # processed/ and masks/ went with the PNG round-trip
    expect_null(dirs$processed)
    expect_null(dirs$masks)
  })

  it("creates only the working dirs that type's pipeline reads", {
    extra <- list(
      cortical = character(),
      subcortical = "meshes",
      tract = character(),
      cerebellar = character(),
      white_matter = "meshes",
      hippocampal = character()
    )

    expect_setequal(names(extra), ggseg.formats::atlas_types())

    for (type in ggseg.formats::atlas_types()) {
      tmp <- withr::local_tempdir()
      dirs <- setup_atlas_dirs(tmp, atlas_name = "a", type = type)

      expect_setequal(names(dirs), c("base", "snapshots", extra[[type]]))
      for (d in dirs) {
        expect_true(dir.exists(d))
      }
    }
  })

  it("handles existing directories without error", {
    tmp <- withr::local_tempdir()
    dirs1 <- setup_atlas_dirs(tmp, atlas_name = "test_atlas")

    expect_no_error({
      dirs2 <- setup_atlas_dirs(tmp, atlas_name = "test_atlas")
    })
    expect_identical(dirs1$base, dirs2$base)
  })
})


describe("setup_atlas_dirs with NULL atlas_name", {
  it("uses output_dir directly as base when atlas_name is NULL", {
    tmp <- withr::local_tempdir()
    dirs <- setup_atlas_dirs(tmp, atlas_name = NULL)

    expect_identical(dirs$base, tmp)
    expect_true(dir.exists(dirs$snapshots))
    expect_identical(dirs$snapshots, as.character(fs::path(tmp, "snapshots")))
  })
})


describe("build_atlas_components", {
  it("builds core, palette and vertices from atlas data", {
    atlas_data <- data.frame(
      hemi = c("left", "left", "right"),
      region = c("motor", "visual", "motor"),
      label = c("lh_motor", "lh_visual", "rh_motor"),
      colour = c("#FF0000", "#00FF00", "#0000FF"),
      stringsAsFactors = FALSE
    )
    atlas_data$vertices <- list(c(1L, 2L, 3L), c(4L, 5L), c(6L, 7L, 8L))

    result <- build_atlas_components(atlas_data)

    expect_true("core" %in% names(result))
    expect_true("palette" %in% names(result))
    expect_true("vertices_df" %in% names(result))

    expect_identical(nrow(result$core), 3L)
    expect_length(result$palette, 3)
    expect_identical(nrow(result$vertices_df), 3L)
  })

  it("builds meshes_df when mesh column present", {
    atlas_data <- data.frame(
      hemi = c("left", "right"),
      region = c("thalamus", "thalamus"),
      label = c("Left-Thalamus", "Right-Thalamus"),
      colour = c("#FF0000", "#0000FF"),
      stringsAsFactors = FALSE
    )
    mock_mesh <- list(
      vertices = data.frame(x = 1:3, y = 1:3, z = 1:3),
      faces = data.frame(i = 1, j = 2, k = 3)
    )
    atlas_data$mesh <- list(mock_mesh, mock_mesh)

    result <- build_atlas_components(atlas_data)

    expect_true("meshes_df" %in% names(result))
    expect_identical(nrow(result$meshes_df), 2L)
  })

  it("returns no palette when all colours are NA", {
    atlas_data <- data.frame(
      hemi = c("left", "right"),
      region = c("motor", "visual"),
      label = c("lh_motor", "rh_visual"),
      colour = c(NA_character_, NA_character_),
      stringsAsFactors = FALSE
    )
    atlas_data$vertices <- list(c(1L, 2L), c(3L, 4L))

    result <- build_atlas_components(atlas_data)

    expect_null(result$palette)
  })

  it("keeps supplied colours and leaves NA entries NA", {
    atlas_data <- data.frame(
      hemi = c("left", "left", "right"),
      region = c("motor", "visual", "motor"),
      label = c("lh_motor", "lh_visual", "rh_motor"),
      colour = c("#FF0000", NA_character_, "#0000FF"),
      stringsAsFactors = FALSE
    )
    atlas_data$vertices <- list(c(1L, 2L), 3L, c(4L, 5L))

    result <- build_atlas_components(atlas_data)

    expect_identical(result$palette[["lh_motor"]], "#FF0000")
    expect_identical(result$palette[["rh_motor"]], "#0000FF")
    expect_true(is.na(result$palette[["lh_visual"]]))
  })

  it("returns no palette when only the unknown label is present", {
    atlas_data <- data.frame(
      hemi = c("left", "left"),
      region = c("unknown", "motor"),
      label = c("unknown", "lh_motor"),
      colour = c(NA_character_, NA_character_),
      stringsAsFactors = FALSE
    )
    atlas_data$vertices <- list(1L, c(2L, 3L))

    result <- build_atlas_components(atlas_data)

    expect_null(result$palette)
  })

  it("handles duplicate labels in palette", {
    atlas_data <- data.frame(
      hemi = c("left", "left"),
      region = c("motor", "motor"),
      label = c("lh_motor", "lh_motor"),
      colour = c("#FF0000", "#FF0000"),
      stringsAsFactors = FALSE
    )
    atlas_data$vertices <- list(c(1L, 2L), c(3L, 4L))

    result <- build_atlas_components(atlas_data)

    expect_length(result$palette, 1)
    expect_named(result$palette, "lh_motor")
  })
})


describe("parse_lut_colours", {
  it("returns NULLs for a NULL lut", {
    result <- parse_lut_colours(NULL)
    expect_null(result$region_names)
    expect_null(result$colours)
  })

  it("treats a declared region column as curated, and as the identifier", {
    lut <- data.frame(
      region = c("Unknown", "region1"),
      R = c(0L, 205L),
      G = c(0L, 130L),
      B = c(0L, 176L)
    )
    result <- parse_lut_colours(lut)
    expect_identical(result$source_names, c("Unknown", "region1"))
    expect_identical(result$region_names, c("Unknown", "region1"))
    expect_identical(result$colours, c("#000000", "#CD82B0"))
  })

  it("falls back to a label column for ctab-schema data.frames", {
    lut <- data.frame(
      idx = 0:1,
      label = c("Unknown", "region1"),
      R = c(0L, 205L),
      G = c(0L, 130L),
      B = c(0L, 176L),
      A = c(0L, 0L)
    )
    result <- parse_lut_colours(lut)
    expect_identical(result$source_names, c("Unknown", "region1"))
    expect_null(result$region_names)
    expect_identical(result$colours, c("#000000", "#CD82B0"))
  })

  it("reads region names from a FreeSurfer-style ctab file path", {
    lut_file <- withr::local_tempfile()
    writeLines(
      c(
        "  0  Unknown                         0   0   0   0",
        "  1  region1                       205 130 176   0"
      ),
      lut_file
    )

    result <- parse_lut_colours(lut_file)

    expect_identical(result$source_names, c("Unknown", "region1"))
    expect_null(result$region_names)
    expect_identical(result$colours, c("#000000", "#CD82B0"))
  })

  it("returns NULL region names when no region or label column exists", {
    lut <- data.frame(
      idx = 0:1,
      R = c(0L, 205L),
      G = c(0L, 130L),
      B = c(0L, 176L)
    )

    result <- parse_lut_colours(lut)

    expect_null(result$region_names)
    expect_identical(result$colours, c("#000000", "#CD82B0"))
  })
})


describe("derive_atlas_name", {
  it("strips hemisphere prefixes and single extensions", {
    expect_identical(derive_atlas_name("lh.aparc.annot"), "aparc")
  })

  it("strips the double extension for gifti and nifti files", {
    expect_identical(derive_atlas_name("schaefer.nii"), "schaefer")
    expect_identical(derive_atlas_name("lh.myatlas.label.gii"), "myatlas")
  })

  it("drops the compression suffix along with the format's", {
    expect_identical(derive_atlas_name("/data/thalamus.nii.gz"), "thalamus")
    expect_identical(derive_atlas_name("/data/thalamus.nii"), "thalamus")
  })

  it("aborts for missing or non-scalar input", {
    expect_error(derive_atlas_name(character(0)), "single input file")
    expect_error(derive_atlas_name(NA), "single input file")
    expect_error(
      derive_atlas_name(c("a.nii", "b.nii")),
      "single input file"
    )
  })
})


describe("setup_atlas_dirs working directory safety", {
  it("rejects an atlas name that is not one directory name", {
    output_dir <- withr::local_tempdir()

    expect_snapshot(setup_atlas_dirs(output_dir, atlas_name = ""), error = TRUE)
    for (unusable in list("..", ".", "a/b", "a\\b", " ", NA_character_)) {
      expect_error(
        setup_atlas_dirs(output_dir, atlas_name = unusable),
        "must be a single name"
      )
    }
  })

  it("aborts before building when cleanup would remove someone's files", {
    output_dir <- withr::local_tempdir()
    sources <- file.path(output_dir, "dkt")
    dir.create(sources)
    file.create(file.path(sources, "lh.dkt.annot"))

    expect_error(
      setup_atlas_dirs(output_dir, atlas_name = "dkt", cleanup = TRUE),
      "already holds files this build did not write"
    )
    expect_identical(
      list.files(sources, all.files = TRUE, no.. = TRUE),
      "lh.dkt.annot"
    )
  })

  it("builds in a directory holding other files when cleanup is off", {
    output_dir <- withr::local_tempdir()
    sources <- file.path(output_dir, "dkt")
    dir.create(sources)
    file.create(file.path(sources, "lh.dkt.annot"))

    dirs <- setup_atlas_dirs(output_dir, atlas_name = "dkt", cleanup = FALSE)

    expect_true(dir.exists(dirs$snapshots))
    expect_true(file.exists(file.path(sources, "lh.dkt.annot")))
  })

  it("reuses the working directory an earlier build left behind", {
    output_dir <- withr::local_tempdir()
    first <- setup_atlas_dirs(output_dir, atlas_name = "dkt", cleanup = TRUE)
    file.create(file.path(first$base, "step1.rds"))

    expect_no_error(
      setup_atlas_dirs(output_dir, atlas_name = "dkt", cleanup = TRUE)
    )
  })

  it("recognises a working directory from before the marker by its manifest", {
    output_dir <- withr::local_tempdir()
    legacy <- file.path(output_dir, "dkt")
    dir.create(legacy)
    file.create(file.path(legacy, cache_manifest_name))
    file.create(file.path(legacy, "step1.rds"))

    expect_false(holds_foreign_files(legacy))
  })
})


describe("remove_working_dir", {
  it("removes a directory the build marked as its own", {
    work <- mark_working_dir(file.path(withr::local_tempdir(), "work"))
    file.create(file.path(work, "step1.rds"))

    expect_true(remove_working_dir(work))
    expect_false(dir.exists(work))
  })

  it("keeps a directory holding files no build wrote, and says so", {
    sources <- withr::local_tempdir()
    file.create(file.path(sources, "lh.dkt.annot"))

    expect_warning(
      removed <- remove_working_dir(sources),
      "holds files this build did not write"
    )
    expect_false(removed)
    expect_true(file.exists(file.path(sources, "lh.dkt.annot")))
  })
})


describe("finalize_atlas", {
  it("converts an sf-backed atlas to a polygon atlas", {
    sf_obj <- sf::st_sf(
      label = "test",
      view = "v1",
      geometry = sf::st_sfc(sf::st_polygon(list(matrix(
        c(0, 0, 1, 0, 1, 1, 0, 0),
        ncol = 2,
        byrow = TRUE
      ))))
    )
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = c(test = "#000000"),
      core = data.frame(
        label = "test",
        region = "test",
        stringsAsFactors = FALSE
      ),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )
    expect_true(ggseg.formats::is_atlas_sf(atlas))

    result <- finalize_atlas(
      atlas,
      config = list(cleanup = FALSE, verbose = FALSE, steps = 1L),
      dirs = list(base = withr::local_tempdir()),
      start_time = Sys.time()
    )

    expect_true(ggseg.formats::is_atlas_polygon(result))
  })

  it("clears the nested working directories when cleanup is TRUE", {
    dirs <- setup_atlas_dirs(
      withr::local_tempdir(),
      atlas_name = "test_atlas",
      type = "subcortical"
    )
    file.create(file.path(dirs$snapshots, "view.rda"))
    file.create(file.path(dirs$meshes, "0010_smooth"))

    finalize_atlas(
      NULL,
      config = list(cleanup = TRUE, verbose = FALSE, steps = 1L),
      dirs = dirs,
      start_time = Sys.time()
    )

    # One recursive unlink() of base is the whole cleanup, which only works
    # because setup_atlas_dirs() nests the others inside it.
    expect_false(dir.exists(dirs$base))
    expect_false(dir.exists(dirs$snapshots))
    expect_false(dir.exists(dirs$meshes))
  })
})


describe("lut_region", {
  it("uses the region the table declares, verbatim", {
    # Whatever the lookup table says always wins: a declared `region` is the
    # atlas author saying how these structures group.
    lut <- data.frame(
      idx = 10L,
      label = "Left-Thalamus",
      region = "Thalamus (whole)"
    )
    expect_identical(lut_region(lut, "Left-Thalamus"), "Thalamus (whole)")
  })

  it("does not normalise what the table declares", {
    lut <- data.frame(idx = 1L, label = "x", region = "7Networks_LH_Vis_1")
    expect_identical(lut_region(lut, "x"), "7Networks_LH_Vis_1")
  })

  it("derives when the table has no region column", {
    expect_identical(
      lut_region(data.frame(idx = 1L, label = "x"), "7Networks_LH_Vis_1"),
      "vis 1"
    )
  })

  it("derives when the declared region is blank or missing", {
    blank <- data.frame(idx = 1L, label = "x", region = " ")
    missing <- data.frame(idx = 1L, label = "x", region = NA_character_)
    expect_identical(lut_region(blank, "Left-Thalamus"), "thalamus")
    expect_identical(lut_region(missing, "Left-Thalamus"), "thalamus")
  })

  it("derives when no row matched", {
    lut <- data.frame(idx = 1L, label = "x", region = "declared")
    expect_identical(lut_region(lut[0, ], "Left-Thalamus"), "thalamus")
  })
})

describe("lut_display", {
  it("uses the display name the lookup table gives", {
    row <- data.frame(idx = 10L, label = "Left-Thalamus", display = "Thalamus")

    expect_identical(lut_display(row, "thalamus"), "Thalamus")
  })

  it("derives a display when the table gives none", {
    blank <- data.frame(idx = 10L, label = "Left-Thalamus", display = " ")
    missing <- data.frame(idx = 10L, label = "Left-Thalamus", display = NA)
    no_column <- data.frame(idx = 10L, label = "Left-Thalamus")

    # The fallback goes through derive_display(), so an auto-derived name is
    # readable rather than the raw source spelling.
    expect_identical(lut_display(blank, "thalamus"), "Thalamus")
    expect_identical(lut_display(missing, "thalamus"), "Thalamus")
    expect_identical(lut_display(no_column, "thalamus"), "Thalamus")
    expect_identical(lut_display(no_column[0, ], "thalamus"), "Thalamus")
  })
})


describe("core_with_display", {
  core <- data.frame(
    hemi = c("left", "right"),
    region = c("thalamus", "amygdala"),
    label = c("Left-Thalamus", "Right-Amygdala")
  )

  it("names every row after its region when there is no display", {
    expect_identical(core_with_display(core)$display, c("thalamus", "amygdala"))
  })

  it("keeps the display names it is given and fills only the gaps", {
    partly <- transform(core, display = c("Thalamus proper", NA))

    expect_identical(
      core_with_display(partly)$display,
      c("Thalamus proper", "amygdala")
    )
  })

  it("always returns a character column", {
    numbered <- transform(core, display = c(1, 2))

    expect_type(core_with_display(numbered)$display, "character")
  })
})


describe("lut_context_values", {
  it("reads the usual spellings of yes and no, from a file or a data frame", {
    expect_identical(
      lut_context_values(c("TRUE", "false", "yes", "No", "1", "0", NA, "")),
      c(TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, NA, NA)
    )
    expect_identical(lut_context_values(c(TRUE, NA)), c(TRUE, NA))
  })

  it("reads any other value as context, because it names a group", {
    expect_identical(
      lut_context_values(c("TRUE", "cortex", "cortex", NA)),
      c(TRUE, TRUE, TRUE, NA)
    )
  })
})


describe("lut_context_group", {
  it("gives the group a row joins, and NA for a row that joins none", {
    lut <- data.frame(
      idx = 1:4,
      context = c(NA, "TRUE", "cortex", "cortex"),
      stringsAsFactors = FALSE
    )

    expect_identical(
      lut_context_group(lut),
      c(NA, NA, "cortex", "cortex")
    )
  })

  it("is NA throughout for a logical column or no column", {
    expect_identical(
      lut_context_group(data.frame(idx = 1:2, context = c(TRUE, FALSE))),
      c(NA_character_, NA_character_)
    )
    expect_identical(
      lut_context_group(data.frame(idx = 1:2)),
      c(NA_character_, NA_character_)
    )
  })
})


describe("lut_context_column", {
  it("keeps a group name, which would otherwise flatten to TRUE", {
    expect_identical(
      lut_context_column(c("cortex", "TRUE", NA, "")),
      c("cortex", "TRUE", NA, NA)
    )
  })

  it("gives logical back when every value is a yes or a no", {
    expect_identical(
      lut_context_column(c("TRUE", "no", NA)),
      c(TRUE, FALSE, NA)
    )
  })
})


describe("lut_is_context", {
  it("is true only for the rows the table marks", {
    lut <- data.frame(idx = 1:3, context = c(TRUE, FALSE, NA))

    expect_identical(lut_is_context(lut), c(TRUE, FALSE, FALSE))
  })

  it("is false throughout for a table without the column", {
    expect_identical(lut_is_context(data.frame(idx = 1:2)), c(FALSE, FALSE))
  })
})


describe("context_pattern for one atlas", {
  it("matches that atlas's context shapes and none of its regions", {
    atlas <- ggseg.formats::atlas_region_contextual(
      ggseg.formats::aseg(),
      "Thalamus",
      match_on = "label"
    )
    pattern <- context_pattern(atlas)

    expect_true(all(grepl(pattern, c("Left-Thalamus", "Right-Thalamus"))))
    expect_false(any(grepl(pattern, atlas_labels(atlas))))
  })

  it("matches nothing when the atlas draws no context", {
    atlas <- ggseg.formats::atlas_context_remove(ggseg.formats::dk())
    pattern <- context_pattern(atlas)

    expect_false(any(grepl(pattern, atlas_labels(atlas))))
    # The old "^$" matched the empty string, so a label of "" counted as
    # context. Checking only the atlas's own labels could not see that.
    expect_false(grepl(pattern, ""))
  })

  it("builds the pattern with ggseg.formats' rule, not one of its own", {
    # rx_escape() missed the backslash.
    atlas <- ggseg.formats::atlas_region_contextual(
      ggseg.formats::aseg(),
      "Thalamus",
      match_on = "label"
    )
    context <- setdiff(
      unique(ggseg.formats::atlas_geom(atlas)$label),
      atlas_labels(atlas)
    )

    expect_identical(
      context_pattern(atlas),
      ggseg.formats::labels_to_pattern(context)
    )
  })

  it("rejects what is not an atlas", {
    expect_error(context_pattern("dk"), "must be a")
  })
})


describe("context_pattern", {
  it("matches the silhouette labels the volumetric pipelines produce", {
    expect_true(all(grepl(
      context_pattern(),
      c("cortex", "cortex_", "cortex_left", "cortex_right")
    )))
  })

  it("matches the backdrops the surface pipelines generate", {
    expect_true(all(grepl(
      context_pattern(),
      c("lh_cortex", "rh_cortex", "cerebellum")
    )))
  })

  # A parcellation's own medial wall is demoted during the build.
  it("matches the backdrops a parcellation carries", {
    expect_true(all(grepl(
      context_pattern(),
      c(
        "lh_FreeSurfer_Defined_Medial_Wall",
        "rh_Medial_Wall",
        "lh_unknown",
        "lh_???"
      ),
      ignore.case = TRUE
    )))
  })

  it("does not match structures that merely have cortex in the name", {
    expect_false(any(grepl(
      context_pattern(),
      c(
        "Cerebellar_Cortex_left",
        "Left-Cerebral-Cortex",
        "ctx-lh-cuneus",
        "Left-Cerebellum-Cortex",
        "lh_unknown_gyrus",
        "left_I-IV"
      ),
      ignore.case = TRUE
    )))
  })
})


describe("validate_steps", {
  it("returns all steps when NULL", {
    expect_identical(validate_steps(NULL, 3L), 1:3)
  })

  it("accepts whole numbers in range", {
    expect_identical(validate_steps(c(1, 3), 3L), c(1L, 3L))
  })

  it("refuses a fractional step rather than truncating it", {
    expect_error(validate_steps(2.9, 3L), "whole numbers between 1 and 3")
  })

  it("refuses a character step rather than coercing it", {
    expect_error(validate_steps("2", 3L), "whole numbers between 1 and 3")
  })

  it("refuses steps outside the range", {
    expect_error(validate_steps(0, 3L), "whole numbers")
    expect_error(validate_steps(4, 3L), "whole numbers")
    expect_error(validate_steps(NA, 3L), "whole numbers")
  })
})


describe("resolve_opts", {
  it("keeps an entry the caller explicitly set to NULL as NULL", {
    # modifyList drops a NULL rather than storing one.
    out <- resolve_opts(
      list(b = NULL),
      "opts",
      list(a = 1, b = c(0, 1, 0.1))
    )

    expect_null(out$b)
    expect_identical(out$a, 1)
  })

  it("fills unset entries from the defaults", {
    out <- resolve_opts(list(a = 9), "opts", list(a = 1, b = 2))

    expect_identical(out$a, 9)
    expect_identical(out$b, 2)
  })
})


describe("drop_labels_without_geometry", {
  make_components <- function() {
    list(
      core = data.frame(
        hemi = c("left", "right"),
        region = c("a", "b"),
        label = c("region_a", "region_b"),
        stringsAsFactors = FALSE
      ),
      palette = c(region_a = "#FF0000", region_b = "#00FF00"),
      meshes_df = tibble(
        label = c("region_a", "region_b"),
        mesh = list(NULL, NULL)
      ),
      vertices_df = tibble(
        label = c("region_a", "region_b"),
        vertices = list(0:4, 5:9)
      ),
      vol_idx = c(region_a = 10L, region_b = 11L)
    )
  }
  drawn <- function(...) {
    data.frame(stringsAsFactors = FALSE, label = c(...))
  }

  it("drops a label the geometry does not have, and names it", {
    expect_warning(
      result <- drop_labels_without_geometry(
        make_components(),
        drawn("region_a", NA)
      ),
      "region_b"
    )
    expect_identical(result$core$label, "region_a")
  })

  it("prunes every label-keyed field together", {
    # A palette entry or mesh left behind for a dropped region is the same
    # inconsistency in a new place.
    suppressWarnings(
      result <- drop_labels_without_geometry(
        make_components(),
        drawn("region_a")
      )
    )

    expect_named(result$palette, "region_a")
    expect_identical(result$meshes_df$label, "region_a")
    expect_identical(result$vertices_df$label, "region_a")
    expect_named(result$vol_idx, "region_a")
  })

  it("keeps everything and stays quiet when all labels have geometry", {
    expect_no_warning(
      result <- drop_labels_without_geometry(
        make_components(),
        drawn("region_a", "region_b")
      )
    )
    expect_setequal(result$core$label, c("region_a", "region_b"))
  })

  it("tolerates components carrying only core and palette", {
    bare <- make_components()
    bare$meshes_df <- NULL
    bare$vertices_df <- NULL
    bare$vol_idx <- NULL

    suppressWarnings(
      result <- drop_labels_without_geometry(bare, drawn("region_a"))
    )

    expect_identical(result$core$label, "region_a")
    expect_null(result$meshes_df)
  })

  it("tolerates an atlas built without a palette", {
    none <- make_components()
    none$palette <- NULL

    suppressWarnings(
      result <- drop_labels_without_geometry(none, drawn("region_a"))
    )

    expect_null(result$palette)
  })

  it("aborts rather than build an atlas with no drawable region", {
    expect_snapshot(
      drop_labels_without_geometry(make_components(), NULL),
      error = TRUE
    )
  })
})


describe("check_atlas_coverage", {
  # A square per label, each in its own view, so the geometry can be thinned
  # independently of `core`.
  coverage_atlas <- function(n_core, n_drawn) {
    labels <- sprintf("region_%02d", seq_len(n_core))
    square <- function(i) {
      sf::st_polygon(list(matrix(
        c(i, 0, i + 1, 0, i + 1, 1, i, 1, i, 0),
        ncol = 2,
        byrow = TRUE
      )))
    }
    drawn <- labels[seq_len(n_drawn)]
    sf_obj <- sf::st_sf(
      label = drawn,
      view = "v1",
      geometry = sf::st_sfc(lapply(seq_len(n_drawn), square))
    )
    ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "subcortical",
      palette = stats::setNames(rep("#000000", n_core), labels),
      core = data.frame(
        label = labels,
        region = labels,
        stringsAsFactors = FALSE
      ),
      data = ggseg.formats::ggseg_data_subcortical(geom = sf_obj)
    )
  }

  it("names the labels with no geometry when coverage is short", {
    atlas <- coverage_atlas(10, 9)
    expect_warning(
      check_atlas_coverage(atlas, min_coverage = 0.95),
      "region_10"
    )
  })

  it("reports the percentage covered, not just the shortfall", {
    expect_warning(
      check_atlas_coverage(coverage_atlas(10, 9), min_coverage = 0.95),
      "90%"
    )
  })

  it("stays quiet when coverage meets the threshold exactly", {
    expect_no_warning(
      check_atlas_coverage(coverage_atlas(10, 9), min_coverage = 0.9)
    )
  })

  it("stays quiet at full coverage", {
    expect_no_warning(
      check_atlas_coverage(coverage_atlas(10, 10), min_coverage = 1)
    )
  })

  it("is off at a threshold of zero", {
    expect_no_warning(
      check_atlas_coverage(coverage_atlas(10, 9), min_coverage = 0)
    )
  })

  it("returns the atlas unchanged", {
    atlas <- coverage_atlas(10, 10)
    expect_identical(check_atlas_coverage(atlas, 1), atlas)
  })

  it("leaves a run that assembled no atlas alone", {
    expect_no_warning(expect_null(check_atlas_coverage(NULL, 1)))
  })

  it("leaves a 3D-only build alone, having no 2D geometry to measure", {
    atlas <- ggseg.formats::ggseg_atlas(
      atlas = "t",
      type = "cortical",
      palette = c(region_a = "#000000", region_b = "#111111"),
      core = data.frame(
        label = c("region_a", "region_b"),
        region = c("region_a", "region_b"),
        stringsAsFactors = FALSE
      ),
      data = ggseg.formats::ggseg_data_cortical(
        vertices = data.frame(
          stringsAsFactors = FALSE,
          label = c("region_a", "region_b"),
          vertices = I(list(1:3, 4:6))
        )
      )
    )
    expect_no_warning(check_atlas_coverage(atlas, 1))
  })

  it("leaves an object that is not a real atlas alone", {
    stub <- structure(
      list(core = data.frame(stringsAsFactors = FALSE, label = "lh_r")),
      class = "ggseg_atlas"
    )
    expect_no_warning(expect_identical(check_atlas_coverage(stub, 1), stub))
  })

  it("leaves geometry that is not a data frame alone", {
    # A stubbed or half-built data slot can hand back something with no
    # `label` column at all, and reading one off an atomic vector errors.
    testthat::local_mocked_bindings(
      atlas_geom = function(...) list(1, 2),
      .package = "ggseg.formats"
    )
    expect_no_warning(check_atlas_coverage(coverage_atlas(10, 9), 1))
  })

  it("cannot be handed a core that repeats a label", {
    # The check counts the label vocabulary, not the rows of core.
    atlas <- coverage_atlas(10, 10)
    core <- ggseg.formats::atlas_core(atlas)
    expect_error(atlas@core <- rbind(core, core), "must be unique")
    expect_no_warning(check_atlas_coverage(atlas, 1))
  })

  it("fires whatever the verbosity, because it reports data loss", {
    withr::local_options(ggseg.extra.verbose = 0)
    expect_warning(
      check_atlas_coverage(coverage_atlas(10, 9), min_coverage = 0.95),
      "region_10"
    )
  })
})


describe("get_min_coverage", {
  it("defaults to the threshold ggseg.formats used to enforce", {
    expect_identical(get_min_coverage(), 0.8)
  })

  it("reads the option", {
    withr::local_options(ggseg.extra.min_coverage = 0.5)
    expect_identical(get_min_coverage(), 0.5)
  })

  it("reads the environment variable", {
    withr::local_envvar(GGSEG_EXTRA_MIN_COVERAGE = "0.25")
    expect_identical(get_min_coverage(), 0.25)
  })

  it("prefers an explicit value to either", {
    withr::local_options(ggseg.extra.min_coverage = 0.5)
    expect_identical(get_min_coverage(0.75), 0.75)
  })

  it("rejects a value outside the unit interval", {
    expect_error(get_min_coverage(1.5), "between 0 and 1")
  })

  it("rejects something that is not a number", {
    expect_error(get_min_coverage("most of it"), "between 0 and 1")
  })

  it("rejects an unparseable option rather than falling back", {
    withr::local_options(ggseg.extra.min_coverage = "lots")
    expect_error(get_min_coverage(), "between 0 and 1")
  })
})


describe("min_coverage reaches the pipelines", {
  it("every atlas creator takes it", {
    creators <- grep(
      "^create_",
      getNamespaceExports("ggseg.extra"),
      value = TRUE
    )
    # A deprecated shim forwards through `...` by design, so the contract is
    # about the creators that are still the way in.
    deprecated <- vapply(
      creators,
      function(nm) {
        body <- deparse(body(get(nm, envir = asNamespace("ggseg.extra"))))
        any(grepl("deprecate_warn", body, fixed = TRUE))
      },
      logical(1)
    )
    creators <- creators[!deprecated]
    takes_it <- vapply(
      creators,
      function(nm) {
        "min_coverage" %in%
          names(formals(get(nm, envir = asNamespace("ggseg.extra"))))
      },
      logical(1)
    )
    expect_setequal(creators[!takes_it], character())
  })

  it("the resolved config carries it", {
    config <- validate_surface_config(
      output_dir = tempdir(),
      verbose = 0,
      cleanup = FALSE,
      skip_existing = FALSE,
      min_coverage = 0.42
    )
    expect_identical(config$min_coverage, 0.42)
  })
})


describe("source_name", {
  it("keeps the source's own spelling after taking the hemisphere off", {
    expect_identical(source_name("Left_17Networks_1"), "17Networks_1")
    expect_identical(source_name("Right-Thalamus"), "Thalamus")
    expect_identical(source_name("Vermis_VIIAt"), "VIIAt")
  })

  it("leaves a name that carries no hemisphere alone", {
    expect_identical(source_name("17Networks_1"), "17Networks_1")
    expect_identical(source_name("M1L"), "M1L")
  })

  it("is vectorised", {
    expect_identical(
      source_name(c("Left_Region1", "Right_Region2")),
      c("Region1", "Region2")
    )
  })
})


describe("core_with_display", {
  it("prefers a display the lookup table gave over anything derived", {
    core <- data.frame(
      region = "v1 roi",
      label = "lh_L_V1_ROI",
      display = "Primary Visual Cortex",
      stringsAsFactors = FALSE
    )
    expect_identical(
      core_with_display(core, source = "L_V1_ROI")$display,
      "Primary Visual Cortex"
    )
  })

  it("falls back to the source name, not the derived region", {
    core <- data.frame(
      region = c("v1 roi", "17networks 1"),
      label = c("lh_L_V1_ROI", "midline_17Networks_1"),
      stringsAsFactors = FALSE
    )
    expect_identical(
      core_with_display(core, source = c("L_V1_ROI", "17Networks_1"))$display,
      c("L_V1_ROI", "17Networks_1")
    )
  })

  it("falls back to region only when there is no source name", {
    core <- data.frame(
      region = "thalamus",
      label = "left_Thalamus",
      stringsAsFactors = FALSE
    )
    expect_identical(core_with_display(core)$display, "thalamus")
    expect_identical(
      core_with_display(core, source = NA_character_)$display,
      "thalamus"
    )
    expect_identical(
      core_with_display(core, source = "")$display,
      "thalamus"
    )
  })
})


describe("lut_display", {
  it("derives from the fallback when the table has no display column", {
    expect_identical(
      lut_display(data.frame(label = "x"), "17Networks_1"),
      "17Networks 1"
    )
  })

  it("returns the fallback when the row's display is blank", {
    expect_identical(
      lut_display(data.frame(display = NA_character_), "M1L"),
      "M1L"
    )
    expect_identical(lut_display(data.frame(display = " "), "M1L"), "M1L")
  })

  it("returns what the table gave when it gave something", {
    expect_identical(
      lut_display(data.frame(display = "Motor 1 Left"), "M1L"),
      "Motor 1 Left"
    )
  })
})


describe("carries_no_colour()", {
  it("is true for a table black in every channel", {
    expect_true(carries_no_colour(rep("#000000", 4)))
  })

  it("is true when the only colour is the backdrop grey", {
    # A wholly black parcellation arrives with its backdrop already grey.
    expect_true(carries_no_colour(c("#000000", "#000000", "#BEBEBE")))
  })

  it("is true for missing colours, and for none at all", {
    expect_true(carries_no_colour(rep(NA_character_, 3)))
    expect_true(carries_no_colour(character(0)))
  })

  it("is false as soon as one region has a colour of its own", {
    expect_false(carries_no_colour(c("#000000", "#78124A", "#BEBEBE")))
  })
})


describe("check_vertex_space()", {
  cortical_atlas <- function(idx) {
    v <- data.frame(label = "lh_a", stringsAsFactors = FALSE)
    v$vertices <- list(idx)
    ggseg.formats::ggseg_atlas(
      atlas = "demo",
      type = "cortical",
      core = data.frame(
        hemi = "left",
        region = "a",
        label = "lh_a",
        stringsAsFactors = FALSE
      ),
      data = ggseg.formats::ggseg_data_cortical(vertices = v)
    )
  }

  it("says nothing when the indices fit the space the type implies", {
    expect_no_warning(check_vertex_space(cortical_atlas(0:100)))
  })

  it("warns when the atlas was built against a denser surface", {
    # Three distributed atlases carry fsaverage7 indices.
    expect_warning(
      check_vertex_space(cortical_atlas(c(0:10, 163841L))),
      "do not fit"
    )
  })

  it("counts how many fall outside rather than only flagging that some do", {
    expect_warning(
      check_vertex_space(cortical_atlas(c(0L, 99999L))),
      "1 of 2"
    )
  })

  it("says the 2D geometry is unaffected, because it is", {
    expect_warning(
      check_vertex_space(cortical_atlas(c(0L, 99999L))),
      "2D geometry is unaffected"
    )
  })

  it("passes a real cortical atlas untouched", {
    expect_no_warning(check_vertex_space(ggseg.formats::dk()))
  })

  it("passes a real cerebellar atlas, which has its own space", {
    expect_no_warning(check_vertex_space(ggseg.formats::suit()))
  })

  it("has nothing to say about a type that stores no vertices", {
    expect_null(vertex_space_size("subcortical"))
    expect_no_warning(check_vertex_space(ggseg.formats::aseg()))
  })

  it("knows the size of every vertex-indexed type's space", {
    expect_identical(vertex_space_size("hippocampal"), 7262L)
    expect_identical(
      vertex_space_size("cortical"),
      nrow(ggseg.formats::get_brain_mesh("lh")$vertices)
    )
  })

  it("tolerates the stubs the pipeline tests hand the finalizers", {
    expect_no_warning(check_vertex_space(NULL))
    expect_no_warning(check_vertex_space(structure(
      list(),
      class = "ggseg_atlas"
    )))
  })
})


describe("check_lut_label_collisions()", {
  it("names the rows that become one label", {
    # sanitize_label() maps "(" to "_", drops ")" and squeezes repeats, so
    # these two differ in the table and are identical afterwards.
    lut <- data.frame(
      idx = c(10L, 11L),
      label = c("Left Thalamus (whole)", "Left_Thalamus_whole"),
      stringsAsFactors = FALSE
    )

    expect_error(
      check_lut_label_collisions(lut),
      "Left_Thalamus_whole"
    )
    expect_error(check_lut_label_collisions(lut), "collide")
  })

  it("catches a collision made by the slash rule too", {
    lut <- data.frame(
      idx = c(1L, 2L),
      label = c("ctx/lh", "ctx-lh"),
      stringsAsFactors = FALSE
    )
    expect_error(check_lut_label_collisions(lut), "ctx-lh")
  })

  it("passes a table whose labels stay distinct", {
    lut <- data.frame(
      idx = c(10L, 11L),
      label = c("Left-Thalamus", "Right-Thalamus"),
      stringsAsFactors = FALSE
    )
    expect_silent(expect_identical(check_lut_label_collisions(lut), lut))
  })

  it("passes a table with no label column, and reads a path", {
    expect_silent(check_lut_label_collisions(data.frame(idx = 1L)))

    path <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c("10 Left-Thalamus 0 118 14 0", "11 Left-Caudate 122 186 220 0"),
      path
    )
    expect_invisible(check_lut_label_collisions(path))
  })
})

describe("cortical_views", {
  it("is what every exported `views` default is built from", {
    # The vocabulary was written out at eight sites. These are the defaults a
    # user sees, so if one drifts from the owner the plots quietly lose a view.
    defaults <- lapply(
      list(
        create_cortical_from_annotation,
        create_cortical_from_gifti,
        create_cortical_from_cifti,
        create_cortical_from_neuromaps
      ),
      function(f) eval(formals(f)$views)
    )
    for (d in defaults) {
      expect_identical(d, cortical_views())
    }
  })

  it("is the set the validator accepts, and nothing else", {
    expect_no_error(check_cortical_views(cortical_views()))
    expect_error(check_cortical_views("sideways"))
  })
})

describe("stub_atlas", {
  it("builds every atlas type the constructor accepts", {
    # It listed four of the five, so a white_matter stub fell through to
    # subcortical data and died in the constructor on a type mismatch.
    for (type in ggseg.formats::atlas_types()) {
      expect_identical(
        ggseg.formats::atlas_type(stub_atlas(type = type)),
        type
      )
    }
  })

  it("still defaults to a subcortical atlas", {
    expect_identical(ggseg.formats::atlas_type(stub_atlas()), "subcortical")
  })
})
