# The reports never attach neoipcr: every call they make is qualified `neoipcr::`, so the package
# only needs to be loaded, not put on the search path. Loaded but not attached, a call that omits
# `neoipcr::` finds no function on the search path at render time — it halts the render rather
# than silently running the package. This drives the source branch on a minimal local package,
# with no network: after load_neoipcr() the package is loaded and its export resolves through `::`,
# its name is not on search(), and the value it returns is invisible, so a bare call typesets
# nothing. It is red while the loader attaches the package, or returns the namespace visibly.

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
  res <- withVisible(suppressWarnings(suppressMessages(load_neoipcr(dev_pkg_path = src))))

  # The source branch, like the installed one, must return invisibly: it is called bare at a
  # chunk's top level, so a visible namespace value would typeset the namespace into the report.
  expect_false(res$visible)
  expect_true(isNamespaceLoaded("loaderfake"))
  expect_true(is.function(loaderfake::loaderfake_exported))
  expect_false("package:loaderfake" %in% search())
})

# The installed branch, driven offline with no network: a minimal package named `neoipcr` is
# installed into a temporary library put first on .libPaths(), NEOIPCR_DEV_PATH is unset, and the
# loader's `loadNamespace("neoipcr")` branch runs. Red where the installed branch attaches the
# package, because `library(neoipcr)` puts it on search(), where the loader's loadNamespace does
# not; and red where it returns the namespace visibly, which the loader now returns invisibly.
test_that("load_neoipcr() loads the installed package without attaching it or printing it", {
  pkg <- tempfile("neoipcr")
  dir.create(file.path(pkg, "R"), recursive = TRUE)
  writeLines(c("Package: neoipcr", "Version: 0.0.0", "Encoding: UTF-8"),
             file.path(pkg, "DESCRIPTION"))
  writeLines("export(neoipcr_exported)", file.path(pkg, "NAMESPACE"))
  writeLines("neoipcr_exported <- function() 42", file.path(pkg, "R", "fun.R"))
  lib <- tempfile("lib")
  dir.create(lib, recursive = TRUE)

  prev_libs <- .libPaths()
  r_bin <- file.path(R.home("bin"), if (identical(.Platform$OS.type, "windows")) "R.exe" else "R")
  install <- suppressWarnings(system2(r_bin,
    c("CMD", "INSTALL", "-l", shQuote(lib), "--no-docs", "--no-byte-compile", shQuote(pkg)),
    stdout = FALSE, stderr = FALSE))
  if (!dir.exists(file.path(lib, "neoipcr")))
    skip(sprintf("the minimal neoipcr could not be installed (system2 status %s)", install))
  .libPaths(c(lib, prev_libs))
  on.exit({
    .libPaths(prev_libs)
    try(unloadNamespace("neoipcr"), silent = TRUE)
  }, add = TRUE)
  if (isNamespaceLoaded("neoipcr")) unloadNamespace("neoipcr")

  prev_env <- Sys.getenv("NEOIPCR_DEV_PATH", unset = NA)
  Sys.unsetenv("NEOIPCR_DEV_PATH")
  on.exit({
    if (is.na(prev_env)) Sys.unsetenv("NEOIPCR_DEV_PATH")
    else Sys.setenv(NEOIPCR_DEV_PATH = prev_env)
  }, add = TRUE)

  source(report_path("common", "load-neoipcr.R"))

  # The installed branch must return invisibly: a visible namespace value at a chunk's top level
  # typesets it into the report, the defect this test pins.
  res <- withVisible(suppressWarnings(suppressMessages(load_neoipcr(dev_pkg_path = NULL))))
  expect_false(res$visible)
  expect_true(isNamespaceLoaded("neoipcr"))
  expect_true(is.function(neoipcr::neoipcr_exported))
  expect_false("package:neoipcr" %in% search())
})
