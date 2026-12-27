#' Render a hex logo for an atlas package
#'
#' Draws the atlas with [ggseg::geom_brain()] in its own palette inside the
#' ggsegverse brand hex: an off-white hexagon with one inset teal line, a
#' faint honeycomb of the atlas palette tiled across the ground, and the
#' package name in the brand font Nelphim under the brain. The name is set
#' at one size for every package, the size at which `"ggsegHammersmith"`
#' fills 85% of the hex width, so names up to about fifteen characters reach
#' the 77% of the official wordmark; a name that would exceed 77% shrinks.
#'
#' The view defaults by atlas type: a cortical atlas shows the left lateral
#' surface, every other type shows its first view with all hemispheres.
#'
#' Nelphim is not bundled: its licence does not allow redistribution. The
#' first call downloads the brand `woff2` from the ggsegverse website into
#' `tools::R_user_dir("ggseg.extra", "cache")` and converts it with the
#' `woff2_decompress` command-line tool. Without that tool or network access
#' the name falls back to Montserrat or a serif font with a warning; the
#' family used is the `font` attribute of the return value.
#'
#' @param atlas A `ggseg_atlas` object.
#' @param name Text under the brain, normally the package name.
#' @param out Path of the PNG to write.
#' @param view,hemi Passed to [ggseg::geom_brain()]; `NULL` picks the
#'   per-type default described above.
#' @param fill Hexagon ground colour.
#' @param border Colour of the inset line and of the region outlines.
#' @param text_colour Colour of `name`.
#' @param width_in Width of the PNG in inches; the height follows the hexagon.
#' @param dpi Resolution of the PNG.
#'
#' @return `out`, invisibly, with the fitted text size in mm as the
#'   `text_size` attribute and the font family used as the `font` attribute.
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
  fill = "#f2f0ef",
  border = "#29393e",
  text_colour = "#29393e",
  width_in = 4,
  dpi = 300
) {
  rlang::check_installed(c("ggseg", "ggplot2", "ragg", "systemfonts"))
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
  font <- hex_logo_font()
  palette <- ggseg.formats::atlas_plot_palette(atlas)

  hex <- hex_polygon()
  line_inset <- 0.0516
  line_width <- 0.74
  line_scale <- 1 - line_inset / (sqrt(3) / 2)
  hex_width_in <- width_in * sqrt(3) / 1.84
  text_width_in <- systemfonts::string_width(
    c(name, "ggsegHammersmith"),
    family = font,
    size = 12,
    res = 72
  ) /
    72
  text_size <- min(
    c(0.77, 0.85) * hex_width_in * 12 / (text_width_in * ggplot2::.pt)
  )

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
    ggplot2::scale_fill_manual(values = palette, na.value = "grey80") +
    ggplot2::theme_void()
  logo <- ggplot2::ggplot() +
    ggplot2::geom_polygon(
      ggplot2::aes(x, y),
      data = hex,
      fill = fill,
      colour = NA
    ) +
    ggplot2::geom_polygon(
      ggplot2::aes(x, y, group = piece, fill = fill),
      data = honeycomb(palette, clip_scale = line_scale - 0.008),
      alpha = 0.14,
      colour = fill,
      linewidth = 0.3
    ) +
    ggplot2::scale_fill_identity() +
    ggplot2::geom_polygon(
      ggplot2::aes(x, y),
      data = hex * line_scale,
      fill = NA,
      colour = border,
      linewidth = line_width
    ) +
    ggplot2::annotation_custom(
      ggplot2::ggplotGrob(brain),
      xmin = -0.624,
      xmax = 0.624,
      ymin = -0.1625,
      ymax = 0.8125
    ) +
    ggplot2::annotate(
      "text",
      x = 0,
      y = -0.42,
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
    device = ragg::agg_png,
    width = width_in,
    height = width_in / 1.84 * 2.1,
    dpi = dpi,
    bg = "transparent"
  )
  invisible(structure(out, text_size = text_size, font = font))
}

hex_polygon <- function(centre = c(0, 0), radius = 1) {
  data.frame(
    x = centre[1] + radius * sqrt(3) / 2 * c(-1, -1, 0, 1, 1, 0),
    y = centre[2] + radius * c(0.5, -0.5, -1, -0.5, 0.5, 1)
  )
}

hex_sf <- function(centre = c(0, 0), radius = 1) {
  xy <- hex_polygon(centre, radius)[c(1:6, 1), ]
  sf::st_polygon(list(as.matrix(xy)))
}

honeycomb <- function(palette, radius = 0.075, clip_scale = 0.93) {
  colours <- unique(unname(palette))
  if (length(colours) < 6) {
    colours <- rep_len(colours, 6)
  }
  xs <- seq(-1, 1, by = sqrt(3) * radius)
  ys <- seq(-1.1, 1.1, by = 1.5 * radius)
  centres <- do.call(
    rbind,
    lapply(seq_along(ys), function(j) {
      data.frame(cx = xs + (j %% 2) * sqrt(3) * radius / 2, cy = ys[j])
    })
  )
  frame <- hex_sf(radius = clip_scale)
  centres$fill <- withr::with_seed(
    1,
    sample(colours, nrow(centres), replace = TRUE)
  )
  cells <- lapply(seq_len(nrow(centres)), function(i) {
    cell <- sf::st_intersection(
      hex_sf(c(centres$cx[i], centres$cy[i]), radius),
      frame
    )
    if (sf::st_is_empty(cell)) {
      return(NULL)
    }
    xy <- sf::st_coordinates(sf::st_cast(sf::st_sfc(cell), "POLYGON"))
    data.frame(
      x = xy[, "X"],
      y = xy[, "Y"],
      piece = paste(i, xy[, "L2"]),
      fill = centres$fill[i]
    )
  })
  do.call(rbind, cells)
}

hex_logo_font <- function(
  cache = tools::R_user_dir("ggseg.extra", "cache"),
  url = paste0(
    "https://raw.githubusercontent.com/ggsegverse/ggsegverse.github.io/",
    "main/fonts/Nelphim.woff2"
  )
) {
  if ("Nelphim" %in% systemfonts::registry_fonts()$family) {
    return("Nelphim")
  }
  ttf <- file.path(cache, "Nelphim.ttf")
  if (!file.exists(ttf)) {
    woff2 <- file.path(cache, "Nelphim.woff2")
    fs::dir_create(cache)
    fetched <- tryCatch(
      {
        utils::download.file(url, woff2, mode = "wb", quiet = TRUE)
        TRUE
      },
      error = function(e) FALSE,
      warning = function(w) FALSE
    )
    reason <- if (!fetched) {
      "the brand font could not be downloaded"
    } else if (Sys.which("woff2_decompress") == "") {
      "{.code woff2_decompress} is not installed"
    }
    if (!is.null(reason)) {
      fallback <- hex_logo_fallback_font()
      cli::cli_warn(
        c(
          paste0("Nelphim is unavailable: ", reason, "."),
          i = "The name is set in {.val {fallback}} instead."
        ),
        class = "ggseg_extra_font_fallback"
      )
      return(fallback)
    }
    processx::run("woff2_decompress", woff2)
  }
  systemfonts::register_font("Nelphim", plain = ttf)
  "Nelphim"
}

hex_logo_fallback_font <- function() {
  path <- tolower(systemfonts::match_fonts("Montserrat")$path)
  if (grepl("montserrat", path, fixed = TRUE)) {
    "Montserrat"
  } else {
    "serif"
  }
}
