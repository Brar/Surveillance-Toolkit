# The closing "Sources and Attributions" section as the whole Partner Report
# shows it, like test-sources-section-render.R for the Reference Report.
#
# A department's own figures print whatever the reference withholds, and a
# table in which the department has nothing to count prints that there are no
# data in its place.
with_own_counts_at_zero <- function(slots, count = "n_own",
                                    benchmark = withheld_base("rare")$benchmark) {
  for (slot in intersect(slots, names(benchmark))) {
    benchmark[[slot]][[count]][] <- 0L
  }
  benchmark
}
all_agents <- lapply(no_agents, `!`)
partner_agent_slots <- c(
  "infectious_agent_detection_rate_per_agent_ontology_table",
  "infectious_agent_detection_rate_per_agent_table",
  "abr_infection_rate_ontology_table", "abr_infection_rate_table",
  "infectious_agent_resistance_rate_ontology_table",
  "infectious_agent_resistance_rate_table")

test_that("a Partner Report names each source with the tables that use it", {
  places <- section_places(knit_partner_report(
    withheld_base("rare")$benchmark, all_agents))
  # The department found a fungus that the reference gives no row, so its table
  # prints the name, and MycoBank stands here though not in the reference's report.
  expect_identical(
    places, c(kinds_place, groups_place(), bacteria_place(),
              list(mycobank = "infectious-agent-species"), antibiotic_places,
              other_places))
})

test_that("a Partner Report names none of the sources of names by default", {
  places <- section_places(knit_partner_report(withheld_base("rare")$benchmark))
  expect_true(all(c("nhsn", "neoipc_list", "ecdc", "aware", "atc", "ichi",
                    "world_bank") %in% names(places)))
  expect_length(intersect(names(places), c("lpsn", "lorn", "mycobank", "ictv")), 0L)
})

test_that("a department without an infectious agent leaves their sources out", {
  report <- knit_partner_report(
    with_own_counts_at_zero(partner_agent_slots), all_agents)
  expect_match(collapse_ws(report$text), "No data.", fixed = TRUE)
  expect_identical(section_places(report),
                   c(kinds_place, antibiotic_places, other_places))
})

test_that("a resistance table stored under its earlier name keeps its sources", {
  # NEOIPC-PERMANENT(dataset-format): see the slot lists in the Partner
  # Report's `_setup.qmd`.
  benchmark <- withheld_base()$benchmark
  benchmark$organism_resistance_rate_table <-
    benchmark$infectious_agent_resistance_rate_table
  benchmark$infectious_agent_resistance_rate_table <- NULL
  benchmark$infectious_agent_resistance_rate_ontology_table <- NULL
  params <- utils::modifyList(
    no_agents, list(includeOrganismResistanceRateTable = TRUE))
  places <- section_places(knit_partner_report(
    benchmark, c(params, no_incidence, no_antibiotics, no_surgery)))
  expect_identical(places, c(groups_place("organism-resistance-rate"),
                             other_places["world_bank"]))
})

test_that("a department without antibiotic figures keeps the ATC entry its caption names", {
  benchmark <- with_own_counts_at_zero("antibiotic_utilization_table")
  benchmark$antibiotic_utilization_table$pooled_own[] <- 0
  report <- knit_partner_report(
    benchmark, c(no_agents, list(includeOutlierInterpretation = TRUE)))
  # The table of risk and protective factors still prints the categories of
  # the AWaRe classification, as shares of 0. The table of antibiotic use
  # prints no figures, and its caption — "Antibiotic Use by ATC 4th Level and
  # Substance" — names the ATC classification above the sentence that stands
  # in for the table, so the classification stands in the section.
  expect_identical(
    section_places(report),
    c(kinds_place,
      list(aware = "risk-density-rates", atc = "antibiotic-utilization"),
      other_places))
  # The comparison beneath the table would name the groups of the reference
  # that the department did not use.
  text <- collapse_ws(report$text)
  rows <- benchmark$antibiotic_utilization_table
  groups <- rows$display_name[rows$row_type == "atc5"]
  expect_gt(length(groups), 0L)
  for (group in groups) expect_no_match(text, group, fixed = TRUE, info = group)
})

test_that("a department without a day of any factor lists AWaRe where a text names it", {
  # The explanation of the risk and protective factors names the categories of
  # the AWaRe classification, so the classification stands under that table
  # through the explanation, though the department has no day of any factor;
  # the table of antibiotic use places it on its own figures.
  places <- section_places(knit_partner_report(
    with_own_counts_at_zero("usage_density_rate_table", count = "days_own"),
    no_agents))
  expect_identical(places$aware,
                   c("risk-density-rates", "antibiotic-utilization"))
})

# The Partner incidence table prints only where the department has a rate;
# without patient-days its stored rows carry no rate and the chunk prints
# nothing.
test_that("a department without patient-days prints no kinds of sepsis/BSI", {
  benchmark <- withheld_base()$benchmark
  benchmark$incidence_density_rate_table$pooled_own <- NA_real_
  report <- knit_partner_report(
    strip_wb_class(benchmark), c(no_agents, no_antibiotics, no_surgery))
  expect_null(section_places(report))
})

test_that("a department earlier than the network names the sources of its tables", {
  # The fixture is the real merge result for a department earlier than the
  # network (`helper-antibiotic-fixture.R`): its own antibiotic figures hold
  # the earlier shape and the reference columns are refused.
  places <- section_places(knit_partner_report(antibiotic_shape_benchmark_earlier()))
  expect_identical(places$atc, "antibiotic-utilization")
})

test_that("the Partner Report's other sources follow the department's operations and
           the countries of either side", {
  bare <- c(no_agents, no_antibiotics, no_incidence)
  base <- withheld_base()$benchmark
  places <- function(benchmark, params = bare) {
    section_places(knit_partner_report(benchmark, params))
  }
  expect_identical(
    places(with_own_counts_at_zero("surgery_rate_table",
                                   count = "n_patients_operated_own",
                                   benchmark = base)),
    other_places["world_bank"])
  expect_identical(places(strip_wb_class(base)), other_places["ichi"])
  # The title page groups the department's own countries and the reference's.
  for (side in c("own", "ref")) {
    expect_identical(places(strip_wb_class(base, side), c(bare, no_surgery)),
                     other_places["world_bank"], info = side)
  }
})

# One Partner Report edition driven as the render drives it: the department's
# data in `benchmark_data`, the switches in `params_state`, and the translated
# names in `names` (empty by default), read through the setup assignments the
# closing section needs; then the shared section chunk, purl'd and evaluated
# as the render runs it, so the places and the flags come from the same lines
# the render runs. The harness shows no caption: it is the caption of the
# table of antibiotic use, "Antibiotic Use by ATC 4th Level and Substance",
# that names the ATC classification in the report, and it prints above the
# sentence that stands in for a table whose department figures add up to
# nothing.
partner_edition <- function(benchmark = withheld_base("rates")$benchmark,
                            params_state = list(), names = list()) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  params <<- modifyList(list(
    includeIncidenceDensityTable = FALSE,
    includeAgentPerInfectionRateTable = FALSE,
    includeInfectiousAgentSpeciesTable = FALSE,
    includeResistantPathogenInfectionRateTable = FALSE,
    includeOrganismResistanceRateTable = FALSE,
    includeSurgicalProcedureRateTable = FALSE,
    includeRiskDensityRateTable = FALSE,
    includeAntibioticUtilisationTable = FALSE,
    includeMethodsTexts = FALSE), params_state)
  list_names <<- names
  benchmark_data <<- benchmark
  src <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                    quiet = TRUE, output = tempfile(fileext = ".R"))
  for (name in c("agent_species_shown", "surgery_table_state",
                 "surgery_prose_names_table", "own_table_prints",
                 "risk_table_prints", "antibiotic_table_prints",
                 "risk_methods_prints", "printed_agent_rows",
                 "printed_agent_tables", "source_places", "names_translated",
                 "infectious_agents_release")) {
    setup_definition("Partner-Report", name, src = src, optional = TRUE)
  }
  chunk <- knitr::purl(report_path("common", "_sources_attributions.Rmd"),
                       quiet = TRUE, output = tempfile(fileext = ".R"))
  old <- setwd(report_path("Partner-Report"))
  on.exit(setwd(old), add = TRUE)
  out <- capture.output(
    suppressWarnings(suppressMessages(
      eval(parse(chunk), envir = globalenv()))),
    type = "output")
  list(section = paste(out, collapse = "\n"),
       places = get("source_places", envir = globalenv()),
       translated = get("names_translated", envir = globalenv()))
}

test_that("the switched-on antibiotic table places the ATC classification on its caption alone", {
  rates <- withheld_base("rates")$benchmark
  without <- with_own_counts_at_zero("antibiotic_utilization_table",
                                     benchmark = rates)
  state <- list(includeAntibioticUtilisationTable = TRUE)
  for (methods in c(TRUE, FALSE)) {
    edition <- partner_edition(
      without, c(state, list(includeMethodsTexts = methods)))
    expect_identical(edition$places$atc, "tbl-antibiotic-utilization")
    expect_match(edition$section, "WHO ATC/DDD index", fixed = TRUE)
    # The explanation of antibiotic use names the ATC classification and no
    # AWaRe category, so the antibiotic table places AWaRe on its figures
    # alone.
    expect_false("tbl-antibiotic-utilization" %in% edition$places$aware)
  }
  # A table switched off stands in no report at all, and its classification
  # reaches no section.
  off <- partner_edition(without)
  expect_null(off$places$atc)
  expect_no_match(off$section, "WHO ATC/DDD index", fixed = TRUE)
})

test_that("AWaRe stands under the table of risk factors where its rows print or its explanation does", {
  rates <- withheld_base("rates")$benchmark
  no_days <- with_own_counts_at_zero("usage_density_rate_table",
                                     count = "days_own", benchmark = rates)
  on <- list(includeRiskDensityRateTable = TRUE,
             includeAntibioticUtilisationTable = TRUE)
  # With both tables' figures printing, the classification stands under the
  # table of risk factors on its rows and under the table of antibiotic use
  # on that table's own figures.
  expect_identical(
    partner_edition(params_state = c(on, list(includeMethodsTexts = FALSE)))
      $places$aware, c("tbl-risk-density-rates", "tbl-antibiotic-utilization"))
  # Without a day of any factor the explanation names the categories, and the
  # classification stands under that table through the explanation.
  expect_identical(
    partner_edition(no_days, c(on, list(includeMethodsTexts = TRUE)))
      $places$aware, c("tbl-risk-density-rates", "tbl-antibiotic-utilization"))
  # Neither rows nor explanation name it: it stands only under the table of
  # antibiotic use, on that table's own figures.
  expect_identical(
    partner_edition(no_days, c(on, list(includeMethodsTexts = FALSE)))
      $places$aware, "tbl-antibiotic-utilization")
  # An edition with neither table's figures and no explanation names nothing.
  expect_null(
    partner_edition(
      with_own_counts_at_zero("antibiotic_utilization_table",
                              benchmark = no_days), on)$places$aware)
})

test_that("the Partner Report's claim of translated group names follows the figures of the antibiotic table", {
  rates <- withheld_base("rates")$benchmark
  groups <- rates$antibiotic_utilization_table
  atc_group <- sort(unique(groups$row_id[nchar(groups$row_id) == 5L]))
  expect_gte(length(atc_group), 1L)
  translated <- list(antibiotics = stats::setNames(
    "Localized group name", atc_group[[1L]]))
  state <- list(includeAntibioticUtilisationTable = TRUE,
                includeMethodsTexts = TRUE)
  # A table switched on whose department figures add up to nothing names the
  # classification and prints no group's name to translate.
  without <- with_own_counts_at_zero("antibiotic_utilization_table",
                                     benchmark = rates)
  expect_identical(
    partner_edition(without, state, names = translated)
      $translated[["antibiotic_groups"]], FALSE)
  expect_identical(
    partner_edition(rates, state, names = translated)
      $translated[["antibiotic_groups"]], TRUE)
  expect_identical(
    partner_edition(rates, list(includeMethodsTexts = TRUE),
                    names = translated)$translated[["antibiotic_groups"]],
    FALSE)
})
