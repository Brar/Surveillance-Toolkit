# A reference stored by an earlier release of neoipcr renders as a whole
# report, with every table switched on: a table's chunk that reads a column
# the dataset lacks stops the report, whatever the tables' own tests cover.
# NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release.

test_that("the Reference Report prints every table of a reference stored by neoipcr 0.0.0.9008", {
  dataset <- antibiotic_shape_reference_stored()
  # A report of fewer than 5 departments is not published, and its setup
  # says so in place of the tables.
  dataset$n_departments <- 6L
  report <- knit_reference_report(dataset, preset = "full")
  expect_null(report$message)
  # It holds no table of exposed patients or of surgical site infections, and
  # its surgical table gives one rate where the report prints two measures.
  expect_setequal(
    knitted_tables(report),
    c("tbl-incidence-density-rates",
      "tbl-device-associated-incidence-density-rates",
      "tbl-secondary-bsi-rates", "tbl-infectious-agent-detection-rate",
      "tbl-agent-per-infection-rate", "tbl-abr-infection-rate",
      "tbl-organism-resistance-rate", "tbl-resistance-test-rate",
      "tbl-risk-density-rates", "tbl-antibiotic-utilization"))
  # The two tables whose measure has changed since stand under the caption of
  # their own definition, and the introduction gives the denominators of it.
  captions <- knitted_captions(report)
  expect_identical(captions[["tbl-agent-per-infection-rate"]],
                   "Infectious Agents Detected in Nosocomial Infections")
  expect_match(captions[["tbl-infectious-agent-detection-rate"]],
               "Infections in Which an Infectious Agent Has Been Identified",
               fixed = TRUE)
  text <- paste(visible_lines(report), collapse = "\n")
  expect_match(text, paste(
    "Infectious agent detection rates are expressed per infections. Infection",
    "rates with resistant infectious agents are expressed per infections in",
    "which an infectious agent was detected. Each table's formula footnote"),
    fixed = TRUE)
})
