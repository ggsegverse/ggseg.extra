# FreeSurfer is Unix-only.
skip_if_no_freesurfer <- function() {
  if (nzchar(Sys.getenv("GGSEG_REQUIRE_FREESURFER"))) {
    if (!freesurfer::have_fs() || !nzchar(Sys.which("mri_info"))) {
      stop("GGSEG_REQUIRE_FREESURFER is set but FreeSurfer is not available")
    }
    return(invisible(TRUE))
  }
  skip_on_os("windows")
  skip_if_not_installed(
    "freesurfer",
    minimum_version = freesurfer_min_version()
  )
  # have_fs() only checks the directory, not a runnable binary.
  if (!freesurfer::have_fs() || !nzchar(Sys.which("mri_info"))) {
    skip("FreeSurfer not available")
  }
}

fsaverage5_file <- function(...) {
  file.path(freesurfer::fs_subj_dir(), "fsaverage5", ...)
}

# Stands in for FreeSurfer's MNI152 transform.
local_mock_mni152_path <- function(env = parent.frame()) {
  reg_file <- withr::local_tempfile(fileext = ".dat", .local_envir = env)
  file.create(reg_file)
  local_mocked_bindings(
    mni152_register_path = function() reg_file,
    .env = env
  )
  reg_file
}
