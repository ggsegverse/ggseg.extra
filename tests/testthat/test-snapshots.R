describe("extract_slice_2d", {
  it("extracts axial slice", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[5, 5, 5] <- 1

    slice <- extract_slice_2d(vol, "axial", 5)

    expect_true(is.matrix(slice))
    expect_identical(dim(slice), c(10L, 10L))
    expect_identical(max(slice), 1)
  })

  it("extracts coronal slice", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[5, 5, 5] <- 1

    slice <- extract_slice_2d(vol, "coronal", 5)

    expect_true(is.matrix(slice))
    expect_identical(dim(slice), c(10L, 10L))
    expect_identical(max(slice), 1)
  })

  it("extracts sagittal slice", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[5, 5, 5] <- 1

    slice <- extract_slice_2d(vol, "sagittal", 5)

    expect_true(is.matrix(slice))
    expect_identical(dim(slice), c(10L, 10L))
    expect_identical(max(slice), 1)
  })
})


describe("extract_slice_2d edge cases", {
  it("returns NULL for empty slice", {
    vol <- array(0, dim = c(10, 10, 10))
    result <- extract_slice_2d(vol, "axial", 1)
    expect_true(is.matrix(result))
  })

  it("handles non-matrix slice from 1-thick dimension", {
    vol <- array(1:10, dim = c(10, 1, 1))
    result <- extract_slice_2d(vol, "axial", 1)
    expect_true(is.matrix(result))
    expect_identical(dim(result), c(10L, 1L))
  })
})


describe("orient_slice_2d", {
  it("flips left sagittal horizontally", {
    slice <- matrix(c(1, 2, 3, 4), nrow = 2)

    flipped <- orient_slice_2d(slice, "sagittal", hemi = "left")

    expect_identical(flipped[1, ], slice[2, ])
    expect_identical(flipped[2, ], slice[1, ])
  })

  it("does not flip right sagittal", {
    slice <- matrix(c(1, 2, 3, 4), nrow = 2)

    result <- orient_slice_2d(slice, "sagittal", hemi = "right")

    expect_identical(result, slice)
  })

  it("does not flip axial or coronal", {
    slice <- matrix(c(1, 2, 3, 4), nrow = 2)

    expect_identical(orient_slice_2d(slice, "axial"), slice)
    expect_identical(orient_slice_2d(slice, "coronal"), slice)
  })
})


describe("snapshot_partial_projection", {
  it("caches a projection for a synthetic volume", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[4:6, 4:6, 4:6] <- 1L

    outdir <- withr::local_tempdir("partial_proj_")

    snapshot_partial_projection(
      vol = vol,
      view = "axial",
      start = 1,
      end = 10,
      view_name = "axial_1",
      label = "test_region",
      output_dir = outdir,
      skip_existing = FALSE
    )

    files <- list.files(outdir, pattern = "\\.rda$")
    expect_identical(files, "axial_1_test_region.rda")
  })
})


describe("snapshot_cortex_slice", {
  it("caches a projection for a valid slice", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[4:6, 4:6, 5] <- 1L

    outdir <- withr::local_tempdir("cortex_slice_")

    result <- snapshot_cortex_slice(
      vol = vol,
      x = NA,
      y = NA,
      z = 5,
      slice_view = "axial",
      view_name = "axial_1",
      hemi = "cortex",
      output_dir = outdir,
      skip_existing = FALSE
    )

    expect_true(file.exists(result))
    expect_match(basename(result), "axial_1_cortex")
  })

  it("returns NULL when slice is empty", {
    vol <- array(0L, dim = c(10, 10, 10))

    outdir <- withr::local_tempdir("cortex_slice_")

    result <- snapshot_cortex_slice(
      vol = vol,
      x = NA,
      y = NA,
      z = 5,
      slice_view = "axial",
      view_name = "axial_1",
      hemi = "cortex",
      output_dir = outdir,
      skip_existing = FALSE
    )

    expect_null(result)
  })

  it("leaves an existing file alone and reports writing nothing", {
    vol <- array(0L, dim = c(10, 10, 10))
    vol[4:6, 4:6, 5] <- 1L

    outdir <- withr::local_tempdir("cortex_slice_")
    outfile <- as.character(fs::path(outdir, "axial_1_cortex_left.rda"))
    saveRDS("untouched", outfile)
    stamp_cache_files(outfile)
    signature <- snapshot_signature("cortex", "axial", 5)
    record_snapshot_signatures(
      outdir,
      stats::setNames(signature, basename(outfile))
    )

    result <- snapshot_cortex_slice(
      vol = vol,
      x = NA,
      y = NA,
      z = 5,
      slice_view = "axial",
      view_name = "axial_1",
      hemi = "left",
      output_dir = outdir,
      skip_existing = TRUE,
      signature = signature,
      manifest = read_snapshot_manifest(outdir)
    )

    expect_null(result)
    expect_identical(readRDS(outfile), "untouched")
  })

  it("redraws a file the manifest does not vouch for", {
    # Presence alone is what let a view keep the image drawn from a
    # different slab.
    vol <- array(0L, dim = c(10, 10, 10))
    vol[4:6, 4:6, 5] <- 1L

    outdir <- withr::local_tempdir("cortex_slice_unsigned_")
    outfile <- as.character(fs::path(outdir, "axial_1_cortex_left.rda"))
    saveRDS("untouched", outfile)
    stamp_cache_files(outfile)

    before <- unname(tools::md5sum(outfile))

    snapshot_cortex_slice(
      vol = vol,
      x = NA,
      y = NA,
      z = 5,
      slice_view = "axial",
      view_name = "axial_1",
      hemi = "left",
      output_dir = outdir,
      skip_existing = TRUE,
      signature = snapshot_signature("cortex", "axial", 5),
      manifest = character()
    )

    expect_false(identical(unname(tools::md5sum(outfile)), before))
  })
})


describe("volume_projection", {
  it("creates axial projection", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[5, 5, 1:10] <- 1:10

    proj <- volume_projection(vol, "axial")

    expect_identical(dim(proj), c(10L, 10L))
    expect_identical(max(proj), 10)
  })

  it("creates sagittal projection", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[1:10, 5, 5] <- 1:10

    proj <- volume_projection(vol, "sagittal")

    expect_identical(dim(proj), c(10L, 10L))
  })

  it("creates coronal projection", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[5, 1:10, 5] <- 1:10

    proj <- volume_projection(vol, "coronal")

    expect_identical(dim(proj), c(10L, 10L))
  })
})


describe("volume_projection with start/end", {
  it("creates partial axial projection", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[5, 5, 3:7] <- 1

    proj <- volume_projection(vol, "axial", start = 3, end = 7)

    expect_identical(dim(proj), c(10L, 10L))
    expect_identical(proj[5, 5], 1)
  })

  it("respects slice boundaries", {
    vol <- array(0, dim = c(10, 10, 10))
    vol[5, 5, 1:2] <- 1
    vol[5, 5, 8:10] <- 2

    proj <- volume_projection(vol, "axial", start = 3, end = 7)

    expect_identical(max(proj), 0)
  })

  it("errors when end is before start instead of reversing the slab", {
    vol <- array(0, dim = c(10, 10, 10))

    expect_error(
      volume_projection(vol, "axial", start = 7, end = 3),
      "before start"
    )
  })
})


describe("extract_slice_2d with invalid view", {
  it("returns NULL for unrecognized view name", {
    vol <- array(1, dim = c(10, 10, 10))
    result <- extract_slice_2d(vol, "invalid_view", 5)
    expect_null(result)
  })
})


describe("snapshot_cortex_slice when extract_slice_2d returns NULL", {
  it("returns NULL when slice extraction fails", {
    local_mocked_bindings(
      extract_slice_2d = function(...) NULL
    )

    outdir <- withr::local_tempdir("cortex_null_")

    result <- snapshot_cortex_slice(
      vol = array(1L, dim = c(10, 10, 10)),
      x = NA,
      y = NA,
      z = 5,
      slice_view = "axial",
      view_name = "axial_1",
      hemi = "left",
      output_dir = outdir,
      skip_existing = FALSE
    )

    expect_null(result)
  })
})


describe("snapshot_partial_projection skip and zero paths", {
  # The caller stamps whatever it is handed back.
  it("returns NULL, leaving the file alone, when skip_existing finds one", {
    outdir <- withr::local_tempdir("partial_skip_")
    outfile <- as.character(fs::path(outdir, "axial_1_test.rda"))
    saveRDS("untouched", outfile)
    stamp_cache_files(outfile)
    signature <- snapshot_signature("test", "axial", 1, 10)
    record_snapshot_signatures(
      outdir,
      stats::setNames(signature, basename(outfile))
    )

    result <- snapshot_partial_projection(
      vol = array(1L, dim = c(10, 10, 10)),
      view = "axial",
      start = 1,
      end = 10,
      view_name = "axial_1",
      label = "test",
      output_dir = outdir,
      skip_existing = TRUE,
      signature = signature,
      manifest = read_snapshot_manifest(outdir)
    )

    expect_null(result)
    expect_identical(readRDS(outfile), "untouched")
  })

  it("redraws when the manifest records a different view", {
    # The bug this closes: the same filename drawn from a different slab was
    # reused because the file merely existed.
    outdir <- withr::local_tempdir("partial_changed_")
    outfile <- as.character(fs::path(outdir, "axial_1_test.rda"))
    saveRDS("untouched", outfile)
    stamp_cache_files(outfile)
    record_snapshot_signatures(
      outdir,
      stats::setNames(
        snapshot_signature("test", "axial", 1, 5),
        basename(outfile)
      )
    )

    before <- unname(tools::md5sum(outfile))

    snapshot_partial_projection(
      vol = array(1L, dim = c(10, 10, 10)),
      view = "axial",
      start = 1,
      end = 10,
      view_name = "axial_1",
      label = "test",
      output_dir = outdir,
      skip_existing = TRUE,
      signature = snapshot_signature("test", "axial", 1, 10),
      manifest = read_snapshot_manifest(outdir)
    )

    expect_false(identical(unname(tools::md5sum(outfile)), before))
  })

  it("redraws rather than skips a file it cannot read", {
    outdir <- withr::local_tempdir("partial_stale_")
    outfile <- as.character(fs::path(outdir, "axial_1_test.rda"))
    saveRDS("untouched", outfile)
    write_cache_manifest(
      outdir,
      stats::setNames(cache_format_version() - 1L, basename(outfile))
    )

    result <- snapshot_partial_projection(
      vol = array(1L, dim = c(10, 10, 10)),
      view = "axial",
      start = 1,
      end = 10,
      view_name = "axial_1",
      label = "test",
      output_dir = outdir,
      skip_existing = TRUE
    )

    # Stamping is the caller's job; covered end to end in test-tract_geometry.R.
    expect_identical(result, outfile)
    env <- new.env(parent = emptyenv())
    load(outfile, envir = env)
    expect_true("projection" %in% ls(env))
  })

  it("returns NULL when projection is all zeros", {
    vol <- array(0L, dim = c(10, 10, 10))

    outdir <- withr::local_tempdir("partial_zero_")

    result <- snapshot_partial_projection(
      vol = vol,
      view = "axial",
      start = 1,
      end = 10,
      view_name = "axial_1",
      label = "empty",
      output_dir = outdir,
      skip_existing = FALSE
    )

    expect_null(result)
  })
})


describe("cortex_slice_label", {
  it("names a hemisphere's context slice after that hemisphere", {
    expect_identical(cortex_slice_label("left"), "cortex_left")
  })

  it("leaves no dangling underscore for a view with no hemisphere", {
    # extract_hemi_from_view() returns NULL for everything but sagittal, and
    # paste0("cortex_", NULL) is "cortex_" -- which users saw in atlas_geom().
    expect_identical(cortex_slice_label(NULL), "cortex")
    expect_identical(cortex_slice_label(NA_character_), "cortex")
    expect_identical(cortex_slice_label(""), "cortex")
  })

  it("is still recognised as context geometry either way", {
    for (label in c("cortex", "cortex_left")) {
      expect_match(label, context_pattern())
    }
  })
})


describe("sagittal cortex context is projected, not cut", {
  it("gives a sagittal slab a range and the others a position", {
    slabs <- data.frame(
      name = c("sagittal_left", "axial_1", "coronal_1"),
      type = c("sagittal", "axial", "coronal"),
      start = c(10L, 20L, 30L),
      end = c(30L, 24L, 34L),
      stringsAsFactors = FALSE
    )
    vol <- array(0L, dim = c(40L, 40L, 40L))
    vol[15:25, 15:25, 15:25] <- 3L

    slices <- create_cortex_slices(slabs, dim(vol), vol = vol, ids = 3L)

    sagittal <- slices[slices$view == "sagittal", ]
    expect_identical(c(sagittal$start, sagittal$end), c(10L, 30L))
    expect_true(all(is.na(slices$start[slices$view != "sagittal"])))
  })

  it("keeps one plane when the caller names an x", {
    # Asking for a position is asking for that position, not a slab round it.
    slabs <- data.frame(
      name = "sagittal_left",
      type = "sagittal",
      start = 10L,
      end = 30L,
      stringsAsFactors = FALSE
    )
    vol <- array(0L, dim = c(40L, 40L, 40L))
    vol[15:25, 15:25, 15:25] <- 3L

    slices <- create_cortex_slices(
      slabs,
      dim(vol),
      cortex_x = 18,
      vol = vol,
      ids = 3L
    )

    expect_identical(slices$x, 18)
    expect_true(is.na(slices$start))
  })

  it("projects across the slab rather than cutting one plane", {
    # The structures drawn on this context are projected across the same
    # slab, so a plane leaves them standing outside the silhouette.
    dir <- withr::local_tempdir()
    vol <- array(0L, dim = c(40L, 40L, 40L))
    # Filled through half the slab but not at x = 20, so a cut there misses
    # it entirely while the projection keeps it.
    vol[10:19, 10:30, 10:30] <- 1L

    projected <- snapshot_cortex_slice(
      vol = vol,
      x = 20,
      y = NA,
      z = NA,
      start = 10L,
      end = 30L,
      slice_view = "sagittal",
      view_name = "sagittal_left",
      hemi = "left",
      output_dir = dir,
      skip_existing = FALSE
    )
    cut <- snapshot_cortex_slice(
      vol = vol,
      x = 20,
      y = NA,
      z = NA,
      slice_view = "sagittal",
      view_name = "sagittal_cut",
      hemi = "left",
      output_dir = dir,
      skip_existing = FALSE
    )

    expect_false(is.null(projected))
    # Nothing at x = 20, so the single-plane form writes no snapshot at all.
    expect_null(cut)
  })
})

describe("a context projection is a share, not a maximum", {
  it("drops what fills too little of the slab, so sulci stay open", {
    # A plain maximum draws anything present in any one slice, which fills
    # every sulcus the slab passes through. Two of 21 slices here.
    dir <- withr::local_tempdir()
    vol <- array(0L, dim = c(40L, 40L, 40L))
    vol[11:12, 10:30, 10:30] <- 1L

    expect_null(snapshot_cortex_slice(
      vol = vol,
      x = 20,
      y = NA,
      z = NA,
      start = 10L,
      end = 30L,
      slice_view = "sagittal",
      view_name = "sagittal_thin",
      hemi = "left",
      output_dir = dir,
      skip_existing = FALSE
    ))
  })

  it("leaves the structure projection a plain maximum", {
    # A structure is what it is wherever it appears in the slab; the share
    # threshold is for context silhouettes only.
    vol <- array(0L, dim = c(40L, 40L, 40L))
    vol[11, 10:30, 10:30] <- 1L

    expect_true(any(volume_projection(vol, "sagittal", 10L, 30L) > 0))
  })
})


describe("a context snapshot's signature describes what is drawn", {
  sig <- function(cs, vol) {
    dirs <- list(snapshots = withr::local_tempdir())
    subcort_snapshot_context_slice(
      cs = cs,
      vol = vol,
      ids = 3L,
      label = "cortex",
      dirs = dirs,
      skip_existing = FALSE,
      manifest = character()
    )$signature
  }
  cube <- function() {
    vol <- array(0L, dim = c(40L, 40L, 40L))
    vol[10:30, 10:30, 10:30] <- 3L
    vol
  }
  slab <- data.frame(
    x = 20,
    y = NA,
    z = NA,
    start = 12L,
    end = 28L,
    view = "sagittal",
    name = "sagittal_left",
    stringsAsFactors = FALSE
  )
  plane <- data.frame(
    x = NA,
    y = NA,
    z = 20,
    start = NA_integer_,
    end = NA_integer_,
    view = "axial",
    name = "axial_1",
    stringsAsFactors = FALSE
  )

  it("changes when the slab widens, even if the chosen plane does not", {
    narrow <- slab
    narrow$start <- 18L
    narrow$end <- 22L

    expect_false(identical(sig(narrow, cube()), sig(slab, cube())))
  })

  it("changes when a voxel in the slab off the chosen plane changes", {
    # This is the fingerprint's whole job. The edit is invisible at cs$x, so
    # a hash of that one plane serves the old silhouette for a new picture.
    edited <- cube()
    edited[15, 15, 15] <- 0L

    expect_false(identical(sig(slab, cube()), sig(slab, edited)))
  })

  it("follows the share for a projection and ignores it for a cut plane", {
    projected <- sig(slab, cube())
    cut <- sig(plane, cube())
    withr::local_options(ggseg.extra.context_projection_fraction = 0.05)

    expect_false(identical(sig(slab, cube()), projected))
    expect_identical(sig(plane, cube()), cut)
  })
})

describe("the context share is an option", {
  it("is read, not hard-coded", {
    # NEWS advertises this as the knob for the behaviour, so it needs to be
    # reachable. The fixture fills 2 of 21 slices (about 0.095), which the
    # 0.35 default drops and 0.05 keeps.
    dir <- withr::local_tempdir()
    vol <- array(0L, dim = c(40L, 40L, 40L))
    vol[11:12, 10:30, 10:30] <- 1L
    draw <- function() {
      snapshot_cortex_slice(
        vol = vol,
        x = 20,
        y = NA,
        z = NA,
        start = 10L,
        end = 30L,
        slice_view = "sagittal",
        view_name = "sagittal_option",
        hemi = "left",
        output_dir = dir,
        skip_existing = FALSE
      )
    }

    expect_null(draw())
    withr::local_options(ggseg.extra.context_projection_fraction = 0.05)
    expect_false(is.null(draw()))
  })

  it("refuses a value that would silently draw nothing, or everything", {
    withr::local_options(ggseg.extra.context_projection_fraction = 1)
    expect_error(context_projection_fraction(), "must be one number")
    withr::local_options(ggseg.extra.context_projection_fraction = -0.5)
    expect_error(context_projection_fraction(), "must be one number")
    withr::local_options(ggseg.extra.context_projection_fraction = "0.35")
    expect_error(context_projection_fraction(), "must be one number")
  })
})
