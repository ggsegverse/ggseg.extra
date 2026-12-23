#' Run a furrr map, muffling future's export warning
#'
#' `plan(multicore)` is left alone. It used to be downgraded to
#' `multisession` because fork is incompatible with chromote, but nothing
#' renders through a headless browser any more, and the downgrade was the
#' whole reason parallelism stopped paying: a `multisession` worker needs its
#' own copy of the volume, which costs more than the projection it computes.
#' @noRd
with_safe_plan <- function(expr) {
  withCallingHandlers(
    force(expr),
    warning = function(w) {
      if (
        grepl(
          "may not be available when loading",
          conditionMessage(w),
          fixed = TRUE
        )
      ) {
        invokeRestart("muffleWarning")
      }
    }
  )
}

#' @noRd
safe_future_pmap <- function(
  .l,
  .f,
  .options = furrr_options(seed = NULL),
  ...
) {
  with_safe_plan(future_pmap(.l, .f, ..., .options = .options))
}

#' @noRd
safe_future_map <- function(
  .x,
  .f,
  .options = furrr_options(seed = NULL),
  ...
) {
  with_safe_plan(future_map(.x, .f, ..., .options = .options))
}

#' @noRd
safe_future_map2 <- function(
  .x,
  .y,
  .f,
  .options = furrr_options(seed = NULL),
  ...
) {
  with_safe_plan(future_map2(.x, .y, .f, ..., .options = .options))
}
