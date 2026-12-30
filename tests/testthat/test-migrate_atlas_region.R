describe("escape_regex()", {
  it("quotes the metacharacters real region names contain", {
    # JHU ships `fornix (column and body)`.
    expect_true(grepl(
      paste0("^", escape_regex("fornix (column and body)"), "$"),
      "fornix (column and body)"
    ))
    expect_false(grepl(
      paste0("^", escape_regex("fornix (column and body)"), "$"),
      "fornix column and body"
    ))
  })
})

describe("migrate_atlas_region()", {
  skip_if_not_installed("ggseg.formats")

  it("rejects a non-atlas", {
    expect_error(migrate_atlas_region(mtcars), "must be a")
  })

  it("leaves a current atlas untouched", {
    atlas <- ggseg.formats::dk()
    expect_identical(
      ggseg.formats::atlas_core(migrate_atlas_region(atlas, verbose = FALSE)),
      ggseg.formats::atlas_core(atlas)
    )
  })

  it("drops the redundant tokens an old atlas carries", {
    atlas <- ggseg.formats::dk()
    stale <- ggseg.formats::atlas_region_rename(
      atlas,
      pattern = "^bankssts$",
      replacement = "region lh bankssts",
      match_on = "region"
    )
    fixed <- migrate_atlas_region(stale, verbose = FALSE)
    expect_true("bankssts" %in% ggseg.formats::atlas_regions(fixed))
    expect_false("region lh bankssts" %in% ggseg.formats::atlas_regions(fixed))
  })

  it("moves region without disturbing label or display", {
    atlas <- ggseg.formats::dk()
    stale <- ggseg.formats::atlas_region_rename(
      atlas,
      "^bankssts$",
      "region lh bankssts",
      match_on = "region"
    )
    fixed <- migrate_atlas_region(stale, verbose = FALSE)
    expect_identical(
      ggseg.formats::atlas_labels(fixed),
      ggseg.formats::atlas_labels(atlas)
    )
    expect_identical(
      ggseg.formats::atlas_core(fixed)$display,
      ggseg.formats::atlas_core(atlas)$display
    )
  })

  it("keeps core and the geometry in step", {
    atlas <- ggseg.formats::dk()
    stale <- ggseg.formats::atlas_region_rename(
      atlas,
      "^bankssts$",
      "region lh bankssts",
      match_on = "region"
    )
    fixed <- migrate_atlas_region(stale, verbose = FALSE)
    geom_regions <- unique(ggseg.formats::atlas_sf(fixed)$region)
    expect_false("region lh bankssts" %in% geom_regions)
    expect_true("bankssts" %in% geom_regions)
  })

  it("is idempotent", {
    atlas <- ggseg.formats::dk()
    stale <- ggseg.formats::atlas_region_rename(
      atlas,
      "^bankssts$",
      "region lh bankssts",
      match_on = "region"
    )
    once <- migrate_atlas_region(stale, verbose = FALSE)
    twice <- migrate_atlas_region(once, verbose = FALSE)
    expect_identical(
      ggseg.formats::atlas_core(twice),
      ggseg.formats::atlas_core(once)
    )
  })
})
