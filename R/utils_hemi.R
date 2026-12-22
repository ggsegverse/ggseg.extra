#' Detect hemisphere from label name
#'
#' Detects whether a label belongs to left or right hemisphere based on
#' common naming conventions. Handles multiple patterns:
#' - Prefix: "Left-", "left_", "lh.", "lh_", "L_"
#' - Suffix: "_left", "_lh", "_L", "_l"
#' - Contains: "left", "right" (case insensitive)
#'
#' @param label_name Character string containing label/region name
#' @param strict If TRUE, only match prefix patterns. If FALSE (default),
#'   also check if label contains "left"/"right" anywhere.
#' @param default Value to return when no hemisphere detected. Default is
#'   NA_character_. Use "midline" for tract atlases.
#' @return "left", "right", or the default value
#' @noRd
detect_hemi <- function(label_name, strict = FALSE, default = NA_character_) {
  if (length(label_name) != 1L || is.na(label_name) || !nzchar(label_name)) {
    return(default)
  }

  affix <- detect_hemi_affix(label_name)
  if (!is.null(affix)) {
    return(affix)
  }

  if (!strict) {
    contains <- detect_hemi_contains(label_name)
    if (!is.null(contains)) {
      return(contains)
    }
  }

  default
}

#' Detect hemisphere from prefix/suffix affix patterns
#' @noRd
detect_hemi_affix <- function(label_name) {
  left_prefix <- grepl("^(Left|left|lh|L)[- _.]+", label_name)
  left_suffix <- grepl("[- _.]+(left|lh|L|l)$", label_name)
  if (left_prefix || left_suffix) {
    return("left")
  }

  right_prefix <- grepl("^(Right|right|rh|R)[- _.]+", label_name)
  right_suffix <- grepl("[- _.]+(right|rh|R|r)$", label_name)
  if (right_prefix || right_suffix) {
    return("right")
  }

  NULL
}

#' Detect hemisphere from substring anywhere in the label
#' @noRd
detect_hemi_contains <- function(label_name) {
  embedded <- embedded_hemi_token(label_name)
  if (!is.na(embedded)) {
    return(embedded)
  }
  if (grepl("left", label_name, ignore.case = TRUE)) {
    return("left")
  }
  if (grepl("right", label_name, ignore.case = TRUE)) {
    return("right")
  }
  NULL
}

#' Read a declared hemisphere in any of its usual spellings
#'
#' `NA` for anything unrecognised. Whether that is an error is not decided
#' here: `check_lut_hemi()` aborts on a value that declares something this
#' cannot read, and lets `NA` and an empty string through as undeclared.
#'
#' Parsing source spellings is this package's job -- ggseg.formats has no LUT
#' to read -- but every spelling it repairs must be read here too. `NA` is a
#' legal `hemi` value, so a spelling this turns into `NA` is accepted by the
#' constructor in silence rather than repaired: `mid` was lost that way.
#' @noRd
normalise_hemi <- function(x) {
  if (length(x) != 1L || is.na(x) || !nzchar(trimws(x))) {
    return(NA_character_)
  }
  switch(
    tolower(trimws(x)),
    "left" = ,
    "lh" = ,
    "l" = "left",
    "right" = ,
    "rh" = ,
    "r" = "right",
    "midline" = ,
    "middle" = ,
    "mid" = ,
    "vermis" = "midline",
    NA_character_
  )
}

#' Map long hemisphere to short code
#' @noRd
hemi_to_short <- function(hemi_long) {
  if (hemi_long == "left") {
    "lh"
  } else if (hemi_long == "right") {
    "rh"
  } else {
    hemi_long
  }
}

#' The hemisphere of a lookup table row
#'
#' A `hemi` column wins over the name: it is the more explicit of the two, and
#' an author who adds it is overriding what the name happens to say. A row
#' whose column declares nothing falls back to its name, so a partly filled
#' column behaves like a table without one for the rows it leaves empty.
#'
#' @param lut_row The label's lookup table row.
#' @param label_name The label's source name.
#' @param from_name Function reading a hemisphere out of a label name.
#' @return The declared hemisphere, or whatever `from_name` makes of the name.
#' @noRd
lut_hemi <- function(lut_row, label_name, from_name = detect_hemi) {
  if ("hemi" %in% names(lut_row)) {
    check_lut_hemi(lut_row)
    declared <- normalise_hemi(lut_row$hemi[1])
    if (!is.na(declared)) {
      return(declared)
    }
  }
  from_name(label_name)
}

#' Abort on a `hemi` value no pipeline recognises
#'
#' `NA` and an empty string are allowed: they declare nothing and leave the
#' hemisphere to be read from the label's name. A lookup table without a
#' `hemi` column passes untouched.
#'
#' @param lut A lookup table, or the path to a lookup table file.
#' @noRd
check_lut_hemi <- function(lut) {
  if (rlang::is_string(lut) && file.exists(lut)) {
    lut <- read_lut(lut)
  }
  if (!is.data.frame(lut) || !"hemi" %in% names(lut)) {
    return(invisible(lut))
  }
  declared <- trimws(as.character(lut$hemi))
  declares_something <- !is.na(declared) & nzchar(declared)
  recognised <- !is.na(vapply(declared, normalise_hemi, character(1)))
  unrecognised <- declares_something & !recognised
  if (any(unrecognised)) {
    cli::cli_abort(c(
      "{.arg input_lut} has {sum(unrecognised)} label{?s} with an
      unrecognised {.field hemi}",
      "x" = "Not a hemisphere: {.val {unique(declared[unrecognised])}}",
      "i" = "Allowed: {.val {c('left', 'right', 'midline')}}, or {.code NA}
      to read it from the label's name. {.val vermis} and {.val middle} are
      accepted and recorded as {.val midline}."
    ))
  }
  invisible(lut)
}
