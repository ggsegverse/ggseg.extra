skip_if_not_installed("xml2")

square_path <- function(id, structure, x0, x1, extra = "", hemisphere = "any") {
  sprintf(
    '<path id="%s" data-structure="%s" data-hemisphere="%s" fill-rule="evenodd" d="M%d,-100 L%d,-100 L%d,0 L%d,0 Z%s"/>',
    id,
    structure,
    hemisphere,
    x0,
    x1,
    x1,
    x0,
    extra
  )
}

local_template <- function(
  paths = c(
    square_path("Alpha-front", "alpha", 0, 50),
    square_path("Alpha-back", "alpha", 50, 100),
    square_path("Beta", "beta", 200, 300)
  ),
  regions = data.frame(
    id = c("context_brain", "Alpha-front", "Alpha-back", "Beta"),
    structure = c("brain", "alpha", "alpha", "beta"),
    hemisphere = "any",
    role = c("backdrop", "region", "region", "region"),
    behind = ""
  ),
  env = parent.frame()
) {
  dir <- withr::local_tempdir(.local_envir = env)
  dir.create(file.path(dir, "with-context", "filled"), recursive = TRUE)
  writeLines(
    c(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-500 -500 1000 1000" data-viewed-from="lateral">',
      '<g id="context"><path id="context_brain" data-structure="brain" data-hemisphere="any" d="M-400,-400 L400,-400 L400,400 L-400,400 Z"/></g>',
      paths,
      "</svg>"
    ),
    file.path(dir, "with-context", "filled", "box_lateral.svg")
  )
  utils::write.csv(
    data.frame(
      drawing = "box_lateral",
      plane = "sagittal",
      structure_type = "projection",
      structure_at_mm = "x>0",
      viewed_from = "lateral",
      svg_units_per_mm = 10,
      horizontal_axis = "mni_y",
      h_scale = 10,
      h_offset = 0,
      vertical_axis = "mni_z",
      v_scale = -10,
      v_offset = 0
    ),
    file.path(dir, "slices.csv"),
    row.names = FALSE
  )
  utils::write.csv(
    cbind(drawing = "box_lateral", regions),
    file.path(dir, "regions.csv"),
    row.names = FALSE
  )
  dir
}

# Alpha fills y 0-9 mm and z 0-9 mm on the right (x 2-5 mm), in 1 mm voxels
# centred on whole millimetres; label 1.
local_segmentation <- function(env = parent.frame()) {
  skip_if_not_installed("RNifti")
  volume <- array(0L, c(20, 30, 30))
  origin <- c(-10, -10, -10)
  x <- 12:15
  y <- 11:20
  z <- 11:20
  volume[x, y, z] <- 1L
  image <- RNifti::asNifti(volume)
  RNifti::sform(image) <- structure(
    rbind(cbind(diag(3), origin), c(0, 0, 0, 1)),
    code = 4L
  )
  path <- withr::local_tempfile(fileext = ".nii.gz", .local_envir = env)
  RNifti::writeNifti(image, path)
  list(
    path = path,
    labels = data.frame(id = 1L, structure = "alpha", hemisphere = "right")
  )
}

describe("check_schematic_templates()", {
  it("passes a clean drawing", {
    dir <- local_template()
    expect_message(
      result <- check_schematic_templates(dir),
      "1 of 1 drawing OK, 0 problems"
    )
    expect_identical(nrow(result$geometry), 0L)
    expect_null(result$comparison)
  })

  it("reports overlapping parts", {
    dir <- local_template(
      paths = c(
        square_path("Alpha-front", "alpha", 0, 50),
        square_path("Alpha-back", "alpha", 50, 100),
        square_path("Beta", "beta", 80, 300)
      )
    )
    expect_message(
      result <- check_schematic_templates(dir),
      "problem"
    )
    expect_match(result$geometry$problem, "overlap Alpha-back/Beta 20.00 mm2")
  })

  it("reports ids missing from regions.csv and mismatched structures", {
    dir <- local_template(
      paths = c(
        square_path("Alpha-front", "alpha", 0, 50),
        square_path("Alpha-back", "beta", 50, 100),
        square_path("Gamma", "gamma", 200, 300)
      )
    )
    expect_message(result <- check_schematic_templates(dir), "problem")
    expect_setequal(
      result$geometry$problem,
      c(
        "ids differ from regions.csv: Beta, Gamma",
        "Alpha-back: data-structure differs"
      )
    )
  })

  it("reports a data-hemisphere that differs from regions.csv", {
    dir <- local_template(
      paths = c(
        square_path("Alpha-front", "alpha", 0, 50, hemisphere = "left"),
        square_path("Alpha-back", "alpha", 50, 100),
        square_path("Beta", "beta", 200, 300)
      )
    )
    expect_message(result <- check_schematic_templates(dir), "problem")
    expect_identical(
      result$geometry$problem,
      "Alpha-front: data-hemisphere differs"
    )
  })

  it("requires the side attributes a template carries", {
    dir <- local_template(
      paths = c(
        sub(
          ' data-hemisphere="any"',
          "",
          square_path("Alpha-front", "alpha", 0, 50)
        ),
        square_path("Alpha-back", "alpha", 50, 100),
        square_path("Beta", "beta", 200, 300)
      )
    )
    svg <- file.path(dir, "with-context", "filled", "box_lateral.svg")
    writeLines(sub(' data-viewed-from="lateral"', "", readLines(svg)), svg)

    expect_message(result <- check_schematic_templates(dir), "problem")
    expect_setequal(
      result$geometry$problem,
      c("<svg> has no data-viewed-from", "Alpha-front: no data-hemisphere")
    )
  })

  it("reports slivers inside a structure", {
    dir <- local_template(
      paths = c(
        square_path(
          "Alpha-front",
          "alpha",
          0,
          50,
          " M40,-60 L44,-60 L44,-56 L40,-56 Z"
        ),
        square_path("Alpha-back", "alpha", 50, 100),
        square_path("Beta", "beta", 200, 300)
      )
    )
    expect_message(result <- check_schematic_templates(dir), "problem")
    expect_identical(result$geometry$problem, "alpha: 1 sliver(s)")
  })

  it("compares drawn structures with a segmentation in mm", {
    dir <- local_template()
    seg <- local_segmentation()
    expect_message(
      result <- check_schematic_templates(dir, seg$path, seg$labels),
      "Compared 1 drawn structure"
    )
    row <- result$comparison
    expect_identical(row$structure, "alpha")
    expect_equal(c(row$reference_width, row$reference_height), c(10, 10))
    expect_equal(c(row$drawn_width, row$drawn_height), c(10, 10))
    expect_equal(c(row$offset_horizontal, row$offset_vertical), c(0.5, 0.5))
    expect_gt(row$dice, 0.85)
  })

  it("converts an MNI305 segmentation to MNI152 first", {
    dir <- local_template()
    seg <- local_segmentation()
    expect_message(
      mni152 <- check_schematic_templates(dir, seg$path, seg$labels)
    )
    expect_message(
      mni305 <- check_schematic_templates(
        dir,
        seg$path,
        seg$labels,
        space = "MNI305"
      )
    )
    shift <- mni152$comparison$offset_vertical -
      mni305$comparison$offset_vertical
    expect_gt(shift, 1)
    expect_lt(shift, 2)
  })

  it("needs labels with a segmentation", {
    dir <- local_template()
    expect_error(
      check_schematic_templates(dir, segmentation = "seg.nii.gz"),
      "labels"
    )
  })
})
