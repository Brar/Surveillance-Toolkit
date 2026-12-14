# The shared coercion helpers back every argument that reaches the
# report layer. An empty right-hand side is a missing value, a missing
# value is refused naming the argument it came from rather than dying
# in a base comparison, a numeric argument is refused naming it when
# what stands there is no number, and a flag stands only for a
# boolean: never for a date, a number or text.

source(file.path(report_common, "parse-args.R"), local = TRUE)

long_map <- list("date-from" = "surveillance_end_from")
short_map <- list(d = "surveillance_end_from")

test_that("an empty right-hand side parses as an empty value in the long form", {
  long <- parse_args(c("--date-from="), long_map)
  expect_identical(long$surveillance_end_from, "")
})

test_that("an empty right-hand side parses as an empty value in the short form", {
  short <- parse_args(c("-d="), list(), short_map)
  expect_identical(short$surveillance_end_from, "")
})

test_that("an empty right-hand side reaches the coercions as a missing value", {
  long <- parse_args(c("--date-from="), long_map)
  expect_null(as_date_or_null(long$surveillance_end_from, "surveillance_end_from"))
})

test_that("an empty short-form right-hand side reaches the coercions as a missing value", {
  short <- parse_args(c("-d="), list(), short_map)
  expect_null(as_date_or_null(short$surveillance_end_from, "surveillance_end_from"))
})

test_that("a character missing value is refused naming the argument", {
  expect_error(as_null(NA_character_, "patientId"), 'patientId" must be text')
  expect_error(as_date_or_null(NA_character_, "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_bool(NA_character_, FALSE, "includeTestData"),
               'includeTestData" must be a boolean')
  expect_error(as_number_or_null(NA_character_, "birthWeightFrom"),
               'birthWeightFrom" must be a number')
  expect_error(as_vector_or_null(NA_character_, "unitCodes"),
               'unitCodes" must be text')
})

test_that("a logical missing value is refused by every coercion", {
  expect_error(as_null(NA, "file"), 'file" must be text')
  expect_error(as_bool(NA, FALSE, "includeTestData"),
               'includeTestData" must be a boolean')
  expect_error(as_number_or_null(NA, "birthWeightFrom"),
               'birthWeightFrom" must be a number')
  expect_error(as_vector_or_null(NA, "unitCodes"), 'unitCodes" must be text')
})

test_that("empty values are missing for every coercion", {
  expect_null(as_null("", "file"))
  expect_identical(as_bool("", FALSE, "includeTestData"), FALSE)
  expect_null(as_number_or_null("", "birthWeightFrom"))
  expect_null(as_vector_or_null("", "unitCodes"))
})

test_that("a boolean flag passes the coercions unchanged", {
  expect_true(as_bool(TRUE, FALSE, "includeTestData"))
})

test_that("a flag is refused where a date, a number or text is expected", {
  expect_error(as_date_or_null(TRUE, "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_number_or_null(TRUE, "birthWeightFrom"),
               'birthWeightFrom" must be a number')
  expect_error(as_vector_or_null(TRUE, "unitCodes"), 'unitCodes" must be text')
})

test_that("a value that is no number is refused naming the argument", {
  expect_error(as_number_or_null("abc", "birthWeightFrom"),
               'birthWeightFrom" must be a number')
})
