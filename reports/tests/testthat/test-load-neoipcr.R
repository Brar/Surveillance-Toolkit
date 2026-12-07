# The reports never attach neoipcr: every call they make is qualified `neoipcr::`, so the package
# only needs to be loaded, not put on the search path. Loaded but not attached, a call that omits
# `neoipcr::` finds no function on the search path at render time — it halts the render rather
# than silently running the package. This drives the source branch on a minimal local package,
# with no network: after load_neoipcr() the package is loaded and its export resolves through `::`,
# its name is not on search(), and the value it returns is invisible, so a bare call typesets
# nothing. It is red while the loader attaches the package, or returns the namespace visibly.

# A minimal package's files, written with LF regardless of platform: R's writeLines ends with the
# native newline, which is CRLF on Windows, and the repository keeps its text files LF on every
# platform.
write_lf <- function(path, lines) {
  con <- file(path, open = "wb")
  on.exit(close(con))
  writeBin(charToRaw(paste0(paste(lines, collapse = "\n"), "\n")), con)
}

test_that("load_neoipcr() loads the source package without attaching it", {
  src <- tempfile("loaderfake")
  dir.create(file.path(src, "R"), recursive = TRUE)
  write_lf(file.path(src, "DESCRIPTION"),
           c("Package: loaderfake", "Version: 0.0.0", "Encoding: UTF-8"))
  write_lf(file.path(src, "NAMESPACE"), "export(loaderfake_exported)")
  write_lf(file.path(src, "R", "fun.R"), "loaderfake_exported <- function() 42")

  on.exit({
    if ("package:loaderfake" %in% search())
      try(detach("package:loaderfake", character.only = TRUE), silent = TRUE)
    try(unloadNamespace("loaderfake"), silent = TRUE)
    unlink(src, recursive = TRUE)
    if ("package:devtools_shims" %in% search())
      try(detach("package:devtools_shims", character.only = TRUE), silent = TRUE)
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
# not; and red where it returns the namespace visibly, which the loader returns invisibly.
test_that("load_neoipcr() loads the installed package without attaching it or printing it", {
  pkg <- tempfile("neoipcr")
  dir.create(file.path(pkg, "R"), recursive = TRUE)
  write_lf(file.path(pkg, "DESCRIPTION"),
           c("Package: neoipcr", "Version: 0.0.0", "Encoding: UTF-8"))
  write_lf(file.path(pkg, "NAMESPACE"), "export(neoipcr_exported)")
  write_lf(file.path(pkg, "R", "fun.R"), "neoipcr_exported <- function() 42")
  lib <- tempfile("lib")
  dir.create(lib, recursive = TRUE)

  prev_libs <- .libPaths()
  r_bin <- file.path(R.home("bin"), if (identical(.Platform$OS.type, "windows")) "R.exe" else "R")
  # Separate streams: one path for stdout and stderr reaches the same file from two handles, which
  # on Windows lets one truncate what the other has just written.
  out <- c(tempfile("install-out"), tempfile("install-err"))
  on.exit({
    .libPaths(prev_libs)
    try(unloadNamespace("neoipcr"), silent = TRUE)
    unlink(c(pkg, lib, out), recursive = TRUE)
    if ("package:devtools_shims" %in% search())
      try(detach("package:devtools_shims", character.only = TRUE), silent = TRUE)
  }, add = TRUE)
  install <- suppressWarnings(system2(r_bin,
    c("CMD", "INSTALL", "-l", shQuote(lib), "--no-docs", "--no-byte-compile", shQuote(pkg)),
    stdout = out[1], stderr = out[2]))
  install_log <- paste(vapply(out, function(f)
    if (file.exists(f)) paste(readLines(f, warn = FALSE), collapse = "\n") else "",
    character(1)), collapse = "\n")
  # The install must not fail in silence: it is the only step that reaches the installed branch, so
  # a discarded output and a bare skip would stop checking the guard against `library(neoipcr)` and
  # the visible return without a word. Fail with the output, which says why.
  if (!dir.exists(file.path(lib, "neoipcr")))
    rlang::abort(sprintf("the minimal neoipcr could not be installed (status %s):\n%s", install, install_log))
  .libPaths(c(lib, prev_libs))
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
