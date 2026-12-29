describe("hippunfold_flatmap_path", {
  it("returns a surface that is flat, which the folded ones are not", {
    path <- hippunfold_flatmap_path()
    expect_true(file.exists(path))

    sheet <- gifti::readgii(path)$data$pointset
    expect_length(unique(round(sheet[, 3], 6)), 1L)

    folded <- gifti::readgii(hippunfold_surface_path("lh"))$data$pointset
    expect_gt(length(unique(round(folded[, 3], 6))), 1L)
  })

  it("is at the density the bundled hippocampal mesh is", {
    flat <- read_flatmap_surface(hippunfold_flatmap_path())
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
      n_vertices = 7262,
      file_name = "hemi-L_sub.label.gii",
      names = c("Subiculum", "CA1")
    )
    rh <- create_mock_suit_labels(
      n_vertices = 7262,
      file_name = "hemi-R_sub.label.gii",
      names = c("Subiculum", "CA1")
    )

    rows <- read_hippunfold_labels(c(lh, rh), c("left", "right"))

    expect_identical(
      rows$label,
      c("left_Subiculum", "left_CA1", "right_Subiculum", "right_CA1")
    )
    expect_identical(rows$hemi, rep(c("left", "right"), each = 2))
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
  it("refuses a label file at the wrong density", {
    # Every index of a coarser file is in range, so nothing downstream
    # notices: the parcels land by raw index correspondence between two
    # unrelated meshes.
    coarse <- create_mock_suit_labels(
      n_vertices = 2000,
      file_name = "hemi-L_coarse.label.gii"
    )

    expect_error(
      create_hippocampal_from_gifti(coarse, verbose = FALSE),
      "not at the unfolded sheet's density"
    )
  })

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


# Volume pipeline ----

two_region_lut <- function(label = c("anterior", "posterior")) {
  data.frame(idx = 1:2, label = label, stringsAsFactors = FALSE)
}


describe("hippunfold_templates", {
  it("names only templates whose surfaces are bundled", {
    for (tpl in hippunfold_templates()) {
      for (hemi in c("lh", "rh")) {
        expect_true(file.exists(hippunfold_surface_path(hemi, tpl)))
      }
    }
  })
})


describe("hippunfold_surface_path", {
  it("gives every template the vertex order of the unfolded sheet", {
    n_sheet <- read_flatmap_surface(hippunfold_flatmap_path())$n_vertices
    for (tpl in hippunfold_templates()) {
      for (hemi in c("lh", "rh")) {
        surf <- read_flatmap_surface(hippunfold_surface_path(hemi, tpl))
        expect_identical(surf$n_vertices, n_sheet)
      }
    }
  })

  it("places the hemispheres on their own sides of the midline", {
    verts <- function(hemi) {
      gifti::readgii(hippunfold_surface_path(hemi))$data$pointset
    }
    expect_lt(max(verts("lh")[, 1]), 0)
    expect_gt(min(verts("rh")[, 1]), 0)
  })

  it("gives different templates different coordinates", {
    read_x <- function(tpl) {
      gifti::readgii(hippunfold_surface_path("lh", tpl))$data$pointset[, 1]
    }
    expect_false(isTRUE(all.equal(
      read_x("MNI152NLin2009cAsym"),
      read_x("MNI152NLin6Asym")
    )))
  })

  it("rejects a hemisphere or template it has no surface for", {
    expect_error(hippunfold_surface_path("both"), "should be one of")
    expect_error(
      hippunfold_surface_path("lh", "MNI305"),
      "should be one of"
    )
  })
})


describe("read_hippunfold_volume", {
  it("gives a side-neutral label to both surfaces", {
    # Nothing in the name says which side, so only the surface that sampled
    # it can; a name-driven implementation would have to invent one.
    volume <- local_hippocampal_volume(split_front_back)

    rows <- read_hippunfold_volume(
      volume,
      template = "MNI152NLin2009cAsym",
      input_lut = two_region_lut()
    )

    expect_setequal(rows$hemi, c("left", "right"))
    expect_false(anyNA(rows$hemi))
    expect_setequal(
      rows$label,
      c(
        "left_anterior",
        "left_posterior",
        "right_anterior",
        "right_posterior"
      )
    )
  })

  it("leaves a vertex the volume says nothing about unclaimed", {
    # Growing a label into it would manufacture coverage, and the backdrop
    # is what tells a reader where the source atlas stops.
    volume <- local_hippocampal_volume(
      function(x, y, z) ifelse(y > -25 & y < -20, 1L, 0L)
    )

    rows <- read_hippunfold_volume(
      volume,
      template = "MNI152NLin2009cAsym",
      input_lut = two_region_lut()
    )

    claimed <- sum(lengths(rows$vertices))
    expect_gt(claimed, 0L)
    expect_lt(claimed, 2L * 7262L * 0.5)
  })

  it("skips a label the lookup table declares as context", {
    volume <- local_hippocampal_volume(split_front_back)
    lut <- two_region_lut()
    lut$context <- c(FALSE, TRUE)

    rows <- read_hippunfold_volume(
      volume,
      template = "MNI152NLin2009cAsym",
      input_lut = lut
    )

    expect_setequal(rows$label, c("left_anterior", "right_anterior"))
  })

  it("warns when the lookup table gives one index twice", {
    volume <- local_hippocampal_volume(function(x, y, z) 1L)

    expect_warning(
      read_hippunfold_volume(
        volume,
        template = "MNI152NLin2009cAsym",
        input_lut = data.frame(idx = c(1L, 1L), label = c("a", "b"))
      ),
      "using the first"
    )
  })

  it("keeps the original hemisphere-free naming", {
    volume <- local_hippocampal_volume(split_front_back)

    rows <- read_hippunfold_volume(
      volume,
      template = "MNI152NLin2009cAsym",
      input_lut = two_region_lut()
    )

    expect_setequal(rows$hemi, c("left", "right"))
    expect_setequal(
      rows$label,
      c(
        "left_anterior",
        "left_posterior",
        "right_anterior",
        "right_posterior"
      )
    )
    expect_true(all(lengths(rows$vertices) > 0))
  })

  it("drops a label the opposite hemisphere's surface sampled", {
    volume <- local_hippocampal_volume(function(x, y, z) 1L)

    expect_warning(
      rows <- read_hippunfold_volume(
        volume,
        template = "MNI152NLin2009cAsym",
        input_lut = data.frame(idx = 1L, label = "Left-Thing")
      ),
      "opposite hemisphere"
    )

    expect_identical(rows$hemi, "left")
    expect_identical(rows$label, "left_Thing")
  })

  it("keeps only the labels pattern matches", {
    volume <- local_hippocampal_volume(split_front_back)

    rows <- read_hippunfold_volume(
      volume,
      template = "MNI152NLin2009cAsym",
      input_lut = two_region_lut(),
      pattern = "^anterior$"
    )

    expect_setequal(rows$label, c("left_anterior", "right_anterior"))
  })

  it("names an index the lookup table does not", {
    volume <- local_hippocampal_volume(function(x, y, z) 7L)

    rows <- read_hippunfold_volume(
      volume,
      template = "MNI152NLin2009cAsym",
      input_lut = two_region_lut()
    )

    expect_setequal(rows$label, c("left_region_7", "right_region_7"))
  })

  it("carries the lookup table's colours", {
    volume <- local_hippocampal_volume(split_front_back)
    lut <- two_region_lut()
    lut$R <- c(255, 0)
    lut$G <- c(0, 255)
    lut$B <- c(0, 0)

    rows <- read_hippunfold_volume(
      volume,
      template = "MNI152NLin2009cAsym",
      input_lut = lut
    )

    expect_setequal(rows$colour, c("#FF0000", "#00FF00"))
  })

  it("errors when nothing falls on the hippocampal surfaces", {
    volume <- local_hippocampal_volume(function(x, y, z) 0L)

    expect_error(
      read_hippunfold_volume(volume, template = "MNI152NLin2009cAsym"),
      "No labels fall on the hippocampal surfaces"
    )
  })
})


describe("create_hippocampal_from_volume", {
  it("errors on a volume that is not there", {
    expect_error(
      create_hippocampal_from_volume("nope.nii.gz"),
      "must be one existing file"
    )
  })

  it("rejects a template it has no surface for", {
    expect_error(
      create_hippocampal_from_volume("nope.nii.gz", template = "MNI305"),
      "should be one of"
    )
  })

  it("builds an atlas drawn on the unfolded sheet", {
    volume <- local_hippocampal_volume(split_front_back)
    out <- withr::local_tempdir()

    atlas <- create_hippocampal_from_volume(
      volume,
      input_lut = two_region_lut(),
      template = "MNI152NLin2009cAsym",
      atlas_name = "test_volume_hippocampus",
      output_dir = out,
      verbose = FALSE
    )

    expect_s3_class(atlas, "hippocampal_atlas")
    expect_identical(ggseg.formats::atlas_type(atlas), "hippocampal")
    expect_identical(ggseg.formats::atlas_template(atlas), "hippunfold")
    expect_setequal(ggseg.formats::atlas_hemi(atlas), c("left", "right"))
    expect_true(all(ggseg.formats::atlas_sf(atlas)$view == "flatmap"))
  })

  it("draws the second template's volume on the same sheet", {
    volume <- local_hippocampal_volume(split_front_back)
    out <- withr::local_tempdir()

    atlas <- create_hippocampal_from_volume(
      volume,
      input_lut = two_region_lut(),
      template = "MNI152NLin6Asym",
      atlas_name = "test_fsl_hippocampus",
      output_dir = out,
      verbose = FALSE
    )

    expect_identical(ggseg.formats::atlas_type(atlas), "hippocampal")
    expect_setequal(ggseg.formats::atlas_hemi(atlas), c("left", "right"))
    sheet <- sf::st_bbox(ggseg.formats::atlas_sf(atlas))
    reference <- sf::st_bbox(
      ggseg.formats::atlas_sf(ggseg.formats::hippunfold())
    )
    expect_equal(
      as.numeric(sheet[c("ymin", "ymax")]),
      as.numeric(reference[c("ymin", "ymax")]),
      tolerance = 0.1
    )
  })
})
