#' Grow labels no camera can see, so they get a 2D shape
#'
#' A parcel confined to a pole of the inflated surface sits edge-on to every
#' standard view: all of its triangles face away from all four cameras, it
#' projects to nothing and the build drops it. For the 2D polygons only, such
#' a label grows ring by ring over neighbouring vertices until one of its
#' vertices lies on a camera-facing triangle. The vertex table, and with it
#' the 3D rendering, is untouched; what is drawn is a marker, not the parcel.
#'
#' @param mesh A brain mesh with `vertices` and 0-indexed `faces`.
#' @param vertex_labels Character vector, one label (or `NA`) per vertex.
#' @param cameras List of camera positions, one per view.
#' @param max_rings How many rings a label may grow before giving up.
#' @return `vertex_labels` with hidden labels grown.
#' @noRd
grow_hidden_labels <- function(
  mesh,
  vertex_labels,
  cameras,
  max_rings = 4L,
  verbose = get_verbose()
) {
  verts <- as.matrix(mesh$vertices)
  faces <- as.matrix(mesh$faces) + 1L
  visible_vertex <- rep(FALSE, nrow(verts))
  for (cam in cameras) {
    visible_vertex[faces[cull_backfaces(verts, faces, cam), ]] <- TRUE
  }
  labelled <- !is.na(vertex_labels)
  seen <- tapply(visible_vertex[labelled], vertex_labels[labelled], any)
  hidden <- names(seen)[!seen]
  if (length(hidden) == 0L) {
    return(vertex_labels)
  }
  adj <- build_adjacency(faces, nrow(verts))
  for (lbl in hidden) {
    rings <- 0L
    repeat {
      own <- which(!is.na(vertex_labels) & vertex_labels == lbl)
      if (any(visible_vertex[own]) || rings >= max_rings) {
        break
      }
      ring <- setdiff(unique(unlist(adj[own])), own)
      if (length(ring) == 0L) {
        break
      }
      vertex_labels[ring] <- lbl
      rings <- rings + 1L
    }
    if (verbose) {
      cli::cli_alert_info(
        "{.val {lbl}} faces no camera; grown by {rings} ring{?s} of
        vertices so the 2D views can show it.",
        wrap = TRUE
      )
    }
  }
  vertex_labels
}
