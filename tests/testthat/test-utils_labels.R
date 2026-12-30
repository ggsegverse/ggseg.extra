describe("label_to_region()", {
  it("strips a hemisphere affix and normalises separators", {
    expect_identical(label_to_region("Left-Thalamus"), "thalamus")
    expect_identical(label_to_region("Pu_Left"), "pu")
    expect_identical(label_to_region("HC-Presubiculum"), "hc presubiculum")
  })

  it("drops a hemisphere left inside the name", {
    # The affix rules only reach the ends, so this is the case that put `lh`
    # into Schaefer's and Yan's region column and stopped it grouping sides.
    expect_identical(label_to_region("7Networks_LH_Vis_1"), "vis 1")
    expect_identical(label_to_region("L_V1_ROI"), "v1")
  })

  it("groups the two hemispheres onto one region", {
    sides <- label_to_region(c("7Networks_LH_Vis_1", "7Networks_RH_Vis_1"))
    expect_length(unique(sides), 1L)
  })

  it("drops generic filler but keeps nomenclature", {
    expect_identical(label_to_region("Region_134"), "134")
    expect_identical(label_to_region("17Networks_2"), "2")
    expect_identical(label_to_region("Parcel_009"), "009")
    # `ba` is Brodmann and `amy` is amygdala: shared across an atlas, but
    # they say which structure this is, so they stay.
    expect_identical(
      label_to_region("Left_Caudal_Visual_Cortex_BA_17-18"),
      "caudal visual cortex ba 17 18"
    )
    expect_identical(label_to_region("Amy_BLN_La"), "amy bln la")
  })

  it("only drops whole tokens", {
    expect_identical(label_to_region("Lateral_Orbital"), "lateral orbital")
    expect_identical(label_to_region("Parcellation_Unit"), "parcellation unit")
  })

  it("never empties a name", {
    # Dropping every token would leave nothing, so the normalised name is
    # kept instead -- a structure really called "left" still has a region.
    expect_identical(label_to_region("left"), "left")
    expect_identical(label_to_region("Region"), "region")
    expect_identical(label_to_region("LH"), "lh")
  })

  it("is idempotent, so reapplying it to a region is safe", {
    once <- label_to_region("7Networks_LH_Vis_1")
    expect_identical(label_to_region(once), once)
  })

  it("leaves the name alone when normalising is off", {
    expect_identical(
      label_to_region("7Networks_LH_Vis_1", normalize = FALSE),
      "7Networks_LH_Vis_1"
    )
  })

  it("is vectorised and does not depend on the other elements", {
    many <- label_to_region(c("Region_1", "Left-Thalamus"))
    expect_identical(many, c("1", "thalamus"))
    expect_identical(many[[1]], label_to_region("Region_1"))
  })
})
