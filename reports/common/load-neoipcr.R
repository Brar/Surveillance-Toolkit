load_neoipcr <- function(dev_pkg_path = NULL) {
  env_path <- Sys.getenv("NEOIPCR_DEV_PATH", unset = "")
  effective_path <- if (nzchar(env_path)) env_path else dev_pkg_path
  is_dev <- !is.null(effective_path) &&
    file.exists(file.path(effective_path, "DESCRIPTION"))
  # The reports never attach neoipcr: every call the reports make is qualified `neoipcr::`, so
  # the package needs only to be loaded, not put on the search path. Loaded but not attached, a
  # call that omits `neoipcr::` finds no function on the search path at render time — not even
  # one R would reach by skipping a non-function binding of the same name — so it halts the
  # render instead of silently running the package. This is the render's own guard; the static
  # checker is CI's early warning.
  if (is_dev) {
    resolved <- normalizePath(effective_path, mustWork = FALSE)
    cat(sprintf("Loading neoipcr from source: %s\n", resolved), file = stderr())
    if (!requireNamespace("pkgload", quietly = TRUE)) {
      cat("Installing pkgload (needed to load neoipcr from local source)...\n",
        file = stderr())
      install.packages("pkgload", repos = "https://cloud.r-project.org")
    }
    # pkgload::load_all is where `attach` is defined (devtools wraps this and forwards it).
    # attach = FALSE loads the namespace and registers it for `neoipcr::` without putting
    # neoipcr on the search path, exactly as loadNamespace does below.
    pkgload::load_all(resolved, attach = FALSE)
  } else {
    if (!is.null(effective_path)) {
      checked <- normalizePath(
        file.path(effective_path, "DESCRIPTION"), mustWork = FALSE)
      cat(sprintf(
        "Dev path specified but DESCRIPTION not found at %s. Falling back to the installed neoipcr.\n",
        checked), file = stderr())
    }
    # loadNamespace loads neoipcr and registers it for `neoipcr::` without attaching it to the
    # search path, matching the source branch.
    loadNamespace("neoipcr")
  }
}
