describe("mesh_tkras_to_world()", {
  mesh <- function() {
    list(
      vertices = data.frame(x = c(1, -2, 3), y = c(4, 5, -6), z = c(7, -8, 9)),
      faces = data.frame(i = 1L, j = 2L, k = 3L)
    )
  }

  it("leaves a mesh alone under the identity", {
    # Which is what a FreeSurfer-conformed volume produces, and is why the
    # missing transform was invisible: every atlas built from conformed data
    # was correct by coincidence.
    out <- mesh_tkras_to_world(mesh(), diag(4))
    expect_equal(out$vertices, mesh()$vertices, ignore_attr = TRUE)
  })

  it("reflects x when the transform does", {
    flip <- diag(4)
    flip[1, 1] <- -1
    out <- mesh_tkras_to_world(mesh(), flip)
    expect_identical(out$vertices$x, -mesh()$vertices$x)
    expect_identical(out$vertices$y, mesh()$vertices$y)
  })

  it("permutes axes when the transform does", {
    # MCALT's real transform: x negated, y and z swapped.
    m <- rbind(c(-1, 0, 0, 0), c(0, 0, -1, 0), c(0, 1, 0, 0), c(0, 0, 0, 1))
    out <- mesh_tkras_to_world(mesh(), m)
    expect_identical(out$vertices$x, -mesh()$vertices$x)
    expect_identical(out$vertices$y, -mesh()$vertices$z)
    expect_identical(out$vertices$z, mesh()$vertices$y)
  })

  it("carries the translation", {
    m <- diag(4)
    m[1:3, 4] <- c(10, -20, 30)
    out <- mesh_tkras_to_world(mesh(), m)
    expect_identical(out$vertices$x, mesh()$vertices$x + 10)
    expect_identical(out$vertices$z, mesh()$vertices$z + 30)
  })

  it("passes a NULL mesh or transform straight through", {
    expect_null(mesh_tkras_to_world(NULL, diag(4)))
    expect_identical(mesh_tkras_to_world(mesh(), NULL), mesh())
  })

  it("keeps the faces", {
    out <- mesh_tkras_to_world(mesh(), diag(4))
    expect_identical(out$faces, mesh()$faces)
  })
})


describe("a tessellated structure keeps its side", {
  it("puts a left-sided label on the left of a non-conformed volume", {
    # The regression this file exists for. tkRAS is derived from a volume's
    # dimensions alone, so for a volume that is not in FreeSurfer's conformed
    # order the x axis can come back reflected -- and a mesh on the wrong
    # side is a defect, not an approximation, however tight its vertices are.
    skip_if_no_freesurfer()

    # Two blobs either side of the midline, in a right-handed (RAS) volume:
    # +x is anatomical right, so label 10 is left and label 20 is right.
    arr <- array(0L, dim = c(40L, 40L, 40L))
    arr[8:14, 18:24, 18:24] <- 10L
    arr[26:32, 18:24, 18:24] <- 20L
    img <- RNifti::asNifti(
      arr,
      reference = list(
        sform_code = 1L,
        srow_x = c(1, 0, 0, -20),
        srow_y = c(0, 1, 0, -20),
        srow_z = c(0, 0, 1, -20)
      )
    )
    volume <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(img, volume)
    expect_gt(det(RNifti::xform(RNifti::readNifti(volume))[1:3, 1:3]), 0)

    work <- withr::local_tempdir()
    tkr <- get_tkras_to_world(volume)
    side <- function(id) {
      mesh <- tessellate_label(
        volume_file = volume,
        label_id = id,
        output_dir = work,
        verbose = FALSE,
        skip_existing = FALSE
      )
      mean(as.matrix(mesh_tkras_to_world(mesh, tkr)$vertices)[, 1])
    }

    expect_lt(side(10L), 0)
    expect_gt(side(20L), 0)
  })
})


describe("check_mesh_hemispheres()", {
  meshes_with <- function(x_left, x_right, hemis = c("left", "right")) {
    mesh <- function(x) {
      list(
        vertices = data.frame(x = c(x, x + 1), y = 0:1, z = 0:1),
        faces = data.frame(i = 1L, j = 2L, k = 1L)
      )
    }
    out <- data.frame(
      label = c("a", "b"),
      hemi = hemis,
      stringsAsFactors = FALSE
    )
    out$mesh <- list(mesh(x_left), mesh(x_right))
    out
  }

  it("passes meshes that honour the convention", {
    expect_no_error(check_mesh_hemispheres(meshes_with(-20, 20)))
  })

  it("aborts on mirrored meshes", {
    # The MCALT shape: left-labelled structures sitting right of the midline.
    expect_error(
      check_mesh_hemispheres(meshes_with(20, -20)),
      "wrong side of the midline"
    )
  })

  it("names both averages so the direction is readable", {
    expect_error(check_mesh_hemispheres(meshes_with(20, -20)), "20.5")
  })

  it("ignores meshes from only one hemisphere", {
    # Nothing to compare, so nothing to claim.
    expect_no_error(
      check_mesh_hemispheres(meshes_with(-20, -18, hemis = c("left", "left")))
    )
  })

  it("ignores structures with no hemisphere", {
    expect_no_error(
      check_mesh_hemispheres(meshes_with(20, -20, hemis = c(NA, NA)))
    )
  })

  it("ignores a row whose mesh is missing", {
    m <- meshes_with(-20, 20)
    m$mesh[1] <- list(NULL)
    expect_no_error(check_mesh_hemispheres(m))
  })

  it("passes a frame with no meshes in it", {
    # A subcortical atlas can legitimately carry none.
    expect_no_error(check_mesh_hemispheres(data.frame(label = "a")))
    expect_no_error(check_mesh_hemispheres(NULL))
  })
})


describe("the hemisphere contract is checked where atlases are built", {
  # These drive the real assembly functions rather than a hand-made frame.
  # The check was vacuous in production for exactly that reason: it was
  # handed `components$meshes_df`, which build_atlas_components() keeps to
  # `label` and `mesh`, so it read an absent `hemi` and passed everything.
  # A unit test on a frame that happens to carry `hemi` cannot see that.
  mesh_at <- function(x) {
    list(
      vertices = data.frame(x = x + c(0, 1, 0), y = c(0, 0, 1), z = c(0, 0, 0)),
      faces = data.frame(i = 1, j = 2, k = 3)
    )
  }
  subcortical_components <- function(x_left, x_right) {
    d <- data.frame(
      label = c("Left-Caudate", "Right-Caudate"),
      hemi = c("left", "right"),
      region = c("caudate", "caudate"),
      colour = c("#FF0000", "#00FF00"),
      stringsAsFactors = FALSE
    )
    d$mesh <- list(mesh_at(x_left), mesh_at(x_right))
    build_atlas_components(d)
  }

  it("stops a mirrored subcortical atlas being assembled", {
    expect_error(
      subcort_assemble_3d("test", subcortical_components(20, -20)),
      "wrong side of the midline"
    )
  })

  it("lets a subcortical atlas that honours the convention through", {
    expect_no_error(subcort_assemble_3d(
      "test",
      subcortical_components(-20, 20)
    ))
  })

  it("still checks after labels without geometry are dropped", {
    # subcort_assemble_full() checks again on its own components, so the
    # second call site has to carry the hemisphere too.
    comps <- subcortical_components(20, -20)
    expect_error(
      check_mesh_hemispheres(
        comps$meshes_df,
        hemi = hemi_for_labels(comps$core, comps$meshes_df$label)
      ),
      "wrong side of the midline"
    )
  })

  points_at <- function(x) {
    cbind(x = x + c(0, 1, 2), y = c(0, 1, 2), z = c(0, 1, 2))
  }
  tract_step1 <- function(x_left, x_right) {
    cl <- data.frame(label = c("lh.cst", "rh.cst"), stringsAsFactors = FALSE)
    cl$points <- list(points_at(x_left), points_at(x_right))
    cl$tangents <- list(points_at(0), points_at(0))
    list(
      atlas_name = "t",
      palette = NULL,
      core = data.frame(
        hemi = c("left", "right"),
        region = c("cst", "cst"),
        label = c("lh.cst", "rh.cst"),
        stringsAsFactors = FALSE
      ),
      centerlines_df = cl
    )
  }

  it("stops a mirrored tract atlas being assembled", {
    # tracula shipped mirrored because this pipeline had no check at all.
    expect_error(
      tract_assemble_3d(tract_step1(20, -20)),
      "wrong side of the midline"
    )
  })

  it("lets a tract atlas that honours the convention through", {
    expect_no_error(tract_assemble_3d(tract_step1(-20, 20)))
  })
})

describe("check_centerline_hemispheres()", {
  centerlines_with <- function(x_left, x_right, hemis = c("left", "right")) {
    out <- data.frame(
      label = c("lh", "rh"),
      hemi = hemis,
      stringsAsFactors = FALSE
    )
    out$points <- list(
      cbind(x = x_left + c(0, 1), y = c(0, 1), z = c(0, 1)),
      cbind(x = x_right + c(0, 1), y = c(0, 1), z = c(0, 1))
    )
    out
  }

  it("passes centerlines that honour the convention", {
    expect_no_error(check_centerline_hemispheres(centerlines_with(-20, 20)))
  })

  it("aborts on mirrored centerlines, naming them as tracts", {
    expect_error(
      check_centerline_hemispheres(centerlines_with(20, -20)),
      "tracts"
    )
  })

  it("ignores a tract with no points", {
    cl <- centerlines_with(20, -20)
    # `[[1]] <- NULL` would drop the element and slide the right-hemisphere
    # tract onto the left row; `[1] <- list(NULL)` empties it in place.
    cl$points[1] <- list(NULL)
    expect_no_error(check_centerline_hemispheres(cl))
  })

  it("passes a frame carrying no centerlines", {
    expect_no_error(check_centerline_hemispheres(data.frame(label = "a")))
  })
})

describe("hemi_for_labels()", {
  core <- data.frame(
    label = c("b", "a"),
    hemi = c("right", "left"),
    stringsAsFactors = FALSE
  )

  it("matches on label rather than row order", {
    expect_identical(hemi_for_labels(core, c("a", "b")), c("left", "right"))
  })

  it("gives NA for a label the core does not carry", {
    expect_identical(hemi_for_labels(core, "c"), NA_character_)
  })

  it("returns NULL when the core cannot answer, so the check stays inert", {
    expect_null(hemi_for_labels(NULL, "a"))
    expect_null(hemi_for_labels(data.frame(label = "a"), "a"))
  })
})

describe("mri_info_matrix()", {
  matrix_stdout <- paste(
    "niiRead(): detected input as 64 bit double, reading in as 32 bit float",
    " -1.00000    0.00000    0.00000    1.50000 ",
    "  0.00000    0.00000    1.00000   -1.50000 ",
    "  0.00000   -1.00000    0.00000    1.50000 ",
    "  0.00000    0.00000    0.00000    1.00000 ",
    # Trailing newline, as the real tool emits: without the blank-line filter
    # in split_stream_lines() the tail would pick the blank up and the parse
    # would fail on a perfectly good volume.
    "",
    sep = "\n"
  )

  it("ignores anything the tool writes to stderr after the matrix", {
    # The reason this runs through processx. `system2(stdout = TRUE,
    # stderr = TRUE)` interleaves the streams, so a late warning joined the
    # last four lines and was parsed as geometry -- silently, because the
    # numbers it folded in still produced a 4x4 of plausible values.
    local_mocked_bindings(
      run = function(...) {
        list(
          status = 0L,
          stdout = matrix_stdout,
          stderr = "WARNING: ignoring 1.23 4.56 7.89 0.00 in the header"
        )
      },
      .package = "processx"
    )
    out <- mri_info_matrix("--vox2ras-tkr", "volume.nii.gz")
    expect_identical(dim(out), c(4L, 4L))
    expect_identical(out[1, 1], -1)
    expect_identical(out[4, ], c(0, 0, 0, 1))
  })

  it("passes the volume path whole, so spaces cannot split it", {
    # This replaces a test that asserted the path was shQuote()d. Without a
    # shell there is nothing to quote for: the path is one argument, and a
    # space in it cannot become an argument boundary. The guarantee got
    # stronger, so the assertion changed rather than went away.
    seen <- new.env(parent = emptyenv())
    local_mocked_bindings(
      run = function(command, args, ...) {
        seen$args <- args
        list(status = 0L, stdout = matrix_stdout, stderr = "")
      },
      .package = "processx"
    )
    mri_info_matrix("--vox2ras", "/data/my atlas/vol.nii.gz")
    expect_identical(
      seen$args,
      c("--vox2ras", "/data/my atlas/vol.nii.gz")
    )
  })

  it("ignores informational lines printed ahead of the matrix", {
    local_mocked_bindings(
      run = function(...) {
        list(status = 0L, stdout = matrix_stdout, stderr = "")
      },
      .package = "processx"
    )
    expect_identical(
      mri_info_matrix("--vox2ras-tkr", "vol.nii.gz"),
      matrix(c(-1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, 1.5, -1.5, 1.5, 1), 4, 4)
    )
  })

  it("errors when the output does not parse into a complete 4x4", {
    local_mocked_bindings(
      run = function(...) {
        list(status = 0L, stdout = "1 2 3\n4 5 6", stderr = "")
      },
      .package = "processx"
    )
    expect_error(
      mri_info_matrix("--vox2ras-tkr", "vol.nii.gz"),
      "did not return a valid 4x4 matrix"
    )
  })

  it("does not evaluate braces in what the tool printed", {
    # The abort bullets are cli templates, so a brace in captured output is
    # run as R code in the calling frame. FreeSurfer echoes the path it was
    # given, and a directory named `sub-01_{run}` is ordinary in BIDS-shaped
    # data, so this is reachable without anything unusual happening.
    withr::local_envvar(GGSEG_BRACE_CANARY = "untouched")
    local_mocked_bindings(
      run = function(...) {
        list(
          status = 1L,
          stdout = "",
          stderr = paste0(
            "No such file: /data/{Sys.setenv(GGSEG_BRACE_CANARY=",
            "'evaluated')}/vol.nii.gz"
          )
        )
      },
      .package = "processx"
    )
    expect_error(mri_info_matrix("--vox2ras", "vol.nii.gz"))
    expect_identical(Sys.getenv("GGSEG_BRACE_CANARY"), "untouched")
  })

  it("reports both streams when the tool fails", {
    local_mocked_bindings(
      run = function(...) {
        list(status = 2L, stdout = "partial output", stderr = "No such file")
      },
      .package = "processx"
    )
    expect_error(
      mri_info_matrix("--vox2ras", "missing.nii.gz"),
      "failed for.*exit 2"
    )
    expect_error(
      mri_info_matrix("--vox2ras", "missing.nii.gz"),
      "No such file"
    )
    expect_error(
      mri_info_matrix("--vox2ras", "missing.nii.gz"),
      "partial output"
    )
  })

  it("names the volume when the binary cannot be started at all", {
    # processx throws from C when exec fails, which loses the volume path.
    # A half-moved FREESURFER_HOME is the ordinary way to reach this.
    local_mocked_bindings(
      run = function(...) stop("cannot start processx process"),
      .package = "processx"
    )
    expect_error(
      mri_info_matrix("--vox2ras", "my-volume.nii.gz"),
      "my-volume.nii.gz"
    )
  })

  it("says so when a failing tool printed nothing at all", {
    local_mocked_bindings(
      run = function(...) list(status = 1L, stdout = "", stderr = ""),
      .package = "processx"
    )
    expect_error(
      mri_info_matrix("--vox2ras", "vol.nii.gz"),
      "produced no error output"
    )
  })
})
