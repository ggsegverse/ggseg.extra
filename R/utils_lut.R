#' A lookup table's `context` column as `TRUE`, `FALSE` or `NA`
#'
#' The column says whether a label is backdrop rather than one of the atlas's
#' regions. It arrives as a logical from a data frame and as text from a file,
#' so the usual spellings of yes and no are read; anything else is an error
#' rather than a guess. `NA` and an empty string declare nothing.
#' @param context The column's values.
#' @noRd
lut_context_values <- function(context) {
  if (is.logical(context)) {
    return(context)
  }
  text <- trimws(as.character(context))
  lower <- tolower(text)
  declares_something <- !is.na(text) & nzchar(text)
  is_yes <- lower %in% c("true", "t", "yes", "1")
  is_no <- lower %in% c("false", "f", "no", "0")

  declared <- rep(NA, length(text))
  declared[is_yes] <- TRUE
  declared[is_no] <- FALSE
  declared[declares_something & !is_yes & !is_no] <- TRUE
  declared
}

#' A `context` column as it should be held in memory
#'
#' Logical when every declared value is a yes or a no, and the text itself
#' when any row names a group -- so a group survives a round trip through
#' [read_lut()] instead of flattening to `TRUE`.
#' @param context The column as read.
#' @return Logical or character, one element per row.
#' @noRd
lut_context_column <- function(context) {
  if (is.logical(context)) {
    return(context)
  }
  text <- trimws(as.character(context))
  lower <- tolower(text)
  declared <- !is.na(text) & nzchar(text)
  boolish <- lower %in% c("true", "t", "yes", "1", "false", "f", "no", "0")

  if (!any(declared & !boolish)) {
    return(lut_context_values(context))
  }
  text[!declared] <- NA_character_
  text
}

#' The silhouette each context row belongs to
#'
#' `TRUE` puts a row in a silhouette of its own, under its own name. Any
#' other value names a group, and every row carrying that name is drawn as
#' one shape called after it -- which is how a table says that its seventy
#' cortical parcels are one ribbon, without anything having to recognise a
#' parcel by its id.
#' @param lut A lookup table data frame.
#' @return Character vector, one per row: the group a context row belongs to,
#'   and `NA` for a region or for context under its own name.
#' @noRd
lut_context_group <- function(lut) {
  if (!"context" %in% names(lut) || is.logical(lut$context)) {
    return(rep(NA_character_, nrow(lut)))
  }
  text <- trimws(as.character(lut$context))
  lower <- tolower(text)
  named <- !is.na(text) &
    nzchar(text) &
    !lower %in% c("true", "t", "yes", "1", "false", "f", "no", "0")
  out <- rep(NA_character_, nrow(lut))
  out[named] <- text[named]
  out
}

#' Which rows of a lookup table are declared context
#'
#' A table without a `context` column declares none, and so does a row left
#' `NA`: a label is a region unless the table says otherwise.
#' @param lut A lookup table data frame.
#' @return Logical vector, one per row, never `NA`.
#' @noRd
lut_is_context <- function(lut) {
  if (!"context" %in% names(lut)) {
    return(rep(FALSE, nrow(lut)))
  }
  declared <- lut_context_values(lut$context)
  !is.na(declared) & declared
}

#' Abort on a `context` value that is neither yes nor no
#' @template lut
#' @noRd
check_lut_context <- function(lut) {
  if (rlang::is_string(lut) && file.exists(lut)) {
    lut <- read_lut(lut)
  }
  if (is.data.frame(lut) && "context" %in% names(lut)) {
    lut_context_values(lut$context)
  }
  invisible(lut)
}

#' Reject labels that collide once they are made filesystem-safe
#'
#' `sanitize_label()` maps spaces and brackets to `_` and `/` to `-`, so two
#' rows that differ in the source table can end up the same label. Nothing
#' downstream can tell them apart: they name the same snapshot file, and the
#' finished atlas fails `assert_atlas_core()` on duplicate labels -- after the
#' meshes and snapshots have been built, which is hours on a real atlas.
#'
#' @template lut
#' @noRd
check_lut_label_collisions <- function(lut) {
  if (rlang::is_string(lut) && file.exists(lut)) {
    lut <- read_lut(lut)
  }
  if (!is.data.frame(lut) || !"label" %in% names(lut)) {
    return(invisible(lut))
  }
  source_label <- as.character(lut$label)
  safe <- sanitize_label(source_label)
  clashing <- unique(safe[duplicated(safe)])
  if (length(clashing) == 0L) {
    return(invisible(lut))
  }
  examples <- vapply(
    clashing,
    function(one) {
      paste0(one, " <- ", toString(unique(source_label[safe == one])))
    },
    character(1)
  )
  cli::cli_abort(c(
    "{.arg input_lut} has {length(clashing)} label{?s} that collide once made
     filesystem-safe.",
    rlang::set_names(examples, rep("x", length(examples))),
    "i" = "Spaces and brackets become {.code _} and {.code /} becomes
     {.code -}, so these rows would name one label, one snapshot file and one
     region. Rename them in the lookup table.",
    "i" = "Left as it is, the build finishes the meshes and snapshots first
     and only then fails on duplicate labels."
  ))
}

#' `display` is the long-form name an atlas shows in a legend, taken from the
#' table's `display` column when it has one and `fallback` otherwise.
#'
#' `fallback` must be the source's name, not the derived region: passing the
#' latter makes `display` a copy of `region`, losing what it exists to keep.
#' @param lut_row One row of a lookup table.
#' @param fallback The source's name for that label, from [source_name()].
#'   Used through [derive_display()], so an auto-derived `display` is
#'   readable rather than the raw source spelling.
#' @return A single string.
#' @noRd
lut_display <- function(lut_row, fallback) {
  if (!"display" %in% names(lut_row) || nrow(lut_row) == 0) {
    return(derive_display(fallback))
  }
  given <- trimws(as.character(lut_row$display[1]))
  if (is.na(given) || !nzchar(given)) {
    return(derive_display(fallback))
  }
  given
}

#' The region a lookup table gives a label, or the derived one
#'
#' Whatever the lookup table declares always wins. A `region` column is the
#' atlas author saying how these structures group, which is editorial
#' knowledge no derivation recovers -- the same reason a declared `display`
#' is used verbatim. [label_to_region()] fills in only where the table is
#' silent.
#' @param lut_row One row of a lookup table.
#' @param fallback The source's name for that label.
#' @return A single string.
#' @noRd
lut_region <- function(lut_row, fallback) {
  if (!"region" %in% names(lut_row) || nrow(lut_row) == 0) {
    return(label_to_region(fallback))
  }
  given <- trimws(as.character(lut_row$region[1]))
  if (is.na(given) || !nzchar(given)) {
    return(label_to_region(fallback))
  }
  given
}

#' @noRd
parse_lut_colours <- function(input_lut) {
  if (is.null(input_lut)) {
    return(list(source_names = NULL, region_names = NULL, colours = NULL))
  }

  lut <- if (is.character(input_lut)) read_lut(input_lut) else input_lut
  source_names <- if ("region" %in% names(lut)) {
    lut$region
  } else if ("label" %in% names(lut)) {
    lut$label
  } else {
    NULL
  }
  region_names <- if ("region" %in% names(lut)) lut$region else NULL
  colours <- if ("hex" %in% names(lut)) {
    lut$hex
  } else if (all(c("R", "G", "B") %in% names(lut))) {
    hex_from_rgb(lut$R, lut$G, lut$B)
  } else {
    NULL
  }

  list(
    source_names = source_names,
    region_names = region_names,
    colours = colours
  )
}
