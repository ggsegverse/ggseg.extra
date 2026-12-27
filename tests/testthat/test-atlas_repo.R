.cap <- new.env()

# Extract the atlas-creation calls from a generated create-atlas.R.
scaffold_pipeline_calls <- function(path) {
  lines <- readLines(path, warn = FALSE)
  code <- sub("^#[[:blank:]]?", "", lines[startsWith(lines, "#")])
  starts <- grep("create_[a-z_]+\\(", code)

  calls <- lapply(starts, function(start) {
    for (end in seq(start, length(code))) {
      expr <- tryCatch(
        parse(text = paste(code[start:end], collapse = "\n")),
        error = function(e) NULL
      )
      if (!is.null(expr) && length(expr) == 1) {
        expr <- expr[[1]]
        if (identical(as.character(expr[[1]]), "<-")) {
          expr <- expr[[3]]
        }
        return(expr)
      }
    }
    NULL
  })

  Filter(Negate(is.null), calls)
}

# setup_atlas_repo() prints its path after normalizePath(), which resolves
# the macOS /var -> /private/var symlink, so match the normalized form.
scrub_repo_path <- function(path) {
  function(x) gsub(normalizePath(path), "<repo>", x, fixed = TRUE)
}

local_bundled_template <- function(env = parent.frame()) {
  local_mocked_bindings(
    download_atlas_template = function(url = NULL) {
      system.file("templates", "atlas-fallback", package = "ggseg.extra")
    },
    .env = env
  )
}

describe("setup_atlas_repo", {
  it("derives the package name from a ggsegXxx path", {
    tmp <- file.path(normalizePath(withr::local_tempdir()), "ggsegSchaefer")
    local_bundled_template()

    expect_snapshot(
      setup_atlas_repo(tmp, open = FALSE),
      transform = scrub_repo_path(tmp)
    )

    desc <- readLines(file.path(tmp, "DESCRIPTION"))
    expect_match(desc[grep("^Package:", desc)], "ggsegSchaefer")
  })

  it("errors on empty atlas name", {
    tmp <- withr::local_tempdir("atlas_test_")

    expect_error(
      setup_atlas_repo(
        file.path(tmp, "newpkg"),
        atlas_name = "---",
        open = FALSE
      ),
      "must contain at least one letter"
    )
  })

  it("errors on non-empty directory", {
    tmp <- withr::local_tempdir("atlas_test_")
    writeLines("test", file.path(tmp, "existing.txt"))

    expect_error(
      setup_atlas_repo(tmp, atlas_name = "test", open = FALSE),
      "not empty"
    )
  })

  it("skips .Rproj file when rstudio = FALSE", {
    tmp <- withr::local_tempdir("atlas_test_")
    local_bundled_template()

    expect_snapshot(
      setup_atlas_repo(tmp, atlas_name = "test", open = FALSE, rstudio = FALSE),
      transform = scrub_repo_path(tmp)
    )

    expect_length(list.files(tmp, pattern = "\\.Rproj$"), 0)
  })
})


describe("copy_template_files", {
  it("leaves the template's own README.md and .github behind", {
    template_dir <- withr::local_tempdir()
    writeLines("about the template", file.path(template_dir, "README.md"))
    writeLines("# PKGNAME", file.path(template_dir, "README.qmd"))
    dir.create(
      file.path(template_dir, ".github", "workflows"),
      recursive = TRUE
    )
    writeLines(
      "on: push",
      file.path(template_dir, ".github", "workflows", "x.yaml")
    )
    pkg <- withr::local_tempdir()

    copy_template_files(pkg, template_dir)

    expect_true(file.exists(file.path(pkg, "README.qmd")))
    expect_false(file.exists(file.path(pkg, "README.md")))
    expect_false(dir.exists(file.path(pkg, ".github")))
  })
})

describe("atlas_name_from_path", {
  it("strips the ggseg prefix from a ggsegXxx directory", {
    expect_identical(atlas_name_from_path("/x/ggsegSchaefer", NULL), "schaefer")
  })

  it("strips a lowercase ggseg prefix", {
    expect_identical(atlas_name_from_path("/x/ggsegfoo", NULL), "foo")
  })

  it("uses a plain directory name as is", {
    expect_identical(atlas_name_from_path("/x/myatlas", NULL), "myatlas")
  })

  it("cleans an explicit name to lowercase alphanumerics", {
    expect_identical(
      atlas_name_from_path("/x/ignored", "My-Atlas_123!"),
      "myatlas123"
    )
  })
})


describe("setup_atlas_repo template files", {
  tmp <- withr::local_tempdir("atlas_template_test_")
  .cap$opened <- NULL
  local_bundled_template()
  local_mocked_bindings(
    open_rstudio_project = function(path) {
      .cap$opened <- path
      invisible(TRUE)
    }
  )
  expect_snapshot(
    result <- setup_atlas_repo(tmp, atlas_name = "testatlas", open = TRUE),
    transform = scrub_repo_path(tmp)
  )

  it("returns the package path", {
    expect_identical(result, normalizePath(tmp))
  })

  it("opens the RStudio project when open and rstudio are TRUE", {
    expect_identical(.cap$opened, normalizePath(tmp))
  })

  it("creates an .Rproj file with package build settings", {
    expect_identical(
      list.files(tmp, pattern = "\\.Rproj$"),
      "ggsegTestatlas.Rproj"
    )

    rproj <- readLines(file.path(tmp, "ggsegTestatlas.Rproj"))
    expect_true(any(grepl("BuildType: Package", rproj, fixed = TRUE)))
    expect_true(any(grepl("PackageUseDevtools: Yes", rproj, fixed = TRUE)))
    expect_true(any(grepl("PackageRoxygenize:", rproj, fixed = TRUE)))
  })

  it("creates all required directories", {
    expect_true(dir.exists(file.path(tmp, "R")))
    expect_true(dir.exists(file.path(tmp, "data-raw")))
    expect_true(dir.exists(file.path(tmp, "tests", "testthat")))
  })

  it("creates all required files", {
    expected_files <- c(
      "DESCRIPTION",
      "NAMESPACE",
      "LICENSE",
      "NEWS.md",
      "README.qmd",
      "_pkgdown.yml",
      ".gitignore",
      ".Rbuildignore",
      ".lintr",
      "R/data.R",
      "data-raw/create-atlas.R",
      "data-raw/create-hex-logo.R",
      "tests/testthat.R",
      "tests/testthat/test-data.R"
    )

    for (f in expected_files) {
      expect_true(
        file.exists(file.path(tmp, f)),
        info = paste("Missing file:", f)
      )
    }
  })

  it("excludes only commented_code_linter, and only from create-atlas.R", {
    # A blanket data-raw exclusion would also silence object_usage_linter.
    config <- readLines(file.path(tmp, ".lintr"), warn = FALSE)

    expect_match(config, "create-atlas\\.R", all = FALSE)
    expect_match(config, "commented_code_linter", all = FALSE)
    expect_false(any(grepl("object_usage_linter", config, fixed = TRUE)))
  })

  it("declares the data-raw dependencies for the lint job", {
    # Without these, object_usage_linter cannot resolve what create-atlas.R
    # loads and reports every call through them as an undefined global.
    needs <- read.dcf(file.path(tmp, "DESCRIPTION"))[1, "Config/Needs/lint"]
    declared <- trimws(strsplit(needs, ",", fixed = TRUE)[[1]])

    expect_setequal(
      declared,
      c("dplyr", "future", "progressr", "ggsegverse/ggseg.extra")
    )
  })

  it("adds the shared GitHub Actions workflows", {
    written <- list.files(file.path(tmp, ".github", "workflows"))

    expect_setequal(written, paste0(ggseg_atlas_github_actions(), ".yaml"))
  })

  it("renames package-level documentation file", {
    expect_true(
      file.exists(file.path(tmp, "R", "ggsegTestatlas-package.R"))
    )
    expect_false(
      file.exists(file.path(tmp, "R", "PKGNAME-package.R"))
    )
    expect_false(
      file.exists(file.path(tmp, "R", "REPO-package.R"))
    )
  })

  it("replaces ATLASNAME placeholder with atlas name", {
    data_r <- readLines(file.path(tmp, "R/data.R"))

    expect_false(any(grepl("ATLASNAME", data_r, fixed = TRUE)))
    expect_true(any(grepl("testatlas", data_r, fixed = TRUE)))
  })

  it("replaces PKGNAME placeholder with package name", {
    desc <- readLines(file.path(tmp, "DESCRIPTION"))

    expect_false(any(grepl("PKGNAME", desc, fixed = TRUE)))
    expect_true(any(grepl("ggsegTestatlas", desc, fixed = TRUE)))
  })

  it("leaves no unsubstituted placeholders anywhere", {
    files <- list.files(tmp, recursive = TRUE, full.names = TRUE)
    files <- files[!grepl("\\.(png|rda|rds)$", files, ignore.case = TRUE)]

    leftovers <- Filter(
      function(f) {
        any(grepl(
          "ATLASNAME|ATLASTITLE|PKGNAME|YEARNUM|\\{GGSEG\\}|\\{REPO\\}|\\{YEAR\\}",
          readLines(f, warn = FALSE)
        ))
      },
      files
    )

    expect_identical(leftovers, character(0))
  })

  it("generates syntactically valid R sources", {
    r_files <- list.files(
      tmp,
      pattern = "\\.R$",
      recursive = TRUE,
      full.names = TRUE
    )

    expect_gt(length(r_files), 0)
    for (f in r_files) {
      expect_no_error(parse(f))
    }
  })

  it("generates an atlas accessor returning the internal object", {
    data_r <- paste(readLines(file.path(tmp, "R/data.R")), collapse = "\n")

    expect_match(data_r, "testatlas <- function() .testatlas", fixed = TRUE)
  })

  it("creates valid DESCRIPTION file", {
    desc <- readLines(file.path(tmp, "DESCRIPTION"))

    expect_true(any(grepl("^Package: ggsegTestatlas", desc)))
    expect_true(any(grepl("^License: MIT \\+ file LICENSE", desc)))
    expect_true(any(grepl("ggseg.formats", desc)))
  })

  it("starts at a dev version so a push to main does not publish", {
    desc <- read.dcf(file.path(tmp, "DESCRIPTION"))
    expect_identical(unname(desc[1, "Version"]), "0.0.0.9000")

    news <- readLines(file.path(tmp, "NEWS.md"))
    expect_identical(news[1], "# ggsegTestatlas 0.0.0.9000")
    expect_true(any(startsWith(news, "- ")))
  })

  it("says ggsegverse, with the atlas title-cased, never ggseg ecosystem", {
    desc <- read.dcf(file.path(tmp, "DESCRIPTION"))
    expect_identical(
      unname(desc[1, "Title"]),
      "Testatlas Brain Atlas for the ggsegverse"
    )

    prose <- c(
      readLines(file.path(tmp, "DESCRIPTION")),
      readLines(file.path(tmp, "README.qmd")),
      readLines(file.path(tmp, "data-raw", "create-atlas.R"))
    )
    expect_no_match(prose, "ecosystem")
  })

  it("floors every ggsegverse dependency", {
    desc <- read.dcf(file.path(tmp, "DESCRIPTION"))
    deps <- paste(desc[1, c("Imports", "Suggests")], collapse = ",")
    for (pkg in c("ggseg.formats", "ggseg", "ggseg3d")) {
      expect_match(deps, paste0("\\b", pkg, " \\(>= [0-9.]+\\)"))
    }
  })

  it("lets the README workflow comment on pull requests", {
    workflow <- readLines(
      file.path(tmp, ".github", "workflows", "render-readme.yaml")
    )
    expect_match(workflow, "pull-requests: write", all = FALSE)
    expect_match(workflow, "workflow_dispatch:", all = FALSE)
  })

  it("declares a LICENSE file that the template ships", {
    desc <- readLines(file.path(tmp, "DESCRIPTION"))
    license <- grep("^License:", desc, value = TRUE)

    expect_identical(
      grepl("file LICENSE", license, fixed = TRUE),
      file.exists(file.path(tmp, "LICENSE"))
    )
  })

  it("creates valid test file", {
    test_file <- readLines(file.path(tmp, "tests/testthat/test-data.R"))

    expect_true(any(grepl("describe.*testatlas", test_file)))
    expect_true(any(grepl("ggseg_atlas", test_file, fixed = TRUE)))
  })

  it("creates data-raw script with correct atlas name", {
    create_script <- readLines(file.path(tmp, "data-raw/create-atlas.R"))

    expect_true(any(grepl("testatlas", create_script, fixed = TRUE)))
    expect_false(any(grepl("ATLASNAME", create_script, fixed = TRUE)))
  })

  it("creates README with correct package references", {
    readme <- readLines(file.path(tmp, "README.qmd"))

    expect_true(any(grepl("ggsegTestatlas", readme, fixed = TRUE)))
    expect_true(any(grepl("testatlas", readme, fixed = TRUE)))
    expect_true(any(grepl("Citation", readme, fixed = TRUE)))
    expect_false(any(grepl("PKGNAME", readme, fixed = TRUE)))
  })

  it("scaffold contains all pipeline methods", {
    create_script <- readLines(file.path(tmp, "data-raw/create-atlas.R"))
    script_text <- paste(create_script, collapse = "\n")

    expect_match(script_text, "CORTICAL ATLAS")
    expect_match(script_text, "SUBCORTICAL ATLAS")
    expect_match(script_text, "CEREBELLAR ATLAS")
    expect_match(script_text, "TRACT ATLAS")
    expect_match(script_text, "WHOLEBRAIN ATLAS")
  })

  it("scaffold only calls functions ggseg.extra exports", {
    script_text <- paste(
      readLines(file.path(tmp, "data-raw/create-atlas.R")),
      collapse = "\n"
    )

    # Unqualified calls in the ggseg.extra naming families; namespaced calls
    # (here::here, freesurfer::fs_subj_dir) are somebody else's to validate.
    pattern <- paste0(
      "(?<!:)\\b(create|read|write|atlas|lut|transform|coregister|",
      "project|prepare)_[a-z_0-9]+(?=\\()"
    )
    called <- unique(unlist(regmatches(
      script_text,
      gregexpr(pattern, script_text, perl = TRUE)
    )))

    expect_gt(length(called), 0)
    expect_setequal(
      setdiff(called, getNamespaceExports("ggseg.extra")),
      character(0)
    )
  })

  it("scaffold passes argument names the pipelines accept", {
    calls <- scaffold_pipeline_calls(file.path(tmp, "data-raw/create-atlas.R"))

    expect_gte(length(calls), 9)
    for (call in calls) {
      fn_name <- as.character(call[[1]])
      supplied <- names(as.list(call))[-1]
      accepted <- names(formals(getExportedValue("ggseg.extra", fn_name)))

      expect_true(
        all(nzchar(supplied)),
        info = paste(fn_name, "passes an argument positionally")
      )
      expect_setequal(setdiff(supplied, accepted), character(0))
    }
  })

  it("scaffold supplies every required argument", {
    calls <- scaffold_pipeline_calls(file.path(tmp, "data-raw/create-atlas.R"))

    for (call in calls) {
      fn_name <- as.character(call[[1]])
      args <- formals(getExportedValue("ggseg.extra", fn_name))
      required <- names(args)[vapply(
        args,
        function(a) is.symbol(a) && !nzchar(as.character(a)),
        logical(1)
      )]
      # `...` has no default either, but a template is not obliged to pass it.
      required <- setdiff(required, "...")

      expect_setequal(
        setdiff(required, names(as.list(call))[-1]),
        character(0)
      )
    }
  })

  it("scaffold does not use deprecated creation arguments", {
    create_script <- readLines(file.path(tmp, "data-raw/create-atlas.R"))
    script_text <- paste(create_script, collapse = "\n")

    expect_no_match(script_text, "tolerance\\s*=")
    expect_no_match(script_text, "smooth_refinements\\s*=")
    expect_no_match(script_text, "color_lut\\s*=")
  })
})


describe("setup_atlas_repo github actions", {
  fake_template <- function(env = parent.frame()) {
    src <- withr::local_tempdir(.local_envir = env)
    dir.create(file.path(src, "R"), recursive = TRUE)
    writeLines("Package: PKGNAME", file.path(src, "DESCRIPTION"))
    writeLines("ATLASNAME <- function() .ATLASNAME", file.path(src, "R/data.R"))

    dir.create(file.path(src, ".github", "workflows"), recursive = TRUE)
    dir.create(file.path(src, ".github", "scripts"), recursive = TRUE)
    writeLines(
      "name: template-check",
      file.path(
        src,
        ".github",
        "workflows",
        "template-check.yaml"
      )
    )
    writeLines("stop()", file.path(src, ".github", "scripts", "render.R"))
    src
  }

  describe("with the shared workflows", {
    src <- fake_template()
    tmp <- withr::local_tempdir()
    local_mocked_bindings(download_atlas_template = function(url = NULL) src)
    expect_snapshot(
      setup_atlas_repo(tmp, atlas_name = "gha", open = FALSE, rstudio = FALSE),
      transform = scrub_repo_path(tmp)
    )

    it("does not copy the template's own .github infrastructure", {
      expect_false(dir.exists(file.path(tmp, ".github", "scripts")))
      expect_false(
        file.exists(
          file.path(tmp, ".github", "workflows", "template-check.yaml")
        )
      )
    })

    it("writes the shared workflows from bundled templates", {
      expect_setequal(
        list.files(file.path(tmp, ".github", "workflows")),
        paste0(ggseg_atlas_github_actions(), ".yaml")
      )
    })
  })

  it("skips workflows when github_actions is FALSE", {
    src <- fake_template()
    tmp <- withr::local_tempdir()
    local_mocked_bindings(download_atlas_template = function(url = NULL) src)

    expect_snapshot(
      setup_atlas_repo(
        tmp,
        atlas_name = "gha",
        open = FALSE,
        rstudio = FALSE,
        github_actions = FALSE
      ),
      transform = scrub_repo_path(tmp)
    )

    expect_false(dir.exists(file.path(tmp, ".github")))
  })
})


describe("download_atlas_template", {
  it("falls back to bundled template on download failure", {
    local_mocked_bindings(try_download_template = function(url) NULL)

    expect_message(
      result <- download_atlas_template(),
      "Download failed, using bundled fallback template"
    )

    expect_true(dir.exists(result))
    expect_true(file.exists(file.path(result, "DESCRIPTION")))
  })
})


describe("open_rstudio_project", {
  it("returns FALSE when rstudioapi not available", {
    local_mocked_bindings(
      rstudioapi_available = function() FALSE
    )

    result <- open_rstudio_project("/tmp/some_path")

    expect_false(result)
  })

  it("returns FALSE when no .Rproj files found", {
    tmp <- withr::local_tempdir("rproj_test_")

    local_mocked_bindings(
      rstudioapi_available = function() TRUE
    )

    result <- open_rstudio_project(tmp)

    expect_false(result)
  })

  it("opens project when rstudioapi available and Rproj exists", {
    tmp <- withr::local_tempdir("rproj_test_")
    writeLines("Version: 1.0", file.path(tmp, "test.Rproj"))
    .cap$opened_path <- NULL

    local_mocked_bindings(
      rstudioapi_available = function() TRUE
    )
    local_mocked_bindings(
      isAvailable = function() TRUE,
      openProject = function(path, ...) {
        .cap$opened_path <- path
        invisible(NULL)
      },
      .package = "rstudioapi"
    )

    result <- open_rstudio_project(tmp)

    expect_true(result)
    expect_identical(.cap$opened_path, file.path(tmp, "test.Rproj"))
  })
})


describe("rstudioapi_available", {
  it("returns FALSE when rstudioapi is not installed", {
    local_mocked_bindings(
      requireNamespace = function(pkg, ...) FALSE,
      .package = "base"
    )

    expect_false(rstudioapi_available())
  })
})


describe("replace_template_placeholders", {
  it("skips files under .git", {
    tmp <- withr::local_tempdir()
    dir.create(file.path(tmp, ".git"))
    writeLines("ATLASNAME", file.path(tmp, ".git", "config"))
    writeLines("ATLASNAME", file.path(tmp, "DESCRIPTION"))

    expect_message(
      replace_template_placeholders(tmp, "myatlas"),
      "Replaced template placeholders"
    )

    expect_identical(readLines(file.path(tmp, ".git", "config")), "ATLASNAME")
    expect_identical(readLines(file.path(tmp, "DESCRIPTION")), "myatlas")
  })
})


describe("rename_package_doc", {
  it("renames the current PKGNAME-package.R name", {
    tmp <- withr::local_tempdir()
    dir.create(file.path(tmp, "R"))
    file.create(file.path(tmp, "R", "PKGNAME-package.R"))

    expect_true(rename_package_doc(tmp, "ggsegMyatlas"))
    expect_true(file.exists(file.path(tmp, "R", "ggsegMyatlas-package.R")))
  })

  it("renames the legacy REPO-package.R name", {
    tmp <- withr::local_tempdir()
    dir.create(file.path(tmp, "R"))
    file.create(file.path(tmp, "R", "REPO-package.R"))

    expect_true(rename_package_doc(tmp, "ggsegMyatlas"))
    expect_true(file.exists(file.path(tmp, "R", "ggsegMyatlas-package.R")))
  })

  it("is a no-op when neither name is present", {
    tmp <- withr::local_tempdir()
    dir.create(file.path(tmp, "R"))

    expect_false(rename_package_doc(tmp, "ggsegMyatlas"))
  })
})


describe("template_replace error handling", {
  it("returns NULL and warns for unreadable files", {
    expect_snapshot(
      result <- template_replace("/nonexistent/path/file.txt", "test")
    )

    expect_null(result)
  })
})


describe("new_project_setup_atlas_repo", {
  it("delegates to setup_atlas_repo with correct parameters", {
    tmp <- withr::local_tempdir("wizard_test_")
    .cap$called_args <- NULL

    local_mocked_bindings(
      setup_atlas_repo = function(path, atlas_name, open, rstudio) {
        .cap$called_args <- list(
          path = path,
          atlas_name = atlas_name,
          open = open,
          rstudio = rstudio
        )
        invisible(path)
      }
    )

    new_project_setup_atlas_repo(tmp, atlas_name = "myatlas")

    expect_identical(.cap$called_args$path, tmp)
    expect_identical(.cap$called_args$atlas_name, "myatlas")
    expect_false(.cap$called_args$open)
    expect_true(.cap$called_args$rstudio)
  })

  it("passes NULL atlas_name when not provided", {
    tmp <- withr::local_tempdir("wizard_null_test_")
    .cap$called_args <- NULL

    local_mocked_bindings(
      setup_atlas_repo = function(path, atlas_name, open, rstudio) {
        .cap$called_args <- list(atlas_name = atlas_name)
        invisible(path)
      }
    )

    new_project_setup_atlas_repo(tmp)

    expect_null(.cap$called_args$atlas_name)
  })
})


describe("template_replace", {
  it("replaces both atlas and package placeholders", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c(
        "Package: PKGNAME",
        "Atlas: ATLASNAME",
        "URL: https://github.com/ggsegverse/PKGNAME"
      ),
      tmp
    )

    template_replace(tmp, "myatlas")

    result <- readLines(tmp)
    expect_identical(result[1], "Package: ggsegMyatlas")
    expect_identical(result[2], "Atlas: myatlas")
    expect_identical(
      result[3],
      "URL: https://github.com/ggsegverse/ggsegMyatlas"
    )
  })

  it("still replaces the legacy brace-wrapped placeholders", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines(
      c("Package: {REPO}", "Atlas: {GGSEG}", "Year: {YEAR}"),
      tmp
    )

    template_replace(tmp, "myatlas")

    result <- readLines(tmp)
    expect_identical(result[1], "Package: ggsegMyatlas")
    expect_identical(result[2], "Atlas: myatlas")
    expect_identical(result[3], paste("Year:", format(Sys.Date(), "%Y")))
  })

  it("substitutes the year placeholder", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines("YEAR: YEARNUM", tmp)

    template_replace(tmp, "myatlas")

    expect_identical(
      readLines(tmp),
      paste("YEAR:", format(Sys.Date(), "%Y"))
    )
  })

  it("handles files without placeholders", {
    tmp <- withr::local_tempfile(fileext = ".txt")
    writeLines("No placeholders here", tmp)

    expect_no_error(template_replace(tmp, "test"))

    result <- readLines(tmp)
    expect_identical(result, "No placeholders here")
  })
})


describe("apply_usethis_description", {
  local_scaffold <- function(defaults, env = parent.frame()) {
    tmp <- file.path(
      normalizePath(withr::local_tempdir(.local_envir = env)),
      "ggsegDemo"
    )
    local_bundled_template(env = env)
    withr::local_options(usethis.description = defaults, .local_envir = env)
    suppressMessages(setup_atlas_repo(
      tmp,
      open = FALSE,
      rstudio = FALSE,
      github_actions = FALSE
    ))
    .cap$scaffold <- tmp
    read.dcf(file.path(tmp, "DESCRIPTION"))
  }

  it("names the first author as the LICENSE copyright holder", {
    local_scaffold(list(
      "Authors@R" = c(
        person("Jane", "Doe", role = c("aut", "cre")),
        person("John", "Smith", role = "aut")
      )
    ))
    license <- readLines(file.path(.cap$scaffold, "LICENSE"))
    expect_true("COPYRIGHT HOLDER: Jane Doe" %in% license)
  })

  it("takes the author from usethis.description", {
    desc <- local_scaffold(list(
      "Authors@R" = person(
        "Jane",
        "Doe",
        email = "jane@example.com",
        role = c("aut", "cre"),
        comment = c(ORCID = "0000-0002-5756-0223")
      )
    ))

    author <- eval(parse(text = desc[1, "Authors@R"]))
    expect_s3_class(author, "person")
    expect_identical(format(author$email), "jane@example.com")
    expect_false(grepl("your.email@example.com", desc[1, "Authors@R"]))
  })

  it("writes a person() call rather than a structure() dump", {
    desc <- local_scaffold(list(
      "Authors@R" = person("Jane", "Doe", role = c("aut", "cre"))
    ))

    expect_match(desc[1, "Authors@R"], "^person\\(")
  })

  it("accepts the source text of a person() call", {
    desc <- local_scaffold(list(
      "Authors@R" = 'person("Jane", "Doe", role = c("aut", "cre"))'
    ))

    expect_s3_class(eval(parse(text = desc[1, "Authors@R"])), "person")
  })

  it("replaces a field the template already declares", {
    desc <- local_scaffold(list(License = "GPL-3"))
    expect_identical(unname(desc[1, "License"]), "GPL-3")
  })

  it("appends a field the template does not declare", {
    desc <- local_scaffold(list(Language = "en-GB"))
    expect_identical(unname(desc[1, "Language"]), "en-GB")
  })

  it("never lets a stored default rename the package", {
    desc <- local_scaffold(list(Package = "somethingElse"))
    expect_identical(unname(desc[1, "Package"]), "ggsegDemo")
  })

  it("leaves the placeholder alone when the option is unset", {
    desc <- local_scaffold(NULL)
    expect_match(desc[1, "Authors@R"], "your.email@example.com", fixed = TRUE)
  })

  it("keeps the DESCRIPTION parseable", {
    desc <- local_scaffold(list(
      "Authors@R" = person("Jane", "Doe", role = c("aut", "cre")),
      Language = "en-GB"
    ))

    expect_true(all(c("Package", "Authors@R", "Language") %in% colnames(desc)))
  })
})
