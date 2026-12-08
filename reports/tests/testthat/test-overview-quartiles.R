# The overall reference's per-department quartiles of patient records and
# of patient-days: overview_quartiles() stands them from 5 departments —
# below 5, a quartile can be one named department's count — and only where
# the dataset stores the triple, which a class's or range's dataset does
# not. The introduction list words both lines where the fields ride and
# prints neither without them; that rendering stands with the list's other
# states in `test-methods-engine-texts.R`.
test_that("the overview quartiles stand from 5 departments and where the dataset stores them", {
  store <- list(total = 210L, q1 = 2L, q2 = 7L, q3 = 15L)
  expect_identical(overview_quartiles(store, 5L), store[c("q1", "q2", "q3")])
  expect_identical(overview_quartiles(store, 9L), store[c("q1", "q2", "q3")])
  expect_null(overview_quartiles(store, 4L))
  expect_null(overview_quartiles(store, NA_integer_))
  expect_null(overview_quartiles(store, character(0)))
  expect_null(overview_quartiles(list(total = 210L), 9L))
  expect_null(overview_quartiles(NULL, 9L))
})
