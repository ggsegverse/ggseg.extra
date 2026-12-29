# Geometry of the ggsegverse brand hex, as fractions of the hexagon's width.
# The hexagon is regular: width is sqrt(3) and height 2 for a radius of 1.
hex_const <- list(
  inset_line = 0.009,
  inset_gap = 0.026,
  region_line = 0.00186,
  context_line = 0.00144,
  context_alpha = 0.27,
  fit = 0.97,
  fit_width = 0.86,
  fit_height = 0.54,
  lift = 0.07,
  text_width = 0.74,
  text_y = 0.77,
  text_margin = 0.84,
  canvas_width = 1.84,
  canvas_height = 2.1
)

#' Render a hex logo for an atlas package
#'
#' Draws the atlas in its own palette inside the ggsegverse brand hex: an
#' off-white hexagon with one inset teal line and the package name in the
#' brand font Nelphim. Where the atlas carries contextual geometry - the
#' polygons it draws behind its regions, such as a whole-brain slice - that
#' silhouette is drawn faintly behind, so that an atlas of a few deep
#' structures still reads as a brain rather than as specks on a blank ground.
#'
#' A cortical atlas is shown as the left lateral surface. Any other atlas is
#' shown in whichever of its views draws the most regions, because a fixed
#' default under-sells atlases whose structures fall outside one slice.
#'
#' The name is set at one size for every package, the size at which
#' `"ggsegHammersmith"` fills the available width, so that names of ordinary
#' length match across the family; a longer name shrinks to fit. The width
#' available is measured at the name's own height, where the hexagon has
#' already begun to narrow.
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
#' @param view,hemi Passed through to select the geometry drawn; `NULL` picks
#'   the per-type default described above.
#' @param context How to draw the atlas's contextual geometry behind its
#'   regions: `"fill"` (the default) a faint silhouette, `"outline"` its
#'   outline only, or `"none"`. Atlases carrying no context ignore this.
#' @param fill Hexagon ground colour.
#' @param border Colour of the inset line, the region outlines and the
#'   context silhouette.
#' @param text_colour Colour of `name`.
#' @param width_in Width of the PNG in inches; the height follows the hexagon.
#' @param dpi Resolution of the PNG.
#'
#' @return `out`, invisibly, with the fitted text size in mm as the
#'   `text_size` attribute, the font family used as the `font` attribute and
#'   the view drawn as the `view` attribute.
#' @export
#' @examples
#' \donttest{
#' out <- tempfile(fileext = ".png")
#' logo <- atlas_hex_logo(ggseg.formats::dk(), "ggsegDK", out)
#' attr(logo, "view")
#' }
atlas_hex_logo <- function(
  atlas,
  name,
  out = "man/figures/logo.png",
  view = NULL,
  hemi = NULL,
  context = c("fill", "outline", "none"),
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
  context <- rlang::arg_match(context)

  parts <- hex_logo_geometry(atlas, view = view, hemi = hemi)
  font <- hex_logo_font()

  hex_width_in <- width_in * sqrt(3) / hex_const$canvas_width
  mm <- function(fraction) fraction * hex_width_in * 25.4

  inset <- hex_polygon(radius = 1 - hex_const$inset_gap * sqrt(3))
  text_y <- 1 - 2 * hex_const$text_y
  text_size <- hex_logo_text_size(name, font, text_y, hex_width_in)

  logo <- ggplot2::ggplot() +
    ggplot2::geom_polygon(
      ggplot2::aes(x, y),
      data = hex_polygon(),
      fill = fill,
      colour = NA
    )
  if (context != "none" && length(parts$context)) {
    logo <- logo +
      ggplot2::geom_sf(
        data = sf::st_sf(geometry = parts$context),
        fill = if (context == "fill") border else NA,
        alpha = if (context == "fill") hex_const$context_alpha else 1,
        colour = border,
        linewidth = mm(hex_const$context_line),
        inherit.aes = FALSE
      )
  }
  logo <- logo +
    ggplot2::geom_sf(
      data = sf::st_sf(fill = parts$fill, geometry = parts$regions),
      ggplot2::aes(fill = fill),
      colour = border,
      linewidth = mm(hex_const$region_line),
      inherit.aes = FALSE
    ) +
    ggplot2::scale_fill_identity() +
    ggplot2::geom_polygon(
      ggplot2::aes(x, y),
      data = inset,
      fill = NA,
      colour = border,
      linewidth = mm(hex_const$inset_line)
    ) +
    ggplot2::annotate(
      "text",
      x = 0,
      y = text_y,
      label = name,
      family = font,
      colour = text_colour,
      size = text_size
    ) +
    ggplot2::coord_sf(
      xlim = c(-1, 1) * hex_const$canvas_width / 2,
      ylim = c(-1, 1) * hex_const$canvas_height / 2,
      expand = FALSE,
      datum = NA
    ) +
    ggplot2::theme_void()

  ggplot2::ggsave(
    out,
    logo,
    device = ragg::agg_png,
    width = width_in,
    height = width_in / hex_const$canvas_width * hex_const$canvas_height,
    dpi = dpi,
    bg = "transparent"
  )
  invisible(structure(
    out,
    text_size = text_size,
    font = font,
    view = parts$view
  ))
}

#' Pick the view to draw and place its geometry inside the hexagon
#'
#' Takes a `ggseg_atlas`; the parameter is not documented with `@param`
#' because a third package-wide `@param atlas` trips the duplicate-params
#' check, which reads it as a cue to use a template instead.
#'
#' @param view,hemi Overrides; `NULL` uses the per-type default.
#'
#' @return A list of `regions` and `context` geometry scaled into hex
#'   coordinates, the region `fill` colours and the `view` drawn.
#' @keywords internal
#' @noRd
hex_logo_geometry <- function(atlas, view = NULL, hemi = NULL) {
  sfa <- ggseg.formats::atlas_sf(atlas)
  sfa <- sfa[!sf::st_is_empty(sf::st_geometry(sfa)), ]
  drawn <- !is.na(sfa$region)
  if (!any(drawn)) {
    cli::cli_abort("{.arg atlas} draws no regions.")
  }
  if (ggseg.formats::is_cortical_atlas(atlas)) {
    views <- ggseg.formats::atlas_views(atlas)
    view <- view %||% if ("lateral" %in% views) "lateral" else views[[1]]
    hemi <- hemi %||% "left"
  } else {
    # A fixed view leaves some atlases nearly empty; take the fullest one.
    view <- view %||% names(which.max(table(sfa$view[drawn])))
  }
  keep <- sfa$view == view
  if (!is.null(hemi)) {
    keep <- keep & !is.na(sfa$hemi) & sfa$hemi %in% hemi
  }
  regions <- sf::st_make_valid(sf::st_geometry(sfa[keep & drawn, ]))
  if (!length(regions)) {
    cli::cli_abort("The atlas draws no regions in view {.val {view}}.")
  }
  labels <- sfa$label[keep & drawn]
  palette <- ggseg.formats::atlas_plot_palette(atlas)
  fill <- unname(palette[labels])
  fill[is.na(fill)] <- "#9aa7ab"

  context <- sf::st_make_valid(sf::st_geometry(sfa[
    sfa$view == view & !drawn,
  ]))
  context <- hex_logo_context(context, regions)

  box <- sf::st_bbox(c(regions, context))
  centre <- c(
    (box[["xmin"]] + box[["xmax"]]) / 2,
    (box[["ymin"]] + box[["ymax"]]) / 2
  )
  scale <- hex_const$fit *
    min(
      sqrt(3) * hex_const$fit_width / (box[["xmax"]] - box[["xmin"]]),
      2 * hex_const$fit_height / (box[["ymax"]] - box[["ymin"]])
    )
  place <- function(g) {
    if (!length(g)) {
      return(g)
    }
    (g - centre) * scale + c(0, hex_const$lift * 2)
  }
  list(
    regions = place(regions),
    context = place(context),
    fill = fill,
    view = view
  )
}

#' Drop context that is not a backdrop for this view
#'
#' Context has to be both the right size and in the right place. Some atlases
#' carry a thin strip spanning every view on the sheet, and a view that
#' selects one hemisphere still sees the other hemisphere's context, because
#' context carries no hemisphere of its own. Either would shrink the regions
#' to nothing once everything is scaled to fit.
#'
#' @param context,regions Geometry for one view.
#'
#' @return The context geometry worth drawing.
#' @keywords internal
#' @noRd
hex_logo_context <- function(context, regions) {
  if (!length(context)) {
    return(context)
  }
  box <- sf::st_bbox(regions)
  width <- box[["xmax"]] - box[["xmin"]]
  height <- box[["ymax"]] - box[["ymin"]]
  keep <- vapply(
    context,
    function(g) {
      b <- sf::st_bbox(g)
      (b[["xmax"]] - b[["xmin"]]) >= 0.4 * width &&
        (b[["ymax"]] - b[["ymin"]]) >= 0.4 * height
    },
    logical(1)
  )
  covers <- lengths(sf::st_intersects(context, sf::st_as_sfc(box))) > 0
  context[keep & covers]
}

#' Half-width of the hexagon at a given height
#'
#' The wordmark sits low, where the hexagon has begun to narrow, so a name
#' sized against the full width overhangs the frame.
#'
#' @param y Height, with 0 at the centre and 1 at the top vertex.
#' @param radius Hexagon radius.
#'
#' @return Half the hexagon's width at `y`.
#' @keywords internal
#' @noRd
hex_half_width <- function(y, radius = 1) {
  dy <- abs(y)
  if (dy >= radius) {
    return(0)
  }
  if (dy <= radius / 2) {
    sqrt(3) / 2 * radius
  } else {
    sqrt(3) * (radius - dy)
  }
}

#' Fit the wordmark to the width available at its own height
#'
#' @param name Text to set.
#' @param font Family to set it in.
#' @param y Height of the baseline in hex coordinates.
#' @param hex_width_in Width of the hexagon on the page, in inches.
#'
#' @return Text size in mm, for [ggplot2::annotate()].
#' @keywords internal
#' @noRd
hex_logo_text_size <- function(name, font, y, hex_width_in) {
  radius <- 1 - hex_const$inset_gap * sqrt(3)
  available <- min(
    hex_const$text_width * sqrt(3),
    2 * hex_half_width(y, radius) * hex_const$text_margin
  )
  available_in <- available / sqrt(3) * hex_width_in
  width_at <- function(txt, size) {
    systemfonts::string_width(txt, family = font, size = size, res = 72) / 72
  }
  # Hinting makes width slightly non-linear in size, so a single ratio can
  # still overhang; shrink until the text really fits.
  converge <- function(txt, size) {
    for (i in seq_len(8)) {
      drawn <- width_at(txt, size)
      if (drawn <= 0 || drawn <= available_in) {
        break
      }
      size <- size * available_in / drawn
    }
    size
  }
  reference <- "ggsegHammersmith"
  base <- converge(reference, 12 * available_in / width_at(reference, 12))
  # Only a name wider than the reference shrinks; the reference itself must
  # not be re-measured against the margin, or every name drifts a little.
  size <- if (width_at(name, base) > width_at(reference, base)) {
    converge(name, base)
  } else {
    base
  }
  size / ggplot2::.pt
}

hex_polygon <- function(centre = c(0, 0), radius = 1) {
  data.frame(
    x = centre[1] + radius * sqrt(3) / 2 * c(-1, -1, 0, 1, 1, 0),
    y = centre[2] + radius * c(0.5, -0.5, -1, -0.5, 0.5, 1)
  )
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
