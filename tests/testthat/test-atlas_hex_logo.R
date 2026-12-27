describe("atlas_hex_logo", {
  skip_on_cran()
  skip_if_not_installed("ggseg")
  skip_if_not_installed("png")

  it("writes a 1200x1369 transparent PNG for a cortical atlas", {
    out <- withr::local_tempfile(fileext = ".png")
    logo <- atlas_hex_logo(ggseg.formats::dk(), "ggsegDK", out)

    expect_identical(as.character(logo), out)
    img <- png::readPNG(out)
    expect_identical(dim(img), c(1369L, 1200L, 4L))
    expect_identical(img[1, 1, 4], 0)
  })

  it("caps the text size at the one fitting ggsegHammersmith", {
    out <- withr::local_tempfile(fileext = ".png")
    short <- attr(
      atlas_hex_logo(ggseg.formats::dk(), "ggsegHO", out),
      "text_size"
    )
    long <- attr(
      atlas_hex_logo(ggseg.formats::dk(), "ggsegHammersmith", out),
      "text_size"
    )
    longer <- attr(
      atlas_hex_logo(ggseg.formats::dk(), "ggsegHammersmithExtended", out),
      "text_size"
    )

    expect_equal(short, long)
    expect_lt(longer, long)
  })

  it("renders a subcortical atlas with its first view", {
    out <- withr::local_tempfile(fileext = ".png")
    expect_no_warning(atlas_hex_logo(ggseg.formats::aseg(), "ggsegAseg", out))
    expect_gt(file.size(out), 0)
  })

  it("errors on a non-atlas", {
    expect_error(
      atlas_hex_logo(mtcars, "ggsegCars", tempfile()),
      "must be a"
    )
  })
})
