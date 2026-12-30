#' @noRd
wholebrain_resolve_projection <- function(config, dirs) {
  files <- c(
    as.character(fs::path(dirs$base, "atlas_data.rds")),
    as.character(fs::path(dirs$base, "colortable.rds"))
  )
  cached <- load_or_run_step(
    1L,
    config$steps,
    files,
    config$skip_existing,
    "Step 1 (Project to surface)",
    signature = step_signature(
      config$input_volume,
      config$input_lut,
      config$projfrac,
      config$projfrac_range,
      config$subject,
      config$registration,
      config$min_vertices
    )
  )

  if (!cached$run) {
    if (config$verbose) {
      cli::cli_h2("Surface projection")
      cli::cli_alert_success("Loaded existing surface projection")
    }
    return(list(
      atlas_data = cached$data[["atlas_data.rds"]],
      colortable = cached$data[["colortable.rds"]]
    ))
  }

  wholebrain_compute_projection(config, dirs)
}

#' Project the volume onto the surface and cache the result
#' @noRd
wholebrain_compute_projection <- function(config, dirs) {
  if (config$verbose) {
    cli::cli_h2("Surface projection")
    cli::cli_progress_step("Projecting volume onto surface")
  }

  colortable <- load_volume_colortable(
    config$lut,
    config$input_volume,
    config$verbose
  )$colortable

  atlas_data <- wholebrain_project_to_surface(
    input_volume = config$input_volume,
    colortable = colortable,
    subject = config$subject,
    projfrac = config$projfrac,
    projfrac_range = config$projfrac_range,
    registration = config$registration,
    output_dir = dirs$base,
    verbose = config$verbose
  )

  save_cache_rds(
    dirs$base,
    atlas_data.rds = atlas_data,
    colortable.rds = colortable
  )
  if (config$verbose) {
    cli::cli_progress_done()
  }

  list(atlas_data = atlas_data, colortable = colortable)
}

#' Convert a filled overlay vector to atlas_data rows for one hemisphere
#'
#' @param include_unknown If TRUE, unlabeled vertices (value 0) are included
#'   as an "unknown" region. This provides the brain outline context geometry
#'   needed for medial wall rendering.
#' @noRd
overlay_to_atlas_data <- function(
  overlay,
  hemi_short,
  colortable,
  include_unknown = FALSE
) {
  hemi <- normalise_hemi(hemi_short)
  unique_labels <- sort(unique(overlay[overlay != 0L]))

  rows <- lapply(
    unique_labels,
    overlay_label_row,
    overlay = overlay,
    hemi = hemi,
    hemi_short = hemi_short,
    colortable = colortable
  )

  result <- bind_rows(Filter(Negate(is.null), rows))

  if (include_unknown) {
    unknown_verts <- which(overlay == 0L) - 1L
    if (length(unknown_verts) > 0) {
      result <- bind_rows(
        result,
        tibble(
          hemi = hemi,
          region = "unknown",
          label = paste0(hemi_short, "_unknown"),
          colour = "#BEBEBE",
          vertices = list(unknown_verts),
          source_label = "unknown",
          source_idx = 0L
        )
      )
    }
  }

  result
}

#' Build the atlas_data row for a single label value of an overlay
#' @noRd
overlay_label_row <- function(
  label_val,
  overlay,
  hemi,
  hemi_short,
  colortable
) {
  ct_row <- colortable[colortable$idx == label_val, ]
  if (nrow(ct_row) == 0) {
    return(NULL)
  }

  label_name <- ct_row$label[1]
  if (!label_belongs_to_hemi(ct_row, label_name, hemi)) {
    return(NULL)
  }

  safe_name <- sanitize_label(label_name)
  colour <- if ("color" %in% names(ct_row)) {
    ct_row$color[1]
  } else if (all(c("R", "G", "B") %in% names(ct_row))) {
    hex_from_rgb(ct_row$R[1], ct_row$G[1], ct_row$B[1])
  } else {
    NA_character_
  }

  region <- lut_region(ct_row, label_name)
  tibble(
    hemi = hemi,
    region = region,
    label = paste(hemi_short, safe_name, sep = "_"),
    display = lut_display(ct_row, source_name(label_name)),
    colour = colour,
    vertices = list(which(overlay == label_val) - 1L),
    source_label = label_name,
    source_idx = label_val
  )
}

#' Does a parcel belong to the surface it has just been found on?
#'
#' Nothing else in the package can answer this. A cortical label carries no
#' hemisphere in its own right -- the prefix in `lh_bankssts` comes from
#' whichever surface the vertices landed on, not from the lookup table -- so a
#' parcel whose voxels cross the midline is sampled onto *both* surfaces and
#' becomes two regions the parcellation never had. ggsegShen has one: 96.5% of
#' `Region_174`'s 826 voxels are left of the midline, and the right-hemisphere
#' region was built from the 3.5% that spill across.
#'
#' The answer is taken from what the lookup table *declares*, never inferred
#' from the voxels. A `hemi` column says it outright, as `type` does for
#' cortical/subcortical/cerebellar; failing that, the label's own name is read
#' with [detect_hemi()], which covers the `Left-`/`lh.`/`_L` spellings
#' parcellations already use. A label that declares nothing is left alone, so a
#' lookup table naming each structure once for both hemispheres keeps
#' producing `lh_` and `rh_` as it should.
#'
#' Declaring beats measuring here even though the volume knows: a voxel
#' majority is a guess made silently on every build, and a column is a fact the
#' atlas author can see and correct. [lut_classify_anatomy()] already sets this
#' precedent for `type`.
#'
#' @inheritParams lut_hemi
#' @param ct_row The label's lookup table row.
#' @param hemi Long hemisphere name of the surface being read.
#' @return `TRUE` to keep the parcel on this surface.
#' @noRd
label_belongs_to_hemi <- function(ct_row, label_name, hemi) {
  declared <- declared_hemi(ct_row, label_name)
  !declared %in% c("left", "right") || identical(declared, hemi)
}

#' The hemisphere a lookup table row declares, or `NA` if it declares none
#'
#' The name is read strictly here: a parcel is dropped from the surface it
#' does not belong to, so a loose match on the word "left" inside a bilateral
#' label would delete half of it.
#' @noRd
declared_hemi <- function(ct_row, label_name) {
  lut_hemi(ct_row, label_name, from_name = function(label_name) {
    embedded <- embedded_hemi_token(label_name)
    if (!is.na(embedded)) {
      return(embedded)
    }
    detect_hemi(label_name, strict = TRUE)
  })
}

#' Hemisphere from an `lh`/`rh` token in the middle of a label
#'
#' FreeSurfer's own cortical labels put it there -- `ctx-lh-superiorfrontal` --
#' and a wholebrain build from `aparc+aseg` is full of them, so
#' [detect_hemi()]'s prefix and suffix patterns miss the commonest declared
#' form the volume path sees.
#'
#' Separators are required on both sides. A bare substring search for `lh` or
#' `rh` assigns a hemisphere to any label that happens to contain those
#' letters -- `Entorhinal` reads as right -- and a bounded token cannot do
#' that.
#' @noRd
embedded_hemi_token <- function(label_name) {
  if (grepl("[-_. ]lh[-_. ]", label_name, ignore.case = TRUE)) {
    return("left")
  }
  if (grepl("[-_. ]rh[-_. ]", label_name, ignore.case = TRUE)) {
    return("right")
  }
  NA_character_
}

#' @noRd
wholebrain_project_to_surface <- function(
  input_volume,
  colortable,
  subject,
  projfrac,
  projfrac_range,
  registration,
  output_dir,
  verbose
) {
  surf_dir <- as.character(fs::path(output_dir, "surface_overlays"))
  mkdir(surf_dir)

  registration_args <- resolve_vol2surf_registration(registration, subject)
  write_registration_record(
    output_dir,
    registration,
    subject,
    registration_args
  )

  projection_volume <- write_projection_volume(
    input_volume,
    colortable$idx,
    surf_dir
  )

  all_data <- list()

  for (hemi_short in c("lh", "rh")) {
    hemi <- normalise_hemi(hemi_short) # nolint: object_usage_linter.
    overlay <- wholebrain_vol2surf_overlay(
      input_volume = projection_volume,
      hemi_short = hemi_short,
      subject = subject,
      projfrac = projfrac,
      projfrac_range = projfrac_range,
      registration_args = registration_args,
      surf_dir = surf_dir,
      verbose = verbose
    )
    overlay <- zero_unlisted_labels(overlay, colortable$idx)
    overlay <- mask_to_cortex(overlay, hemi_short, subject)

    n_before <- sum(overlay != 0L)
    overlay <- fill_surface_labels(overlay, hemi_short, subject)
    if (verbose) {
      wholebrain_log_hemi_coverage(hemi_short, n_before, overlay)
    }

    all_data[[hemi_short]] <- overlay_to_atlas_data(
      overlay,
      hemi_short,
      colortable,
      include_unknown = TRUE
    )
  }

  bind_rows(all_data)
}

#' Record which registration produced the surface overlays
#'
#' The projection is the step whose output cannot be judged by looking at
#' it: a volume registered the wrong way yields a displaced atlas that still
#' looks plausible. A plain-text sidecar beside the overlays keeps that
#' decision answerable later. It is deliberately not a cache entry, so it is
#' never stamped, reused as pipeline state, or read back by the pipeline.
#' @noRd
write_registration_record <- function(dir, registration, subject, args) {
  writeLines(
    c(
      paste("registration:", registration),
      paste("subject:", subject),
      if (!is.null(args$reg)) paste("reg:", args$reg),
      if (!is.null(args$srcsubject)) paste("srcsubject:", args$srcsubject),
      if (!is.null(args$regheader)) paste("regheader:", args$regheader),
      paste("ggseg.extra:", as.character(utils::packageVersion("ggseg.extra")))
    ),
    as.character(fs::path(dir, "registration.txt"))
  )
}

#' Set label ids that are missing from the lookup table to zero
#' @noRd
zero_unlisted_labels <- function(labels, keep_idx) {
  labels[!labels %in% keep_idx] <- 0L
  labels
}

#' Write the lookup-table-only copy of the volume, or return the input as is
#'
#' An MGZ without valid RAS information is written without it, so FreeSurfer
#' applies the same default geometry to the copy.
#' @noRd
write_projection_volume <- function(input_volume, keep_idx, output_dir) {
  if (grepl("\\.mgz$", input_volume, ignore.case = TRUE)) {
    rlang::check_installed(
      "freesurferformats",
      reason = "to rewrite FreeSurfer MGZ volumes"
    )
    mgh <- freesurferformats::read.fs.mgh(input_volume, with_header = TRUE)
    if (all(mgh$data %in% c(0L, keep_idx))) {
      return(input_volume)
    }
    vox2ras <- if (freesurferformats::mghheader.is.ras.valid(mgh$header)) {
      freesurferformats::mghheader.vox2ras(mgh$header)
    }
    output_file <- file.path(output_dir, "projection_volume.mgh")
    freesurferformats::write.fs.mgh(
      output_file,
      zero_unlisted_labels(mgh$data, keep_idx),
      vox2ras_matrix = vox2ras
    )
    return(output_file)
  }

  vol <- read_volume(input_volume, reorient = FALSE)
  label_array <- as.array(vol)
  if (all(label_array %in% c(0L, keep_idx))) {
    return(input_volume)
  }
  output_file <- file.path(output_dir, "projection_volume.nii")
  label_array <- zero_unlisted_labels(label_array, keep_idx)
  RNifti::writeNifti(
    nifti_with_source_geometry(label_array, input_volume, vol),
    output_file
  )
  output_file
}

#' Run mri_vol2surf for one hemisphere and read the resulting overlay
#' @noRd
wholebrain_vol2surf_overlay <- function(
  input_volume,
  hemi_short,
  subject,
  projfrac,
  projfrac_range,
  registration_args,
  surf_dir,
  verbose
) {
  output_mgz <- as.character(fs::path(
    surf_dir,
    paste0(hemi_short, "_overlay.nii.gz")
  ))

  mri_vol2surf(
    input_file = input_volume,
    output_file = output_mgz,
    hemisphere = hemi_short,
    projfrac = projfrac,
    projfrac_range = projfrac_range,
    reg = registration_args$reg,
    srcsubject = registration_args$srcsubject,
    regheader = registration_args$regheader,
    opts = paste("--interp nearest --trgsubject", shQuote(subject)),
    verbose = verbose
  )

  if (!file.exists(output_mgz)) {
    cli::cli_abort(c(
      "mri_vol2surf failed to produce output for {hemi_short}",
      "i" = "Expected: {.path {output_mgz}}",
      "i" = "Check that the volume is in the correct space (MNI152 or native)" # nolint
    ))
  }

  as.integer(c(RNifti::readNifti(output_mgz)))
}

#' Report labeled-vertex coverage for one hemisphere after label dilation
#' @noRd
wholebrain_log_hemi_coverage <- function(hemi_short, n_before, overlay) {
  # nolint start: object_usage_linter.
  n_after <- sum(overlay != 0L)
  n_total <- length(overlay)
  n_medial <- n_total - n_after
  pct <- sprintf(
    "%.0f%%",
    100 * n_after / n_total
  )
  # nolint end
  cli::cli_alert(
    "{hemi_short}: {n_before} -> {n_after} labeled vertices ({pct} cortex,
    {n_medial} medial wall)",
    wrap = TRUE
  )
  invisible(NULL)
}
