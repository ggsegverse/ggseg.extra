describe("best_view_per_label", {
  it("gives a label to the view that draws it largest", {
    won <- best_view_per_label(
      label = c("a", "a", "b", "b"),
      view = c("wide", "narrow", "wide", "narrow"),
      area = c(100, 1, 100, 1)
    )
    expect_setequal(won$wide, c("a", "b"))
    expect_length(won$narrow, 0)
  })

  it("lets a view win on one label without holding many", {
    won <- best_view_per_label(
      label = c("a", "a", "b", "b"),
      view = c("wide", "narrow", "wide", "narrow"),
      area = c(100, 1, 1, 100)
    )
    expect_identical(won$wide, "a")
    expect_identical(won$narrow, "b")
  })

  it("sums a label split into pieces within one view", {
    # three slivers in `narrow` outweigh one square in `wide`
    won <- best_view_per_label(
      label = rep("a", 4),
      view = c("wide", "narrow", "narrow", "narrow"),
      area = c(90, 40, 40, 40)
    )
    expect_identical(won$narrow, "a")
    expect_length(won$wide, 0)
  })

  it("names every view, including those winning nothing", {
    won <- best_view_per_label(
      label = c("a", "a"),
      view = c("wide", "narrow"),
      area = c(10, 1),
      views = c("wide", "narrow", "empty")
    )
    expect_setequal(names(won), c("wide", "narrow", "empty"))
    expect_length(won$empty, 0)
  })

  it("breaks a tie on view order, not row order", {
    forward <- best_view_per_label(
      label = c("a", "a"),
      view = c("second", "first"),
      area = c(5, 5),
      views = c("first", "second")
    )
    expect_identical(forward$first, "a")
    expect_length(forward$second, 0)
  })

  it("returns nothing when there is nothing drawn", {
    expect_length(best_view_per_label(character(), character(), numeric()), 0)
  })
})

describe("atlas_view_best_regions", {
  skip_on_cran()

  it("wins every drawn region exactly once, across all views", {
    aseg <- ggseg.formats::aseg()
    best <- atlas_view_best_regions(aseg)
    drawn <- setdiff(
      ggseg.formats::atlas_labels(aseg),
      ggseg.formats::atlas_context(aseg)
    )

    expect_setequal(unlist(best, use.names = FALSE), drawn)
    expect_identical(sum(lengths(best)), length(drawn))
  })

  it("names every view the atlas has", {
    aseg <- ggseg.formats::aseg()
    expect_setequal(
      names(atlas_view_best_regions(aseg)),
      ggseg.formats::atlas_views(aseg)
    )
  })
})

describe("atlas_view_remove_redundant", {
  skip_on_cran()

  it("keeps every drawn region, which is the point", {
    aseg <- ggseg.formats::aseg()
    context <- ggseg.formats::atlas_context(aseg)
    before <- setdiff(ggseg.formats::atlas_labels(aseg), context)
    after <- setdiff(
      ggseg.formats::atlas_labels(atlas_view_remove_redundant(aseg)),
      context
    )
    expect_setequal(after, before)
  })

  it("keeps exactly the views that win a region", {
    aseg <- ggseg.formats::aseg()
    best <- atlas_view_best_regions(aseg)
    expect_setequal(
      ggseg.formats::atlas_views(atlas_view_remove_redundant(aseg)),
      names(best)[lengths(best) > 0]
    )
  })

  it("is a no-op when every view already earns its place", {
    aseg <- atlas_view_remove_redundant(ggseg.formats::aseg())
    expect_identical(
      ggseg.formats::atlas_views(atlas_view_remove_redundant(aseg)),
      ggseg.formats::atlas_views(aseg)
    )
  })

  it("keeps more views than the region-count rule on a tract atlas", {
    # Tract builds prune tracts out of a busy view so each stays legible, and
    # spread them over several views; a count-based rule discards the thin
    # panels those tracts were moved to.
    tracula <- ggseg.formats::tracula()
    by_rule <- ggseg.formats::atlas_views(atlas_view_remove_redundant(tracula))
    expect_gt(length(by_rule), 0)
    expect_true(all(by_rule %in% ggseg.formats::atlas_views(tracula)))
  })
})

describe("atlas_view_remove_redundant guard", {
  it("refuses rather than emptying an atlas nothing is drawn in", {
    # An atlas whose every label is context: no region wins any view, so a
    # naive sweep would remove all of them.
    aseg <- ggseg.formats::aseg()
    local_mocked_bindings(
      atlas_view_best_regions = function(...) {
        stats::setNames(
          vector("list", length(ggseg.formats::atlas_views(aseg))),
          ggseg.formats::atlas_views(aseg)
        )
      }
    )
    expect_error(
      atlas_view_remove_redundant(aseg),
      "No view draws a region"
    )
  })
})
