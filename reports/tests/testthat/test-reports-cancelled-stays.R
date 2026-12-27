# Pins on the Patient Data Report and its standalone generator, held together
# by the Article 15 copy: both ask the import for the cancelled enrolments it
# would otherwise drop, the generator exports the record's notes filtered to
# the patient and without their authors, and both announce a note-bearing
# record on the log channel in one and the same sentence, which the build
# wrapper recognizes to advise whoever hands the copy out. neoipcr's
# `include_incomplete = "enrollments"` no longer brings an enrolment a
# cancellation ended; only `include_cancelled_enrollments = TRUE` does. The
# Patient Data Report answers access requests under GDPR Article 15, so it must
# not silently omit a person's cancelled stays. Each test reads the dataset
# options from the report's own top-level assignment, never from what the report
# hands the import: `neoipcr::dhis2_dataset_options()` is a pure constructor, so
# reading its result reaches no network.

suppressPackageStartupMessages(library(neoipcr))

# The dataset options a report builds, read from its own top-level assignment.
# `bindings` supplies the few globals that assignment reads (a parameter, the
# department filter, the locale); they stand in the global environment for the
# read and are removed after it, so nothing leaks to the next test. The report's
# _setup.qmd is render machinery and is never sourced whole.
report_dataset_options <- function(report, bindings) {
  old <- ls(globalenv(), all.names = TRUE)
  for (nm in names(bindings)) {
    assign(nm, bindings[[nm]], envir = globalenv())
  }
  on.exit({
    added <- setdiff(ls(globalenv(), all.names = TRUE), old)
    if (length(added)) rm(list = added, envir = globalenv())
  })
  setup_definition(report, "dataset_options")
}

test_that("the Patient Data Report asks the import for cancelled enrolments", {
  opts <- report_dataset_options("Patient-Data-Report", list(
    department_code = "TEST_DEP",
    locale = "C"))
  expect_true(isTRUE(opts$include_cancelled_enrollments))
})

# The dataset options the standalone generator builds, read from its own
# top-level `ds_opt` assignment. The whole script parses its arguments and logs
# before the import, which this coverage of the dataset options does not run.
# Where `defs` names helper functions the assignment calls, their top-level
# definitions are evaluated in the same cleanup window first; the script not
# holding one yet is no error — the test that expects it then runs red.
r_assignment_value <- function(path, name, bindings, defs = NULL) {
  old <- ls(globalenv(), all.names = TRUE)
  for (nm in names(bindings)) {
    assign(nm, bindings[[nm]], envir = globalenv())
  }
  on.exit({
    added <- setdiff(ls(globalenv(), all.names = TRUE), old)
    if (length(added)) rm(list = added, envir = globalenv())
  })
  exprs <- as.list(parse(path))
  helper_defs <- Filter(
    function(x) is.call(x) && identical(as.character(x[[1]]), "<-") &&
      as.character(x[[2]]) %in% defs &&
      is.call(x[[3]]) && identical(as.character(x[[3]][[1]]), "function"),
    exprs)
  for (d in helper_defs) eval(d, envir = globalenv())
  e <- Filter(function(x) is.call(x) && identical(as.character(x[[1]]), "<-") &&
                identical(as.character(x[[2]]), name), exprs)
  if (length(e) != 1L) {
    rlang::abort(paste0("`", name, "` is not assigned exactly once at the top level"))
  }
  eval(e[[1L]], envir = globalenv())
  get(name, envir = globalenv())
}

test_that("the standalone Patient Data generator asks the import for cancelled enrolments", {
  opts <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "ds_opt",
    list(department_code = "TEST_DEP"))
  expect_true(isTRUE(opts$include_cancelled_enrollments))
})

test_that("the standalone Patient Data generator exports the patient's notes without their authors", {
  ds <- fixture_import_pdr_cancelled_stays()
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  department <- ds$metadata$departments |>
    dplyr::filter(department_key == patient$department_key)
  res <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "result",
    list(ds = ds, pk = pk, patient = patient, department = department),
    defs = "patient_note_tables")
  expect_true(all(c("enrollmentNotes", "eventNotes") %in% names(res)))
  own_enrollments <- ds$enrollments |> dplyr::filter(patient_key == pk)
  own_events <- ds$events |> dplyr::filter(patient_key == pk)
  # The copy holds exactly the notes of this patient's stays and forms; the
  # fixture's second patient holds a note of its own, which must not appear.
  expect_equal(
    sort(res$enrollmentNotes$value),
    sort(ds$enrollment_notes |>
           dplyr::filter(.data$enrollment_key %in%
                           own_enrollments$enrollment_key) |>
           dplyr::pull(.data$value)))
  expect_equal(
    sort(res$eventNotes$value),
    sort(ds$eventNotes |>
           dplyr::filter(.data$event_key %in% own_events$event_key) |>
           dplyr::pull(.data$value)))
  expect_gt(nrow(res$eventNotes), 0L)
  expect_false("storedBy" %in% names(res$enrollmentNotes))
  expect_false("createdBy" %in% names(res$enrollmentNotes))
  expect_false("storedBy" %in% names(res$eventNotes))
  expect_false("createdBy" %in% names(res$eventNotes))
})

test_that("the copy exports no notes tables for an older dataset without the slots", {
  ds <- fixture_import_pdr_cancelled_stays()
  ds$enrollment_notes <- NULL
  ds$eventNotes <- NULL
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  department <- ds$metadata$departments |>
    dplyr::filter(department_key == patient$department_key)
  res <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "result",
    list(ds = ds, pk = pk, patient = patient, department = department),
    defs = "patient_note_tables")
  expect_null(res$enrollmentNotes)
  expect_null(res$eventNotes)
})

# The announcement a note-bearing record earns on the log channel: the report's
# setup and the standalone generator state it in one identical sentence, which
# is what Build-PatientDataReport.ps1 recognizes to print its own advisory. The
# literal below is the subject of that identity, not a label looked up — the
# log channel is English, as every other log line of the reports is.
announcement_sentence <- "The record holds {n_record_notes} free-text note(s)."

# The note announcement's logInfo sentence of a file, read from its syntax
# tree — from an R script directly, from a .qmd through knitr's own chunk
# parser, never a scan over its text. NULL where the file announces nothing.
logged_sentence_of <- function(path) {
  if (tolower(tools::file_ext(path)) == "qmd") {
    code_file <- withr::local_tempfile(fileext = ".R")
    suppressMessages(knitr::purl(path, output = code_file, quiet = TRUE))
    code <- parse(code_file)
  } else {
    code <- parse(path)
  }
  found <- NULL
  walk <- function(e) {
    if (!is.null(found) || !is.call(e)) return(invisible())
    if (identical(e[[1L]], as.name("logInfo"))) {
      arg <- e[[2L]]
      if (is.character(arg) && any(grepl("free-text note", arg, fixed = TRUE))) {
        found <<- arg
      }
    }
    for (i in seq_along(e)) {
      part <- e[[i]]
      if (!is.null(part) && is.language(part)) walk(part)
    }
    invisible()
  }
  for (e in code) walk(e)
  found
}

test_that("the report and the generator announce a note-bearing record in one and the same sentence", {
  expect_equal(logged_sentence_of(report_path("Patient-Data-Report", "_setup.qmd")),
    announcement_sentence)
  expect_equal(logged_sentence_of(report_path("Patient-Data-Report", "Generate-PatientData.R")),
    announcement_sentence)
})

test_that("the generator counts exactly the notes its copy carries", {
  ds <- fixture_import_pdr_cancelled_stays()
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  n <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"),
    "n_record_notes", list(ds = ds, pk = pk),
    defs = "patient_note_tables")
  own_enrollments <- ds$enrollments |> dplyr::filter(patient_key == pk)
  own_events <- ds$events |> dplyr::filter(patient_key == pk)
  expect_equal(n,
    nrow(ds$enrollment_notes |>
      dplyr::filter(.data$enrollment_key %in% own_enrollments$enrollment_key)) +
      nrow(ds$eventNotes |>
        dplyr::filter(.data$event_key %in% own_events$event_key)))
})

test_that("the generator counts no notes for an older dataset without the slots", {
  ds <- fixture_import_pdr_cancelled_stays()
  ds$enrollment_notes <- NULL
  ds$eventNotes <- NULL
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  n <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"),
    "n_record_notes", list(ds = ds, pk = pk),
    defs = "patient_note_tables")
  expect_equal(n, 0L)
})
