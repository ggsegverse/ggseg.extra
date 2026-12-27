describe("atlas_hex_logo", {
  skip_on_cran()
  skip_if_not_installed("ggseg")
  skip_if_not_installed("ragg")
  skip_if_not_installed("png")

  it("writes the brand hex as a 1200x1369 transparent PNG", {
    out <- withr::local_tempfile(fileext = ".png")
    logo <- atlas_hex_logo(ggseg.formats::dk(), "ggsegDK", out)

    expect_identical(as.character(logo), out)
    expect_true(attr(logo, "font") %in% c("Nelphim", "Montserrat", "serif"))
    img <- png::readPNG(out)
    expect_identical(dim(img), c(1369L, 1200L, 4L))
    expect_identical(img[1, 1, 4], 0)
    ground <- img[1304, 600, 1:3]
    expect_equal(ground, c(0xf2, 0xf0, 0xef) / 255, tolerance = 0.02)
    honeycomb <- img[1075:1140, 560:640, 1:3]
    expect_gt(max(abs(sweep(honeycomb, 3, ground))), 0.02)
  })

  it("shares one text size up to ggsegHammersmith and shrinks past 77%", {
    out <- withr::local_tempfile(fileext = ".png")
    fit <- function(name) {
      logo <- atlas_hex_logo(ggseg.formats::dk(), name, out)
      text_in <- systemfonts::string_width(
        name,
        family = attr(logo, "font"),
        size = 12,
        res = 72
      ) /
        72
      size <- attr(logo, "text_size")
      c(
        size = size,
        width = size * ggplot2::.pt * text_in / 12 / (4 * sqrt(3) / 1.84)
      )
    }
    short <- fit("ggsegHO")
    long <- fit("ggsegHammersmith")
    longer <- fit("ggsegHammersmithExtended")

    expect_equal(short[["size"]] / long[["size"]], 0.85 / 0.77)
    expect_equal(long[["width"]], 0.77)
    expect_lt(longer[["width"]], 0.77)
    expect_lt(longer[["size"]], long[["size"]])
  })

  it("renders a subcortical atlas with its first view", {
    out <- withr::local_tempfile(fileext = ".png")
    expect_no_warning(
      withCallingHandlers(
        atlas_hex_logo(ggseg.formats::aseg(), "ggsegAseg", out),
        ggseg_extra_font_fallback = function(w) rlang::cnd_muffle(w)
      )
    )
    expect_gt(file.size(out), 0)
  })

  it("errors on a non-atlas", {
    expect_error(
      atlas_hex_logo(mtcars, "ggsegCars", tempfile()),
      "must be a"
    )
  })
})
