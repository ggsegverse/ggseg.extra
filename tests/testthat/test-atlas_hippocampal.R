describe("hippunfold_flatmap_path", {
  it("returns an existing unfolded surface at HippUnfold 0p5mm density", {
    path <- hippunfold_flatmap_path()
    expect_true(file.exists(path))
    expect_match(path, "space-unfold_den-0p5mm")

    flat <- read_flatmap_surface(path)
    expect_identical(flat$n_vertices, 7262L)
    expect_identical(
      flat$n_vertices,
      nrow(ggseg.formats::get_hippocampal_mesh("lh")$vertices)
    )
  })
})


describe("hippunfold_hemi_of", {
  it("reads the BIDS hemi entity from the file name", {
    files <- c(
      "sub-01_hemi-R_den-0p5mm_label-hipp_subfields.label.gii",
      "sub-01_hemi-L_den-0p5mm_label-hipp_subfields.label.gii"
    )
    expect_identical(hippunfold_hemi_of(files), c("right", "left"))
  })

  it("falls back to the vector names when the file name carries none", {
    files <- c(lh = "a.label.gii", right = "b.label.gii")
    expect_identical(hippunfold_hemi_of(files), c("left", "right"))
  })

  it("prefers the entity over a disagreeing name", {
    files <- c(rh = "hemi-L_subfields.label.gii")
    expect_identical(hippunfold_hemi_of(files), "left")
  })

  it("errors when a hemisphere cannot be told", {
    expect_error(
      hippunfold_hemi_of(c("subfields.label.gii")),
      "Cannot tell the hemisphere"
    )
    expect_error(
      hippunfold_hemi_of(c(both = "subfields.label.gii")),
      "Cannot tell the hemisphere"
    )
  })

  it("errors when a hemisphere is given twice", {
    expect_error(
      hippunfold_hemi_of(c("hemi-L_a.label.gii", "hemi-L_b.label.gii")),
      "once"
    )
  })
})


describe("read_hippunfold_labels", {
  it("prefixes every label with the hemisphere it was given", {
    lh <- create_mock_suit_labels(
      file_name = "hemi-L_sub.label.gii",
      names = c("Subiculum", "CA1")
    )
    rh <- create_mock_suit_labels(
      file_name = "hemi-R_sub.label.gii",
      names = c("Subiculum", "CA1")
    )

    rows <- read_hippunfold_labels(c(lh, rh), c("left", "right"))

    expect_identical(
      rows$label,
      c("left_Subiculum", "left_CA1", "right_Subiculum", "right_CA1")
    )
    expect_identical(rows$hemi, rep(c("left", "right"), each = 2))
    # Both hemispheres index the same template, so the indices repeat.
    expect_identical(rows$vertices[[1]], rows$vertices[[3]])
  })

  it("errors on a missing file", {
    expect_error(
      read_hippunfold_labels("nope.label.gii", "left"),
      "not found"
    )
  })
})


describe("hippocampal_build_sf_flatmap", {
  components_for <- function(hemis) {
    labels <- paste0(hemis, "_CA1")
    vertices_df <- data.frame(label = labels, stringsAsFactors = FALSE)
    vertices_df$vertices <- rep(list(0:3), length(labels))
    list(
      core = data.frame(
        hemi = hemis,
        region = "ca1",
        label = labels,
        stringsAsFactors = FALSE
      ),
      vertices_df = vertices_df
    )
  }

  it("draws the right sheet to the right of the left one", {
    surf <- create_mock_suit_surface()

    sf_data <- hippocampal_build_sf_flatmap(
      components_for(c("left", "right")),
      surface_path = surf
    )

    expect_s3_class(sf_data, "sf")
    expect_identical(sf_data$label, c("left_CA1", "right_CA1"))
    expect_true(all(sf_data$view == "flatmap"))
    left <- sf::st_bbox(sf_data[sf_data$label == "left_CA1", ])
    right <- sf::st_bbox(sf_data[sf_data$label == "right_CA1", ])
    expect_gt(right[["xmin"]], left[["xmax"]])
    expect_equal(right[["ymin"]], left[["ymin"]])
  })

  it("builds one sheet when only one hemisphere is given", {
    surf <- create_mock_suit_surface()

    sf_data <- hippocampal_build_sf_flatmap(
      components_for("right"),
      surface_path = surf
    )

    expect_identical(sf_data$label, "right_CA1")
  })
})


describe("create_hippocampal_from_gifti", {
  it("errors on empty gifti_files", {
    expect_error(
      create_hippocampal_from_gifti(gifti_files = character()),
      "must not be empty"
    )
  })

  it("runs the full pipeline on the bundled unfolded surface", {
    lh <- create_mock_suit_labels(
      n_vertices = 7262,
      file_name = "hemi-L_sub.label.gii",
      names = c("Subiculum", "CA1")
    )
    rh <- create_mock_suit_labels(
      n_vertices = 7262,
      file_name = "hemi-R_sub.label.gii",
      names = c("Subiculum", "CA1")
    )
    out <- withr::local_tempdir()

    atlas <- create_hippocampal_from_gifti(
      gifti_files = c(lh, rh),
      atlas_name = "test_hippocampus",
      output_dir = out,
      verbose = FALSE
    )

    expect_s3_class(atlas, "hippocampal_atlas")
    expect_identical(ggseg.formats::atlas_type(atlas), "hippocampal")
    expect_s3_class(
      ggseg.formats::atlas_data(atlas),
      "ggseg_data_hippocampal"
    )
    expect_setequal(ggseg.formats::atlas_hemi(atlas), c("left", "right"))
    expect_identical(ggseg.formats::atlas_template(atlas), "hippunfold")
    expect_true(all(ggseg.formats::atlas_sf(atlas)$view == "flatmap"))
    expect_identical(
      nrow(ggseg.formats::atlas_vertices(atlas)),
      length(ggseg.formats::atlas_labels(atlas))
    )
  })
})
