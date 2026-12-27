# Mock GIFTI surfaces and label files, shared by the flatmap pipelines ----

create_mock_suit_surface <- function() {
  dir <- withr::local_tempdir(.local_envir = parent.frame())
  surf_file <- file.path(dir, "SUIT.flat.surf.gii")

  pointset <- c(0, 0, 0, 1, 0, 0, 0.5, 1, 0, 1.5, 1, 0)
  pointset_b64 <- base64enc::base64encode(
    writeBin(as.double(pointset), raw(), size = 4)
  )

  triangles <- c(0L, 1L, 2L, 1L, 3L, 2L)
  triangles_b64 <- base64enc::base64encode(
    writeBin(triangles, raw(), size = 4)
  )

  # nolint start: indentation_linter.
  xml <- sprintf(
    '<?xml version="1.0" encoding="UTF-8"?>
<GIFTI Version="1.0" NumberOfDataArrays="2">
  <MetaData/><LabelTable/>
  <DataArray Intent="NIFTI_INTENT_POINTSET" DataType="NIFTI_TYPE_FLOAT32"
    ArrayIndexingOrder="RowMajorOrder" Dimensionality="2"
    Dim0="4" Dim1="3" Encoding="Base64Binary" Endian="LittleEndian">
    <MetaData/><Data>%s</Data>
  </DataArray>
  <DataArray Intent="NIFTI_INTENT_TRIANGLE" DataType="NIFTI_TYPE_INT32"
    ArrayIndexingOrder="RowMajorOrder" Dimensionality="2"
    Dim0="2" Dim1="3" Encoding="Base64Binary" Endian="LittleEndian">
    <MetaData/><Data>%s</Data>
  </DataArray>
</GIFTI>',
    pointset_b64,
    triangles_b64
  )
  # nolint end

  writeLines(xml, surf_file)
  surf_file
}


create_mock_suit_labels <- function(
  n_vertices = 4,
  file_name = "Lobules-SUIT.label.gii",
  names = c("Left I-IV", "Vermis VI")
) {
  dir <- withr::local_tempdir(.local_envir = parent.frame())
  label_file <- file.path(dir, file_name)

  labels <- as.integer(c(1, 1, 2, 2))
  if (n_vertices > 4) {
    labels <- c(labels, rep(0L, n_vertices - 4))
  }
  labels_b64 <- base64enc::base64encode(
    writeBin(labels, raw(), size = 4)
  )

  # nolint start: indentation_linter.
  xml <- sprintf(
    '<?xml version="1.0" encoding="UTF-8"?>
<GIFTI Version="1.0" NumberOfDataArrays="1">
  <MetaData/>
  <LabelTable>
    <Label Key="0" Red="0" Green="0" Blue="0" Alpha="0">Background</Label>
    <Label Key="1" Red="0.8" Green="0.2" Blue="0.2" Alpha="1">%s</Label>
    <Label Key="2" Red="0.2" Green="0.8" Blue="0.2" Alpha="1">%s</Label>
  </LabelTable>
  <DataArray Intent="NIFTI_INTENT_LABEL" DataType="NIFTI_TYPE_INT32"
    ArrayIndexingOrder="RowMajorOrder" Dimensionality="1"
    Dim0="%d" Encoding="Base64Binary" Endian="LittleEndian">
    <MetaData/><Data>%s</Data>
  </DataArray>
</GIFTI>',
    names[1],
    names[2],
    n_vertices,
    labels_b64
  )
  # nolint end

  writeLines(xml, label_file)
  label_file
}

# Tests ----
