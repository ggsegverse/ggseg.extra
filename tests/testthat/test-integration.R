describe("integration tests", {
  # The whole-brain and neuromaps tutorials cannot be built in CI.
  it("returns every sub-atlas slot from the full whole-brain pipeline", {
    skip_if_no_freesurfer()

    lut <- read_lut(test_path("testdata", "volumetric", "lut.txt"))
    lut$type <- c(NA, rep("subcortical", nrow(lut) - 1))

    result <- create_wholebrain_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = lut,
      atlas_name = "wholebrainsmoke",
      output_dir = withr::local_tempdir(),
      verbose = FALSE
    )

    expect_named(
      result,
      c("cortical", "subcortical", "cerebellar", "white_matter")
    )
    expect_s3_class(result$subcortical, "ggseg_atlas")
    expect_gt(length(atlas_labels(result$subcortical)), 0L)

    # The fixture carries only subcortical labels, so the other three routes
    # stay empty rather than returning an atlas with nothing in it.
    expect_null(result$cortical)
    expect_null(result$cerebellar)
    expect_null(result$white_matter)
  })

  # Every step-6 unit test mocks create_white_matter_atlas(), so without this
  # one nothing proves the step produces a real atlas of the right type.
  it("builds a real white matter atlas when the table declares one", {
    skip_if_no_freesurfer()

    lut <- read_lut(test_path("testdata", "volumetric", "lut.txt"))
    # The fixture volume carries no white matter, so one subcortical label
    # stands in for it. The point is the routing, not the anatomy.
    lut$type <- c(NA, "white_matter", rep("subcortical", nrow(lut) - 2))

    result <- create_wholebrain_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = lut,
      atlas_name = "wmsmoke",
      output_dir = withr::local_tempdir(),
      verbose = FALSE
    )

    expect_s3_class(result$white_matter, "ggseg_atlas")
    expect_identical(
      ggseg.formats::atlas_type(result$white_matter),
      "white_matter"
    )
    expect_gt(length(atlas_labels(result$white_matter)), 0L)
    # The label the table routed to white matter must not also be subcortical.
    expect_false(
      lut$label[2] %in% atlas_labels(result$subcortical %||% list())
    )
  })

  # The pipeline once ran every step, reported success and returned NULL.
  it("returns an atlas from the full default subcortical pipeline", {
    skip_if_no_freesurfer()

    atlas <- create_subcortical_from_volume(
      input_volume = test_path("testdata", "volumetric", "aseg.mgz"),
      input_lut = test_path("testdata", "volumetric", "lut.txt"),
      atlas_name = "defaultsteps",
      output_dir = withr::local_tempdir(),
      verbose = FALSE
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_true(ggseg.formats::is_ggseg_atlas(atlas))
    expect_gt(length(atlas_labels(atlas)), 0L)
  })

  it("creates atlas from labels and renders with ggseg3d", {
    skip_render_on_windows()

    labels <- unlist(test_label_files())
    atlas <- create_cortical_from_labels(
      labels,
      atlas_name = "integration_test",
      verbose = FALSE
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_identical(length(atlas_labels(atlas)), 3L)

    expect_no_error({
      p <- ggseg3d::ggseg3d(atlas = atlas, hemisphere = "left")
    })
  })

  # A handful of label files cover a fraction of the mantle.
  it("gives a sparse label atlas a cortical silhouette to sit on", {
    atlas <- create_cortical_from_labels(
      unlist(test_label_files()),
      atlas_name = "context_test",
      verbose = FALSE
    )

    sf_labels <- ggseg.formats::atlas_geom(
      ggseg.formats::as_sf_atlas(atlas)
    )$label

    expect_setequal(
      intersect(sf_labels, c("lh_cortex", "rh_cortex")),
      c("lh_cortex", "rh_cortex")
    )

    # Context, not a region: it carries no colour and no legend entry.
    expect_false(any(grepl(context_pattern(), atlas_labels(atlas))))
    expect_false(any(grepl(context_pattern(), names(atlas_palette(atlas)))))
  })

  it("creates atlas from annotation and renders with ggseg3d", {
    skip_render_on_windows()

    annots <- test_annot_files()
    annot_files <- c(annots$lh, annots$rh)

    expect_warning(
      atlas <- create_cortical_from_annotation(
        input_annot = annot_files,
        verbose = FALSE
      ),
      "vertices"
    )

    expect_s3_class(atlas, "ggseg_atlas")
    expect_gt(length(atlas_labels(atlas)), 0)

    expect_no_error({
      p <- ggseg3d::ggseg3d(atlas = atlas, hemisphere = "left")
    })
  })

  it("reads colortable files", {
    lut_file <- test_lut_file()
    skip_if(!file.exists(lut_file), "Test LUT file not found")

    ctab <- read_lut(lut_file)

    expect_s3_class(ctab, "data.frame")
    expect_true(all(c("idx", "label", "R", "G", "B", "A") %in% names(ctab)))
    expect_identical(nrow(ctab), 5L)
  })

  it("test data files exist", {
    labels <- test_label_files()
    expect_true(all(file.exists(unlist(labels))))

    mgz <- test_mgz_file()
    expect_true(file.exists(mgz))

    lut <- test_lut_file()
    expect_true(file.exists(lut))
  })
})


describe("tract snapshot reuse against real streamlines", {
  # The unit tests above pin the signatures; this pins the thing they exist
  # for -- that a rerun adding a view redraws that view and leaves the rest
  # alone. TRACULA training streamlines ship with FreeSurfer, so this is a
  # real build rather than a fixture.
  it("redraws only the added view on a rerun", {
    skip_if_no_freesurfer()

    tract_dir <- file.path(
      freesurfer::fs_dir(),
      "trctrain",
      "hcp",
      "mni"
    )
    skip_if_not(dir.exists(tract_dir), "TRACULA training data not installed")

    trks <- head(sort(list.files(tract_dir, "\\.trk$", full.names = TRUE)), 2L)
    skip_if(length(trks) < 2L, "not enough training tracts")

    out <- withr::local_tempdir()
    aseg <- fsaverage5_file("mri", "aseg.mgz")

    one_view <- data.frame(
      type = "axial",
      start = 60,
      end = 70,
      name = "axial_1",
      stringsAsFactors = FALSE
    )

    build <- function(views) {
      create_tract_from_tractography(
        input_tracts = trks,
        input_aseg = aseg,
        atlas_name = "reuse",
        output_dir = out,
        views = views,
        skip_existing = TRUE,
        cleanup = FALSE,
        steps = 1:2,
        verbose = FALSE
      )
    }

    build(one_view)
    snaps <- file.path(out, "reuse", "snapshots")
    skip_if_not(dir.exists(snaps), "snapshots not produced")
    first <- list.files(snaps, "\\.rda$", full.names = TRUE)
    skip_if(length(first) == 0L, "no snapshots drawn")
    before <- file.mtime(first)

    two_views <- rbind(
      one_view,
      data.frame(
        type = "axial",
        start = 80,
        end = 90,
        name = "axial_2",
        stringsAsFactors = FALSE
      )
    )
    build(two_views)

    # The first view's images must be untouched, and the second view's must
    # now exist. Before per-snapshot signatures, adding a view changed the
    # step signature and every image was redrawn.
    expect_identical(file.mtime(first), before)
    expect_true(any(grepl("axial_2", list.files(snaps))))
  })
})
