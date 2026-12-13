# The surveillance-end and reporting-period bounds the title tables
# print arrive through as_date_or_null. A missing value that reaches
# the conversion becomes NA and would print as "NA" in the report, so
# the conversion refuses it and names the argument it came from; a
# malformed date string fails the build in as.Date's own error.

source(file.path(report_common, "parse-args.R"), local = TRUE)

test_that("a missing value in a date argument is refused, naming argument and value", {
  expect_error(as_date_or_null(NA, "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_date_or_null(NA, "surveillance_end_from"), "NA")
})

test_that("a date string arrives as the date the report prints", {
  expect_identical(as_date_or_null("2024-01-15", "surveillance_end_from"),
                   as.Date("2024-01-15"))
})

test_that("empty and null-like values stay open bounds", {
  expect_null(as_date_or_null(NULL, "surveillance_end_from"))
  expect_null(as_date_or_null("", "surveillance_end_from"))
  expect_null(as_date_or_null("na", "surveillance_end_from"))
})

test_that("a malformed date string still fails the build", {
  expect_error(as_date_or_null("2024-02-30", "surveillance_end_from"))
})
