describe("read_volume", {
  it("errors on missing file", {
    expect_error(
      read_volume("/nonexistent/file.mgz"),
      "not found"
    )
  })

  it("errors on unsupported format", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines("test", tmp)

    expect_error(
      read_volume(tmp),
      "Unsupported volume format"
    )
  })

  it("reads MGZ files", {
    skip_if_no_freesurfer()

    mgz_file <- test_mgz_file()
    skip_if(!file.exists(mgz_file), "Test MGZ file not found")

    vol <- read_volume(mgz_file)
    expect_true(is.array(vol))
    expect_length(dim(vol), 3)
  })

  it("reads NIfTI files when RNifti available", {
    tmp <- withr::local_tempfile(fileext = ".nii.gz")
    vol <- array(1:27, dim = c(3, 3, 3))
    RNifti::writeNifti(as_oriented_nifti(vol), tmp)

    result <- read_volume(tmp)
    expect_true(is.array(result))
    expect_identical(dim(result), c(3L, 3L, 3L))
  })
})


describe("read_volume with reorient FALSE", {
  it("returns niftiImage when reorient is FALSE", {
    tmp <- withr::local_tempfile(fileext = ".nii.gz")
    vol <- array(1:27, dim = c(3, 3, 3))
    RNifti::writeNifti(vol, tmp)

    result <- read_volume(tmp, reorient = FALSE)

    expect_s3_class(result, "niftiImage")
  })
})


describe("reorient_volume_to_ras", {
  # LIA vox2ras: axis1 -> Left (-R), axis2 -> Inferior (-S), axis3 -> Anterior
  lia <- rbind(c(-1, 0, 0), c(0, 0, 1), c(0, -1, 0))

  it("reorients an LIA volume to RAS+", {
    vol <- array(0L, dim = c(2, 2, 2))
    vol[1, 1, 1] <- 1L

    out <- reorient_volume_to_ras(vol, lia)

    expect_identical(dim(out), c(2L, 2L, 2L))
    # [1,1,1] in LIA = most Left, Superior, Posterior -> in RAS that voxel is at
    # max-R (dim1=2), min-A (dim2=1), max-S (dim3=2)
    expect_equal(
      which(out == 1L, arr.ind = TRUE)[1, ],
      c(2L, 1L, 2L),
      ignore_attr = TRUE
    )
  })

  it("leaves an already-RAS volume unchanged", {
    vol <- array(seq_len(8), dim = c(2, 2, 2))
    expect_identical(reorient_volume_to_ras(vol, diag(4)), vol)
  })

  it("accepts a bare 3x3 direction matrix", {
    vol <- array(seq_len(8), dim = c(2, 2, 2))
    expect_identical(reorient_volume_to_ras(vol, diag(3)), vol)
  })

  it("errors when the affine has no clear axis mapping", {
    vol <- array(0L, dim = c(2, 2, 2))
    degenerate <- rbind(c(1, 1, 0), c(1, 1, 0), c(0, 0, 1))
    expect_error(
      reorient_volume_to_ras(vol, degenerate),
      "RAS axis mapping"
    )
  })
})


describe("read_volume MGZ reorientation", {
  lia <- rbind(c(-1, 0, 0, 2), c(0, 0, 1, -2), c(0, -1, 0, 2), c(0, 0, 0, 1))

  make_lia_mgz <- function() {
    tmp <- withr::local_tempfile(
      fileext = ".mgz",
      .local_envir = parent.frame()
    )
    vol <- array(0L, dim = c(4, 4, 4))
    vol[1, 1, 1] <- 7L
    freesurferformats::write.fs.mgh(tmp, vol, vox2ras_matrix = lia)
    tmp
  }

  it("reorients a native-LIA MGZ to RAS+ by default", {
    out <- read_volume(make_lia_mgz())

    expect_identical(dim(out), c(4L, 4L, 4L))
    expect_equal(
      which(out == 7L, arr.ind = TRUE)[1, ],
      c(4L, 1L, 4L),
      ignore_attr = TRUE
    )
  })

  it("warns rather than silently returning a volume it could not orient", {
    mgz <- make_lia_mgz()
    local_mocked_bindings(
      mghheader.vox2ras = function(...) stop("no valid RAS"),
      .package = "freesurferformats"
    )

    expect_warning(
      out <- read_volume(mgz),
      "native voxel order"
    )
    # the caller still gets the data, in the layout the file had
    expect_equal(
      which(out == 7L, arr.ind = TRUE)[1, ],
      c(1L, 1L, 1L),
      ignore_attr = TRUE
    )
  })

  it("stays quiet when reorient is FALSE and the affine is unreadable", {
    mgz <- make_lia_mgz()
    local_mocked_bindings(
      mghheader.vox2ras = function(...) stop("no valid RAS"),
      .package = "freesurferformats"
    )

    expect_no_warning(read_volume(mgz, reorient = FALSE))
  })

  it("preserves native voxel order when reorient is FALSE", {
    out <- read_volume(make_lia_mgz(), reorient = FALSE)

    expect_equal(
      which(out == 7L, arr.ind = TRUE)[1, ],
      c(1L, 1L, 1L),
      ignore_attr = TRUE
    )
  })
})


describe("read_volume NIfTI reorientation", {
  # LAS vox2ras: axis1 -> Left (-R), axis2 -> Anterior, axis3 -> Superior
  las <- rbind(
    c(-1, 0, 0, 1.5),
    c(0, 1, 0, -1.5),
    c(0, 0, 1, -1.5),
    c(0, 0, 0, 1)
  )

  make_las_nii <- function(with_affine, envir = parent.frame()) {
    tmp <- withr::local_tempfile(fileext = ".nii.gz", .local_envir = envir)
    vol <- array(0L, dim = c(4, 4, 4))
    vol[1, 1, 1] <- 7L
    img <- RNifti::asNifti(vol)
    RNifti::pixdim(img) <- c(1, 1, 1)
    if (with_affine) {
      RNifti::qform(img) <- structure(las, code = 1L)
      RNifti::sform(img) <- structure(las, code = 1L)
    }
    RNifti::writeNifti(img, tmp)
    tmp
  }

  it("reorients a native-LAS NIfTI to RAS+", {
    out <- read_volume(make_las_nii(TRUE))

    # [1,1,1] in LAS is the most-Right voxel, so in RAS+ it sits at dim1 = 4
    expect_equal(
      which(out == 7L, arr.ind = TRUE)[1, ],
      c(4L, 1L, 1L),
      ignore_attr = TRUE
    )
  })

  it("warns rather than trusting a header that declares no affine", {
    # Both xform codes zero: RNifti reports "RAS" whatever the voxel order is
    # and an orientation<- assignment is a no-op, so the same LAS data would
    # otherwise come back mirrored and unannounced.
    nii <- make_las_nii(FALSE)

    expect_warning(out <- read_volume(nii), "native voxel order")
    expect_equal(
      which(out == 7L, arr.ind = TRUE)[1, ],
      c(1L, 1L, 1L),
      ignore_attr = TRUE
    )
  })

  it("stays quiet when reorient is FALSE and there is no affine", {
    nii <- make_las_nii(FALSE)

    expect_no_warning(read_volume(nii, reorient = FALSE))
  })
})


describe("read_lut", {
  it("skips a label with a space rather than shifting its colours", {
    path <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c(
        "  1  Region 10 20 30 40 50 60",
        "  2  Good-Region 1 2 3 4"
      ),
      path
    )

    expect_warning(result <- read_lut(path), "unparseable line")

    expect_equal(nrow(result), 1L)
    expect_equal(result$label, "Good-Region")
    expect_equal(result$R, 1L)
    expect_equal(result$G, 2L)
    expect_equal(result$B, 3L)
    expect_equal(result$A, 4L)
  })

  it("reads color table from file", {
    lut_file <- test_lut_file()
    skip_if(!file.exists(lut_file), "Test LUT file not found")

    result <- read_lut(lut_file)

    expect_s3_class(result, "data.frame")
    expect_true(all(c("idx", "label", "R", "G", "B", "A") %in% names(result)))
    expect_gt(nrow(result), 0)
  })

  it("reads optional type column when present", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c(
        "  0  Unknown          0   0   0   0",
        "  1  Lobule-I        205 130 176   0  Anterior",
        "  2  Lobule-II       100  50  25   0  Posterior"
      ),
      tmp
    )

    result <- read_lut(tmp)

    expect_s3_class(result, "data.frame")
    expect_identical(nrow(result), 3L)
    expect_true("type" %in% names(result))
    expect_identical(result$type, c(NA, "Anterior", "Posterior"))
  })

  it("omits type column when no rows have it", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c(
        "  0  Unknown          0   0   0   0",
        "  1  Region1        205 130 176   0"
      ),
      tmp
    )

    result <- read_lut(tmp)

    expect_named(result, c("idx", "label", "R", "G", "B", "A"))
  })

  it("reads the fields a header names, in the order it names them", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c(
        "# idx label R G B A hemi type",
        "  1  Region1  205 130 176   0  left  NA",
        "  2  Region2  100  50  25   0  NA    cortical",
        "  3  Region3  100  50  25   0"
      ),
      tmp
    )

    result <- read_lut(tmp)

    expect_identical(result$hemi, c("left", NA, NA))
    expect_identical(result$type, c(NA, "cortical", NA))
  })

  it("warns about unparseable data lines but keeps comments silent", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c(
        "# a comment line",
        "  0  Unknown          0   0   0   0",
        "this is not a valid lut row",
        "  1  Region1        205 130 176   0"
      ),
      tmp
    )

    expect_warning(
      result <- read_lut(tmp),
      "Skipped 1 unparseable line"
    )
    expect_identical(nrow(result), 2L)
  })
})


describe("write_lut", {
  it("writes color table to file", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = c(1L, 2L, 3L),
      label = c("Region1", "Region2", "Region3"),
      R = c(255, 0, 0),
      G = c(0, 255, 0),
      B = c(0, 0, 255),
      A = c(0, 0, 0)
    )

    tmp <- withr::local_tempfile(fileext = ".txt")
    write_lut(ctab, tmp)

    expect_true(file.exists(tmp))

    read_back <- read_lut(tmp)
    expect_identical(nrow(read_back), 3L)
    expect_identical(read_back$idx, ctab$idx)
  })

  it("writes the type column so read_lut() reads it back", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = c(1L, 2L, 3L),
      label = c("Region1", "Region2", "Region3"),
      R = c(255, 0, 0),
      G = c(0, 255, 0),
      B = c(0, 0, 255),
      A = c(0, 0, 0),
      type = c("cortical", "subcortical", "cerebellar")
    )

    tmp <- withr::local_tempfile(fileext = ".txt")
    write_lut(ctab, tmp)

    expect_identical(read_lut(tmp)$type, ctab$type)
  })

  it("omits the type field for rows that have none", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = c(1L, 2L),
      label = c("Region1", "Region2"),
      R = c(255, 0),
      G = c(0, 255),
      B = c(0, 0),
      A = c(0, 0),
      type = c("cortical", NA_character_)
    )

    tmp <- withr::local_tempfile(fileext = ".txt")
    write_lut(ctab, tmp)

    lines <- readLines(tmp)
    expect_match(lines[1], "cortical$")
    expect_match(lines[2], "0$")
    expect_identical(read_lut(tmp)$type, ctab$type)
  })

  it("writes every declared column so read_lut() reads the table back", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = c(1L, 2L, 3L),
      label = c("Region1", "Region2", "Region3"),
      R = c(255L, 0L, 0L),
      G = c(0L, 255L, 0L),
      B = c(0L, 0L, 255L),
      A = c(0L, 0L, 0L),
      type = c(NA, "subcortical", "cerebellar"),
      hemi = c("left", NA, "vermis")
    )
    tmp <- withr::local_tempfile(fileext = ".txt")

    write_lut(ctab, tmp)
    expect_identical(read_lut(tmp), ctab)

    ctab$type <- NULL
    write_lut(ctab, tmp)
    expect_identical(read_lut(tmp), ctab)
  })

  it("names its fields in a comment only when type is not the one extra", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = 1L,
      label = "Region1",
      R = 255L,
      G = 0L,
      B = 0L,
      A = 0L,
      type = "cortical"
    )
    tmp <- withr::local_tempfile(fileext = ".txt")

    expect_false(any(startsWith(write_lut(ctab, tmp), "#")))

    ctab$hemi <- "left"
    expect_identical(write_lut(ctab, tmp)[1], lut_header(c("type", "hemi")))
  })

  it("leaves out columns that declare nothing a pipeline reads", {
    ctab <- get_lut(data.frame(
      stringsAsFactors = FALSE,
      idx = 1L,
      label = "Region1",
      R = 255L,
      G = 0L,
      B = 0L,
      A = 0L
    ))
    tmp <- withr::local_tempfile(fileext = ".txt")
    write_lut(ctab, tmp)

    expect_named(read_lut(tmp), c("idx", "label", "R", "G", "B", "A"))
  })

  it("refuses a type that read_lut() could not parse back", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = 1L,
      label = "Region1",
      R = 255,
      G = 0,
      B = 0,
      A = 0,
      type = "deep grey"
    )

    expect_error(
      write_lut(ctab, withr::local_tempfile(fileext = ".txt")),
      "must be a single word"
    )
  })

  it("refuses a label that read_lut() would read back shifted", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = 1L,
      label = "Bad Label",
      R = 255,
      G = 0,
      B = 0,
      A = 0
    )

    expect_error(
      write_lut(ctab, withr::local_tempfile(fileext = ".txt")),
      "must be a single word with no whitespace"
    )
  })

  it("refuses a colour channel that read_lut() would drop the row for", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = 1L,
      label = "Region1",
      R = NA_integer_,
      G = 0,
      B = 0,
      A = 0
    )

    expect_error(
      write_lut(ctab, withr::local_tempfile(fileext = ".txt")),
      "must be a whole number"
    )

    ctab$R <- -1L
    expect_error(
      write_lut(ctab, withr::local_tempfile(fileext = ".txt")),
      "must be a whole number"
    )
  })

  it("writes a factor type as its label", {
    ctab <- data.frame(
      idx = 1L,
      label = "Region1",
      R = 255,
      G = 0,
      B = 0,
      A = 0,
      type = factor("cortical")
    )

    tmp <- withr::local_tempfile(fileext = ".txt")
    write_lut(ctab, tmp)

    expect_identical(read_lut(tmp)$type, "cortical")
  })

  it("writes long label names without truncating them", {
    long_label <- strrep("a", 40)
    ctab <- data.frame(
      idx = 1,
      label = long_label,
      R = 255,
      G = 0,
      B = 0,
      A = 0
    )

    tmp <- withr::local_tempfile(fileext = ".txt")
    write_lut(ctab, tmp)

    expect_identical(read_lut(tmp)$label, long_label)
  })

  it("keeps long labels distinct when they share a 29-character prefix", {
    # A cap at 29 characters cut `Ch_123_(Basal_Forebrain)_right` to
    # `..._righ`, losing the hemisphere suffix, and collapsed any two labels
    # differing only past that point into one region.
    labels <- c(
      "Ch_123_(Basal_Forebrain)_left",
      "Ch_123_(Basal_Forebrain)_right"
    )
    ctab <- data.frame(
      idx = 1:2,
      label = labels,
      R = c(255, 0),
      G = 0,
      B = c(0, 255),
      A = 0
    )

    tmp <- withr::local_tempfile(fileext = ".txt")
    write_lut(ctab, tmp)

    expect_identical(read_lut(tmp)$label, labels)
  })

  it("errors when input is not a valid LUT", {
    expect_error(
      write_lut(data.frame(a = 1, b = 2), withr::local_tempfile()),
      "must be a valid LUT"
    )
  })
})


describe("is_lut", {
  it("returns TRUE for valid color table", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = 1:3,
      label = c("a", "b", "c"),
      R = c(255, 0, 0),
      G = c(0, 255, 0),
      B = c(0, 0, 255),
      A = c(0, 0, 0)
    )

    expect_true(is_lut(ctab))
  })

  it("returns FALSE for non-data.frame", {
    expect_false(is_lut(list(idx = 1, label = "a")))
    expect_false(is_lut("not a data.frame"))
    expect_false(is_lut(NULL))
  })

  it("returns FALSE for missing columns", {
    partial <- data.frame(
      stringsAsFactors = FALSE,
      idx = 1,
      label = "a",
      R = 255
    )
    expect_false(is_lut(partial))
  })
})


describe("get_lut", {
  it("reads and adds hex colors from file path", {
    lut_file <- test_lut_file()
    skip_if(!file.exists(lut_file), "Test LUT file not found")

    result <- get_lut(lut_file)

    expect_true("color" %in% names(result))
    expect_true("roi" %in% names(result))
    expect_true(all(grepl("^#[0-9A-Fa-f]{6}$", result$color)))
  })

  it("accepts data.frame input", {
    ctab <- data.frame(
      stringsAsFactors = FALSE,
      idx = c(1, 2),
      label = c("Region1", "Region2"),
      R = c(255, 0),
      G = c(0, 255),
      B = c(0, 0),
      A = c(0, 0)
    )

    result <- get_lut(ctab)

    expect_identical(result$color, c("#FF0000", "#00FF00"))
    expect_identical(result$roi, c("0001", "0002"))
  })

  it("errors for invalid color table format", {
    invalid <- data.frame(x = 1, y = 2)

    expect_error(get_lut(invalid), "correct format")
  })
})


describe("read_label_vertices", {
  it("warns and returns empty for malformed file", {
    tmp <- withr::local_tempfile(fileext = ".label")
    writeLines("", tmp)

    expect_warning(
      {
        result <- read_label_vertices(tmp)
      },
      "Could not parse"
    )

    expect_type(result, "integer")
    expect_length(result, 0)
  })

  it("reads standard FreeSurfer label file", {
    tmp <- withr::local_tempfile(fileext = ".label")
    content <- c(
      "#!ascii label from subject",
      "3",
      "100  0.0  0.0  0.0  0.0",
      "101  1.0  0.0  0.0  0.0",
      "102  2.0  0.0  0.0  0.0"
    )
    writeLines(content, tmp)

    result <- read_label_vertices(tmp)

    expect_identical(result, c(100L, 101L, 102L))
  })

  it("returns 0-indexed vertex indices", {
    tmp <- withr::local_tempfile(fileext = ".label")
    content <- c(
      "#!ascii label",
      "2",
      "0  0.0  0.0  0.0  0.0",
      "1  1.0  0.0  0.0  0.0"
    )
    writeLines(content, tmp)

    result <- read_label_vertices(tmp)

    expect_identical(result, c(0L, 1L))
  })
})


describe("read_dpv", {
  it("reads vertices and 0-indexed faces from a .dpv file", {
    tmp <- withr::local_tempfile(fileext = ".dpv")
    writeLines(
      c(
        "#!ascii",
        "3 1",
        "0 0 0 0",
        "1 0 0 0",
        "0 1 0 0",
        "0 1 2 0"
      ),
      tmp
    )

    result <- read_dpv(tmp)

    expect_type(result, "list")
    expect_true(all(c("vertices", "faces") %in% names(result)))
    expect_identical(nrow(result$vertices), 3L)
    expect_identical(nrow(result$faces), 1L)
    expect_named(result$vertices, c("x", "y", "z"))
    expect_named(result$faces, c("i", "j", "k"))
    expect_identical(as.numeric(result$faces[1, ]), c(0, 1, 2))
  })

  it("returns zero faces (not reversed rows) when n_faces is 0", {
    tmp <- withr::local_tempfile(fileext = ".dpv")
    writeLines(
      c(
        "#!ascii",
        "2 0",
        "0 0 0 0",
        "1 1 1 0"
      ),
      tmp
    )

    result <- read_dpv(tmp)

    expect_identical(nrow(result$vertices), 2L)
    expect_identical(nrow(result$faces), 0L)
  })

  it("errors when the header counts cannot be parsed", {
    tmp <- withr::local_tempfile(fileext = ".dpv")
    writeLines(c("#!ascii", "not numbers", "0 0 0 0"), tmp)

    expect_error(read_dpv(tmp), "Could not read vertex/face counts")
  })
})


describe("extract_vertex_regions", {
  it("merges unlabeled vertices into an existing 'unknown' region", {
    vertex_codes <- c(0L, 0L, 5L, 99L)
    regions <- data.frame(
      code = c(0L, 5L),
      name = c("unknown", "regionA"),
      colour = c("#000000", "#FF0000"),
      stringsAsFactors = FALSE
    )

    result <- extract_vertex_regions(vertex_codes, regions, "left", "lh")

    labels <- vapply(result, function(d) d$label, character(1))
    expect_identical(sum(labels == "lh_unknown"), 1L)

    unknown_row <- result[[which(labels == "lh_unknown")]]
    expect_setequal(unknown_row$vertices[[1]], c(0L, 1L, 3L))
  })
})


describe("cifti_label_regions", {
  it("warns and uses the first map when several are present", {
    map <- mock_cifti_label_table(
      names = c("a", "b"),
      keys = c(0, 1),
      red = c(0, 1),
      green = c(0, 1),
      blue = c(0, 1)
    )
    cii <- list(meta = list(cifti = list(labels = list(map, map))))

    expect_warning(
      res <- cifti_label_regions(cii),
      "2 label maps"
    )
    expect_identical(res$name, c("a", "b"))
  })

  it("takes region names from the label table row names", {
    regions <- cifti_label_regions(mock_subcortical_cii())

    expect_identical(
      regions$name,
      c("???", "Thalamus-L", "Caudate-R", "Putamen-L")
    )
    expect_identical(regions$code, c(0L, 101L, 102L, 103L))
    expect_identical(regions$colour[2], "#FF0000")
  })
})


describe("read_annotation_data", {
  it("warns and skips files without hemisphere prefix", {
    tmp <- withr::local_tempfile(fileext = ".annot")
    writeLines("dummy", tmp)

    local_mocked_bindings(
      read.fs.annot = function(...) {
        stop("should not be called")
      },
      .package = "freesurferformats"
    )

    expect_warning(
      {
        result <- read_annotation_data(tmp)
      },
      "Cannot detect hemisphere"
    )

    expect_identical(nrow(result), 0L)
  })

  it("skips regions with zero matching vertices", {
    tmp_dir <- withr::local_tempdir()
    tmp_lh <- file.path(tmp_dir, "lh.test.annot")
    writeLines("dummy", tmp_lh)

    mock_annot <- list(
      label_codes = c(1L, 1L, 1L),
      colortable_df = data.frame(
        struct_name = c("motor", "ghost_region"),
        r = c(255L, 0L),
        g = c(0L, 255L),
        b = c(0L, 0L),
        a = c(0L, 0L),
        code = c(1L, 999L),
        hex_color_string_rgb = c("#FF0000", "#00FF00"),
        hex_color_string_rgba = c("#FF000000", "#00FF0000"),
        struct_index = c(0L, 1L),
        stringsAsFactors = FALSE
      )
    )

    local_mocked_bindings(
      read.fs.annot = function(...) mock_annot,
      .package = "freesurferformats"
    )

    result <- read_annotation_data(tmp_lh)

    region_names <- result$region
    expect_true("motor" %in% region_names)
    expect_false("ghost_region" %in% region_names)
  })
})


describe("read_neuromaps_volume", {
  it("registers the volume with FreeSurfer's MNI152 transform", {
    output_dir <- withr::local_tempdir()
    surf_dir <- file.path(output_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    reg_file <- withr::local_tempfile(fileext = ".dat")
    file.create(reg_file)
    cap <- new.env()

    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mni152_register_path = function() reg_file,
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        cap$args <- list(...)
        RNifti::writeNifti(
          array(rep(1, 10242L), dim = c(10242L, 1, 1)),
          output_file
        )
      }
    )

    result <- read_neuromaps_volume(
      local_nifti_volume(),
      output_dir = output_dir
    )

    expect_s3_class(result, "tbl_df")
    expect_identical(cap$args$reg, reg_file)
    expect_identical(cap$args$srcsubject, "fsaverage5")
    expect_null(cap$args$regheader)
    expect_match(
      cap$args$opts,
      paste("--trgsubject", shQuote("fsaverage5")),
      fixed = TRUE
    )
  })

  it("names parcels from label_table for an integer volume", {
    local_mock_mni152_path()

    output_dir <- withr::local_tempdir()
    surf_dir <- file.path(output_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    n <- 10242L
    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        RNifti::writeNifti(
          array(c(rep(1, 5000), rep(2, 5242)), dim = c(n, 1, 1)),
          output_file
        )
      }
    )

    label_table <- data.frame(
      stringsAsFactors = FALSE,
      idx = c(1L, 2L),
      region = c("frontal", "parietal")
    )

    result <- read_neuromaps_volume(
      local_nifti_volume(),
      label_table = label_table,
      output_dir = output_dir
    )

    expect_true(all(c("frontal", "parietal") %in% result$region))
  })

  it("projects volume to surface and returns atlas data", {
    local_mock_mni152_path()

    output_dir <- withr::local_tempdir()
    surf_dir <- file.path(output_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    n <- 10242L
    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        values <- if (grepl("lh", hemisphere, fixed = TRUE)) {
          c(rep(1, 5000), rep(2, 5242))
        } else {
          c(rep(1, 4000), rep(2, 6242))
        }
        RNifti::writeNifti(array(values, dim = c(n, 1, 1)), output_file)
      }
    )

    result <- read_neuromaps_volume(
      local_nifti_volume(),
      output_dir = output_dir
    )

    expect_s3_class(result, "tbl_df")
    expect_named(result, c("hemi", "region", "label", "colour", "vertices"))
    expect_true("left" %in% result$hemi)
    expect_true("right" %in% result$hemi)
  })

  it("auto-assigns colours to regions without colour", {
    local_mock_mni152_path()

    output_dir <- withr::local_tempdir()
    surf_dir <- file.path(output_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    n <- 10242L
    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        values <- c(rep(1, 5000), rep(2, 5242))
        RNifti::writeNifti(array(values, dim = c(n, 1, 1)), output_file)
      }
    )

    result <- read_neuromaps_volume(
      local_nifti_volume(),
      output_dir = output_dir
    )

    named_regions <- result[result$region != "unknown", ]
    expect_false(anyNA(named_regions$colour))
  })

  it("handles continuous values with binning", {
    local_mock_mni152_path()

    output_dir <- withr::local_tempdir()
    surf_dir <- file.path(output_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    n <- 10242L
    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        values <- seq(0.1, 10, length.out = n)
        RNifti::writeNifti(array(values, dim = c(n, 1, 1)), output_file)
      }
    )

    result <- read_neuromaps_volume(
      local_nifti_volume(c(0.25, 1.5, 2.75)),
      breaks = 5,
      output_dir = output_dir
    )

    expect_s3_class(result, "tbl_df")
    bin_regions <- result[grepl("^bin ", result$region), ]
    expect_gt(nrow(bin_regions), 0)
    expect_false(anyNA(bin_regions$colour))
  })

  it("errors when mri_vol2surf fails to produce output", {
    local_mock_mni152_path()

    output_dir <- withr::local_tempdir()

    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(...) invisible(NULL)
    )

    expect_error(
      read_neuromaps_volume(local_nifti_volume(), output_dir = output_dir),
      "mri_vol2surf failed"
    )
  })

  it("includes medial wall as unknown region for parcellation data", {
    local_mock_mni152_path()

    output_dir <- withr::local_tempdir()
    surf_dir <- file.path(output_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    n <- 10242L
    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        values <- c(rep(0, 2000), rep(1, 4000), rep(2, 4242))
        RNifti::writeNifti(array(values, dim = c(n, 1, 1)), output_file)
      }
    )

    result <- read_neuromaps_volume(
      local_nifti_volume(),
      output_dir = output_dir
    )

    expect_true("unknown" %in% result$region)
  })
})


describe("read_cifti_annotation", {
  it("skips label_table entries with zero matching vertices", {
    local_mocked_bindings(
      read_cifti = function(...) {
        list(
          data = list(
            cortex_left = matrix(c(rep(1L, 5000), rep(2L, 5242)), ncol = 1),
            cortex_right = matrix(rep(1L, 10242), ncol = 1)
          ),
          meta = list(
            cifti = list(
              labels = list(mock_cifti_label_table(
                names = c("region_a", "region_b", "ghost"),
                keys = c(1, 2, 999),
                red = c(1, 0, 0.5),
                green = c(0, 1, 0.5),
                blue = c(0, 0, 0.5)
              ))
            )
          )
        )
      },
      .package = "ciftiTools"
    )

    tmp <- withr::local_tempfile(fileext = ".dlabel.nii")
    file.create(tmp)

    result <- read_cifti_annotation(tmp)

    expect_false("ghost" %in% result$region)
    expect_true("region a" %in% result$region)
    expect_true("region b" %in% result$region)
  })

  it("creates unknown region for unlabeled vertices", {
    local_mocked_bindings(
      read_cifti = function(...) {
        list(
          data = list(
            cortex_left = matrix(c(rep(1L, 5000), rep(0L, 5242)), ncol = 1),
            cortex_right = NULL
          ),
          meta = list(
            cifti = list(
              labels = list(mock_cifti_label_table(
                names = "region_a",
                keys = 1,
                red = 1,
                green = 0,
                blue = 0
              ))
            )
          )
        )
      },
      .package = "ciftiTools"
    )

    tmp <- withr::local_tempfile(fileext = ".dlabel.nii")
    file.create(tmp)

    result <- read_cifti_annotation(tmp)

    expect_true("unknown" %in% result$region)
    unknown_row <- result[result$region == "unknown", ]
    expect_identical(unknown_row$colour[1], "#BEBEBE")
  })
})


describe("parse_parcellation_values", {
  it("skips parcel_id with zero matching vertices", {
    values <- c(1, 1, 2, 2, 0)
    result <- parse_parcellation_values(values, "left", "lh", NULL)
    regions <- vapply(result, function(x) x$region[1], character(1))
    expect_true("parcel 1" %in% regions)
    expect_true("parcel 2" %in% regions)
  })
})


describe("lookup table context column", {
  it("survives a write and a read", {
    lut <- data.frame(
      idx = 1:3,
      label = c("thalamus", "white_matter", "cortex"),
      R = 1L,
      G = 2L,
      B = 3L,
      A = 0L,
      context = c(FALSE, TRUE, NA)
    )
    f <- withr::local_tempfile(fileext = ".txt")

    write_lut(lut, f)

    expect_identical(read_lut(f)$context, c(FALSE, TRUE, NA))
  })

  it("reads a value that is neither yes nor no as a group name", {
    f <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c("# idx label R G B A context", "1 thalamus 1 2 3 0 backdrop"),
      f
    )

    expect_identical(read_lut(f)$context, "backdrop")
  })
})


describe("neuromaps_hemi_regions binning", {
  bins_by_hemi <- function(regions) {
    rows <- dplyr::bind_rows(regions)
    rows <- rows[grepl("^bin ", rows$region), ]
    split(rows$region, rows$hemi)
  }

  it("cuts both hemispheres on one set of bin edges", {
    left <- seq(0, 1, length.out = 100)
    right <- seq(5, 10, length.out = 100)

    regions <- neuromaps_hemi_regions(
      list(lh = left, rh = right),
      holds_labels = FALSE,
      label_table = NULL,
      breaks = 4
    )

    expect_identical(
      bins_by_hemi(regions),
      list(left = c("bin 1", "bin 2"), right = c("bin 3", "bin 4"))
    )
  })

  it("gives a bin one colour whichever hemisphere it is in", {
    values <- seq(0, 1, length.out = 200)

    rows <- dplyr::bind_rows(neuromaps_hemi_regions(
      list(lh = values, rh = rev(values)),
      holds_labels = FALSE,
      label_table = NULL,
      breaks = 5
    ))

    colours_per_bin <- tapply(rows$colour, rows$region, function(x) {
      length(unique(x))
    })
    expect_true(all(colours_per_bin == 1L))
  })

  it("uses the bin edges it is given", {
    regions <- neuromaps_hemi_regions(
      list(lh = c(0.1, 0.4, 0.9), rh = c(0.2, 0.6, 0.7)),
      holds_labels = FALSE,
      label_table = NULL,
      breaks = c(0, 0.5, 1)
    )

    expect_identical(
      bins_by_hemi(regions),
      list(left = c("bin 1", "bin 2"), right = c("bin 1", "bin 2"))
    )
  })

  it("hands a breaks function the finite values of both hemispheres", {
    seen <- NULL
    regions <- neuromaps_hemi_regions(
      list(lh = c(1, 2, NaN), rh = c(3, 4, NaN)),
      holds_labels = FALSE,
      label_table = NULL,
      breaks = function(values) {
        seen <<- values
        c(0, 2.5, 5)
      }
    )

    expect_identical(seen, c(1, 2, 3, 4))
    expect_identical(
      bins_by_hemi(regions),
      list(left = "bin 1", right = "bin 2")
    )
  })

  it("rejects a breaks function that does not return bin edges", {
    expect_error(
      neuromaps_hemi_regions(
        list(lh = c(1, 2), rh = c(3, 4)),
        holds_labels = FALSE,
        label_table = NULL,
        breaks = function(values) "quartiles"
      ),
      "at least two increasing numbers"
    )
  })

  it("leaves values outside the given edges unknown, and says so", {
    expect_warning(
      regions <- neuromaps_hemi_regions(
        list(lh = c(0.2, 0.7, 20)),
        holds_labels = FALSE,
        label_table = NULL,
        breaks = c(0, 0.5, 1)
      ),
      "1 vertex falls outside"
    )

    rows <- dplyr::bind_rows(regions)
    expect_identical(rows$vertices[[which(rows$region == "unknown")]], 2L)
  })

  it("puts non-finite vertices in unknown", {
    rows <- dplyr::bind_rows(neuromaps_hemi_regions(
      list(lh = c(1, 2, NaN, NaN, NaN)),
      holds_labels = FALSE,
      label_table = NULL,
      breaks = 2
    ))

    expect_length(rows$vertices[[which(rows$region == "unknown")]], 3)
  })

  it("names the hemisphere that has no finite values", {
    expect_error(
      neuromaps_hemi_regions(
        list(lh = c(1, 2), rh = rep(NaN, 3)),
        holds_labels = FALSE,
        label_table = NULL,
        breaks = 2
      ),
      "No finite values to bin for the right hemisphere"
    )
  })
})


describe("quantile_bin_breaks", {
  it("returns one more edge than the bins asked for", {
    expect_length(quantile_bin_breaks(seq(0, 1, length.out = 100), 5), 6)
  })

  it("chooses the bin count by Sturges' rule, kept between 5 and 20", {
    expect_length(quantile_bin_breaks(seq(0, 1, length.out = 10000)), 16)
    expect_length(quantile_bin_breaks(seq(0, 1, length.out = 10)), 6)
  })

  it("collapses tied quantiles and warns instead of failing", {
    expect_warning(
      edges <- quantile_bin_breaks(c(rep(0, 200), rep(1, 42)), 10),
      "fewer distinct values"
    )
    expect_identical(edges, c(0, 1))
  })
})


describe("check_breaks", {
  it("accepts a bin count, bin edges, a function, or nothing", {
    expect_no_error(check_breaks(NULL))
    expect_no_error(check_breaks(7))
    expect_no_error(check_breaks(c(0, 1, 2)))
    expect_no_error(check_breaks(function(x) pretty(x)))
  })

  it("rejects what is neither a bin count nor bin edges", {
    expect_snapshot(error = TRUE, {
      check_breaks(2.5)
      check_breaks(0)
      check_breaks(c(2, 1))
      check_breaks("quartiles")
    })
  })
})


describe("read_neuromaps_volume interpolation", {
  projected_with <- function(volume, label_table = NULL, overlay = c(1, 2)) {
    local_mock_mni152_path()
    output_dir <- withr::local_tempdir()
    cap <- new.env()
    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        cap$opts <- list(...)$opts
        RNifti::writeNifti(
          array(rep_len(overlay, 10242L), dim = c(10242L, 1, 1)),
          output_file
        )
      }
    )
    read_neuromaps_volume(
      volume,
      label_table = label_table,
      output_dir = output_dir
    )
    cap$opts
  }

  it("samples a label volume with nearest-neighbour interpolation", {
    expect_match(
      projected_with(local_nifti_volume(c(0, 1, 2))),
      "--interp nearest",
      fixed = TRUE
    )
  })

  it("samples a continuous volume with trilinear interpolation", {
    expect_match(
      projected_with(
        local_nifti_volume(c(0.25, 1.5, 2.75)),
        overlay = seq(0.1, 10, length.out = 10242L)
      ),
      "--interp trilinear",
      fixed = TRUE
    )
  })

  it("takes a label_table as a declaration that the volume holds labels", {
    label_table <- data.frame(idx = 1:2, region = c("frontal", "parietal"))

    expect_match(
      projected_with(local_nifti_volume(c(0.25, 1.5, 2.75)), label_table),
      "--interp nearest",
      fixed = TRUE
    )
  })

  it("aborts before projecting when the volume does not exist", {
    local_mocked_bindings(check_fs = function(...) invisible(TRUE))

    expect_error(read_neuromaps_volume("absent.nii.gz"), "Volume not found")
  })
})


describe("read_neuromaps_volume vertex count mismatch", {
  it("aborts when projected surface has wrong vertex count", {
    local_mock_mni152_path()

    output_dir <- withr::local_tempdir()
    surf_dir <- file.path(output_dir, "surface_overlays")
    dir.create(surf_dir, recursive = TRUE)

    local_mocked_bindings(
      check_fs = function(...) invisible(TRUE),
      check_mni152_subject = function(...) invisible(TRUE),
      mri_vol2surf = function(input_file, output_file, hemisphere, ...) {
        wrong_n <- 5000L
        values <- rep(1, wrong_n)
        RNifti::writeNifti(array(values, dim = c(wrong_n, 1, 1)), output_file)
      }
    )

    expect_error(
      read_neuromaps_volume(local_nifti_volume(), output_dir = output_dir),
      "expected.*10242"
    )
  })
})


describe("read_neuromaps_annotation", {
  it("rejects unusable breaks before reading any file", {
    gii_file <- file.path(
      withr::local_tempdir(),
      "source_hemi-L_feature.func.gii"
    )
    file.create(gii_file)
    local_mocked_bindings(
      read_gifti = function(...) cli::cli_abort("a file was read"),
      .package = "gifti"
    )

    expect_error(
      read_neuromaps_annotation(gii_file, breaks = c(1, 0)),
      "number of bins, or at least two increasing numbers"
    )
  })

  it("takes a single number as that many quantile bins", {
    gii_file <- file.path(
      withr::local_tempdir(),
      "source_hemi-L_feature.func.gii"
    )
    file.create(gii_file)
    local_mocked_bindings(
      read_gifti = function(...) {
        list(data = list(seq(0.01, 1, length.out = 10242L)))
      },
      .package = "gifti"
    )

    result <- read_neuromaps_annotation(gii_file, breaks = 3)

    expect_identical(result$region, c("bin 1", "bin 2", "bin 3"))
    expect_identical(lengths(result$vertices), c(3414L, 3414L, 3414L))
  })

  it("bins a continuous map on the edges given as breaks", {
    gii_file <- file.path(
      withr::local_tempdir(),
      "source_hemi-L_feature.func.gii"
    )
    file.create(gii_file)
    local_mocked_bindings(
      read_gifti = function(...) {
        list(data = list(rep_len(c(0.25, 0.75), 10242L)))
      },
      .package = "gifti"
    )

    result <- read_neuromaps_annotation(gii_file, breaks = c(0, 0.5, 1))

    expect_identical(result$region, c("bin 1", "bin 2"))
    expect_identical(lengths(result$vertices), c(5121L, 5121L))
  })

  it("skips label_table entries with zero matching vertices", {
    tmp_dir <- withr::local_tempdir()
    gii_file <- file.path(tmp_dir, "source_hemi-L_feature.func.gii")
    file.create(gii_file)

    local_mocked_bindings(
      read_gifti = function(...) {
        list(data = list(c(rep(1, 5000), rep(2, 5242))))
      },
      .package = "gifti"
    )

    label_tbl <- data.frame(
      id = c(1L, 2L, 999L),
      region = c("area_a", "area_b", "phantom"),
      stringsAsFactors = FALSE
    )

    result <- read_neuromaps_annotation(gii_file, label_table = label_tbl)

    expect_true("area_a" %in% result$region)
    expect_true("area_b" %in% result$region)
    expect_false("phantom" %in% result$region)
  })

  it("creates unknown region for unlabeled vertices", {
    tmp_dir <- withr::local_tempdir()
    gii_file <- file.path(tmp_dir, "source_hemi-L_feature.func.gii")
    file.create(gii_file)

    local_mocked_bindings(
      read_gifti = function(...) {
        list(data = list(c(rep(1, 5000), rep(0, 5242))))
      },
      .package = "gifti"
    )

    result <- read_neuromaps_annotation(gii_file, label_table = NULL)

    expect_true("unknown" %in% result$region)
    unknown_row <- result[result$region == "unknown", ]
    expect_identical(unknown_row$colour[1], "#BEBEBE")
  })
})


describe("read_volume dimensionality and reorientation", {
  it("reorients a non-RAS NIfTI to RAS when reorient is TRUE", {
    tmp <- withr::local_tempfile(fileext = ".nii.gz")
    vol <- array(0L, dim = c(3, 3, 3))
    vol[1, 1, 1] <- 5L
    nii <- RNifti::asNifti(vol)
    lpi_xform <- structure(diag(c(-1, -1, -1, 1)), code = 2L)
    RNifti::sform(nii) <- lpi_xform
    RNifti::qform(nii) <- lpi_xform
    RNifti::writeNifti(nii, tmp)

    result <- read_volume(tmp, reorient = TRUE)
    native <- read_volume(tmp, reorient = FALSE)

    expect_true(is.array(result))
    expect_identical(dim(result), c(3L, 3L, 3L))
    expect_identical(sum(result), 5L)
    expect_identical(which(result == 5L), 27L)
    expect_false(identical(as.integer(result), as.integer(native)))
  })

  it("aborts when the volume is not three-dimensional", {
    tmp <- withr::local_tempfile(fileext = ".nii.gz")
    vol <- array(1L, dim = c(3, 3, 3, 2))
    RNifti::writeNifti(as_oriented_nifti(vol), tmp)

    expect_error(read_volume(tmp), "Expected a 3D volume")
  })
})


describe("lut_combine", {
  it("combines multiple LUTs and drops NULL inputs", {
    a <- data.frame(idx = 0L, label = "Unknown", R = 0L, G = 0L, B = 0L, A = 0L)
    b <- data.frame(idx = 1L, label = "Region1", R = 5L, G = 6L, B = 7L, A = 0L)

    out <- lut_combine(a, NULL, b)

    expect_true(is_lut(out))
    expect_identical(nrow(out), 2L)
    expect_identical(out$idx, c(0L, 1L))
  })

  it("aligns columns present in only some tables with NA", {
    a <- data.frame(
      idx = 0L,
      label = "Unknown",
      R = 0L,
      G = 0L,
      B = 0L,
      A = 0L,
      type = "cortical",
      stringsAsFactors = FALSE
    )
    b <- data.frame(
      idx = 1L,
      label = "Region1",
      R = 5L,
      G = 6L,
      B = 7L,
      A = 0L,
      stringsAsFactors = FALSE
    )

    out <- lut_combine(a, b)

    expect_true("type" %in% names(out))
    expect_identical(out$type, c("cortical", NA_character_))
  })

  it("aborts when no LUTs are supplied", {
    expect_error(lut_combine(), "at least one LUT")
    expect_error(lut_combine(NULL), "at least one LUT")
  })

  it("aborts when an input is not a LUT", {
    a <- data.frame(idx = 0L, label = "Unknown", R = 0L, G = 0L, B = 0L, A = 0L)
    expect_error(lut_combine(a, data.frame(x = 1)), "must be LUTs")
  })

  it("warns about duplicate label indices", {
    a <- data.frame(idx = 1L, label = "Region1", R = 0L, G = 0L, B = 0L, A = 0L)
    b <- data.frame(idx = 1L, label = "Region2", R = 5L, G = 6L, B = 7L, A = 0L)

    expect_warning(lut_combine(a, b), "Duplicate label indices")
  })
})


describe("a context group through write_lut and read_lut", {
  it("survives the round trip instead of flattening to TRUE", {
    lut <- data.frame(
      idx = c(10L, 1001L, 1002L),
      label = c("thalamus", "ctx_a", "ctx_b"),
      R = 10L,
      G = 20L,
      B = 30L,
      A = 0L,
      context = c(NA, "cortex", "cortex"),
      stringsAsFactors = FALSE
    )
    path <- withr::local_tempfile(fileext = ".txt")

    write_lut(lut, path)
    back <- read_lut(path)

    expect_identical(back$context, c(NA, "cortex", "cortex"))
    expect_identical(lut_context_group(back), c(NA, "cortex", "cortex"))
    expect_identical(lut_is_context(back), c(FALSE, TRUE, TRUE))
  })
})


describe("affine_is_invertible", {
  it("accepts an affine that can place a voxel", {
    expect_true(affine_is_invertible(diag(c(-1, 1, 1, 1))))
  })

  it("rejects the all-zero matrix an unreadable header returns", {
    # A default header reads as a valid orientation without this.
    expect_false(affine_is_invertible(matrix(0, 4, 4)))
  })

  it("rejects a non-finite affine, where det() == 0 is NA not FALSE", {
    affine <- diag(c(-1, 1, 1, 1))
    affine[1, 1] <- NaN
    expect_false(affine_is_invertible(affine))
  })
})

describe("read_volume()", {
  # Exported, and until now only ever mocked: every other test in this package
  # replaces it. These pin the public contract, above all the orientation
  # promise, which is the reason it is exported at all.
  write_nifti <- function(arr, path, affine = NULL) {
    img <- RNifti::asNifti(arr)
    if (!is.null(affine)) {
      RNifti::qform(img) <- structure(affine, code = 2L)
    }
    RNifti::writeNifti(img, path)
    path
  }

  it("refuses a file that is not there", {
    expect_error(
      read_volume(file.path(tempdir(), "no-such-volume.nii.gz")),
      "Volume file not found"
    )
  })

  it("refuses a format it cannot read", {
    path <- withr::local_tempfile(fileext = ".img")
    writeLines("not a volume", path)
    expect_error(read_volume(path), "Unsupported volume format")
  })

  it("returns a 3D array whose class depends on the format", {
    # Documented rather than tidied: a NIfTI keeps RNifti's class and its
    # header, and `wholebrain_cortex_by_midline()` reads the affine off it via
    # `inherits(vol, "niftiImage")` to place the left/right midline. Stripping
    # the class sends that function to its file-reading fallback, which
    # decides hemisphere assignment, so it is not a tidy-up to make here.
    arr <- array(as.double(seq_len(24)), dim = c(2, 3, 4))
    path <- write_nifti(
      arr,
      withr::local_tempfile(fileext = ".nii.gz"),
      diag(c(1, 1, 1, 1))
    )
    out <- read_volume(path)
    expect_true(is.array(out))
    expect_identical(dim(out), c(2L, 3L, 4L))
    expect_s3_class(out, "niftiImage")
  })

  it("reorients to RAS+, and leaves the native order alone when asked not to", {
    # An LAS affine: x counts the opposite way to RAS, so reorienting has to
    # flip that axis and `reorient = FALSE` has to not. This is the promise a
    # build script depends on when it computes a bounding box the pipelines
    # will compare voxel coordinates against.
    arr <- array(as.double(seq_len(24)), dim = c(2, 3, 4))
    path <- write_nifti(
      arr,
      withr::local_tempfile(fileext = ".nii.gz"),
      diag(c(-1, 1, 1, 1))
    )

    native <- read_volume(path, reorient = FALSE)
    ras <- read_volume(path)

    expect_equal(as.vector(native), as.vector(arr))
    expect_equal(as.vector(ras), as.vector(arr[2:1, , , drop = FALSE]))
  })

  it("warns when the file declares no orientation to reorient from", {
    # writeNifti() leaves both qform and sform codes at zero unless an affine
    # is set, and a volume with no declared orientation cannot be reoriented.
    # Silently returning voxel order as though it were RAS is the trap.
    arr <- array(as.double(seq_len(24)), dim = c(2, 3, 4))
    path <- write_nifti(arr, withr::local_tempfile(fileext = ".nii.gz"))
    expect_warning(read_volume(path))
  })
})
