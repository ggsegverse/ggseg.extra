#' Derive an atlas `region` from a source name
#'
#' The rule every atlas pipeline here uses to fill the `region` column.
#' `region` sits between `label` and `display`: more legible than the
#' machine-safe `label`, less spelled out than `display`, and carrying no
#' information that another column already holds.
#'
#' So it strips the hemisphere affix, turns brackets, hyphens, underscores
#' and slashes into spaces, lower-cases, squeezes whitespace -- and then
#' drops two kinds of token that say nothing about which structure this is:
#' a hemisphere left *inside* the name, and generic filler.
#'
#' The input is the source's own name for the structure, not the finished
#' `label`: by the time a label exists the pipeline has usually added its own
#' hemisphere prefix, and a name like `lh_L_V1_ROI` carries the hemisphere
#' twice.
#'
#' Exported because atlas build scripts need to reproduce it exactly. A script
#' that adds a `name` column keyed on `region`, for instance, has to key on
#' what the pipeline will actually derive; re-implementing the rule by hand is
#' how a key silently stops matching (an underscore handled but a hyphen not,
#' and one region joins to `NA`).
#'
#' The affixes recognised are `Left`/`Right`, `left`/`right`, `lh`/`rh` and
#' `L`/`R`, as a prefix or a suffix, separated by `-`, `_`, `.` or a space.
#' A name is never stripped to nothing, so a structure genuinely named
#' "left" keeps its name.
#'
#' # Tokens dropped as redundant
#'
#' After normalising, any remaining whole token that is a hemisphere
#' (`left`, `right`, `lh`, `rh`, `l`, `r`) is dropped: `hemi` already carries
#' it, and leaving it in stops `region` grouping the two sides -- the one job
#' it has. `7Networks_LH_Vis_1` gives `vis 1`, not `7networks lh vis 1`.
#'
#' Generic filler is dropped too, but only from a fixed list --
#' `region`, `parcel`, `network`, `7networks`, `17networks`, `roi` and their
#' plurals. These name the container, never the structure, so `Region_134`
#' gives `134`. The list is fixed rather than computed as "whatever every
#' name shares", because a shared token is often the most meaningful one:
#' every Mars parcel says `ba` and every CIT168 one says `amy`, and those
#' are nomenclature, not filler.
#'
#' @param label_name Character vector of source names.
#' @param remove_hemi Strip hemisphere affixes, hemisphere tokens and filler
#'   (default `TRUE`).
#' @param normalize Lower-case and convert separators to spaces
#'   (default `TRUE`).
#' @return A character vector of region names.
#' @export
#' @examples
#' label_to_region("Left-Thalamus")
#' label_to_region("Central_Lateral-Lateral_Posterior_Left")
#' label_to_region(c("Pu_Left", "SNc_PBP_VTA_Right"))
#' # hemisphere and filler inside the name go too
#' label_to_region("7Networks_LH_Vis_1")
#' label_to_region("Region_134")
label_to_region <- function(
  label_name,
  remove_hemi = TRUE,
  normalize = TRUE
) {
  region <- label_name

  if (remove_hemi) {
    # A label carrying 'vermis'/'midline' is carrying a hemisphere; keeping
    # it named every cerebellar region 'midline_<something>'.
    stripped <- gsub(
      "^(Left|Right|left|right|lh|rh|L|R|Vermis|vermis|Midline|midline)[- _.]+",
      "",
      region
    )
    stripped <- gsub(
      "[- _.]+(left|right|lh|rh|l|r|vermis|midline)$",
      "",
      stripped,
      ignore.case = TRUE
    )
    # Never strip a label to nothing: a structure named 'left' exists.
    region <- ifelse(nzchar(stripped), stripped, region)
  }

  if (normalize) {
    region <- gsub("[()]", " ", region)
    region <- gsub("[-_/]", " ", region)
    region <- tolower(region)
    region <- gsub("\\s+", " ", trimws(region))
  }

  if (remove_hemi && normalize) {
    region <- drop_redundant_tokens(region)
  }

  region
}

#' Derive a human-readable `display` from a source name
#'
#' The rule the pipelines use to fill `display` when the lookup table offers
#' no name of its own. `display` is the column a legend or an axis shows, so
#' it is the most readable of the three: separators become spaces and the
#' result is title-cased.
#'
#' A token that already carries a capital or a digit is left exactly as the
#' source wrote it. Those are acronyms and designations -- `ROI`, `BA`,
#' `CA1`, `SNc`, `VentralDC` -- and title-casing them produces `Roi` and
#' `Ca1`, which is wrong rather than merely ugly. Everything else is
#' title-cased, so small words stay down: `fornix (column and body)` gives
#' `Fornix (Column and Body)`.
#'
#' Nothing here invents words. An abbreviation the source chose stays
#' abbreviated; pass a `display` column in the lookup table to publish a
#' fuller name, and the pipelines use it instead.
#'
#' @param source_name Character vector of source names, hemisphere already
#'   removed.
#' @return A character vector of display names.
#' @seealso [label_to_region()] for the grouping key derived alongside it.
#' @export
#' @examples
#' derive_display("7Networks_LH_Vis_1")
#' derive_display("L_V1_ROI")
#' derive_display("hippocampus_head_med")
derive_display <- function(source_name) {
  spaced <- gsub("[-_/]", " ", source_name)
  spaced <- gsub("\\s+", " ", trimws(spaced))
  titled <- tools::toTitleCase(spaced)

  vapply(
    seq_along(spaced),
    function(i) {
      if (is.na(spaced[i])) {
        return(NA_character_)
      }
      original <- strsplit(spaced[i], " ", fixed = TRUE)[[1]]
      cased <- strsplit(titled[i], " ", fixed = TRUE)[[1]]
      if (length(original) != length(cased)) {
        return(titled[i])
      }
      keep <- grepl("[A-Z0-9]", original)
      cased[keep] <- original[keep]
      paste(cased, collapse = " ")
    },
    character(1)
  )
}


#' Hemisphere and filler tokens that say nothing about which structure a
#' region is
#' @noRd
redundant_region_tokens <- function() {
  c(
    "left",
    "right",
    "lh",
    "rh",
    "l",
    "r",
    "region",
    "regions",
    "parcel",
    "parcels",
    "network",
    "networks",
    "7networks",
    "17networks",
    "roi",
    "rois"
  )
}

#' Drop redundant whole tokens from an already-normalised region
#'
#' Whole tokens only, so `lateral` keeps its `l` and `parcellation` is not
#' mistaken for `parcel`. A name is never emptied: a structure whose every
#' token is on the list keeps what it had.
#' @noRd
drop_redundant_tokens <- function(region) {
  drop <- redundant_region_tokens()
  out <- vapply(
    strsplit(region, " ", fixed = TRUE),
    function(tokens) paste(tokens[!tokens %in% drop], collapse = " "),
    character(1)
  )
  ifelse(nzchar(out), out, region)
}

#' Make labels filesystem-safe
#'
#' Replaces spaces, parentheses, slashes, and other problematic characters
#' so labels can be safely used in filenames and as machine identifiers.
#' Human-readable names belong in the `region` column, not `label`.
#'
#' @param x Character vector of labels
#' @return Sanitized character vector
#' @noRd
sanitize_label <- function(x) {
  x <- trimws(x)
  x <- gsub("\\s+", "_", x)
  x <- gsub("(", "_", x, fixed = TRUE)
  x <- gsub(")", "", x, fixed = TRUE)
  x <- gsub("/", "-", x, fixed = TRUE)
  x <- gsub("_+", "_", x)
  x <- gsub("^_|_$", "", x)
  x
}

#' The display name a lookup table gives a label, or the region if it gives none
#'
#' The source's own name for a region, with the hemisphere taken off
#'
#' [label_to_region()] also normalises to a lower-case key; this is the
#' hemisphere half alone, so `"Left_17Networks_1"` gives `"17Networks_1"`.
#' @param label_name The name as the annotation or lookup table gives it.
#' @return The name with any hemisphere affix removed, otherwise unchanged.
#' @noRd
source_name <- function(label_name) {
  label_to_region(label_name, remove_hemi = TRUE, normalize = FALSE)
}

#' Drop labels the geometry stage produced no geometry for
#'
#' `core` names an atlas's regions; the geometry holds their shapes. A label in
#' one and not the other is an atlas that claims a region it cannot draw.
#' Nothing complains at build time -- `print()` still counts the region -- so
#' the user meets it much later, as `geom_brain()` warning that some data was
#' not merged properly.
#'
#' A region can lose its geometry for honest reasons: too few vertices to close
#' a polygon, a contour below threshold, a structure lying off the surface being
#' drawn. So the row is dropped and named rather than the build refused. What is
#' not acceptable is keeping it.
#'
#' Every pipeline needs this, because every pipeline builds `core` and its
#' geometry in separate passes over the same labels. This lived in the
#' subcortical pipeline alone, which is why the cerebellar and cortical ones
#' could ship a region with no shape.
#'
#' @param components Components list from [build_atlas_components()].
#' @param sf_data The geometry, carrying a `label` column. Anything that is not
#'   a data.frame counts as no geometry at all.
#' @return `components`, with every label-keyed field pruned in step.
#' @noRd
drop_labels_without_geometry <- function(components, sf_data) {
  drawn <- if (is.data.frame(sf_data)) {
    unique(sf_data$label[!is.na(sf_data$label)])
  } else {
    character(0)
  }
  named <- components$core$label[!is.na(components$core$label)]
  missing <- setdiff(named, drawn)

  if (length(missing) > 0) {
    cli::cli_warn(
      c(
        "Dropping {length(missing)} label{?s} with no geometry.",
        "x" = "Dropped: {.val {missing}}",
        "i" = "A label kept in {.field core} without a shape counts towards
        the region total and cannot be drawn."
      ),
      wrap = TRUE
    )
    components <- prune_component_labels(components, missing)
  }

  if (nrow(components$core) == 0) {
    cli::cli_abort("No labels with geometry remain. Cannot build atlas.")
  }
  components
}

#' Remove labels from every label-keyed field of a components list
#'
#' The fields are pruned together or the atlas is inconsistent in a new way:
#' a palette entry for a region that is gone, or a mesh with no `core` row.
#' @noRd
prune_component_labels <- function(components, drop) {
  components$core <- components$core[
    !components$core$label %in% drop,
    ,
    drop = FALSE
  ]

  for (field in c("vertices_df", "meshes_df")) {
    rows <- components[[field]]
    if (!is.null(rows)) {
      components[[field]] <- rows[!rows$label %in% drop, , drop = FALSE]
    }
  }

  for (field in c("palette", "vol_idx")) {
    keyed <- components[[field]]
    if (!is.null(keyed)) {
      components[[field]] <- keyed[!names(keyed) %in% drop]
    }
  }

  components
}
