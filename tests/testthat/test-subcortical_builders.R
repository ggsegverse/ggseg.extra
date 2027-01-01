describe("subcortical_slabs", {
  vol <- array(0L, dim = c(20, 20, 20))
  vol[8:12, 6:14, 9:11] <- 17L

  it("produces the requested slab counts and types", {
    v <- subcortical_views(
      vol,
      idx = 17,
      coronal = 3,
      axial = 2,
      sagittal = 1
    )
    expect_identical(nrow(v), 6L)
    expect_identical(sum(v$type == "coronal"), 3L)
    expect_identical(sum(v$type == "axial"), 2L)
    expect_identical(sum(v$type == "sagittal"), 1L)
    expect_setequal(names(v), c("name", "type", "start", "end"))
  })

  it("slabs span the label bounding box on the right axis", {
    v <- subcortical_views(
      vol,
      idx = 17,
      coronal = 3,
      axial = 2,
      sagittal = 1
    )
    coronal <- v[v$type == "coronal", ]
    expect_identical(min(coronal$start), 6) # dim2 lower
    expect_lte(max(coronal$end), 14) # dim2 upper
    sagittal <- v[v$type == "sagittal", ]
    expect_identical(sagittal$start, 8) # dim1 lower
    expect_identical(sagittal$end, 12) # dim1 upper
  })

  it("pads the bounding box", {
    v <- subcortical_views(vol, idx = 17, sagittal = 1, pad = 2)
    expect_identical(v$start, 6) # min 8, padded by 2
    expect_identical(v$end, 14) # max 12, padded by 2
  })

  it("errors when no labels are present", {
    expect_error(
      subcortical_views(vol, idx = 999, coronal = 1),
      "None of"
    )
  })

  it("errors when no orientation is requested", {
    expect_error(subcortical_views(vol, idx = 17), "at least one slab")
  })

  it("reads a path volume in the builder's reorient frame (round-trip)", {
    arr <- array(0L, dim = c(10, 12, 14))
    arr[2:4, 5:9, 8:12] <- 17L
    f <- withr::local_tempfile(fileext = ".nii.gz")
    # Non-RAS on disk, so read_volume() must reorient.
    img <- RNifti::asNifti(arr)
    RNifti::sform(img) <- structure(diag(4), code = 2L)
    RNifti::orientation(img) <- "LAS"
    RNifti::writeNifti(img, f)

    from_path <- subcortical_views(f, idx = 17, coronal = 2, axial = 2)
    from_frame <- subcortical_views(
      read_volume(f, reorient = TRUE),
      idx = 17,
      coronal = 2,
      axial = 2
    )
    expect_identical(from_path, from_frame)
  })
})


describe("lut_add / lut_combine", {
  base <- data.frame(
    stringsAsFactors = FALSE,
    idx = 0L,
    label = "Unknown",
    R = 0L,
    G = 0L,
    B = 0L,
    A = 0L
  )

  it("appends recycled rows", {
    out <- lut_add(
      base,
      idx = 20001:20002,
      label = c("Left-Hippocampus-ant", "Left-Hippocampus-post"),
      R = c(220, 60),
      G = c(190, 140),
      B = c(30, 200)
    )
    expect_identical(nrow(out), 3L)
    expect_true(all(c(20001L, 20002L) %in% out$idx))
    expect_true(is_lut(out))
  })

  it("recycles a scalar channel", {
    out <- lut_add(base, idx = 1:3, label = "x", R = 10, G = 20, B = 30)
    expect_identical(out$R[out$idx %in% 1:3], c(10L, 10L, 10L))
  })

  it("combines tables and aligns a missing type column", {
    a <- data.frame(
      idx = 1L,
      label = "a",
      R = 1L,
      G = 1L,
      B = 1L,
      A = 0L,
      type = "subcortical",
      stringsAsFactors = FALSE
    )
    b <- data.frame(
      stringsAsFactors = FALSE,
      idx = 2L,
      label = "b",
      R = 2L,
      G = 2L,
      B = 2L,
      A = 0L
    )
    out <- lut_combine(a, b)
    expect_identical(nrow(out), 2L)
    expect_true("type" %in% names(out))
    expect_true(is.na(out$type[out$idx == 2]))
  })

  it("warns on duplicate indices", {
    a <- data.frame(
      stringsAsFactors = FALSE,
      idx = 1L,
      label = "a",
      R = 1L,
      G = 1L,
      B = 1L,
      A = 0L
    )
    expect_warning(lut_combine(a, a), "Duplicate")
  })

  it("rejects non-LUTs", {
    expect_error(lut_combine(data.frame(x = 1)), "LUT")
    expect_error(lut_add(data.frame(x = 1), 1, "a", 1, 1, 1), "LUT")
  })

  it("errors instead of mis-recycling a mismatched-length label", {
    expect_error(
      lut_add(
        base,
        idx = 1:4,
        label = c("a", "b", "c"),
        R = 1,
        G = 1,
        B = 1
      ),
      "label.*must have length 1 or 4"
    )
  })

  it("errors instead of mis-recycling a mismatched-length channel", {
    expect_error(
      lut_add(base, idx = 1:4, label = "x", R = c(1, 2, 3), G = 1, B = 1),
      "R.*must have length 1 or 4"
    )
  })
})

describe("create_subcortical_from_volume slab specs", {
  it("exposes slabs as a formal (whole-brain forwards it)", {
    expect_true("slabs" %in% names(formals(create_subcortical_from_volume)))
  })

  it("expands a slabs list spec via subcortical_views()", {
    vol <- array(0L, dim = c(20, 20, 20))
    vol[8:12, 6:14, 9:11] <- 17L
    out <- resolve_subcort_slabs_spec(
      list(idx = 17, coronal = 3, axial = 2),
      vol
    )
    expect_s3_class(out, "data.frame")
    expect_identical(nrow(out), 5L)
    expect_setequal(out$type, c("coronal", "axial"))
  })

  it("passes a data.frame slabs table through unchanged", {
    df <- data.frame(
      stringsAsFactors = FALSE,
      name = "v",
      type = "coronal",
      start = 1L,
      end = 2L
    )
    expect_identical(resolve_subcort_slabs_spec(df, NULL), df)
  })

  it("passes NULL slabs through unchanged", {
    expect_null(resolve_subcort_slabs_spec(NULL, NULL))
  })

  it("combines a list of views tables", {
    df <- data.frame(name = "a", type = "axial", start = 1, end = 2)
    out <- resolve_subcort_slabs_spec(
      list(df, schematic_views("b", "x")),
      NULL
    )
    expect_identical(out$name, c("a", "b"))
  })

  it("errors on a non-list, non-data.frame slabs value", {
    expect_error(resolve_subcort_slabs_spec(42, NULL), "a data.frame")
  })
})

describe("the views/slabs rename", {
  it("subcortical_slabs() warns and returns what subcortical_views() does", {
    vol <- array(0L, dim = c(20, 20, 20))
    vol[8:12, 6:14, 9:11] <- 17L

    expect_snapshot(
      old <- subcortical_slabs(vol, idx = 17, coronal = 3, axial = 2)
    )
    expect_identical(
      old,
      subcortical_views(vol, idx = 17, coronal = 3, axial = 2)
    )
  })

  it("accepts `views` without a warning", {
    # `class =` is load-bearing: expect_no_warning() misses lifecycle.
    expect_no_warning(
      resolve_renamed_views("V", lifecycle::deprecated(), "f"),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(
      resolve_renamed_views("V", lifecycle::deprecated(), "f"),
      "V"
    )
  })

  it("accepts the old `slabs` spelling, with a warning, and forwards it", {
    expect_snapshot(got <- resolve_renamed_views(NULL, "S", "f"))
    expect_identical(got, "S")
  })

  it("refuses both spellings at once", {
    expect_snapshot(
      error = TRUE,
      resolve_renamed_views("V", "S", "f")
    )
  })

  it("passes NULL through, so the creators still build their defaults", {
    expect_null(resolve_renamed_views(NULL, lifecycle::deprecated(), "f"))
  })
})


describe("the labels/idx rename", {
  vol <- array(0L, dim = c(20, 20, 20))
  vol[8:12, 6:14, 9:11] <- 17L

  it("subcortical_views() takes the old `labels` spelling", {
    # `class =` is load-bearing: expect_no_warning() misses lifecycle.
    expect_warning(
      old <- subcortical_views(vol, labels = 17, coronal = 3, axial = 2),
      class = "lifecycle_warning_deprecated"
    )
    expect_no_warning(
      new <- subcortical_views(vol, idx = 17, coronal = 3, axial = 2),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(old, new)
  })

  it("refuses both spellings at once", {
    expect_error(
      subcortical_views(vol, idx = 17, labels = 17, coronal = 3),
      "not both"
    )
  })

  it("still requires a label id", {
    expect_error(subcortical_views(vol, coronal = 3), "must name at least one")
  })
})

describe("resolve_renamed_arg()", {
  # Every rename shim routes through this helper, and the end-to-end tests for
  # prepare_subcortical_mni152() cannot reach past check_fs() to see what was
  # forwarded. Covering the helper directly covers the value for all of them.
  shim <- function(idx = NULL, labels = lifecycle::deprecated()) {
    resolve_renamed_arg(idx, labels, "shim", "labels", "idx", "1.9.9.9174")
  }

  it("returns the new spelling untouched", {
    expect_identical(shim(idx = c(10L, 11L)), c(10L, 11L))
  })

  it("returns NULL when neither spelling is supplied", {
    expect_null(shim())
  })

  it("forwards the deprecated spelling's value, not just a warning", {
    withr::local_options(lifecycle_verbosity = "quiet")
    expect_identical(shim(labels = c(10L, 11L)), c(10L, 11L))
  })

  it("warns when the deprecated spelling is used", {
    withr::local_options(lifecycle_verbosity = "warning")
    expect_warning(
      shim(labels = 10L),
      class = "lifecycle_warning_deprecated"
    )
  })

  it("aborts on both spellings without warning first", {
    withr::local_options(lifecycle_verbosity = "warning")
    expect_no_warning(
      expect_error(shim(idx = 10L, labels = 11L), "not both"),
      class = "lifecycle_warning_deprecated"
    )
  })
})
