# The reports load neoipcr without attaching it: every call is qualified `neoipcr::`, so the
# package only needs to be loaded, not put on the search path. Loaded but not attached, an
# unqualified call of an export — whatever binding a report gives the name, even a non-function
# one R's call lookup would skip — finds no function on the search path at render time, and the
# render halts. This drives the source branch on a minimal local package, with no network: after
# load_neoipcr() the package is loaded and its export resolves through `::`, but its name is not
# on search(). It is red while the loader attaches the package.

test_that("load_neoipcr() loads the source package without attaching it", {
  src <- tempfile("loaderfake")
  dir.create(file.path(src, "R"), recursive = TRUE)
  writeLines(c("Package: loaderfake", "Version: 0.0.0", "Encoding: UTF-8"),
             file.path(src, "DESCRIPTION"))
  writeLines("export(loaderfake_exported)", file.path(src, "NAMESPACE"))
  writeLines("loaderfake_exported <- function() 42", file.path(src, "R", "fun.R"))

  on.exit({
    if ("package:loaderfake" %in% search())
      try(detach("package:loaderfake", character.only = TRUE), silent = TRUE)
    try(unloadNamespace("loaderfake"), silent = TRUE)
  }, add = TRUE)
  if ("package:loaderfake" %in% search())
    try(detach("package:loaderfake", character.only = TRUE), silent = TRUE)

  # The loader prefers NEOIPCR_DEV_PATH over its argument; pin it to the synthetic package so the
  # test drives that package whatever the ambient environment sets, and restore it after.
  prev_env <- Sys.getenv("NEOIPCR_DEV_PATH", unset = NA)
  Sys.setenv(NEOIPCR_DEV_PATH = src)
  on.exit({
    if (is.na(prev_env)) Sys.unsetenv("NEOIPCR_DEV_PATH")
    else Sys.setenv(NEOIPCR_DEV_PATH = prev_env)
  }, add = TRUE)

  source(report_path("common", "load-neoipcr.R"))
  suppressWarnings(suppressMessages(load_neoipcr(dev_pkg_path = src)))

  expect_true(isNamespaceLoaded("loaderfake"))
  expect_true(is.function(loaderfake::loaderfake_exported))
  expect_false("package:loaderfake" %in% search())
})
