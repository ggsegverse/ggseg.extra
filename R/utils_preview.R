is_interactive <- function() rlang::is_interactive()

prompt_user <- function(msg) readline(msg)

#' Preview atlas plots interactively
#'
#' Shows ggseg (2D) and ggseg3d (3D) plots of the atlas one at a time,
#' waiting for user input between each. Only runs in interactive sessions.
#'
#' @param atlas A ggseg_atlas object
#' @return Invisible atlas
#' @importFrom ggseg3d ggseg3d pan_camera set_legend
#' @noRd
preview_atlas <- function(atlas) {
  if (!is_interactive()) {
    return(invisible(atlas))
  }

  payload <- ggseg.formats::atlas_data(atlas)
  has_3d <- !is.null(payload$vertices) || !is.null(payload$meshes)

  if (!has_3d) {
    cli::cli_alert_danger(
      "Atlas malformed and doesn't contain compatible data."
    )
    return(invisible(atlas))
  }

  tryCatch(
    {
      if (ggseg.formats::is_cortical_atlas(atlas)) {
        for (hemi in c("left", "right")) {
          p3d <- ggseg3d::ggseg3d(atlas = atlas, hemisphere = hemi) |>
            ggseg3d::pan_camera(paste(hemi, "lateral")) |>
            ggseg3d::set_legend(show = FALSE)
          print(p3d)
          prompt_user(sprintf("3D %s hemisphere. Press Enter for next", hemi))
        }
      } else {
        p3d <- ggseg3d::ggseg3d(atlas = atlas) |>
          ggseg3d::set_legend(show = FALSE)
        print(p3d)
        prompt_user("3D preview. Press Enter to continue")
      }
    },
    error = function(e) {
      cli::cli_alert_warning("3D preview failed: {conditionMessage(e)}")
    }
  )

  invisible(atlas)
}
