# The Reference Report's own withheld figures. An edition's report withholds
# rows, counts, and figures to protect the departments behind them, and its
# dataset stores each as withheld; the report reads that index as it prints.
# A withheld overview count leaves the list with its label and one note; the
# nosocomial opening names the figures it withholds rather than printing
# them. The overview counts and the nosocomial opening stand here; the
# report's tables carry their own notes, tested where those tables render.
# The verdicts and the list terms are setup assignments, tested as the render
# computes them, and the overview list is read back through its rendered
# text. The fixtures mark datasets through the engine
# (`withheld_dataset_with_marks()` of `helper-withheld-fixtures.R`), so the
# index under test is the one `withhold_cells()` records.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  stop("neoipcr is required to mark the withheld fixtures; the CI reports-test step installs the commit named in reports/tests/fixtures/neoipcr-commit")
}

test_that("the reader names the withheld overview counts by their slots", {
  # The coordinate of an overview count is its slot: a one-row table
  # (patients, admissions, patient-days) is queried at the measure it
  # prints, its `total`; a single count (departments) is queried at part
  # `n`, where the whole-slot mark answers as it answers every part of its
  # coordinate; a mark on any other part of a one-row table withholds no
  # overview count. An empty index withholds none, in a dataset stored
  # without the withheld surface as in one whose index is empty.
  base <- withheld_base()
  slot <- function(name) withheld_reference_slot(base, name)
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patients = slot("n_patients")),
    list(list(table = "n_patients", part = "total",
              keys = character())))), "n_patients")
  # A whole-slot mark answers the printed part's query: the admissions
  # count is withheld as a whole, and the reader names it.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_enrollments = slot("n_enrollments")),
    list(list(table = "n_enrollments", part = "",
              keys = character())))), "n_enrollments")
  # A mark on a quartile of the patients slot withholds the quartile, not
  # the printed overview count.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patients = slot("n_patients")),
    list(list(table = "n_patients", part = "q1")))), character())
  # The single departments count is marked at its part `n`.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_departments = slot("n_departments")),
    list(list(table = "n_departments", part = "n")))), "n_departments")
  # The whole-slot mark of a one-row table withholds its printed total too.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patient_days = slot("n_patient_days")),
    list(list(table = "n_patient_days", part = "")))), "n_patient_days")
  # Two withheld counts are named in the order of the reader's slots.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patients = slot("n_patients"),
         n_enrollments = slot("n_enrollments")),
    list(list(table = "n_patients", part = "total"),
         list(table = "n_enrollments", part = "")))),
    c("n_patients", "n_enrollments"))
  # The same coordinate read through the benchmark's dataset-name home —
  # the shape a joined benchmark stores the index in — answers the same.
  fixture <- withheld_fixture_read(
    "rates", list(list(table = "n_patients", part = "total")))
  expect_identical(
    withheld_overview_counts(fixture$benchmark$withheld,
                             dataset_name = "ref"),
    "n_patients")
  # A dataset with no index at all withholds nothing.
  expect_identical(withheld_overview_counts(list(n_patients = 10L)),
                   character())
})

test_that("the overview list leaves withheld counts out and says so", {
  local((function() {
    leaked <- c("sR", "dR", "reference_data", "overview_withheld_terms",
                "withheld_term", "entry", "lines")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    base <- withheld_base()
    slot <- function(name) withheld_reference_slot(base, name)
    dR <<- list(numberOfDepartments = "3", numberOfPatients = "10",
                numberOfAdmissions = "12", sumOfPatientDays = "230",
                averageSurveillancePeriod = "23.0")
    # The withheld count leaves the list together with its label; the counts
    # beside it print, and one note says what happened.
    reference_data <<- withheld_dataset_with_marks(
      list(n_enrollments = slot("n_enrollments")),
      list(list(table = "n_enrollments", part = "")))
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms, "numberOfAdmissions")
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    expect_false(grepl(sR$headerList$numberOfAdmissions, out, fixed = TRUE))
    expect_true(grepl(sR$headerList$numberOfPatients, out, fixed = TRUE))
    expect_true(grepl(sR$headerList$sumOfPatientDays, out, fixed = TRUE))
    expect_true(grepl(sR$overview_withheld_note, out, fixed = TRUE))
    expect_match(sR$overview_withheld_note, "withheld", fixed = TRUE)
    # The note states the protection itself: it stands on its own, without
    # sending the reader to a methods text.
    expect_match(sR$overview_withheld_note, "protect the departments",
                 fixed = TRUE)
    expect_no_match(sR$overview_withheld_note, "methods", fixed = TRUE)

    # The mean surveillance period is a ratio of the patient-days and the
    # patients: withheld on either side, it leaves with them.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patient_days = slot("n_patient_days")),
      list(list(table = "n_patient_days", part = "")))
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_true("sumOfPatientDays" %in% overview_withheld_terms)
    expect_true("averageSurveillancePeriod" %in% overview_withheld_terms)

    # With the patients withheld, the admissions footnote compares nothing:
    # the admissions count prints, bare of the note that needs both counts.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients = slot("n_patients")),
      list(list(table = "n_patients", part = "total")))
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms,
                     c("numberOfPatients", "averageSurveillancePeriod"))
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    expect_false(grepl(sR$headerList$numberOfPatients, out, fixed = TRUE))
    expect_true(grepl(sR$headerList$numberOfAdmissions, out, fixed = TRUE))
    expect_false(grepl(sR$headerList$admissionsExceedRecordsNote, out,
                       fixed = TRUE))

    # Pin: a dataset with no index renders the list as it stood before the
    # index was read at all, with no note and the period's value line as its
    # closing line.
    reference_data <<- list()
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms, character())
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    for (term in c("numberOfDepartments", "numberOfPatients",
                   "numberOfAdmissions", "sumOfPatientDays",
                   "averageSurveillancePeriod")) {
      expect_true(grepl(sR$headerList[[term]], out, fixed = TRUE))
    }
    # The admissions footnote stands where both counts print and differ.
    expect_true(grepl(sR$headerList$admissionsExceedRecordsNote, out,
                      fixed = TRUE))
    expect_false(grepl("withheld", out, fixed = TRUE))
    expect_false(grepl("[ \n]$", out))
  })())
})

test_that("the opening names its withheld severe infections", {
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "reference_data",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "nosocomial_opening_printable",
                "nosocomial_severe_withheld",
                "nosocomial_severe_infections_clause")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    reference_data <<- list()
    ref_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = NA_character_,
                numberOfPatients = "10")
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    base <- withheld_base()
    inc_slot <- list(incidence_density_rate_table = withheld_reference_slot(
      base, "incidence_density_rate_table"))
    # The withheld count of the severe row, marked at the part the opening
    # prints: its place is taken by the sentence naming the withholding, not
    # by the note for figures the dataset lacks.
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "si"))))
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_true(nosocomial_severe_withheld)
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    clause <- setup_definition("Reference-Report",
                               "nosocomial_severe_infections_clause")
    expect_identical(clause, sR$nosocomial_severe_infections_withheld)
    expect_match(clause, "withheld", fixed = TRUE)
    # The whole-row mark of the severe row answers the same query: the
    # engine may record either, and both blank the count the opening gives.
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table",
                keys = c(inf = "si"))))
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_true(nosocomial_severe_withheld)
    # A key of another row does not reach the severe infections.
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "hap"))))
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_false(nosocomial_severe_withheld)
    # Pin: an unmarked blank count keeps the existing note for figures the
    # dataset could not print.
    reference_data <<- list()
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_false(nosocomial_severe_withheld)
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_severe_infections_clause"),
                     opening_omitted(sR, opening_flags_records, "clause"))
    # Pin: sound counts are untouched.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_severe_infections_clause"),
                     severe_infections_clause(5L, "5", sR))
  })())
})

test_that("the patients verdict reads the withheld patients-with-severe-infection count", {
  # The verdict the patients clause reads: a single query per slot the
  # clause gives, on the report's own index — here the single count of
  # patients with at least one severe infection, marked at part `n`, where
  # the engine records a single count (the same query the landed Partner
  # Report verdict makes of its reference dataset).
  local((function() {
    leaked <- c("reference_data", "nosocomial_patients_withheld")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients_with_severe_infection = withheld_reference_slot(
        withheld_base(), "n_patients_with_severe_infection")),
      list(list(table = "n_patients_with_severe_infection", part = "n")))
    setup_definition("Reference-Report", "nosocomial_patients_withheld")
    expect_true(nosocomial_patients_withheld)
    # Pin: the empty index of a dataset stored before the withheld surface
    # withholds nothing, so a merely absent figure never reads as withheld.
    reference_data <<- list()
    setup_definition("Reference-Report", "nosocomial_patients_withheld")
    expect_false(nosocomial_patients_withheld)
  })())
})

test_that("the patients verdict reads the withheld patients total", {
  # The verdict's other query: the patients slot, the one-row table whose
  # `total` the clause gives as the denominator, marked at that printed part.
  local((function() {
    leaked <- c("reference_data", "nosocomial_patients_withheld")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients = withheld_reference_slot(withheld_base(), "n_patients")),
      list(list(table = "n_patients", part = "total")))
    setup_definition("Reference-Report", "nosocomial_patients_withheld")
    expect_true(nosocomial_patients_withheld)
    reference_data <<- list()
    setup_definition("Reference-Report", "nosocomial_patients_withheld")
    expect_false(nosocomial_patients_withheld)
  })())
})

test_that("the patients clause names its withheld patient figures", {
  # A withheld patients figure reaches this clause as its own blanked,
  # absent figure: where the dataset's index marks one of the counts the
  # clause gives, the sentence of the severe infections ends by naming the
  # withheld patient figures — the state the landed sibling, the Partner
  # Report's comparison, names at its own place. A figure merely absent ends
  # the clause at the infections in silence, as it always did.
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "reference_data",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "nosocomial_opening_printable",
                "nosocomial_patients_withheld", "nosocomial_patients_clause")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    reference_data <<- list()
    ref_counts <<- list(n_patients = NA_integer_, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = "5",
                numberOfPatients = format_integer(NA_integer_))
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    # The withheld patients-with-severe-infection count stands in the
    # clause's silence: the clause is the withheld string, and the static
    # prose of the opening closes the sentence after it.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients_with_severe_infection = withheld_reference_slot(
        withheld_base(), "n_patients_with_severe_infection")),
      list(list(table = "n_patients_with_severe_infection", part = "n")))
    setup_definition("Reference-Report", "nosocomial_patients_withheld")
    expect_true(nosocomial_patients_withheld)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"),
                     sR$nosocomial_patients_withheld_clause)
    expect_match(sR$nosocomial_patients_withheld_clause, "withholds",
                 fixed = TRUE)
    # Pin: a blanked patients count whose coordinate is absent ends the
    # clause the same way.
    reference_data <<- list()
    setup_definition("Reference-Report", "nosocomial_patients_withheld")
    expect_false(nosocomial_patients_withheld)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # Pin: sound counts print the clause.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"),
                     interpolate_translation(sR$nosocomial_patients_clause,
                                             infected_count = "3",
                                             patient_count = "10"))
  })())
})
