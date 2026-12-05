# The Partner Certificate's certified-period values come from the end forms
# of the department's stays, by `_setup.qmd`, read with the harness as the
# top-level assignment `stay_end_form_years`. Case 1 is a form of the
# department's stay recorded under another organisation unit, and it counts;
# case 2 is a form recorded under the department for another department's
# stay, and it does not. The fixtures hold no surveillance data; the event
# columns stand as neoipcr's `import_dhis2()` gives them, with the stay's
# department key beside the key of the unit the form was recorded under.

certificate_department <- function() {
  tibble::tribble(
    ~department_key, ~hospital_key,
    "dept_certified", "hospital_one"
  )
}

certificate_end_forms <- function() {
  tibble::tribble(
    ~enrollment_department_key, ~event_department_key, ~event_type_key, ~occurredAt,
    # Case 1: the stay is the certified department's, its form recorded under
    # another unit. It counts, and it is the earliest of the certified forms.
    "dept_certified", "dept_neighbour", "end", as.Date("2021-03-05"),
    # Two ordinary end forms of the department's own stays.
    "dept_certified", "dept_certified", "end", as.Date("2022-08-10"),
    "dept_certified", "dept_certified", "end", as.Date("2023-06-15"),
    # Case 2: the form is recorded under the department for another
    # department's stay. It does not count, and its year would move the far
    # end of the certified period if it did.
    "dept_neighbour", "dept_certified", "end", as.Date("2030-01-02"),
    # An admission form, which does not end the stay. It does not count, and
    # its year would move the start of the certified period if it did.
    "dept_certified", "dept_certified", "adm", as.Date("2019-01-01")
  )
}

test_that("the certificate's end-form years follow the stay's department and not the recording unit", {
  setup_definition("Partner-Certificate", "stay_end_form_years")
  years <- stay_end_form_years(certificate_end_forms(), certificate_department())
  expect_identical(sort(years), c(2021, 2022, 2023))
})
