#!/usr/bin/env Rscript
# Fail when a vignette quotes console output no cli template in R/ can emit.
#   Rscript dev/audit-tutorial-console.R

# Not ours to gate. Each entry is the line verbatim, and says where it is from.
external_quotes <- character()

normalize <- function(x) trimws(gsub("[[:space:]]+", " ", x))

# cli markup nests (`{.val {x}}`), so holes are found by depth, not by regex.
template_fragments <- function(tmpl) {
  chars <- strsplit(tmpl, "", fixed = TRUE)[[1]]
  opens <- chars == "{"
  closes <- chars == "}"
  depth <- cumsum(opens) - cumsum(closes)
  group <- factor(
    cumsum(opens & depth == 1L),
    levels = 0:sum(opens & depth == 1L)
  )
  literal <- depth == 0L & !opens & !closes
  vapply(
    split(chars[literal], group[literal]),
    paste,
    character(1),
    collapse = ""
  )
}

# A template of only holes would match anything; reported, not used.
is_gateable <- function(fragments) {
  literal <- paste(fragments, collapse = "")
  nchar(gsub("[^[:alnum:]]", "", literal)) >= 12L
}

template_pattern <- function(fragments) {
  escaped <- vapply(
    fragments,
    function(f) {
      if (!nzchar(f)) "" else gsub("([][{}().*+?^$|\\\\])", "\\\\\\1", f)
    },
    character(1)
  )
  paste0("^", paste(escaped, collapse = ".*"), "$")
}

cli_literals <- function(expr, out = list()) {
  if (is.character(expr)) {
    return(c(out, list(expr)))
  }
  if (!is.call(expr)) {
    return(out)
  }
  for (part in as.list(expr)[-1]) {
    if (missing(part)) {
      next
    }
    out <- cli_literals(part, out)
  }
  out
}

is_cli_call <- function(expr) {
  head <- expr[[1]]
  if (is.call(head) && identical(as.character(head[[1]]), "::")) {
    return(grepl("^cli_", as.character(head[[3]])))
  }
  is.name(head) && grepl("^cli_", as.character(head))
}

# Also the concatenation: `cli_alert_info(c("a ", "b"))` is one line.
collect_templates <- function(expr, out = character()) {
  if (!is.call(expr)) {
    return(out)
  }
  if (is_cli_call(expr)) {
    literals <- unlist(cli_literals(expr))
    if (length(literals)) {
      out <- c(out, literals, paste(literals, collapse = ""))
    }
  }
  for (part in as.list(expr)[-1]) {
    if (missing(part)) {
      next
    }
    out <- collect_templates(part, out)
  }
  out
}

package_templates <- function() {
  files <- list.files("R", pattern = "[.][Rr]$", full.names = TRUE)
  templates <- character()
  for (path in files) {
    for (expr in as.list(parse(path, keep.source = FALSE))) {
      templates <- c(templates, collect_templates(expr))
    }
  }
  unique(normalize(templates))
}

bullet <- "^(i|!|v|x|\\*|->|ℹ|✔|✖|→) "

# Console-wrapped lines are one message, so continuations are folded back in.
quoted_lines <- function(path) {
  lines <- readLines(path, warn = FALSE)
  fences <- grepl("^```", lines)
  inside <- FALSE
  verbatim <- FALSE
  found <- list()
  current <- NULL
  current_line <- NA_integer_
  flush <- function() {
    if (!is.null(current)) {
      found[[length(found) + 1L]] <<- list(
        line = current_line,
        text = normalize(paste(current, collapse = " "))
      )
      current <<- NULL
    }
  }
  for (i in seq_along(lines)) {
    if (fences[i]) {
      flush()
      inside <- !inside
      verbatim <- inside && !grepl("^```[{ ]*[rR]", lines[i])
      next
    }
    if (!verbatim) {
      next
    }
    if (grepl(bullet, lines[i])) {
      flush()
      current <- sub(bullet, "", lines[i])
      current_line <- i
    } else if (!is.null(current)) {
      if (!nzchar(trimws(lines[i]))) {
        flush()
      } else {
        current <- c(current, lines[i])
      }
    }
  }
  flush()
  found
}

documents <- function() {
  paths <- list.files(
    "vignettes",
    pattern = "[.](qmd|Rmd)([.]orig)?$",
    full.names = TRUE,
    recursive = TRUE
  )
  # A knitted `.qmd` is regenerated from its `.orig`, so only the source is
  # read; editing the generated page is already a CI failure elsewhere.
  sort(Filter(function(p) !file.exists(paste0(p, ".orig")), paths))
}

templates <- package_templates()
gateable <- Filter(
  function(fragments) is_gateable(fragments),
  lapply(templates, template_fragments)
)
patterns <- vapply(gateable, template_pattern, character(1))

external <- normalize(sub(bullet, "", external_quotes))
checked <- 0L
failures <- list()

for (path in documents()) {
  for (quote in quoted_lines(path)) {
    if (quote$text %in% external) {
      next
    }
    checked <- checked + 1L
    if (any(vapply(patterns, grepl, logical(1), x = quote$text))) {
      next
    }
    failures[[length(failures) + 1L]] <- c(
      path = path,
      quote,
      line = quote$line
    )
  }
}

for (failure in failures) {
  cat(sprintf("\n%s:%d\n  %s\n", failure$path, failure$line, failure$text))
  cat("  no cli template in R/ can produce this line\n")
  if (nzchar(Sys.getenv("GITHUB_ACTIONS"))) {
    cat(sprintf(
      paste0(
        "::error file=%s,line=%d::quoted console output no cli template ",
        "can produce; reword the quote, or name it in external_quotes in ",
        "dev/audit-tutorial-console.R if another package emits it\n"
      ),
      failure$path,
      failure$line
    ))
  }
}

if (length(failures)) {
  cat(sprintf(
    "\n%d quoted console line%s drifted from the messages the code emits.\n",
    length(failures),
    if (length(failures) == 1L) "" else "s"
  ))
  quit(status = 1L)
}

cat(sprintf(
  "Checked %d quoted console line%s against %d cli templates; all reachable.\n",
  checked,
  if (checked == 1L) "" else "s",
  length(patterns)
))
