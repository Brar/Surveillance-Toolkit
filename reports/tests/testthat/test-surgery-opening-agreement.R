# The Reference Report's surgery section opening: the sentence the setup
# assigns, in every agreement the family selects and in the states where the
# sentence stands blank. The counts behind the figures are hand-built as
# format_dataset_resources leaves them — formatted figures in dR, raw counts
# in ref_counts — so a disagreement between the two states shows here, and a
# slot the dataset lacks or a share whose denominator left it empty prints
# without that figure instead of failing the render: interpolate_translation
# refuses a zero-length value, so the helper's own normalization is what
# these last cases pin.

test_that("the surgery opening agrees with the counts it reports", {
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "show_section_surgical",
                "opening", "surgical_procedures_recorded")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # The surgery table flag alone opens the section; the introductory texts
    # are the second gate the sentence reads.
    params <<- list(includeIntroductionTexts = TRUE,
                    includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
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
    # A dataset that carries no surgery counts prints the sentence with its
    # figures left out: the slots stand absent in the resources, not zero.
    ref_counts <<- list(n_surgical_departments = NULL,
                        n_surgical_patients = NULL, n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfPatients = "40")
    expect_identical(opening(), paste0(
      "In the period,  of the 5 departments in this dataset () recorded ",
      "surgical procedures, and  of 40 patients () were operated on at ",
      "least once, with  operations per patient operated on ",
      "(@tbl-surgical-procedure-rates)."))
    # A share the resources left empty because a denominator carried no
    # value — a character(0), which the interpolation refuses outright —
    # stands figureless like an absent slot rather than losing the sentence.
    ref_counts <<- list(n_surgical_departments = 3L, n_surgical_patients = 2L,
                        n_patients = 40L)
    dR <<- list(numberOfDepartments = "5", numberOfSurgicalDepartments = "3",
                proportionOfSurgicalDepartments = character(0),
                numberOfPatients = "40", numberOfSurgicalPatients = "2",
                proportionOfOperatedPatients = "5%",
                numberOfSurgicalProceduresPerPatient = "3.5")
    expect_identical(opening(), paste0(
      "In the period, 3 of the 5 departments in this dataset () recorded ",
      "surgical procedures, and 2 of 40 patients (5%) were operated on at ",
      "least once, with 3.5 operations per patient operated on ",
      "(@tbl-surgical-procedure-rates)."))
    # A ratio the resources stand at NA prints as NA, as the inline figure
    # printed it.
    dR <<- modifyList(dR, list(proportionOfSurgicalDepartments = "60%",
                               numberOfSurgicalProceduresPerPatient =
                                 NA_character_))
    expect_identical(opening(), paste0(
      "In the period, 3 of the 5 departments in this dataset (60%) recorded ",
      "surgical procedures, and 2 of 40 patients (5%) were operated on at ",
      "least once, with NA operations per patient operated on ",
      "(@tbl-surgical-procedure-rates)."))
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
    # Every form gives every figure: the forms agree differently, they never
    # leave a figure out.
    placeholders <- c("department_count", "department_total",
                      "department_share", "patient_count", "patient_total",
                      "patient_share", "operations_per_patient")
    for (key in keys) {
      for (placeholder in placeholders) {
        expect_match(forms[[key]], paste0("{", placeholder, "}"),
                     fixed = TRUE)
      }
      # Nothing else waits to be filled: after the seven known placeholders
      # stand removed, no brace survives in the form.
      bare <- forms[[key]]
      for (placeholder in placeholders) {
        bare <- gsub(paste0("{", placeholder, "}"), "", bare, fixed = TRUE)
      }
      expect_no_match(bare, "{", fixed = TRUE)
      # The cross-reference anchor is no prose to translate: every form
      # carries it whole.
      expect_match(forms[[key]], "(@tbl-surgical-procedure-rates)",
                   fixed = TRUE)
    }
    # The patient count decides the verb: the plain form reads in the
    # plural and the one-patient form in the singular.
    expect_match(forms[["surgical_procedures_recorded"]], "were operated on",
                 fixed = TRUE)
    expect_match(forms[["surgical_procedures_recorded_patients_one"]],
                 "was operated on", fixed = TRUE)
  })())
})
