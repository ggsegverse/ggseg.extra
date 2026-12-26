describe("reorient_volume (internal)", {
  it("rejects an orientation that is not three axis letters", {
    skip_if_no_freesurfer()
    expect_error(
      reorient_volume("x.nii.gz", "y.nii.gz", orientation = "left"),
      "three axis letters"
    )
  })

  it("turns a right-handed volume into one the mni152 guard accepts", {
    skip_if_no_freesurfer()
    arr <- array(0L, dim = c(182L, 218L, 182L))
    arr[60:70, 100:110, 80:90] <- 10L
    arr[112:122, 100:110, 80:90] <- 49L
    ras <- RNifti::asNifti(arr)
    # A bare array declares no orientation; the xform code makes it RAS+ on
    # the field of view mni152.register.dat was built for.
    affine <- structure(
      c(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -90, -126, -72, 1),
      dim = c(4L, 4L),
      code = 2L
    )
    RNifti::qform(ras) <- affine
    RNifti::sform(ras) <- affine
    src <- withr::local_tempfile(fileext = ".nii.gz")
    RNifti::writeNifti(ras, src)
    expect_gt(det(volume_grid(src)$vox2ras[1:3, 1:3]), 0)

    las <- reorient_volume(src, withr::local_tempfile(fileext = ".nii.gz"))

    expect_lt(det(volume_grid(las)$vox2ras[1:3, 1:3]), 0)
    expect_no_error(check_mni152_grid(las))
    expect_message(
      from_guard <- check_mni152_grid(src),
      class = "ggseg_extra_mni152_reoriented"
    )
    expect_lt(det(volume_grid(from_guard)$vox2ras[1:3, 1:3]), 0)
    expect_identical(
      table(as.vector(RNifti::readNifti(las))),
      table(as.vector(RNifti::readNifti(src)))
    )
  })
})
