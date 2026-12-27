# The Reference Report's surgery section opening: the sentence the setup
# assigns, in every agreement the family selects and in the states where the
# sentence stands blank. The counts behind the figures are hand-built as
# format_dataset_resources leaves them — formatted figures in dR, raw counts
# in ref_counts — so a disagreement between the two states shows here; the
# surgery table whose print state the prose derives its reference from is the
# shared engine fixture. A figure the dataset lacks or a share whose
# denominator left it empty takes
# the whole sentence: the public report never prints a sentence with holes,
# and the helper's own guard is what these last cases pin.

test_that("the surgery opening agrees with the counts it reports", {
  local((function() {
    leaked <- c("params", "reference_data", "ref_counts", "dR", "sR",
                "show_section_surgical", "surgery_table_printed",
                "opening", "surgical_procedures_recorded",
                "surgery_prose_names_table")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # The surgery table flag alone opens the section; the introductory texts
    # are the second gate the sentence reads.
    params <<- list(includeIntroductionTexts = TRUE,
                    includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
    # The engine's two-measure table stands in the dataset: the print gate
    # reads its shape, and the prose derives its reference from gate and
    # switch together, so the sentence closes with the reference. Its off
    # state has a case of its own below.
    surgery_table <- surgery_engine_fixtures$reference$mixed_quartiles$
      surgery_rate_table
    reference_data <<- list(surgery_rate_table = surgery_table)
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_true(surgery_table_printed)
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_true(surgery_prose_names_table)
    opening <- function() as.character(
      setup_definition("Reference-Report", "surgical_procedures_recorded"))
    # Several departments, several patients: the plural sentence with every
    # figure the dataset resources formatted standing where the string has it.
    ref_counts <<- list(n_surgical_departments = 3L, n_surgical_patients = 2L,
                        n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfSurgicalDepartments = "3",
                proportionOfSurgicalDepartments = "60%",
                numberOfPatients = "40", numberOfSurgicalPatients = "2",
                proportionOfOperatedPatients = "5%",
                numberOfSurgicalProceduresPerPatient = "3.5")
    expect_identical(opening(), paste0(
      "In the period, 3 of the 5 departments in this dataset (60%) recorded ",
      "surgical procedures, and 2 of 40 patients (5%) were operated on at ",
      "least once, with 3.5 operations per patient operated on ",
      "(@tbl-surgical-procedure-rates)."))
    # The table leaves and its reference goes with it: the same counts stand
    # in the same sentence, which now closes on its period without a gap.
    reference_data <<- list()
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_false(surgery_table_printed)
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_false(surgery_prose_names_table)
    expect_identical(opening(), paste0(
      "In the period, 3 of the 5 departments in this dataset (60%) recorded ",
      "surgical procedures, and 2 of 40 patients (5%) were operated on at ",
      "least once, with 3.5 operations per patient operated on."))
    reference_data <<- list(surgery_rate_table = surgery_table)
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_true(surgery_table_printed)
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_true(surgery_prose_names_table)
    # One patient operated on: the sentence agrees with the patient count.
    ref_counts <<- list(n_surgical_departments = 3L, n_surgical_patients = 1L,
                        n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfSurgicalDepartments = "3",
                proportionOfSurgicalDepartments = "60%",
                numberOfPatients = "40", numberOfSurgicalPatients = "1",
                proportionOfOperatedPatients = "2.5%",
                numberOfSurgicalProceduresPerPatient = "1.5")
    expect_identical(opening(), paste0(
      "In the period, 3 of the 5 departments in this dataset (60%) recorded ",
      "surgical procedures, and 1 of 40 patients (2.5%) was operated on at ",
      "least once, with 1.5 operations per patient operated on ",
      "(@tbl-surgical-procedure-rates)."))
    # One department and one patient: the patient count decides the form
    # alone, and the departments count selects nothing.
    ref_counts <<- list(n_surgical_departments = 1L, n_surgical_patients = 1L,
                        n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfSurgicalDepartments = "1",
                proportionOfSurgicalDepartments = "20%",
                numberOfPatients = "40", numberOfSurgicalPatients = "1",
                proportionOfOperatedPatients = "2.5%",
                numberOfSurgicalProceduresPerPatient = "1.5")
    expect_identical(opening(), paste0(
      "In the period, 1 of the 5 departments in this dataset (20%) recorded ",
      "surgical procedures, and 1 of 40 patients (2.5%) was operated on at ",
      "least once, with 1.5 operations per patient operated on ",
      "(@tbl-surgical-procedure-rates)."))
    # One department against several patients: the patient count still
    # decides, and nothing in the sentence varies with the departments count
    # — the limit docs/count-dependent-strings.md records for this family —
    # so the printed text here equals the plain plural sentence's.
    ref_counts <<- list(n_surgical_departments = 1L, n_surgical_patients = 2L,
                        n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfSurgicalDepartments = "1",
                proportionOfSurgicalDepartments = "20%",
                numberOfPatients = "40", numberOfSurgicalPatients = "2",
                proportionOfOperatedPatients = "5%",
                numberOfSurgicalProceduresPerPatient = "3.5")
    expect_identical(opening(), paste0(
      "In the period, 1 of the 5 departments in this dataset (20%) recorded ",
      "surgical procedures, and 2 of 40 patients (5%) were operated on at ",
      "least once, with 3.5 operations per patient operated on ",
      "(@tbl-surgical-procedure-rates)."))
    # A dataset that carries no surgery counts leaves the sentence out
    # altogether: the slots stand absent in the resources, and the section
    # opens with its table instead of a sentence with holes.
    ref_counts <<- list(n_surgical_departments = NULL,
                        n_surgical_patients = NULL, n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfPatients = "40")
    expect_identical(opening(), "")
    # A share the resources left empty because a denominator carried no
    # value — a character(0), which the interpolation refuses outright —
    # takes the whole sentence with it: one figureless placeholder in a
    # public sentence is one hole too many.
    ref_counts <<- list(n_surgical_departments = 3L, n_surgical_patients = 2L,
                        n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfSurgicalDepartments = "3",
                proportionOfSurgicalDepartments = character(0),
                numberOfPatients = "40", numberOfSurgicalPatients = "2",
                proportionOfOperatedPatients = "5%",
                numberOfSurgicalProceduresPerPatient = "3.5")
    expect_identical(opening(), "")
    # A ratio the resources stand at NA falls silent as well: an NA printed
    # among the figures would read as one of them.
    dR <<- modifyList(dR, list(proportionOfSurgicalDepartments = "60%",
                               numberOfSurgicalProceduresPerPatient =
                                 NA_character_))
    expect_identical(opening(), "")
    # The section's own gate: no surgical table shown, no opening sentence —
    # the content file stands inside the section the flag hides, but the
    # assignment is evaluated by the render all the same.
    params <<- list(includeIntroductionTexts = TRUE,
                    includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_false(show_section_surgical)
    expect_identical(opening(), "")
    # The introduction texts off with the section on: silent as well.
    params <<- list(includeIntroductionTexts = FALSE,
                    includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
    expect_identical(opening(), "")
  })())
})

test_that("the surgery opening family carries one form per agreement", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    keys <- c("surgical_procedures_recorded",
              "surgical_procedures_recorded_patients_one")
    forms <- lapply(keys, function(key) sR[[key]])
    names(forms) <- keys
    for (key in keys) expect_type(forms[[key]], "character")
    # Every form gives every figure and the reference slot alike: the forms
    # agree differently, they never leave a figure out.
    placeholders <- c("department_count", "department_total",
                      "department_share", "patient_count", "patient_total",
                      "patient_share", "operations_per_patient",
                      "table_reference")
    for (key in keys) {
      for (placeholder in placeholders) {
        expect_match(forms[[key]], paste0("{", placeholder, "}"),
                     fixed = TRUE)
      }
      # Nothing else waits to be filled: after the known placeholders stand
      # removed, no brace survives in the form.
      bare <- forms[[key]]
      for (placeholder in placeholders) {
        bare <- gsub(paste0("{", placeholder, "}"), "", bare, fixed = TRUE)
      }
      expect_no_match(bare, "{", fixed = TRUE)
      # The reference to the table stands in the table's own string, which
      # the code fills {table_reference} with where the table prints: no
      # anchor may hide in the opening's forms, or it would print twice or
      # point at a table the report left out.
      expect_no_match(forms[[key]], "@tbl-surgical-procedure-rates",
                      fixed = TRUE)
    }
    # The reference the code fills in is the table's own string, anchor and
    # leading space and parentheses whole.
    expect_match(sR[["tbl-surgical-procedure-rates"]]$opening_cross_reference,
                 "^ \\(@tbl-surgical-procedure-rates\\)$")
    # The patient count decides the verb: the plain form reads in the
    # plural and the one-patient form in the singular.
    expect_match(forms[["surgical_procedures_recorded"]], "were operated on",
                 fixed = TRUE)
    expect_match(forms[["surgical_procedures_recorded_patients_one"]],
                 "was operated on", fixed = TRUE)
  })())
})
