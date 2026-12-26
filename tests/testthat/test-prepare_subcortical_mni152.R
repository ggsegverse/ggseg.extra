describe("prepare_subcortical_mni152 registration", {
  right_handed_volume <- function(envir = parent.frame()) {
    tmp <- withr::local_tempfile(fileext = ".nii.gz", .local_envir = envir)
    img <- RNifti::asNifti(array(0L, dim = c(4, 4, 4)))
    RNifti::pixdim(img) <- c(1, 1, 1)
    RNifti::qform(img) <- structure(diag(4), code = 1L)
    RNifti::sform(img) <- structure(diag(4), code = 1L)
    RNifti::writeNifti(img, tmp)
    tmp
  }

  # NIfTI-1 "method 1" (both xform codes 0) declares no affine at all, so the
  # handedness mni152.register.dat depends on is simply unknown.
  affineless_volume <- function(envir = parent.frame()) {
    tmp <- withr::local_tempfile(fileext = ".nii.gz", .local_envir = envir)
    img <- RNifti::asNifti(array(0L, dim = c(4, 4, 4)))
    RNifti::pixdim(img) <- c(1, 1, 1)
    RNifti::writeNifti(img, tmp)
    tmp
  }

  it("refuses mni152 when the header declares no affine at all", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    vol_file <- affineless_volume()
    skip_if_not(attr(RNifti::xform(RNifti::readNifti(vol_file)), "code") == 0L)

    expect_error(
      prepare_subcortical_mni152(vol_file, verbose = FALSE),
      "orientation is unknown"
    )
  })

  it("refuses mni152 when the affine is declared but singular", {
    local_mocked_bindings(check_fs = function(...) TRUE)
    tmp <- withr::local_tempfile(fileext = ".nii.gz")
    img <- RNifti::asNifti(array(0L, dim = c(4, 4, 4)))
    RNifti::pixdim(img) <- c(1, 1, 1)
    singular <- diag(4)
    singular[1, 1] <- 0
    RNifti::sform(img) <- structure(singular, code = 2L)
    RNifti::writeNifti(img, tmp)

    expect_error(
      prepare_subcortical_mni152(tmp, verbose = FALSE),
      "orientation is unknown"
    )
  })

  it("reorders a right-handed volume to LAS before its default registration", {
    # registration = "mni152" assumes an LAS grid; a right-handed volume is
    # reordered (losslessly) rather than refused, and the pipeline goes on
    # with the copy. An empty subjects dir stops it at the next step.
    las <- local_nifti_volume()
    reoriented <- character()
    local_mocked_bindings(
      check_fs = function(...) TRUE,
      # The registration file lives in a FreeSurfer install; the test is
      # about the guard, so the lookup after it is a no-op here.
      resolve_registration = function(...) invisible(NULL),
      reorient_volume = function(input_volume, ...) {
        reoriented <<- c(reoriented, input_volume)
        las
      }
    )
    vol_file <- right_handed_volume()

    expect_message(
      expect_error(
        prepare_subcortical_mni152(
          vol_file,
          subjects_dir = withr::local_tempdir(),
          verbose = FALSE
        ),
        "aseg not found"
      ),
      class = "ggseg_extra_mni152_reoriented"
    )
    expect_identical(reoriented, vol_file)
  })
})


describe("aseg_subcortical_idx", {
  it("returns the 14 lumped subcortical aseg ids as integers", {
    ids <- aseg_subcortical_idx()
    expect_type(ids, "integer")
    expect_length(ids, 14)
    # thalamus, hippocampus, accumbens (left/right)
    expect_true(all(c(10L, 49L, 17L, 53L, 26L, 58L) %in% ids))
    # cortex / white matter must NOT be in the replaced set
    expect_false(any(c(2L, 41L, 3L, 42L) %in% ids))
  })
})

describe("embed_labels_in_aseg", {
  it("blanks replaced structures and stamps parcels, keeping other context", {
    # 10, 49 = replaced subcortical; 42 = cortex, 2 = white matter (context)
    aseg <- array(c(10L, 42L, 49L, 2L), dim = c(2, 2, 1))
    parcels <- array(c(211L, 0L, 0L, 0L), dim = c(2, 2, 1))

    out <- embed_labels_in_aseg(aseg, parcels, c(10L, 49L))

    expect_identical(out[1, 1, 1], 211L) # parcel stamped where thalamus was
    expect_identical(out[2, 1, 1], 42L) # cortex context preserved
    expect_identical(out[1, 2, 1], 0L) # replaced structure blanked, no parcel
    expect_identical(out[2, 2, 1], 2L) # white-matter context preserved
  })

  it("lets parcels win over surviving context where they overlap", {
    aseg <- array(c(42L, 42L), dim = c(2, 1, 1))
    parcels <- array(c(300L, 0L), dim = c(2, 1, 1))

    out <- embed_labels_in_aseg(aseg, parcels, integer(0))

    expect_identical(out[1, 1, 1], 300L) # parcel overrides cortex
    expect_identical(out[2, 1, 1], 42L) # untouched context kept
  })

  it("preserves the input dimensions", {
    aseg <- array(sample(0:60, 24, replace = TRUE), dim = c(2, 3, 4))
    parcels <- array(0L, dim = c(2, 3, 4))
    out <- embed_labels_in_aseg(aseg, parcels, aseg_subcortical_idx())
    expect_identical(dim(out), c(2L, 3L, 4L))
  })
})

describe("validate_labels_clear_of_aseg", {
  it("aborts when a parcel id is also a surviving aseg id", {
    aseg <- array(c(0L, 16L, 42L, 10L), dim = c(2, 2, 1))

    expect_error(
      validate_labels_clear_of_aseg(c(16L, 1001L), aseg, c(10L, 49L)),
      "16"
    )
  })

  it("accepts parcel ids clear of the aseg context", {
    aseg <- array(c(0L, 16L, 42L, 10L), dim = c(2, 2, 1))

    expect_no_error(validate_labels_clear_of_aseg(
      c(1001L, 1002L),
      aseg,
      c(10L, 49L)
    ))
  })

  it("accepts parcel ids that reuse a replaced aseg id", {
    aseg <- array(c(0L, 16L, 42L, 10L), dim = c(2, 2, 1))

    expect_no_error(validate_labels_clear_of_aseg(10L, aseg, c(10L, 49L)))
  })
})

describe("prepare_subcortical_mni152", {
  it("embeds MNI152 parcels into the fsaverage5 aseg context", {
    skip_if(!freesurfer::have_fs(), "FreeSurfer not available")

    aseg_mgz <- fsaverage5_file("mri", "aseg.mgz")
    skip_if(!file.exists(aseg_mgz), "fsaverage5 aseg not available")
    reg <- file.path(freesurfer::fs_dir(), "average", "mni152.register.dat")
    skip_if(!file.exists(reg), "mni152.register.dat not available")

    # a minimal parcellation on the FSL-MNI152 1mm grid with two central blobs
    arr <- array(0L, dim = c(182L, 218L, 182L))
    arr[89:93, 108:112, 90:94] <- 211L
    arr[95:99, 108:112, 90:94] <- 212L
    vol <- RNifti::asNifti(arr)
    RNifti::pixdim(vol) <- c(1, 1, 1)
    # FreeSurfer refuses to orient a volume with no valid qform or sform and
    # says so on stderr, so give the fixture the real FSL-MNI152 1mm affine.
    RNifti::sform(vol) <- structure(
      matrix(
        c(-1, 0, 0, 90, 0, 1, 0, -126, 0, 0, 1, -72, 0, 0, 0, 1),
        nrow = 4,
        byrow = TRUE
      ),
      code = 4L
    )
    in_path <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(vol, in_path)

    merged <- prepare_subcortical_mni152(
      input_volume = in_path,
      idx = c(211L, 212L),
      verbose = FALSE
    )

    expect_named(merged, c("volume", "lut"))
    expect_true(file.exists(merged$volume))
    expect_true(all(c("idx", "label", "R", "G", "B") %in% names(merged$lut)))
    # the two parcels are named in the returned colour table
    expect_true(all(c(211L, 212L) %in% merged$lut$idx))
  })
})


describe("prepare_subcortical_mni152 registration call", {
  # The end-to-end test needs a real FreeSurfer.

  dims <- c(4L, 4L, 4L)
  # A declared LAS affine on the reference tkreg frame.
  write_vol <- function(arr, path, voxel = 1) {
    img <- RNifti::asNifti(arr)
    RNifti::pixdim(img) <- rep(voxel, 3)
    sform <- diag(c(-voxel, voxel, voxel, 1))
    sform[1:3, 4] <- mni152_frame_origin(dim(arr)[1:3], voxel)
    RNifti::sform(img) <- structure(sform, code = 2L)
    RNifti::writeNifti(img, path)
    path
  }

  # 999 is in the volume but absent from `labels`.
  make_parcels <- function() {
    parcels <- array(0L, dim = dims)
    parcels[1, 1, 1] <- 211L
    parcels[2, 1, 1] <- 212L
    parcels[3, 1, 1] <- 999L
    parcels
  }

  # What the resample "returns" differs from what it was given, so reading the
  # un-resampled input instead of the command's output is detectable.
  make_registered <- function() {
    registered <- array(0L, dim = dims)
    registered[1, 2, 1] <- 211L
    registered[2, 2, 1] <- 212L
    registered
  }

  local_mock_prepare_deps <- function(seen, env = parent.frame()) {
    aseg <- array(2L, dim = dims)
    aseg[1:2, 2, 1] <- 10L

    local_mocked_bindings(check_fs = function(...) TRUE, .env = env)
    local_mocked_bindings(
      read_fs_color_lut = function() {
        data.frame(
          stringsAsFactors = FALSE,
          idx = 2L,
          label = "wm",
          R = 1L,
          G = 1L,
          B = 1L,
          A = 0L
        )
      },
      .env = env
    )
    local_mocked_bindings(
      mri_convert = function(file, outfile, ...) write_vol(aseg, outfile),
      mri_vol2vol = function(mov, targ, reg, outfile, interp, ...) {
        # Read while it is still there: the mov volume is a tempfile the
        # caller unlinks on exit.
        seen$mov_ids <- sort(unique(as.integer(
          as.array(RNifti::readNifti(mov))
        )))
        seen$targ <- targ
        seen$reg <- reg
        seen$interp <- interp
        write_vol(make_registered(), outfile)
      },
      .package = "freesurfer",
      .env = env
    )
  }

  local_subjects_dir <- function(env = parent.frame()) {
    subjects_dir <- withr::local_tempdir(.local_envir = env)
    dir.create(
      file.path(subjects_dir, "fsaverage5", "mri"),
      recursive = TRUE
    )
    file.create(file.path(subjects_dir, "fsaverage5", "mri", "aseg.mgz"))
    subjects_dir
  }

  it("resamples the parcels onto the aseg grid with nearest neighbour", {
    in_path <- withr::local_tempfile(fileext = ".nii.gz")
    write_vol(make_parcels(), in_path)
    subjects_dir <- local_subjects_dir()
    seen <- new.env(parent = emptyenv())
    local_mock_prepare_deps(seen)

    merged <- prepare_subcortical_mni152(
      input_volume = in_path,
      idx = c(211L, 212L),
      registration = "header",
      subjects_dir = subjects_dir,
      verbose = FALSE
    )

    expect_identical(seen$interp, "nearest")
    expect_identical(seen$reg, "header")
    expect_identical(
      seen$targ,
      as.character(fs::path(subjects_dir, "fsaverage5", "mri", "aseg.mgz"))
    )
    # Only the requested parcels are handed over; 999 is left behind.
    expect_identical(seen$mov_ids, c(0L, 211L, 212L))

    out <- as.array(RNifti::readNifti(merged$volume))
    # The *resampled* parcels are what gets embedded, at their new positions,
    # replacing the structure they subdivide; the rest stays context.
    expect_identical(out[1, 2, 1], 211L)
    expect_identical(out[2, 2, 1], 212L)
    # The positions the parcels occupied *before* resampling hold context, so
    # reading the un-resampled input instead of the command's output fails.
    expect_identical(out[1, 1, 1], 2L)
    expect_identical(out[2, 1, 1], 2L)
    expect_identical(out[4, 4, 4], 2L)
  })

  it("hands the wrapper the resolved registration, not the argument", {
    # registration = "header" resolves to itself.
    local_mock_mni152_path()
    lta <- withr::local_tempfile(fileext = ".lta")
    local_mocked_bindings(
      lta_from_register_dat = function(path, mov, targ, ...) lta
    )

    in_path <- withr::local_tempfile(fileext = ".nii.gz")
    write_vol(make_parcels(), in_path)
    subjects_dir <- local_subjects_dir()
    seen <- new.env(parent = emptyenv())
    local_mock_prepare_deps(seen)

    prepare_subcortical_mni152(
      input_volume = in_path,
      idx = c(211L, 212L),
      registration = "mni152",
      subjects_dir = subjects_dir,
      verbose = FALSE
    )

    expect_identical(seen$reg, lta)
    expect_false(identical(seen$reg, "mni152"))
  })

  it("carries a 2 mm grayordinate volume through to the registration", {
    # A 2 mm volume sharing the reference field of view.
    local_mock_mni152_path()
    lta <- withr::local_tempfile(fileext = ".lta")
    local_mocked_bindings(
      lta_from_register_dat = function(path, mov, targ, ...) lta
    )

    in_path <- withr::local_tempfile(fileext = ".nii.gz")
    write_vol(make_parcels(), in_path, voxel = 2)

    subjects_dir <- local_subjects_dir()
    seen <- new.env(parent = emptyenv())
    local_mock_prepare_deps(seen)

    expect_no_condition(
      merged <- prepare_subcortical_mni152(
        input_volume = in_path,
        idx = c(211L, 212L),
        registration = "mni152",
        subjects_dir = subjects_dir,
        verbose = FALSE
      ),
      class = "ggseg_extra_mni152_displacement_warning"
    )

    expect_identical(seen$reg, lta)
    expect_true(file.exists(merged$volume))
  })
})


describe("check_fs_output", {
  it("passes a file the command wrote", {
    output <- withr::local_tempfile()
    writeLines("data", output)

    expect_identical(check_fs_output(output, "mri_convert", "aseg.mgz"), output)
  })

  it("aborts when the command left nothing, or an empty file", {
    missing <- withr::local_tempfile()
    empty <- withr::local_tempfile()
    file.create(empty)

    expect_error(
      check_fs_output(missing, "mri_convert", "aseg.mgz"),
      "mri_convert.*produced no output"
    )
    expect_error(
      check_fs_output(empty, "mri_vol2vol", "parcels.nii.gz"),
      "mri_vol2vol.*produced no output"
    )
  })
})


describe("the labels/idx rename", {
  it("aseg_subcortical_labels() warns and returns the new function's ids", {
    # `class =` is load-bearing: expect_no_warning() misses lifecycle.
    expect_warning(
      old <- aseg_subcortical_labels(),
      class = "lifecycle_warning_deprecated"
    )
    expect_identical(old, aseg_subcortical_idx())
  })

  it("prepare_subcortical_mni152() warns on the old `labels` spelling", {
    expect_warning(
      try(
        prepare_subcortical_mni152("missing.nii.gz", labels = 211L),
        silent = TRUE
      ),
      class = "lifecycle_warning_deprecated"
    )
  })

  it("prepare_subcortical_mni152() warns on `replace_labels`", {
    expect_warning(
      try(
        prepare_subcortical_mni152("missing.nii.gz", replace_labels = 10L),
        silent = TRUE
      ),
      class = "lifecycle_warning_deprecated"
    )
  })

  it("prepare_subcortical_mni152() refuses both spellings at once", {
    expect_error(
      prepare_subcortical_mni152("missing.nii.gz", idx = 211L, labels = 211L),
      "not both"
    )
  })
})
