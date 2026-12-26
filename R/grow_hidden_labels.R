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
  faces <- as.matrix(mesh$faces) + 1L
  visible <- camera_visible_vertices(as.matrix(mesh$vertices), faces, cameras)
  labelled <- !is.na(vertex_labels)
  seen <- tapply(visible[labelled], vertex_labels[labelled], any)
  hidden <- names(seen)[!seen]
  if (length(hidden) == 0L) {
    return(vertex_labels)
  }
  adj <- build_adjacency(faces, length(vertex_labels))
  for (lbl in hidden) {
    grown <- grow_label(vertex_labels, lbl, adj, visible, max_rings)
    vertex_labels <- grown$vertex_labels
    if (verbose) {
      cli::cli_alert_info(
        "{.val {lbl}} faces no camera; grown by {grown$rings} ring{?s} of
        vertices so the 2D views can show it.",
        wrap = TRUE
      )
    }
  }
  vertex_labels
}

#' Which vertices sit on a triangle that faces at least one camera
#' @noRd
camera_visible_vertices <- function(verts, faces, cameras) {
  visible <- rep(FALSE, nrow(verts))
  for (cam in cameras) {
    visible[faces[cull_backfaces(verts, faces, cam), ]] <- TRUE
  }
  visible
}

#' Grow one label over its mesh neighbours until a camera sees it
#' @return List of the new `vertex_labels` and the number of `rings` grown.
#' @noRd
grow_label <- function(vertex_labels, lbl, adj, visible, max_rings) {
  rings <- 0L
  repeat {
    own <- which(!is.na(vertex_labels) & vertex_labels == lbl)
    ring <- setdiff(unique(unlist(adj[own])), own)
    if (any(visible[own]) || rings >= max_rings || length(ring) == 0L) {
      return(list(vertex_labels = vertex_labels, rings = rings))
    }
    vertex_labels[ring] <- lbl
    rings <- rings + 1L
  }
}
