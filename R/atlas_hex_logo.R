#' Render a hex logo for an atlas package
#'
#' Draws the atlas with [ggseg::geom_brain()] in its own palette inside the
#' ggsegverse hex: a white hexagon with a grey border and the package name in
#' a monospace font under the brain. The name is scaled to fill three
#' quarters of the hex width, capped at the size that fits `"ggsegHammersmith"`
#' so that every package name up to that length renders at the same size.
#'
#' The view defaults by atlas type: a cortical atlas shows the left lateral
#' surface, every other type shows its first view with all hemispheres.
#'
#' @param atlas A `ggseg_atlas` object.
#' @param name Text under the brain, normally the package name.
#' @param out Path of the PNG to write.
#' @param view,hemi Passed to [ggseg::geom_brain()]; `NULL` picks the
#'   per-type default described above.
#' @param font Font family of `name`.
#' @param fill,border Hexagon fill and border colour; the border colour also
#'   outlines the regions.
#' @param text_colour Colour of `name`.
#' @param width_in Width of the PNG in inches; the height follows the hexagon.
#' @param dpi Resolution of the PNG.
#'
#' @return `out`, invisibly, with the fitted text size in mm as the
#'   `text_size` attribute.
#' @export
#' @examples
#' \donttest{
#' out <- tempfile(fileext = ".png")
#' logo <- atlas_hex_logo(ggseg.formats::dk(), "ggsegDK", out)
#' attr(logo, "text_size")
#' }
atlas_hex_logo <- function(
  atlas,
  name,
  out = "man/figures/logo.png",
  view = NULL,
  hemi = NULL,
  font = "mono",
  fill = "white",
  border = "grey30",
  text_colour = "grey30",
  width_in = 4,
  dpi = 300
) {
  rlang::check_installed(c("ggseg", "ggplot2"))
  if (!ggseg.formats::is_ggseg_atlas(atlas)) {
    cli::cli_abort("{.arg atlas} must be a {.cls ggseg_atlas}.")
  }
  rlang::check_required(name)
  if (ggseg.formats::is_cortical_atlas(atlas)) {
    view <- view %||% "lateral"
    hemi <- hemi %||% "left"
  } else {
    view <- view %||% ggseg.formats::atlas_views(atlas)[[1]]
  }

  hex <- data.frame(
    x = sqrt(3) / 2 * c(-1, -1, 0, 1, 1, 0),
    y = c(0.5, -0.5, -1, -0.5, 0.5, 1)
  )
  hex_width_in <- width_in * sqrt(3) / 1.84
  text_width_in <- withr::with_png(
    tempfile(fileext = ".png"),
    graphics::strwidth(
      c(name, "ggsegHammersmith"),
      family = font,
      units = "inches"
    ),
    width = width_in,
    height = width_in,
    units = "in",
    res = dpi
  )
  text_size <- min(0.75 * hex_width_in * 12 / (text_width_in * ggplot2::.pt))

  brain <- ggplot2::ggplot() +
    ggseg::geom_brain(
      ggplot2::aes(fill = label),
      atlas = atlas,
      hemi = hemi,
      view = view,
      show.legend = FALSE,
      colour = border,
      linewidth = 0.2
    ) +
    ggplot2::scale_fill_manual(
      values = ggseg.formats::atlas_plot_palette(atlas),
      na.value = "grey80"
    ) +
    ggplot2::theme_void()
  logo <- ggplot2::ggplot() +
    ggplot2::geom_polygon(
      ggplot2::aes(x, y),
      data = hex,
      fill = fill,
      colour = border,
      linewidth = 2
    ) +
    ggplot2::annotation_custom(
      ggplot2::ggplotGrob(brain),
      xmin = -0.8,
      xmax = 0.8,
      ymin = -0.3,
      ymax = 0.95
    ) +
    ggplot2::annotate(
      "text",
      x = 0,
      y = -0.55,
      label = name,
      family = font,
      colour = text_colour,
      size = text_size
    ) +
    ggplot2::coord_fixed(
      xlim = c(-0.92, 0.92),
      ylim = c(-1.05, 1.05),
      expand = FALSE
    ) +
    ggplot2::theme_void()
  ggplot2::ggsave(
    out,
    logo,
    width = width_in,
    height = width_in / 1.84 * 2.1,
    dpi = dpi,
    bg = "transparent"
  )
  invisible(structure(out, text_size = text_size))
}
