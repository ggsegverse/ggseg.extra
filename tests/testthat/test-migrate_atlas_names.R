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

describe("migrate_atlas_names()", {
  skip_if_not_installed("ggseg.formats")

  it("rejects a non-atlas", {
    expect_error(migrate_atlas_names(mtcars), "must be a")
  })

  it("leaves a current region untouched", {
    atlas <- ggseg.formats::dk()
    out <- migrate_atlas_names(atlas, verbose = FALSE)
    expect_identical(
      ggseg.formats::atlas_core(out)$region,
      ggseg.formats::atlas_core(atlas)$region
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
    fixed <- migrate_atlas_names(stale, verbose = FALSE)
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
    fixed <- migrate_atlas_names(stale, verbose = FALSE)
    expect_identical(
      ggseg.formats::atlas_labels(fixed),
      ggseg.formats::atlas_labels(atlas)
    )
    # dk's spaced names differ from the source spelling, so they read as
    # curated and are kept; only the region moved.
    curated <- ggseg.formats::atlas_core(atlas)
    kept <- curated$display[curated$label == "lh_bankssts"]
    expect_identical(
      ggseg.formats::atlas_core(fixed)$display[
        ggseg.formats::atlas_core(fixed)$label == "lh_bankssts"
      ],
      kept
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
    fixed <- migrate_atlas_names(stale, verbose = FALSE)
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
    once <- migrate_atlas_names(stale, verbose = FALSE)
    twice <- migrate_atlas_names(once, verbose = FALSE)
    expect_identical(
      ggseg.formats::atlas_core(twice),
      ggseg.formats::atlas_core(once)
    )
  })
})

describe("derive_display()", {
  it("spaces the separators and title-cases prose", {
    expect_identical(
      derive_display("hippocampus_head_med"),
      "Hippocampus Head Med"
    )
    expect_identical(derive_display("superiorfrontal"), "Superiorfrontal")
  })

  it("keeps small words down", {
    expect_identical(
      derive_display("fornix (column and body)"),
      "Fornix (Column and Body)"
    )
  })

  it("leaves acronyms and designations exactly as the source wrote them", {
    # Title-casing these gives `Roi`, `Ca1`, `Ventraldc`, which is wrong
    # rather than merely ugly.
    expect_identical(derive_display("L_V1_ROI"), "L V1 ROI")
    expect_identical(derive_display("CA1"), "CA1")
    expect_identical(derive_display("SNc_PBP_VTA"), "SNc PBP VTA")
    expect_identical(derive_display("Left-VentralDC"), "Left VentralDC")
    expect_identical(derive_display("7Networks_LH_Vis_1"), "7Networks LH Vis 1")
  })

  it("is idempotent", {
    once <- derive_display("7Networks_LH_Vis_1")
    expect_identical(derive_display(once), once)
  })

  it("is vectorised and carries NA through", {
    expect_identical(
      derive_display(c("hippocampus_head", NA_character_)),
      c("Hippocampus Head", NA_character_)
    )
  })
})

describe("migrate_atlas_names() on display", {
  skip_if_not_installed("ggseg.formats")

  it("leaves a curated display alone", {
    # dk's display for `lh_bankssts` spells out the sulcus, which no
    # derivation would recover from the label. Asserted as "the migration
    # did not move it" rather than against the string itself, because the
    # string is ggseg.formats' to change and this test is not about its
    # spelling.
    atlas <- ggseg.formats::dk()
    core_before <- ggseg.formats::atlas_core(atlas)
    curated <- core_before$display[core_before$label == "lh_bankssts"]
    expect_false(identical(curated, ggseg.extra::derive_display("bankssts")))

    out <- migrate_atlas_names(atlas, verbose = FALSE)
    core <- ggseg.formats::atlas_core(out)
    expect_identical(core$display[core$label == "lh_bankssts"], curated)
  })

  it("rewrites a display that is just the source spelling", {
    atlas <- ggseg.formats::dk()
    core <- ggseg.formats::atlas_core(atlas)
    core$display <- source_name(core$label)
    stale <- ggseg.formats::set_atlas_core(atlas, core)

    out <- migrate_atlas_names(stale, verbose = FALSE)
    fixed <- ggseg.formats::atlas_core(out)
    expect_identical(
      fixed$display[fixed$label == "lh_bankssts"],
      "Bankssts"
    )
  })

  it("never touches label", {
    atlas <- ggseg.formats::dk()
    out <- migrate_atlas_names(atlas, verbose = FALSE)
    expect_identical(
      ggseg.formats::atlas_labels(out),
      ggseg.formats::atlas_labels(atlas)
    )
  })
})
