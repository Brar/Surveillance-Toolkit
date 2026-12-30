# test-validation-cancelled-enrolments.R
#
# The Validation Report's cancelled enrolments: what they change in the
# report and what they must not change. The report always reads them, so the
# comparison is between the two trios of the corpus — the same departments
# with and without the cancellations. The corpus and the chunk drive are
# `helper-validation-cancelled-corpus.R`'s; the report is driven over the real
# `neoipcr::import_dhis2()` on mocked HTTP, as the findings tests are.

# The report's English strings, read the way the drive reads them (in the
# report directory, where the string layer lives), for the assertions that
# name a text the report itself must word.
sR <- local({
  old <- setwd(report_path("Validation-Report"))
  on.exit(setwd(old))
  existed <- exists("localeObj", envir = globalenv(), inherits = FALSE)
  localeObj <<- list(language = "en")
  on.exit(if (!existed) rm("localeObj", envir = globalenv()), add = TRUE)
  get_string_resources(NULL)
})

test_that("cancelled enrolments leave the findings as they are", {
  off <- validation_cancelled_render(corpus = "clean")
  on <- validation_cancelled_render(corpus = "full")
  expect_identical(on$problems_listing, off$problems_listing)
  expect_identical(on$exceptions_entry, off$exceptions_entry)
  expect_identical(on$problem_details, off$problem_details)
  expect_identical(on$intro, off$intro)
  # The findings the two reports record are the same rows, and not none of
  # them: the differential would also hold over a corpus without findings,
  # where it could prove nothing. The internal keys the import hands out
  # count over all returned records and shift with the trio; the user-visible
  # ids and texts of the findings do not.
  key_cols <- c("patient_key", "enrollment_key", "event_key")
  expect_identical(on$findings |> dplyr::select(-dplyr::any_of(key_cols)),
                   off$findings |> dplyr::select(-dplyr::any_of(key_cols)))
  expect_gt(nrow(on$findings), 0L)
  # The list's solution prints once with the list: the findings carry no
  # solutions section here, so it stands as a section of its own — and it
  # prints nowhere when the list does not.
  expect_match(on$cancelled_solution, "sec-solution-19")
  expect_identical(off$cancelled_solution, "")
  # The cancelled rows are in the dataset with the cancellations and out
  # without them: the report speaks from the returned dataset, and nothing
  # of the findings changes between the two runs.
  expect_equal(sum(off$data$enrollments$status == "CANCELLED"), 0L)
  expect_equal(sum(on$data$enrollments$status == "CANCELLED"), 5L)
})

test_that("a cancelled enrolment beside a completed stay is listed once", {
  off <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "clean")
  on <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "full")
  expect_identical(off$cancelled_enrolments, "")
  expect_identical(off$intro, on$intro)
  body <- on$cancelled_enrolments
  expect_true(grepl(sR$cancelled_enrolments$heading, body, fixed = TRUE))
  # The heading joins the numbered sections: in a report without findings an
  # unnumbered heading would make the solution it cites stand as "0.1", and
  # the list's reference would read "see Section 0.1".
  expect_match(body, paste0("## ", sR$cancelled_enrolments$heading, "\n"),
               fixed = TRUE)
  # The department heads its entries by name: the organisation unit is an
  # internal identifier, and the dashboard links below carry it already.
  expect_true(grepl("Department C1", body, fixed = TRUE))
  expect_no_match(body, "Department C1 (OU_DEPT_C1)", fixed = TRUE)
  # PAT_C001's cancelled enrolment, with the dashboard link to its tracked
  # entity and the admission date of that enrolment — and only of it: the
  # completed stay's admission date does not belong in the list. The link
  # text is the id escaped for Markdown; the dashboard URL names the tracked
  # entity, so the id appears on exactly the item's own line.
  item <- grep("PAT\\_C001", strsplit(body, "\n")[[1]], fixed = TRUE, value = TRUE)
  expect_equal(length(item), 1L)
  expect_true(any(grepl(
    format_date_named(as.Date("2024-06-01"), sR), item, fixed = TRUE)))
  expect_match(body, "dashboard\\?program=.*tei=TEV_001")
  expect_no_match(body, format_date_named(as.Date("2024-02-01"), sR), fixed = TRUE)
})

test_that("patients whose only enrolment is cancelled stand in the list alone", {
  on <- validation_cancelled_render(department_filter = "DEPT_C1")
  expect_identical(on$problems_listing, "")
  expect_true(any(on$data$patients$patient_id == "PAT_C002"))
  expect_match(on$cancelled_enrolments, "PAT\\_C002", fixed = TRUE)
  expect_match(on$cancelled_enrolments, "PAT\\_C003", fixed = TRUE)
})

test_that("a cancelled enrolment without an admission event is listed without a date", {
  on <- validation_cancelled_render(department_filter = "DEPT_C1")
  item <- grep("PAT\\_C007", strsplit(on$cancelled_enrolments, "\n")[[1]],
               fixed = TRUE, value = TRUE)
  expect_equal(length(item), 1L)
  # The line is the string for the case, with the dashboard link in front of
  # the sentence: whatever follows the link is what the string says after it.
  tail <- trimws(sub("{patient_link}", "",
                     as.character(sR$cancelled_enrolments$item_without_date),
                     fixed = TRUE))
  expect_true(endsWith(item, tail))
  expect_no_match(item, "2024", fixed = TRUE)
})

test_that("the list separates each department from its items with blank lines", {
  # Pandoc reads a `* ` line right below a paragraph line as paragraph text
  # with a stray asterisk: each department name must stand between blank
  # lines, with its first item two lines below the name.
  on <- validation_cancelled_render()
  lines <- strsplit(on$cancelled_enrolments, "\n", fixed = TRUE)[[1]]
  name_idx <- which(grepl("^Department C[0-9]+", lines))
  expect_equal(length(name_idx), 2L)
  for (i in name_idx) {
    expect_equal(lines[i - 1L], "")
    expect_equal(lines[i + 1L], "")
    expect_true(startsWith(lines[i + 2L], "* "))
  }
})

test_that("the list prints where the report has no problem", {
  on <- validation_cancelled_render(department_filter = "DEPT_C1")
  expect_identical(on$problems_listing, "")
  expect_match(on$intro, sR$no_problems_detected, fixed = TRUE)
  expect_match(on$cancelled_enrolments, "PAT\\_C001", fixed = TRUE)
  # With no problem details there is no solutions section to carry it, so
  # the solution the list points at prints as a section of its own.
  expect_match(on$cancelled_solution, "sec-solution-19")
  expect_identical(on$problem_details, "")
})

test_that("a department without cancellations says nothing about them", {
  on <- validation_cancelled_render(department_filter = "DEPT_C2")
  expect_identical(on$cancelled_enrolments, "")
  expect_identical(on$cancelled_solution, "")
  expect_no_match(on$problem_details, "sec-solution-19")
  # The department is not silent because it found nothing: its stay enrolled
  # out of line with its admission event stands in the listing.
  expect_match(on$problems_listing, "PAT\\_C006", fixed = TRUE)
})

test_that("the one requested code the dataset leaves out holds no record", {
  on <- validation_cancelled_render(department_filter = "DEPT_C3")
  # The import resolves the code and goes through, then drops the department
  # no record names: the one code asked for that stands outside the dataset
  # reads under the no-record sentence. A department without a record must
  # not read as a department without a problem.
  expect_false(is.null(on$data))
  expect_match(on$header_departments, "DEPT_C3", fixed = TRUE)
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_without_records, departments = "DEPT\\_C3")),
    fixed = TRUE)
  expect_no_match(on$intro, sR$no_problems_detected, fixed = TRUE)
})

test_that("the same code asked for twice reads as one department", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C3", "DEPT_C3"))
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_without_records, departments = "DEPT\\_C3")),
    fixed = TRUE)
  expect_no_match(on$intro,
                  as.character(interpolate_translation(
                    sR$department_state_unclear, codes = "DEPT\\_C3")),
                  fixed = TRUE)
})

test_that("several codes some of which stand outside the dataset read unclear", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C1", "DEPT_C3"))
  expect_match(on$header_departments, "DEPT_C1", fixed = TRUE)
  expect_match(on$header_departments, "DEPT_C3", fixed = TRUE)
  # The report cannot tell, per code, why the dataset names no record; the
  # sentence for that state names the left-out code as typed. The department
  # the records do name still stands on its own findings beside it.
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_state_unclear, codes = "DEPT\\_C3")),
    fixed = TRUE)
  expect_no_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_without_records, departments = "DEPT\\_C3")),
    fixed = TRUE)
  expect_match(on$intro, sR$no_problems_detected, fixed = TRUE)
})

test_that("the unclear state reads before the findings it stands beside", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C2", "DEPT_C3"))
  sentence <- as.character(interpolate_translation(
    sR$department_state_unclear, codes = "DEPT\\_C3"))
  expect_match(on$intro, sentence, fixed = TRUE)
  # The department with findings speaks through the hint and the problems
  # intro; the sentence for the other code comes before them, as it stands
  # where the findings begin.
  expect_match(on$intro, sR$exception_request_hint_title, fixed = TRUE)
  expect_true(
    regexpr(sentence, on$intro, fixed = TRUE)[[1L]] > 0L &&
      regexpr(sentence, on$intro, fixed = TRUE)[[1L]] <
        regexpr(sR$exception_request_hint_title, on$intro, fixed = TRUE)[[1L]])
  expect_match(on$problems_listing, "PAT\\_C006", fixed = TRUE)
})

test_that("a mistyped code among good ones names it as typed", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C1", "DEPT_NOPE"))
  # The import does not tell the causes of an unanswered code apart and the
  # sentence names them; what the report must never do is drop such a code
  # silently: the sentence names it as typed, and the good department reads
  # on unaffected.
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_state_unclear, codes = "DEPT\\_NOPE")),
    fixed = TRUE)
  expect_match(on$header_departments, "DEPT_C1", fixed = TRUE)
  expect_match(on$header_departments, "DEPT_NOPE", fixed = TRUE)
  expect_match(on$intro, sR$no_problems_detected, fixed = TRUE)
})

test_that("a filter whose codes resolve to nothing reads as not found", {
  # The import's refusal of a filter that names no visible department is an
  # anticipated state: the report names every requested code as answered
  # none for and reads on rather than failing.
  on <- validation_cancelled_render(department_filter = "DEPT_NOPE")
  expect_null(on$data)
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_not_found, codes = "DEPT\\_NOPE")),
    fixed = TRUE)
  expect_match(on$header_departments, "DEPT_NOPE", fixed = TRUE)
  expect_no_match(on$intro, sR$no_problems_detected, fixed = TRUE)
  expect_identical(on$cancelled_enrolments, "")
  expect_identical(on$cancelled_solution, "")
  expect_identical(on$problem_details, "")
})

test_that("an exception list naming a cancelled stay exempts nothing", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "exceptions.csv")
  write_lf(c(
    "RULE_ID,NEOIPC_PATIENT_ID,DEPARTMENT_CODE,ENROLMENT_DATE,EVENT_TYPE,EVENT_DATE",
    "26,PAT_C002,DEPT_C1,2024-06-05,,"), path)
  off <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "clean",
    validation_exception_file = path)
  on <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "full",
    validation_exception_file = path)
  expect_identical(on$exceptions_entry, off$exceptions_entry)
  expect_identical(on$intro, off$intro)
  expect_identical(on$problems_listing, off$problems_listing)
  expect_identical(on$problem_details, off$problem_details)
})
