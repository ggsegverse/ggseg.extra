describe("grow_hidden_labels", {
  skip_if_not_installed("ggseg3d")
  mesh <- ggseg.formats::get_brain_mesh("rh", "inflated")
  n <- nrow(mesh$vertices)
  cameras <- lapply(
    c("lateral", "medial", "superior", "inferior"),
    function(view) view_camera("rh", view)
  )
  # The Kong 2022 900-parcel RH DefaultA_FPole_1: seven vertices at the
  # anterior tip, every triangle facing away from all four cameras.
  pole <- c(58, 1157, 1630, 3077, 7641, 7642, 9222) + 1L
  faces <- as.matrix(mesh$faces) + 1L
  visible <- rep(FALSE, n)
  for (cam in cameras) {
    visible[faces[
      cull_backfaces(as.matrix(mesh$vertices), faces, cam),
    ]] <- TRUE
  }
  lateral <- which(visible)[1]

  labels <- rep(NA_character_, n)
  labels[pole] <- "rh_pole"
  labels[lateral] <- "rh_seen"

  it("grows a label no camera sees until one does", {
    expect_false(any(visible[pole]))
    grown <- grow_hidden_labels(mesh, labels, cameras, verbose = FALSE)
    own <- which(!is.na(grown) & grown == "rh_pole")
    expect_gt(length(own), length(pole))
    expect_true(any(visible[own]))
  })

  it("leaves a label a camera already sees alone", {
    grown <- grow_hidden_labels(mesh, labels, cameras, verbose = FALSE)
    expect_identical(which(!is.na(grown) & grown == "rh_seen"), lateral)
  })

  it("stops at max_rings", {
    grown <- grow_hidden_labels(
      mesh,
      labels,
      cameras,
      max_rings = 0L,
      verbose = FALSE
    )
    expect_identical(grown, labels)
  })

  it("says what it grew when verbose", {
    expect_message(
      grow_hidden_labels(mesh, labels, cameras, verbose = TRUE),
      "rh_pole"
    )
  })
})
