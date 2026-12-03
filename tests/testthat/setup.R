# cli prints step timings, which differ between runs.
withr::local_options(
  cli.user_theme = list(
    span.timestamp = list(transform = function(x) "<time>")
  ),
  .local_envir = teardown_env()
)
cli::start_app(.envir = teardown_env())

# setup_atlas_repo() fills DESCRIPTION from usethis.description.
withr::local_options(
  usethis.description = NULL,
  .local_envir = teardown_env()
)
