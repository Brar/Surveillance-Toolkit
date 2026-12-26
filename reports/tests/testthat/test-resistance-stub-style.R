# Guards the resistance-test rate table against reintroducing a stub rule that
# never fires: the internal keys are translated before gt styles the rows.
#
#   Rscript reports/tests/run-report-tests.R

test_that("the resistance-test rate table carries no dead internal-key stub rule", {
  source <- paste(readLines(
    report_path("Partner-Report", "tables", "_tbl-resistance-test-rate.qmd"),
    warn = FALSE), collapse = "\n")

  expect_no_match(
    source,
    'rows = abr %in% c("car_if_3gcr","cor_if_3gcr&car")',
    fixed = TRUE)
})
