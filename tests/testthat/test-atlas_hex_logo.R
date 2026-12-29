quiet_hex <- function(expr) {
  withCallingHandlers(
    expr,
    ggseg_extra_font_fallback = function(w) rlang::cnd_muffle(w)
  )
}

describe("hex_half_width", {
  it("is flat across the middle and tapers to the vertices", {
    expect_equal(hex_half_width(0), sqrt(3) / 2)
    expect_equal(hex_half_width(0.5), sqrt(3) / 2)
    expect_equal(hex_half_width(0.75), sqrt(3) * 0.25)
    expect_equal(hex_half_width(1), 0)
    expect_equal(hex_half_width(-0.75), hex_half_width(0.75))
    expect_equal(hex_half_width(2), 0)
  })
})

describe("hex_logo_context", {
  square <- function(x0, y0, x1, y1) {
    sf::st_polygon(list(cbind(c(x0, x1, x1, x0, x0), c(y0, y0, y1, y1, y0))))
  }
  regions <- sf::st_sfc(square(0, 0, 10, 10))

  it("keeps a backdrop of comparable size", {
    ctx <- sf::st_sfc(square(-2, -2, 12, 12))
    expect_length(hex_logo_context(ctx, regions), 1)
  })

  it("drops a strip that spans the whole sheet", {
    ctx <- sf::st_sfc(square(-500, 4, 500, 4.3))
    expect_length(hex_logo_context(ctx, regions), 0)
  })

  it("drops a same-size backdrop that sits in another view", {
    # The views share a sheet, so the other hemisphere's unsided context is
    # the same size as this one's and only its position gives it away.
    ctx <- sf::st_sfc(square(1000, -2, 1012, 12))
    expect_length(hex_logo_context(ctx, regions), 0)
  })

  it("keeps a backdrop larger than the regions when it covers them", {
    ctx <- sf::st_sfc(square(-20, -20, 30, 30))
    expect_length(hex_logo_context(ctx, regions), 1)
  })

  it("passes empty context through", {
    expect_length(hex_logo_context(sf::st_sfc(), regions), 0)
  })
})

describe("hex_logo_geometry", {
  skip_if_not_installed("ggseg")

  it("draws a cortical atlas as one lateral hemisphere", {
    parts <- hex_logo_geometry(ggseg.formats::dk())
    expect_identical(parts$view, "lateral")
    expect_length(parts$fill, length(parts$regions))
    expect_true(all(grepl("^#", parts$fill)))
  })

  it("places the geometry inside the hexagon", {
    parts <- hex_logo_geometry(ggseg.formats::dk())
    box <- sf::st_bbox(parts$regions)
    expect_lt(box[["xmax"]] - box[["xmin"]], sqrt(3))
    expect_lt(box[["ymax"]] - box[["ymin"]], 2)
    expect_lt(max(abs(c(box[["xmin"]], box[["xmax"]]))), sqrt(3) / 2)
    expect_lt(max(abs(c(box[["ymin"]], box[["ymax"]]))), 1)
  })

  it("picks the view that draws the most regions, not the first", {
    atlas <- ggseg.formats::aseg()
    sfa <- ggseg.formats::atlas_sf(atlas)
    sfa <- sfa[!sf::st_is_empty(sf::st_geometry(sfa)), ]
    counts <- table(sfa$view[!is.na(sfa$region)])
    fullest <- names(which.max(counts))

    parts <- hex_logo_geometry(atlas)

    expect_identical(parts$view, fullest)
    # A view chosen for fullness is only worth the code if it can differ.
    expect_gte(max(counts), min(counts))
  })

  it("honours an explicit view", {
    atlas <- ggseg.formats::dk()
    other <- setdiff(ggseg.formats::atlas_views(atlas), "lateral")[[1]]
    parts <- hex_logo_geometry(atlas, view = other)
    expect_identical(parts$view, other)
  })

  it("errors when a view draws nothing", {
    expect_error(
      hex_logo_geometry(ggseg.formats::dk(), view = "nonesuch"),
      "draws no regions"
    )
  })
})

describe("atlas_hex_logo", {
  skip_on_cran()
  skip_if_not_installed("ggseg")
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")

  it("writes the brand hex as a 1200x1369 transparent PNG", {
    out <- withr::local_tempfile(fileext = ".png")
    logo <- quiet_hex(atlas_hex_logo(ggseg.formats::dk(), "ggsegDK", out))

    expect_identical(as.character(logo), out)
    expect_true(attr(logo, "font") %in% c("Nelphim", "Montserrat", "serif"))
    expect_identical(attr(logo, "view"), "lateral")
    img <- png::readPNG(out)
    expect_identical(dim(img), c(1369L, 1200L, 4L))
    expect_identical(img[1, 1, 4], 0)
    # a band below the brain and above the name, well inside the inset line
    ground <- apply(img[985:1000, 250:950, 1:3], 3, mean)
    expect_equal(ground, c(0xf2, 0xf0, 0xef) / 255, tolerance = 0.02)
  })

  it("leaves the ground plain, with no motif behind the name", {
    out <- withr::local_tempfile(fileext = ".png")
    quiet_hex(atlas_hex_logo(ggseg.formats::dk(), "ggsegDK", out))
    img <- png::readPNG(out)
    patch <- img[985:1000, 250:950, 1:3]
    ground <- apply(patch, 3, stats::median)
    expect_lt(max(abs(sweep(patch, 3, ground))), 0.01)
  })

  it("draws the context silhouette, and drops it on request", {
    skip_if_not_installed("ggsegCIT168")
    atlas <- ggsegCIT168::cit168()
    skip_if(length(hex_logo_geometry(atlas)$context) == 0)

    with_ctx <- withr::local_tempfile(fileext = ".png")
    without <- withr::local_tempfile(fileext = ".png")
    quiet_hex(atlas_hex_logo(atlas, "ggsegCIT168", with_ctx))
    quiet_hex(atlas_hex_logo(atlas, "ggsegCIT168", without, context = "none"))

    a <- png::readPNG(with_ctx)
    b <- png::readPNG(without)
    expect_gt(mean(abs(a - b)), 0)
  })

  it("keeps the name inside the frame where the hexagon narrows", {
    out <- withr::local_tempfile(fileext = ".png")
    hex_width_in <- 4 * sqrt(3) / 1.84
    text_y <- 1 - 2 * 0.77
    radius <- 1 - 0.026 * sqrt(3)
    available <- 2 * hex_half_width(text_y, radius) * 0.84

    drawn <- function(name) {
      logo <- quiet_hex(atlas_hex_logo(ggseg.formats::dk(), name, out))
      inches <- systemfonts::string_width(
        name,
        family = attr(logo, "font"),
        size = attr(logo, "text_size") * ggplot2::.pt,
        res = 72
      ) /
        72
      inches / hex_width_in * sqrt(3)
    }

    expect_lte(drawn("ggsegHammersmith"), available * 1.001)
    expect_lte(drawn("ggsegHammersmithExtended"), available * 1.001)
    expect_lt(drawn("ggsegHO"), drawn("ggsegHammersmith"))
  })

  it("sets one size for every name up to ggsegHammersmith", {
    out <- withr::local_tempfile(fileext = ".png")
    size <- function(name) {
      attr(
        quiet_hex(atlas_hex_logo(ggseg.formats::dk(), name, out)),
        "text_size"
      )
    }
    expect_equal(size("ggsegHO"), size("ggsegHammersmith"))
    expect_lt(size("ggsegHammersmithExtended"), size("ggsegHammersmith"))
  })

  it("renders a subcortical atlas without warning", {
    out <- withr::local_tempfile(fileext = ".png")
    expect_no_warning(
      quiet_hex(atlas_hex_logo(ggseg.formats::aseg(), "ggsegAseg", out))
    )
    expect_gt(file.size(out), 0)
  })

  it("errors on a non-atlas", {
    expect_error(
      atlas_hex_logo(mtcars, "ggsegCars", tempfile()),
      "must be a"
    )
  })

  it("rejects an unknown context mode", {
    expect_error(
      atlas_hex_logo(
        ggseg.formats::dk(),
        "ggsegDK",
        tempfile(),
        context = "glow"
      ),
      class = "rlang_error"
    )
  })
})
