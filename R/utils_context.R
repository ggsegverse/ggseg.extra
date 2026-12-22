#' The label pattern that matches an atlas's backdrop
#'
#' @description
#' `r lifecycle::badge("experimental")`
#'
#' The grey drawn behind an atlas's structures is not a structure, and almost
#' every polish step treats it differently -- a backdrop wants rounding that
#' keeps its sulci, the structures want their staircase taken off. That means
#' writing the same pattern twice per build, in every build, and the pattern
#' has to agree with what the pipelines actually label it.
#'
#' This is that pattern, in one place. Use it rather than retyping the
#' spellings below, so a change of convention is one release rather than one
#' edit per atlas repository.
#'
#' @details
#' A backdrop reaches an atlas two ways, and this matches both, because from a
#' plotting point of view they are the same thing.
#'
#' The pipelines generate one for the surface a parcellation does not cover:
#' `lh_cortex` / `rh_cortex` on a cortical surface, `cerebellum` on the SUIT
#' flatmap, and `cortex`, `cortex_left` or `cortex_right` from the volumetric
#' slice tracing of a tract atlas.
#'
#' A subcortical build takes its context from its lookup table instead: a
#' row marked `context` keeps its own name, and rows whose `context` names a
#' group are one silhouette called after it -- `cortex` by convention, which
#' this pattern knows. A label the table does not list is not drawn.
#'
#' A parcellation can also carry its own -- an annotation's `unknown`, `???` or
#' medial-wall region. Those arrive as regions and are demoted to backdrop
#' during the build, so an atlas's medial wall is as much the grey behind the
#' structures as a generated silhouette is.
#'
#' Anchored on purpose. A loose `"cortex"` also matches `Cerebellar_Cortex_*`
#' and `Left-Cerebral-Cortex`, which are structures; anchoring at the start is
#' what excludes them, so the pattern is safe to use case-insensitively, as
#' [atlas_simplify()] and [atlas_smooth()] do.
#'
#' @section Asking the atlas instead:
#' Give it an atlas and it stops going by names: the pattern then matches
#' exactly the shapes that atlas draws without their being one of its regions,
#' whatever they are called. That is the form to use on a subcortical atlas,
#' where the lookup table names the context and so no fixed spelling can know
#' it.
#'
#' [atlas_polish()], [atlas_simplify()], [atlas_smooth()] and [atlas_dilate()]
#' do the asking for you when handed the function itself:
#' `exclude = context_pattern`, with no brackets, means "this atlas's
#' context", and works in the middle of a pipe.
#'
#' @param atlas Optional `ggseg_atlas`. When given, the pattern matches that
#'   atlas's own context shapes; when `NULL`, the default, it matches the
#'   names the pipelines generate.
#'
#' @return A regular expression, as a length-one character vector.
#' @seealso [atlas_polish()], [atlas_simplify()] and [atlas_smooth()], which
#'   take it as `labels` or `exclude`.
#' @export
#'
#' @examples
#' context_pattern()
#'
#' # What it does and does not match: the backdrop, not a cortex structure.
#' labels <- c("lh_cortex", "cerebellum", "lh_unknown", "Left-Cerebral-Cortex")
#' grepl(context_pattern(), labels, ignore.case = TRUE)
#'
#' # Asked of an atlas, it matches whatever that atlas draws as context.
#' context_pattern(ggseg.formats::dk())
#'
#' # The usual shape of a build: backdrop and structures, each its own way.
#' \dontrun{
#' atlas <- my_atlas |>
#'   atlas_polish(
#'     keep = 0.4,
#'     smoothness = 0.4,
#'     method = "chaikin",
#'     pattern = context_pattern
#'   ) |>
#'   atlas_polish(keep = 0.1, smoothness = 0.4, exclude = context_pattern)
#' }
context_pattern <- function(atlas = NULL) {
  if (!is.null(atlas)) {
    return(atlas_context_pattern(ggseg.formats::as_ggseg_atlas(atlas)))
  }
  paste(
    "^([lr]h_)?cortex",
    "^cerebellum$",
    "^context_[0-9]+$",
    "(^|_)unknown$",
    "(^|_)[?]{3}$",
    "medial[ _.-]?wall$",
    sep = "|"
  )
}

#' A pattern matching exactly the context shapes one atlas draws
#'
#' Context is geometry whose label is not one of the atlas's regions. An
#' atlas with none gets a pattern that matches nothing.
#' @noRd
atlas_context_pattern <- function(atlas) {
  if (!ggseg.formats::is_ggseg_atlas(atlas)) {
    cli::cli_abort("{.arg atlas} must be a {.cls ggseg_atlas}.")
  }
  geometry <- ggseg.formats::atlas_geom(atlas)
  context <- setdiff(
    unique(geometry$label),
    ggseg.formats::atlas_labels(atlas)
  )
  # ggseg.formats escapes a backslash where rx_escape() did not.
  ggseg.formats::labels_to_pattern(context)
}

#' Names a source parcellation uses for "not a structure"
#'
#' Matched against a *source* `region` or `source_label`, not against a
#' finished atlas's labels, and that is the whole difference from
#' [context_pattern()]. This one answers "did the parcellation mean this as a
#' real structure?", and the answer decides whether a region is demoted to
#' backdrop during the build. [context_pattern()] answers "is this geometry the
#' backdrop?" of an atlas that is already built, whatever produced it -- so it
#' matches these spellings too, plus the backdrops the pipelines generate.
#'
#' Keep them separate. Folding this into [context_pattern()] would mean a
#' generated `lh_cortex` could be read back as something the parcellation
#' declared, which it is not.
#' @noRd
context_region_pattern <- "^(unknown|\\?\\?\\?)$|medial[ _.-]?wall$"

# Backdrop grey, not a region colour.
backdrop_colour <- "#BEBEBE"

#' Hex colours from R/G/B channels, tolerating missing ones
#'
#' [grDevices::rgb()] errors on `NA`, and a lookup table that carries no
#' colours is now left with its channels missing rather than filled with
#' invented ones. A row with no colour becomes `NA`, which is what the rest
#' of the pipeline reads as "this one has no colour".
#' @param r,g,b Integer channels, possibly `NA`.
#' @noRd
hex_from_rgb <- function(r, g, b) {
  out <- rep(NA_character_, length(r))
  ok <- !is.na(r) & !is.na(g) & !is.na(b)
  if (any(ok)) {
    out[ok] <- grDevices::rgb(r[ok], g[ok], b[ok], maxColorValue = 255)
  }
  out
}

#' Does a set of colours say nothing about how regions differ?
#'
#' True when every colour is black, missing, or the grey a backdrop is drawn
#' in. Several published parcellations ship no colours, and a build script
#' padding the colour fields with zeros to make a file FreeSurfer will read
#' says the same thing an empty column does.
#'
#' The backdrop grey is discounted rather than the backdrop rows being
#' identified by name: a context label is `unknown` in the source and
#' `lh_unknown` by the time it is a label, and [is_context_region()] only
#' knows the first spelling.
#' @param colours Character vector of hex colours.
#' @noRd
carries_no_colour <- function(colours) {
  if (length(colours) == 0L) {
    return(TRUE)
  }
  blank <- is.na(colours) |
    toupper(colours) %in% c("#000000", "#000000FF", backdrop_colour)
  all(blank)
}

#' Whether a source parcellation name denotes unlabelled cortex or the medial
#' wall rather than a structure
#' @noRd
is_context_region <- function(x) {
  grepl(context_region_pattern, x, ignore.case = TRUE)
}
