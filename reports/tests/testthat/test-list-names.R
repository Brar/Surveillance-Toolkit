# The names of the antibiotics and their groups print in the report's language.
# The dataset has them in English, and the report looks each up by its code in
# the file that the localization pipeline writes for the language.

source(report_path("common", "list-names.R"), local = TRUE)

# The entries that the invented datasets hold. Sparfloxacin has no translation
# here, and its row keeps the dataset's name.
german <- list(antibiotics = c(
  J01CF = "Beta-Lactamase-resistente Penicilline", J01CF04 = "Oxacillin-Natrium",
  J01DH = "Carbapeneme", J01DH02 = "Meropenem-Trihydrat",
  J01CA04 = "Amoxicillin-Trihydrat"))

german_rows <- function(rows) {
  named <- names_in_language(rows$display_name, rows$row_id, german$antibiotics)
  expect_gt(sum(named != rows$display_name), 0L)
  named
}

test_that("a Partner Report in German prints the antibiotics' names in German, in its table and its texts", {
  benchmark <- antibiotic_shape_benchmark()
  rows <- benchmark$antibiotic_utilization_table
  knit <- function(...) knit_partner_report(
    benchmark, list(includeAntibioticUtilisationTable = TRUE,
                    includeOutlierInterpretation = TRUE),
    emit_notes = TRUE, emit_rows = TRUE, ...)
  report <- knit(language = "de", reports = localized_reports(german))
  expect_null(report$message)
  expect_identical(knitted_rows(report, "tbl-antibiotic-utilization"),
                   german_rows(rows))
  # The box beneath the table lists the groups outside the reference.
  text <- paste(visible_lines(report), collapse = "\n")
  expect_match(text, "- Beta-Lactamase-resistente Penicilline", fixed = TRUE)
  expect_no_match(text, "Carbapenems|Beta-lactamase resistant penicillins")
  # The same report in English has the dataset's names.
  report <- knit()
  expect_null(report$message)
  expect_identical(knitted_rows(report, "tbl-antibiotic-utilization"),
                   rows$display_name)
  expect_match(paste(visible_lines(report), collapse = "\n"),
               "- Beta-lactamase resistant penicillins", fixed = TRUE)
})

test_that("a Reference Report in German prints the antibiotics' names in German", {
  reference <- antibiotic_shape_reference()
  rows <- reference$antibiotic_utilization_table
  knit <- function(...) knit_reference_report(
    reference, params = list(includeAntibioticUtilisationTable = TRUE),
    emit_rows = TRUE, ...)
  report <- knit(language = "de", reports = localized_reports(german))
  expect_null(report$message)
  expect_identical(knitted_rows(report, "tbl-antibiotic-utilization"),
                   german_rows(rows))
  report <- knit()
  expect_null(report$message)
  expect_identical(knitted_rows(report, "tbl-antibiotic-utilization"),
                   rows$display_name)
})

test_that("a dataset stored by an earlier neoipcr has the names in German, too", {
  # NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release.
  # The row of the substances without a group has neither a code nor a name.
  stored <- antibiotic_shape_reference_stored()
  expect_identical(stored$antibiotic_utilization_table$row_id,
                   c(NA, "J01CA04"))
  named <- name_antibiotics(stored, german)
  expect_identical(named$antibiotic_utilization_table$display_name,
                   c(NA, "Amoxicillin-Trihydrat"))
  named$antibiotic_utilization_table$display_name <-
    stored$antibiotic_utilization_table$display_name
  expect_identical(named, stored)
})

test_that("a name without a translation stays as the dataset has it", {
  dataset <- antibiotic_shape_reference()
  # An English report has no names of its own, and one in a language without a
  # file neither.
  expect_identical(name_antibiotics(dataset, list()), dataset)
  expect_identical(name_antibiotics(dataset, list(antibiotics = NULL)), dataset)
  dataset["antibiotic_utilization_table"] <- list(NULL)
  expect_identical(name_antibiotics(dataset, german), dataset)
  # A code that the list does not have, and one that is a part of another.
  expect_identical(
    names_in_language(c("Old name", "Part"), c("J01XX99", "J01DH0"),
                      german$antibiotics),
    c("Old name", "Part"))
})

test_that("the names are those of the language, and of its territory first", {
  dir <- withr::local_tempdir()
  logged <- character(0)
  read <- list2env(list(logWarn = function(message, ...) logged <<- c(logged, message)),
                   parent = environment())
  source(report_path("common", "list-names.R"), local = read)
  write_lf(list_names_yaml(german), file.path(dir, "list-names.de.yaml"))
  expect_identical(read$read_list_names(list(language = "de"), dir), german)
  # No territory has a file of its own today; one that has it changes what it names.
  write_lf(list_names_yaml(list(antibiotics = c(J01DH = "Karbapeneme"))),
           file.path(dir, "list-names.de_AT.yaml"))
  austrian <- read$read_list_names(list(language = "de", territory = "AT"), dir)
  expect_identical(austrian$antibiotics[["J01DH"]], "Karbapeneme")
  expect_identical(austrian$antibiotics[["J01CF"]],
                   german$antibiotics[["J01CF"]])
  expect_identical(read$read_list_names(list(language = "en"), dir), list())
  expect_length(logged, 0L)
  # A language whose file is missing has English names, and the log says so once.
  expect_identical(read$read_list_names(list(language = "el"), dir), list())
  expect_length(logged, 1L)
  expect_match(logged, "list-names.el.yaml", fixed = TRUE)
  # A catalogue without a translation gives a file without a name.
  write_lf(list_names_yaml(list(antibiotics = character(0))),
           file.path(dir, "list-names.el.yaml"))
  expect_length(read$read_list_names(list(language = "el"), dir)$antibiotics, 0L)
  expect_length(logged, 1L)
})
