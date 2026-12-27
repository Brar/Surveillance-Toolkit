# Which list of validation exceptions a render applies where its caller names
# none, and what it says of that: `get_validation_exceptions()` in
# `common/helpers.R`, called in the report's folder as the render calls it.

# The list for a render in `folder`, and what was logged, by level, with the
# file's name still a placeholder, which the logger fills in.
unnamed_exceptions <- function(folder) {
  said <- list(warn = character(0), info = character(0))
  read <- get_validation_exceptions
  environment(read) <- list2env(
    list(
      logWarn = function(text, ...) said$warn <<- c(said$warn, text),
      logInfo = function(text, ...) said$info <<- c(said$info, text)),
    parent = environment(get_validation_exceptions))
  withr::with_dir(folder, list(list = read(NULL), said = said))
}

test_that("a render without a list exempts nothing, and warns of no file", {
  got <- unnamed_exceptions(withr::local_tempdir())
  expect_false(got$list)
  expect_length(got$said$warn, 0L)
  expect_match(got$said$info, "nothing that the validation finds is exempted", fixed = TRUE)
})

test_that("a render that applies the list beside the report says so", {
  folder <- withr::local_tempdir()
  write_lf(c("RULE_ID,NEOIPC_PATIENT_ID,ENROLMENT_DATE,EVENT_TYPE,EVENT_DATE", "57,PAT_2,,,"),
           file.path(folder, "validation-exceptions_ref.csv"))
  got <- unnamed_exceptions(folder)
  expect_identical(got$list$NEOIPC_PATIENT_ID, "PAT_2")
  expect_match(got$said$warn, "the one beside the report applies: '{default_file}'", fixed = TRUE)
})
