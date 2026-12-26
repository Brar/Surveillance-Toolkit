# The shared rename in common/legacy-dataset.R only protects a stored read
# that calls it; these cases pin the benchmark generator's stored read,
# both reports' setup source lines, and the shared file's logging
# namespace, so deleting one of those turns a case red without rendering
# anything. NEOIPC-PERMANENT(dataset-format): a dataset serialized before
# the rename is read forever.

# A call to source() naming the file, at top level or nested, over a parsed
# expression: the reports' setups and the generator scripts stand their
# shared files this way, and the harness reads their sources without
# running them.
has_source_call <- function(expr, file) {
  if (!is.call(expr)) {
    return(FALSE)
  }
  args <- vapply(as.list(expr)[-1], function(a) paste(deparse(a), collapse = " "), "")
  if (identical(expr[[1]], quote(source)) && any(grepl(file, args, fixed = TRUE))) {
    return(TRUE)
  }
  any(vapply(as.list(expr)[-1], has_source_call, FALSE, file = file))
}

# How many reads of stored JSON through jsonlite::unserializeJSON an expression
# holds, at any depth, and how many of them the rename takes directly.
stored_reads <- function(expr, renamed = FALSE) {
  if (!is.call(expr)) {
    return(c(all = 0L, renamed = 0L))
  }
  here <- identical(expr[[1]], quote(jsonlite::unserializeJSON)) ||
    identical(expr[[1]], quote(unserializeJSON))
  within <- lapply(
    as.list(expr)[-1], stored_reads,
    renamed = identical(expr[[1]], quote(rename_legacy_antibiotic_table)))
  Reduce(`+`, within, c(all = as.integer(here),
                        renamed = as.integer(here && renamed)))
}

parsed_r_file <- function(path) {
  parse(path, keep.source = FALSE)
}

test_that("the benchmark generator reads its stored reference through the rename", {
  script <- parsed_r_file(report_path("Partner-Report", "Generate-PartnerData.R"))
  expect_true(any(vapply(script, has_source_call, FALSE,
                         file = "../common/legacy-dataset.R")))
  reads <- Reduce(`+`, lapply(script, stored_reads))
  expect_gt(reads[["all"]], 0L)
  expect_identical(reads[["renamed"]], reads[["all"]])
})

test_that("each report's setup sources the shared legacy-dataset file", {
  for (report in c("Partner-Report", "Reference-Report")) {
    purled <- knitr::purl(report_path(report, "_setup.qmd"), quiet = TRUE,
                          output = tempfile(fileext = ".R"))
    setup <- parse(purled, keep.source = FALSE)
    unlink(purled)
    expect_true(
      any(vapply(setup, has_source_call, FALSE, file = "../common/legacy-dataset.R")),
      label = paste0("setup of `", report, "` sources the shared legacy-dataset file")
    )
  }
})

test_that("the shared rename logs under the shared layer's namespace", {
  shared <- parsed_r_file(report_path("common", "legacy-dataset.R"))
  find_log_info <- function(e) {
    if (!is.call(e)) {
      return(NULL)
    }
    if (identical(e[[1]], quote(logInfo))) {
      return(e)
    }
    for (part in as.list(e)[-1]) {
      found <- find_log_info(part)
      if (!is.null(found)) {
        return(found)
      }
    }
    NULL
  }
  calls <- Filter(Negate(is.null), lapply(shared, find_log_info))
  expect_gte(length(calls), 1L)
  namespaces <- vapply(calls, function(info) {
    as.character(as.list(info)$namespace %||% "")
  }, "")
  expect_true(all(namespaces == "report-common"),
              label = "every logInfo call in the shared file passes its namespace")
})
