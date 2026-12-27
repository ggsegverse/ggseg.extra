#' Create a new ggseg atlas package
#'
#' Scaffold an R package for distributing a brain atlas. Downloads a
#' modern template from the
#' [ggseg-atlas-template](https://github.com/ggsegverse/ggseg-atlas-template)
#' GitHub repository and customises it for your atlas. The generated
#' package follows ggseg conventions and includes GitHub Actions workflows,
#' pkgdown configuration, a test suite, and a multi-method scaffold for
#' building your atlas.
#'
#' The package will be named `ggseg{AtlasName}` (e.g., `ggsegSchaefer` for
#' a Schaefer parcellation). After creation, edit the files in `data-raw/`
#' to build your atlas, then run `devtools::document()` and `devtools::check()`.
#'
#' If the template cannot be downloaded (e.g. no internet), a minimal bundled
#' fallback is used instead. Both paths produce the same GitHub Actions
#' workflows, which are written by [use_atlas_github_actions()] from templates
#' bundled in this package rather than copied from the atlas template.
#'
#' @section DESCRIPTION defaults:
#'
#' The template carries a placeholder author, down to an ORCID of
#' `0000-0000-0000-0000` that roxygen warns about on every render. If you have
#' set the `usethis.description` option, those fields are written into the new
#' package instead, so you do not retype what R already knows:
#'
#' ```r
#' options(usethis.description = list(
#'   "Authors@R" = person(
#'     "Jane", "Doe",
#'     email = "jane@example.com",
#'     role = c("aut", "cre"),
#'     comment = c(ORCID = "0000-0002-1825-0097")
#'   ),
#'   Language = "en-GB"
#' ))
#' ```
#'
#' A field the template already declares is replaced; one it does not is
#' added. `Package`, `Title`, `Description`, `URL` and `BugReports` are the
#' exceptions -- the scaffold derives those from the atlas name, and a stored
#' default would rename the package out from under you.
#'
#' @param path Where to create the package. If the directory exists, it must
#'   be empty.
#' @param atlas_name Name of the atlas (lowercase, no spaces). The package
#'   name becomes `ggseg{AtlasName}`. If NULL, derived from the directory
#'   name (e.g., path `ggsegDkt` becomes atlas name `dkt`).
#' @param open If TRUE, opens the new project in RStudio. Default is TRUE
#'   when running interactively.
#' @param rstudio If TRUE, creates an `.Rproj` file for RStudio users.
#' @param github_actions If TRUE (default), adds the shared ggsegverse
#'   workflows via [use_atlas_github_actions()].
#'
#' @return Invisibly returns the path to the created package.
#' @export
#'
#' @examples
#' \dontrun{
#' # Create atlas package in a new directory
#' setup_atlas_repo("ggsegDkt", "dkt")
#'
#' # Create in current directory, derive name from path
#' setup_atlas_repo("ggsegMyatlas")
#'
#' # Specify full path
#' setup_atlas_repo("~/projects/ggsegSchaefer", "schaefer")
#'
#' # Without opening in RStudio
#' setup_atlas_repo("ggsegHarvard", "harvard", open = FALSE)
#' }
setup_atlas_repo <- function(
  path,
  open = rlang::is_interactive(),
  rstudio = TRUE,
  github_actions = TRUE,
  atlas_name = NULL
) {
  path <- normalizePath(path, mustWork = FALSE)

  atlas_name <- atlas_name_from_path(path, atlas_name)
  repo_name <- paste0("ggseg", tools::toTitleCase(atlas_name))

  if (nchar(atlas_name) == 0) {
    cli::cli_abort(c(
      "Invalid atlas name",
      "x" = "atlas_name must contain at least one letter or number",
      "i" = "Example: {.code setup_atlas_repo('ggsegDkt', 'dkt')}"
    ))
  }

  if (dir.exists(path)) {
    files <- list.files(path, all.files = TRUE, no.. = TRUE)
    if (length(files) > 0) {
      cli::cli_abort(c(
        "Directory is not empty",
        "x" = "{.path {path}} already contains files",
        "i" = "Use an empty directory or a new path"
      ))
    }
  }

  cli::cli_h2("Creating {.pkg {repo_name}}")

  template_dir <- download_atlas_template()
  populate_from_template(path, template_dir, atlas_name, repo_name)

  if (github_actions) {
    use_atlas_github_actions(path = path)
  }

  if (rstudio) {
    create_rproj_file(path, repo_name)
    cli::cli_alert_success("Created {.file {repo_name}.Rproj}")
  }

  report_atlas_repo_created(repo_name, path)

  if (open && rstudio) {
    open_rstudio_project(path)
  }

  invisible(path)
}

#' RStudio project template binding
#'
#' Backs the "Create ggseg brain atlas" entry in the RStudio New Project wizard,
#' declared in `inst/rstudio/templates/project/create-ggseg-atlas.dcf`. RStudio
#' resolves the `Binding:` field against the package's exports, so this must be
#' exported even though it is not meant to be called directly — use
#' [setup_atlas_repo()] instead.
#'
#' @param path Directory RStudio creates for the new project.
#' @param ... Template parameters supplied by the wizard, notably `atlas_name`.
#' @return The path to the new repository, invisibly.
#' @keywords internal
#' @examples
#' \dontrun{
#' # Invoked by the RStudio New Project wizard, not called directly.
#' new_project_setup_atlas_repo(
#'   file.path(tempdir(), "myatlas"),
#'   atlas_name = "myatlas"
#' )
#' }
#' @export
new_project_setup_atlas_repo <- function(path, ...) {
  params <- list(...)
  atlas_name <- params$atlas_name

  setup_atlas_repo(
    path = path,
    atlas_name = atlas_name,
    open = FALSE,
    rstudio = TRUE
  )
}


#' Clean an atlas name, deriving it from the directory name when absent
#' @noRd
atlas_name_from_path <- function(path, atlas_name) {
  if (is.null(atlas_name)) {
    dir_name <- basename(path)
    if (grepl("^ggseg[A-Z]", dir_name)) {
      atlas_name <- sub("^ggseg", "", dir_name)
    } else if (grepl("^ggseg", dir_name, ignore.case = TRUE)) {
      atlas_name <- sub("^ggseg", "", dir_name, ignore.case = TRUE)
    } else {
      atlas_name <- dir_name
    }
  }

  atlas_name <- tolower(atlas_name)
  gsub("[^a-z0-9]", "", atlas_name)
}


#' Report the created package and the next steps for the user
#' @noRd
report_atlas_repo_created <- function(repo_name, path) {
  cli::cli_rule()
  cli::cli_alert_success("Created atlas package {.pkg {repo_name}}")
  cli::cli_alert_info("Location: {.path {path}}")

  cli::cli_h3("Next steps")
  cli::cli_bullets(c(
    "1" = "Edit {.file data-raw/create-atlas.R} to create your atlas",
    "2" = "Update {.file R/data.R} with documentation and citation",
    "3" = "Add atlas citation to {.file README.qmd}",
    "4" = "Run {.code devtools::document()} to generate documentation",
    "5" = "Run {.code devtools::check()} to verify the package"
  ))

  invisible(NULL)
}


template_url <- function() {
  paste0(
    "https://github.com/ggsegverse/ggseg-atlas-template/",
    "archive/refs/heads/main.tar.gz"
  )
}


#' @keywords internal
#' @noRd
download_atlas_template <- function(url = template_url()) {
  extracted <- try_download_template(url)
  if (!is.null(extracted)) {
    return(extracted)
  }

  cli::cli_alert_warning(
    "Download failed, using bundled fallback template"
  )

  fallback <- system.file(
    "templates",
    "atlas-fallback",
    package = "ggseg.extra"
  )

  if (!dir.exists(fallback)) {
    # nocov start
    # Defensive: the bundled fallback ships with the package.
    cli::cli_abort(c(
      "Template not found",
      "x" = "Could not download template or find bundled fallback",
      "i" = "Is ggseg.extra installed correctly?"
    ))
    # nocov end
  }

  fallback
}


# nocov start
# Network + archive extraction, so unavailable on CI.
#' @keywords internal
#' @noRd
try_download_template <- function(url) {
  tmp_tar <- tempfile(fileext = ".tar.gz")
  tmp_dir <- tempfile("ggseg-template-")
  cli::cli_alert_info("Downloading atlas template from GitHub...")

  ok <- tryCatch(
    {
      utils::download.file(url, tmp_tar, quiet = TRUE, mode = "wb")
      TRUE
    },
    error = function(e) FALSE,
    warning = function(w) FALSE
  )

  if (ok && file.exists(tmp_tar) && file.size(tmp_tar) > 0) {
    utils::untar(tmp_tar, exdir = tmp_dir)
    unlink(tmp_tar)
    extracted <- list.dirs(tmp_dir, full.names = TRUE, recursive = FALSE)
    if (length(extracted) == 1) {
      cli::cli_alert_success("Downloaded template")
      return(extracted)
    }
  }
  NULL
}
# nocov end

#' @keywords internal
#' @noRd
populate_from_template <- function(path, template_dir, atlas_name, repo_name) {
  mkdir(path)
  create_template_dirs(path, template_dir)
  copy_template_files(path, template_dir)

  rename_package_doc(path, repo_name)
  replace_template_placeholders(path, atlas_name)
  apply_usethis_description(path)

  invisible(path)
}


#' Fields the scaffold derives from the atlas, which defaults must not touch
#' @keywords internal
#' @noRd
atlas_derived_desc_fields <- function() {
  c("Package", "Title", "Description", "URL", "BugReports")
}


#' Overwrite template DESCRIPTION fields from `usethis.description`
#'
#' The template ships a placeholder author, down to an ORCID of
#' `0000-0000-0000-0000` that roxygen warns about on every render. Anyone who
#' has set `usethis.description` has already told R who they are, so the
#' scaffold honours it rather than making them retype it.
#'
#' Fields the scaffold derives from the atlas name are never overwritten: a
#' stored `Package` or `Title` would rename the package out from under the
#' caller.
#' @keywords internal
#' @noRd
apply_usethis_description <- function(path) {
  desc_path <- as.character(fs::path(path, "DESCRIPTION"))
  defaults <- getOption("usethis.description")
  fields <- usethis_description_fields(defaults)

  if (length(fields) == 0 || !file.exists(desc_path)) {
    return(invisible(character()))
  }

  result <- apply_description_fields(
    readLines(desc_path, warn = FALSE),
    defaults,
    fields
  )
  if (length(result$applied) == 0) {
    return(invisible(character()))
  }

  writeLines(result$lines, desc_path)
  cli::cli_alert_success(
    "Set {.field {result$applied}} in {.file DESCRIPTION} from
     {.code usethis.description}"
  )
  if ("Authors@R" %in% result$applied) {
    set_license_holder(path, defaults[["Authors@R"]])
  }
  invisible(result$applied)
}


#' Name the first author as the LICENSE copyright holder
#'
#' The template's `PKGNAME authors` placeholder is what a package ships when
#' nobody edits LICENSE; the author the scaffold already knows is the better
#' default.
#' @keywords internal
#' @noRd
set_license_holder <- function(path, authors) {
  license_path <- as.character(fs::path(path, "LICENSE"))
  if (!file.exists(license_path)) {
    return(invisible(FALSE))
  }
  if (!inherits(authors, "person")) {
    authors <- eval(parse(text = authors))
  }
  holder <- format(authors[1], include = c("given", "family"))
  lines <- readLines(license_path, warn = FALSE)
  lines[startsWith(lines, "COPYRIGHT HOLDER:")] <- paste(
    "COPYRIGHT HOLDER:",
    holder
  )
  writeLines(lines, license_path)
  invisible(TRUE)
}


#' Names in `usethis.description` that may be written to the scaffold
#' @keywords internal
#' @noRd
usethis_description_fields <- function(defaults) {
  if (!is.list(defaults) || length(defaults) == 0) {
    return(character())
  }
  fields <- setdiff(names(defaults), atlas_derived_desc_fields())
  fields[!is.na(fields) & nzchar(fields)]
}


#' Fold each stored field into the DESCRIPTION lines
#'
#' Returns the updated lines and the names actually written, so the caller
#' can stay quiet when a stored default turned out to be empty.
#' @keywords internal
#' @noRd
apply_description_fields <- function(lines, defaults, fields) {
  applied <- character()
  for (field in fields) {
    value <- format_description_value(defaults[[field]])
    if (length(value) > 0) {
      lines <- set_description_field(lines, field, value)
      applied <- c(applied, field)
    }
  }
  list(lines = lines, applied = applied)
}


#' Render a `usethis.description` value as DESCRIPTION field text
#'
#' usethis accepts either a `person` object or the source text of a
#' `person()` call, so both are turned into lines here. `person` objects go
#' through `format(style = "R")`, which produces the `person(...)` call a
#' hand-written DESCRIPTION would carry rather than the `structure()` dump
#' `deparse()` gives.
#' @keywords internal
#' @noRd
format_description_value <- function(value) {
  if (inherits(value, "person")) {
    return(format(value, style = "R"))
  }
  value <- as.character(value)
  if (length(value) == 0 || anyNA(value)) {
    return(character())
  }
  value <- unlist(strsplit(value, "\n", fixed = TRUE))
  value <- trimws(value)
  value[nzchar(value)]
}


#' Replace one field in DESCRIPTION lines, continuation lines included
#'
#' A field the template does not declare is appended rather than dropped, so
#' a stored `Language` still reaches the generated package. DESCRIPTION does
#' not care about field order.
#' @keywords internal
#' @noRd
set_description_field <- function(lines, field, value) {
  replacement <- format_description_field(field, value)

  starts <- startsWith(lines, paste0(field, ":"))
  if (!any(starts)) {
    return(c(lines, replacement))
  }

  first <- which(starts)[1]
  continues <- grepl("^[[:space:]]", lines)
  last <- first
  while (last < length(lines) && continues[last + 1]) {
    last <- last + 1
  }

  c(
    if (first > 1) lines[seq_len(first - 1)],
    replacement,
    if (last < length(lines)) lines[seq(last + 1, length(lines))]
  )
}


#' Lay a field out as DESCRIPTION expects
#'
#' A short single-line value stays on the field line. Anything longer, or
#' anything already spanning lines, moves below the field name with the
#' four-space indent that marks a continuation.
#' @keywords internal
#' @noRd
format_description_field <- function(field, value) {
  if (length(value) == 1 && nchar(field) + nchar(value) + 2 <= 80) {
    return(paste0(field, ": ", value))
  }
  c(paste0(field, ":"), paste0("    ", value))
}


#' Rename the placeholder package-level doc file to match the package
#'
#' Accepts both the current `PKGNAME-package.R` name and the earlier
#' `REPO-package.R` so older templates still scaffold correctly.
#' @keywords internal
#' @noRd
rename_package_doc <- function(path, repo_name) {
  candidates <- c("PKGNAME-package.R", "REPO-package.R")
  found <- candidates[
    file.exists(as.character(fs::path(path, "R", candidates)))
  ]

  if (length(found) == 0) {
    return(invisible(FALSE))
  }

  renamed <- file.rename(
    as.character(fs::path(path, "R", found[1])),
    as.character(fs::path(path, "R", paste0(repo_name, "-package.R")))
  )
  if (!renamed) {
    cli::cli_warn("Could not rename {.file {found[1]}} to {repo_name}")
  }

  invisible(renamed)
}


#' @keywords internal
#' @noRd
create_template_dirs <- function(path, template_dir) {
  dirs <- list.dirs(template_dir, full.names = FALSE, recursive = TRUE)
  dirs <- dirs[nchar(dirs) > 0 & !grepl("^\\.", dirs)]
  for (d in dirs) {
    mkdir(as.character(fs::path(path, d)))
  }
  cli::cli_alert_success(
    "Created {.path R/}, {.path tests/}, {.path data-raw/}"
  )

  invisible(path)
}


#' @keywords internal
#' @noRd
copy_template_files <- function(path, template_dir) {
  files <- list.files(
    template_dir,
    recursive = TRUE,
    all.files = TRUE,
    no.. = TRUE
  )
  # .github/ and README.md are the template's own infrastructure and
  # documentation, not an atlas's; a package renders its README from
  # README.qmd.
  files <- files[!grepl("^\\.git(/|$)|^\\.github(/|$)|^README\\.md$", files)]

  for (f in files) {
    src <- as.character(fs::path(template_dir, f))
    dst_name <- gsub("(^|/)dot-", "\\1.", f)
    dst <- as.character(fs::path(path, dst_name))
    mkdir(dirname(dst))
    if (!file.copy(src, dst, overwrite = TRUE)) {
      cli::cli_warn("Could not copy template file {.file {f}}")
    }
  }

  invisible(path)
}


#' @keywords internal
#' @noRd
replace_template_placeholders <- function(path, atlas_name) {
  all_files <- list.files(
    path,
    full.names = TRUE,
    recursive = TRUE,
    all.files = TRUE
  )
  all_files <- all_files[
    !grepl("(^|/)\\.git(/|$)", all_files) &
      !grepl(
        "\\.(png|jpg|jpeg|gif|ico|rda|RData|rds)$",
        all_files,
        ignore.case = TRUE
      )
  ]

  for (f in all_files) {
    if (file.exists(f) && !dir.exists(f)) {
      template_replace(f, atlas_name)
    }
  }

  cli::cli_alert_success("Replaced template placeholders")

  invisible(path)
}


#' @keywords internal
#' @noRd
create_rproj_file <- function(path, repo_name) {
  rproj_content <- c(
    "Version: 1.0",
    "",
    "RestoreWorkspace: No",
    "SaveWorkspace: No",
    "AlwaysSaveHistory: Default",
    "",
    "EnableCodeIndexing: Yes",
    "UseSpacesForTab: Yes",
    "NumSpacesForTab: 2",
    "Encoding: UTF-8",
    "",
    "RnwWeave: Sweave",
    "LaTeX: pdfLaTeX",
    "",
    "AutoAppendNewline: Yes",
    "StripTrailingWhitespace: Yes",
    "LineEndingConversion: Posix",
    "",
    "BuildType: Package",
    "PackageUseDevtools: Yes",
    "PackageInstallArgs: --no-multiarch --with-keep.source",
    "PackageRoxygenize: rd,collate,namespace"
  )

  rproj_file <- as.character(fs::path(path, paste0(repo_name, ".Rproj")))
  writeLines(rproj_content, rproj_file)

  invisible(rproj_file)
}


#' @keywords internal
#' @noRd
open_rstudio_project <- function(path) {
  if (!rstudioapi_available()) {
    return(invisible(FALSE))
  }

  rproj_files <- list.files(path, pattern = "\\.Rproj$", full.names = TRUE)
  if (length(rproj_files) == 0) {
    return(invisible(FALSE))
  }

  if (rstudioapi::isAvailable()) {
    rstudioapi::openProject(rproj_files[1], newSession = TRUE)
  }

  invisible(TRUE)
}


#' @keywords internal
#' @noRd
rstudioapi_available <- function() {
  requireNamespace("rstudioapi", quietly = TRUE) &&
    rstudioapi::isAvailable()
}


#' Placeholder tokens recognised in atlas template sources
#'
#' Current templates spell placeholders as bare R identifiers so that template
#' sources parse as valid R. The earlier `{GGSEG}` spelling parses as a brace
#' block, which let `air format` rewrite `.{GGSEG}` into a separate expression
#' and silently break the generated package. Both spellings are substituted so
#' that a current ggseg.extra can still build a package from a template
#' published before the change.
#' @noRd
template_tokens <- function(atlas_name, repo_name) {
  year <- format(Sys.Date(), "%Y")
  c(
    ATLASNAME = atlas_name,
    ATLASTITLE = tools::toTitleCase(atlas_name),
    PKGNAME = repo_name,
    YEARNUM = year,
    "{GGSEG}" = atlas_name,
    "{REPO}" = repo_name,
    "{YEAR}" = year
  )
}


#' @keywords internal
#' @noRd
template_replace <- function(file, atlas_name) {
  repo_name <- paste0("ggseg", tools::toTitleCase(atlas_name))
  tokens <- template_tokens(atlas_name, repo_name)

  tryCatch(
    {
      output <- readLines(file, warn = FALSE)
      for (token in names(tokens)) {
        output <- gsub(token, tokens[[token]], output, fixed = TRUE)
      }
      writeLines(output, file)
    },
    error = function(e) {
      cli::cli_warn("Failed to process template {.file {file}}: {e$message}")
      invisible(NULL)
    }
  )
}
