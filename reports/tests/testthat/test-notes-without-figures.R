# What the Partner Report's introduction texts and table callouts say when the
# table they name prints no figures. A department that has recorded nothing for
# a table reads the sentence that there are no data in its place, and a note
# pointing at that table would name a thing the reader cannot see: where the
# named table prints no figures, the note or cross-reference resolves to the
# empty string. The sentence stays where it stands on its own — only the clause
# naming the table falls away.
#
#   Rscript reports/tests/run-report-tests.R
#
# The unit cases drive the setup's own statements: the chunk that decides
# which tables print, and the references and notes beside it. The chunk cases
# drive the table chunks through `render_case`, and the ABR callout through
# its region of the purled file, as `run_figure_sentence` does for a figure.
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

# Installs the setup, the switches, the dataset, and the print decisions, in
# the order the render has them; the case reads the value the statement it
# pulls leaves in the global environment.
setup_notes <- function(bm, pulls) {
  install_render_setup("Partner-Report", "none")
  show_all_tables()
  benchmark_data <<- bm
  drive_print_decisions()
  for (name in pulls) setup_definition("Partner-Report", name)
}

test_that("the running text names the device-associated table only where it prints its figures",
          with_installed_globals(function() {
  # The switch includes the table and the department has recorded its device
  # days nowhere: the report prints the sentence that there are no data, so
  # the reference falls away although the switch stands.
  bm <- rates_benchmark()
  bm$dev_ass_incidence_density_rate_table <- data.frame(
    factor = c("cvc", "pvc"),
    pooled_own = c(NA_real_, NA_real_),
    stringsAsFactors = FALSE)
  setup_notes(bm, "ref_dev_ass_table")
  expect_identical(ref_dev_ass_table, "")
  # The same dataset with figures in the table keeps the reference.
  bm$dev_ass_incidence_density_rate_table$pooled_own <- c(2.1, 3.4)
  setup_notes(bm, "ref_dev_ass_table")
  expect_identical(ref_dev_ass_table,
                   " (@tbl-device-associated-incidence-density-rates)")
}))

test_that("the ABR introduction names the testing-rate table only where it prints figures",
          with_installed_globals(function() {
  # The testing table's own counts are all missing: its chunk prints the
  # sentence that there are no data, so the introduction's sentence naming it
  # falls away.
  bm <- rates_benchmark()
  counts <- bm$resistance_test_rate_table$n_own
  bm$resistance_test_rate_table$n_own[] <- NA_real_
  setup_notes(bm, c("table_note", "ast_table_note"))
  expect_identical(ast_table_note, "")
  # The same dataset with the table's figures keeps the sentence.
  bm$resistance_test_rate_table$n_own <- counts
  setup_notes(bm, c("table_note", "ast_table_note"))
  expect_gt(nchar(trimws(ast_table_note)), 0L)
}))

test_that("the testing-rate introduction names the ABR table only where it prints figures",
          with_installed_globals(function() {
  bm <- rates_benchmark()
  counts <- bm$abr_infection_rate_table$n_own
  bm$abr_infection_rate_table$n_own[] <- NA_real_
  setup_notes(bm, c("table_note", "abr_table_note"))
  expect_identical(abr_table_note, "")
  bm$abr_infection_rate_table$n_own <- counts
  setup_notes(bm, c("table_note", "abr_table_note"))
  expect_gt(nchar(trimws(abr_table_note)), 0L)
}))

# The Partner dataset for the chunk on infectious-agent detection: the
# department's own detection table beside the secondary bloodstream
# infections, the second sentence of the NEC note naming.
detection_with_sbsi <- function(sbsi) {
  list(
    infectious_agent_detection_rate_per_inf_type_table = fixture_detection_own(),
    secondary_bsi_rate_table = sbsi)
}

test_that("the NEC note names the secondary-BSI table only where it prints the department's figures", {
  # The table's own counts are all missing, switch included: the department
  # reads the sentence that there are no data in its place, and the note may
  # not send the reader to a table without figures.
  sbsi <- rates_benchmark()$secondary_bsi_rate_table
  sbsi$total_n_own[] <- NA_real_
  gt_tbl <- render_case("Partner-Report", "all", "benchmark_data",
                        detection_with_sbsi(sbsi),
                        label = "tbl-infectious-agent-detection-rate",
                        extras = list(includeSecondaryBsiRateTable = TRUE))
  src <- paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  expect_match(src, "NEC has no row", fixed = TRUE)
  expect_no_match(src, "given in the table of secondary bloodstream infections",
                  fixed = TRUE)
  # The same dataset with the table's figures keeps the sentence.
  gt_tbl <- render_case("Partner-Report", "all", "benchmark_data",
                        detection_with_sbsi(rates_benchmark()$secondary_bsi_rate_table),
                        label = "tbl-infectious-agent-detection-rate",
                        extras = list(includeSecondaryBsiRateTable = TRUE))
  src <- paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  expect_match(src, "given in the table of secondary bloodstream infections",
               fixed = TRUE)
})

# The callout the ABR table prints where the department detected no
# resistant infectious agents, read out of the purled file by the marker of
# its sentence: the chunk carries no label of its own, so the region reader
# of `run_figure_sentence` finds it by its content.
ast_callout_text <- function() {
  purled <- knitr::purl(
    report_path("Partner-Report", "tables", "_tbl-abr-infection-rate.qmd"),
    quiet = TRUE, output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    "no_resistant_pathogens_note_ast_ref",
    lines[(sep[i] + 1L):(ends[i] - 1L)], fixed = TRUE)), logical(1)))
  expect_length(region, 1L)
  paste(capture.output(suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[(sep[region] + 1L):(ends[region] - 1L)],
                            collapse = "\n")), envir = globalenv())))),
    collapse = "\n")
}

test_that("the ABR callout names the testing-rate table only where it prints figures",
          with_installed_globals(function() {
  # The department detected no resistant infectious agent (no rows stand in
  # the table's data) and the testing table's counts are all missing: the
  # callout keeps its own sentence and names no table.
  bm <- rates_benchmark()
  counts <- bm$resistance_test_rate_table$n_own
  bm$resistance_test_rate_table$n_own[] <- NA_real_
  install_render_setup("Partner-Report", "none")
  show_all_tables()
  benchmark_data <<- bm
  assign("tbl_data", NULL, envir = globalenv())
  drive_print_decisions()
  out <- ast_callout_text()
  expect_match(out, "No resistant infectious agents were detected",
               fixed = TRUE)
  expect_no_match(out, "under-detection of resistant infectious agents",
                  fixed = TRUE)
  # The same state with the testing table's figures joins the sentence.
  bm$resistance_test_rate_table$n_own <- counts
  benchmark_data <<- bm
  drive_print_decisions()
  out <- ast_callout_text()
  expect_match(out, "under-detection of resistant infectious agents",
               fixed = TRUE)
}))
