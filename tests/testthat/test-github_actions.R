describe("ggseg_atlas_github_actions", {
  it("lists the workflows shipped with the package", {
    available <- ggseg_atlas_github_actions()

    expect_type(available, "character")
    expect_setequal(
      available,
      c(
        "bootstrap",
        "R-CMD-check",
        "code-quality",
        "pkgdown",
        "render-readme",
        "update-codemeta",
        "export-python-atlas"
      )
    )
  })

  it("names a bundled template for every workflow it lists", {
    for (workflow in ggseg_atlas_github_actions()) {
      src <- system.file(
        "templates",
        "workflows",
        paste0(workflow, ".yaml"),
        package = "ggseg.extra"
      )
      expect_true(nzchar(src), info = workflow)
    }
  })
})


describe("use_atlas_github_actions", {
  local_pkg <- function() {
    tmp <- withr::local_tempdir(.local_envir = parent.frame())
    writeLines("Package: ggsegTest", file.path(tmp, "DESCRIPTION"))
    tmp
  }

  it("writes every workflow by default, each calling the shared workflow", {
    tmp <- local_pkg()

    expect_snapshot(use_atlas_github_actions(path = tmp))

    written <- list.files(file.path(tmp, ".github", "workflows"))
    expect_setequal(written, paste0(ggseg_atlas_github_actions(), ".yaml"))
    for (workflow in ggseg_atlas_github_actions()) {
      yaml <- readLines(
        file.path(tmp, ".github", "workflows", paste0(workflow, ".yaml"))
      )
      expect_true(
        any(grepl("ggsegverse/.github/.github/workflows/", yaml, fixed = TRUE)),
        info = workflow
      )
    }
  })

  it("re-renders the README when the atlas changes, not just its source", {
    # A README draws its figures from the atlas. Watching only README.qmd is
    # what let ggseg's README show a seven-panel aseg for ten months after
    # the pipeline settled on three.
    tmp <- local_pkg()
    use_atlas_github_actions("render-readme", path = tmp)

    yaml <- readLines(
      file.path(tmp, ".github", "workflows", "render-readme.yaml")
    )
    for (watched in c("data/", "R/", "DESCRIPTION")) {
      expect_true(any(grepl(watched, yaml, fixed = TRUE)), info = watched)
    }
  })

  it("guards every caller against running in the template repo", {
    tmp <- local_pkg()
    use_atlas_github_actions(path = tmp)

    for (workflow in ggseg_atlas_github_actions()) {
      yaml <- readLines(
        file.path(tmp, ".github", "workflows", paste0(workflow, ".yaml"))
      )
      expect_true(
        any(grepl("ggsegverse/ggseg-atlas-template", yaml, fixed = TRUE)),
        info = workflow
      )
    }
  })

  it("writes only the requested workflows and returns their paths", {
    tmp <- local_pkg()

    expect_snapshot(
      written <- use_atlas_github_actions("pkgdown", path = tmp)
    )

    expect_identical(
      list.files(file.path(tmp, ".github", "workflows")),
      "pkgdown.yaml"
    )
    expect_length(written, 1)
    expect_true(file.exists(written))
  })

  it("keeps existing workflows unless overwrite is TRUE", {
    tmp <- local_pkg()
    target <- file.path(tmp, ".github", "workflows", "pkgdown.yaml")
    dir.create(dirname(target), recursive = TRUE)
    writeLines("edited by hand", target)

    expect_snapshot(use_atlas_github_actions("pkgdown", path = tmp))
    expect_identical(readLines(target), "edited by hand")

    expect_snapshot(
      use_atlas_github_actions("pkgdown", path = tmp, overwrite = TRUE)
    )
    expect_false(identical(readLines(target), "edited by hand"))
  })

  it("errors when the directory is not a package", {
    tmp <- withr::local_tempdir()

    expect_error(
      use_atlas_github_actions(path = tmp),
      "No package found"
    )
  })

  it("errors on an unknown workflow name", {
    tmp <- local_pkg()

    expect_error(
      use_atlas_github_actions("deploy-to-prod", path = tmp),
      "Unknown workflow"
    )
  })

  it("renders the README source that atlas packages actually use", {
    tmp <- local_pkg()
    expect_snapshot(use_atlas_github_actions("render-readme", path = tmp))

    yaml <- paste(
      readLines(file.path(tmp, ".github", "workflows", "render-readme.yaml")),
      collapse = "\n"
    )

    expect_match(yaml, "readme-file: README.qmd", fixed = TRUE)
    expect_no_match(yaml, "README.Rmd", fixed = TRUE)
  })
})


describe("atlas workflow templates", {
  it("never run on the template repo that ships them", {
    # ggseg-atlas-template carries the same callers so a repo created with
    # "Use this template" has CI from the start; on the template itself the
    # placeholders make every job fail, so each caller opts out there.
    for (nm in ggseg_atlas_github_actions()) {
      path <- system.file(
        "templates",
        "workflows",
        paste0(nm, ".yaml"),
        package = "ggseg.extra"
      )
      expect_match(
        paste(readLines(path), collapse = "\n"),
        "if: github.repository != 'ggsegverse/ggseg-atlas-template'",
        fixed = TRUE,
        info = nm
      )
    }
  })

  it("point dependency resolution at the r-universe", {
    # ggseg's DESCRIPTION floor names a ggseg.formats newer than CRAN's, so a
    # workflow that resolves against CRAN alone fails before the check runs.
    needs_deps <- c("R-CMD-check", "code-quality", "pkgdown", "render-readme")

    for (nm in needs_deps) {
      path <- system.file(
        "templates",
        "workflows",
        paste0(nm, ".yaml"),
        package = "ggseg.extra"
      )
      expect_true(file.exists(path), info = nm)
      expect_match(
        paste(readLines(path), collapse = "\n"),
        "extra-repositories: https://ggsegverse\\.r-universe\\.dev",
        info = nm
      )
    }
  })
})
