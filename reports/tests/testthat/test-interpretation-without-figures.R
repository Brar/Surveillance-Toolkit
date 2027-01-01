# What the Partner Report's comparison says when the table it pairs with the
# department's rate prints no figures. A department that has recorded no day of
# the paired measure reads no rate in that table, and an interpretation may
# neither name a table the reader does not get nor read the missing records as
# a low exposure: where the paired table prints no figures, its cross-reference
# resolves to the empty string, and the interpretation gets the state of a
# missing figure for every one of its rows. A recorded zero beside printed
# figures keeps the state the comparison gives it.
#
#   Rscript reports/tests/run-report-tests.R
#
# The cases drive the setup's own statements: the chunk that decides which
# tables print, the reference injection beside it, and the registry statement.
# The marked joined benchmark is `helper-withheld-fixtures.R`.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the Partner rate tables these tests read",
    class = "neoipc_test_package_missing")
}

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to join the datasets these tests read; the ",
           "CI reports-test step installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

# Runs `code` with the global environment returned to its previous names
# afterwards: the cases below install the setup's definitions there, the way
# a render installs them.
with_installed_globals <- function(code) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  code()
}

# Turns on every table the chunk on which tables print asks about, so each
# case answers its own question of the dataset and none of a switch.
show_all_tables <- function() {
  params <<- modifyList(params, list(
    includeInfectiousAgentDetectionRateTable = TRUE,
    includeAntibioticResistanceTestRateTable = TRUE,
    includeAgentPerInfectionRateTable = TRUE,
    includeResistantPathogenInfectionRateTable = TRUE,
    includeOrganismResistanceRateTable = TRUE,
    includeInfectiousAgentSpeciesTable = TRUE,
    includeIncidenceDensityTable = TRUE,
    includeDeviceAssociatedIncidenceDensityTable = TRUE,
    includeSecondaryBsiRateTable = TRUE,
    includeRiskDensityRateTable = TRUE,
    includeAntibioticUtilisationTable = TRUE))
}

# Runs the chunk on which tables print as the render runs it, with the
# section flag it reads from the locale chunk standing before it.
drive_print_decisions <- function() {
  setup_definition("Partner-Report", "show_section_diagnostics")
  setup_chunk("Partner-Report", "Tables that print")
}

# A joined benchmark of the rates family with nothing withheld; the case
# then hands it the dataset state it asks about.
rates_benchmark <- function() {
  bm <- withheld_marked_benchmark("rates", list())
  bm$withheld <- list(ref = withheld_mark_cells_empty_index())
  bm
}

# A department with no day recorded for the risk factors, yet a rate of zero
# standing in the joined table: the reader sees an empty table, the
# comparison sees the zero.
risk_table_without_figures <- function(bm) {
  bm$usage_density_rate_table$days_own[] <- NA_real_
  bm$usage_density_rate_table$rate_own[] <- 0
  bm
}

# The comparison's classification of a benchmark, built through the setup's
# own statements so a change to them reaches these cases. The registry
# statement reads which tables print, so that read stands before it as the
# render has it.
setup_registry <- function(bm) {
  install_render_setup("Partner-Report", "none")
  source(report_path("Partner-Report", "metric-states.R"))
  show_all_tables()
  benchmark_data <<- bm
  setup_definition("Partner-Report", "own_table_prints")
  setup_definition("Partner-Report", "risk_table_prints")
  setup_definition("Partner-Report", "metric_classify_args")
  setup_definition("Partner-Report", "not_comparable_tables")
  setup_definition("Partner-Report", "metric_registry")
}

test_that("the comparison reads no exposure from a risk factors table without figures",
          with_installed_globals(function() {
  bm <- risk_table_without_figures(rates_benchmark())
  expect_true("days_own" %in% names(bm$usage_density_rate_table))
  registry <- setup_registry(bm)
  # The classification itself still sees the recorded zeros: the defect is
  # that the report lets that speak where the reader gets no table.
  seen <- classify_metrics(bm$usage_density_rate_table,
                           identifier_col = "factor")
  expect_true(any(as.character(seen) == "zero"))
  # The interpretation gets the state of a missing figure for every row:
  # it may claim neither a low nor a high exposure.
  expect_true(all(as.character(registry$usage_density_rate_table) == "na"))
}))

test_that("a recorded zero beside printed figures keeps its state",
          with_installed_globals(function() {
  bm <- rates_benchmark()
  bm$usage_density_rate_table$rate_own[] <- 0
  registry <- setup_registry(bm)
  # Only the table without figures loses its states; a department that has
  # recorded its days and used nothing stands at zero, and the comparison
  # says so.
  states <- registry$usage_density_rate_table
  expect_true(any(as.character(states) == "zero"))
  expect_false(all(as.character(states) == "na"))
}))

test_that("the pairing references name no table whose figures the reader does not get",
          with_installed_globals(function() {
  install_render_setup("Partner-Report", "none")
  show_all_tables()
  bm <- risk_table_without_figures(rates_benchmark())
  # This dataset holds no device-associated table at all.
  bm$dev_ass_incidence_density_rate_table <- NULL
  benchmark_data <<- bm
  drive_print_decisions()
  # Every reference to the table of risk and protective factors is empty:
  # the department has recorded no day, so its readers see no figures there.
  for (pairing in c("pairing_dev_ass_cvc", "pairing_dev_ass_pvc",
                    "pairing_dev_ass_vs", "pairing_dev_ass_inv",
                    "pairing_dev_ass_niv"))
    expect_identical(sR$outlier[[pairing]]$paired_ref, "")
  expect_identical(sR$outlier$pairing_nec$primary_paired_ref, "")
  expect_identical(sR$outlier$pairing_nec$secondary_paired_ref, "")
  expect_identical(sR$outlier$pairing_hap$fallback_paired_ref, "")
  # The table of device-associated rates has no slot in this benchmark; its
  # references are empty as well.
  expect_identical(sR$outlier$pairing_bsi$paired_ref, "")
  expect_identical(sR$outlier$pairing_hap$primary_paired_ref, "")
}))

test_that("the pairing references name the tables whose figures the reader gets",
          with_installed_globals(function() {
  install_render_setup("Partner-Report", "none")
  show_all_tables()
  bm <- rates_benchmark()
  bm$dev_ass_incidence_density_rate_table <- data.frame(
    factor = c("cvc", "pvc"),
    pooled_own = c(2.1, 3.4),
    stringsAsFactors = FALSE)
  benchmark_data <<- bm
  drive_print_decisions()
  expect_identical(sR$outlier$pairing_dev_ass_cvc$paired_ref,
                   " (@tbl-risk-density-rates)")
  expect_identical(sR$outlier$pairing_nec$primary_paired_ref,
                   " (@tbl-risk-density-rates)")
  expect_identical(sR$outlier$pairing_bsi$paired_ref,
                   " (@tbl-device-associated-incidence-density-rates)")
}))

test_that("the device-associated reference waits for the figures of its own table",
          with_installed_globals(function() {
  install_render_setup("Partner-Report", "none")
  show_all_tables()
  bm <- rates_benchmark()
  bm$dev_ass_incidence_density_rate_table <- data.frame(
    factor = c("cvc", "pvc"),
    pooled_own = c(NA_real_, NA_real_),
    stringsAsFactors = FALSE)
  benchmark_data <<- bm
  drive_print_decisions()
  # The switch includes the table and the risk factors print their figures,
  # yet the device-associated table has nothing to show: only its own
  # reference falls away.
  expect_identical(sR$outlier$pairing_bsi$paired_ref, "")
  expect_identical(sR$outlier$pairing_hap$primary_paired_ref, "")
  expect_identical(sR$outlier$pairing_nec$primary_paired_ref,
                   " (@tbl-risk-density-rates)")
}))

test_that("the device-associated states go missing with their own table, not by the override",
          with_installed_globals(function() {
  bm <- risk_table_without_figures(rates_benchmark())
  bm$dev_ass_incidence_density_rate_table <- data.frame(
    factor = c("cvc", "pvc"),
    pooled_own = c(NA_real_, NA_real_),
    stringsAsFactors = FALSE)
  registry <- setup_registry(bm)
  # The override runs where it belongs: the risk factors table prints no
  # figures, and every comparison row gets the state of a missing figure.
  expect_gt(length(registry$usage_density_rate_table), 0L)
  expect_true(all(as.character(registry$usage_density_rate_table) == "na"))
  # The table of device-associated rates needs no such override. Where its
  # own figures are all missing, its classification hands the interpretation
  # no state to compare already, so nothing carries a low or high exposure.
  dev <- registry$dev_ass_incidence_density_rate_table
  expect_equal(setdiff(as.character(dev), c("na", "no_benchmark")),
               character(0))
}))
