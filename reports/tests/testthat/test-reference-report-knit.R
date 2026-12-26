# The Reference Report as a whole, over a stored dataset of all patients and
# over one of a birth-weight class or a gestational-age range, which holds only
# the tables that its report prints.

class_report_tables <- c(
  "tbl-incidence-density-rates",
  "tbl-device-associated-incidence-density-rates",
  "tbl-risk-density-rates", "tbl-patients-exposed")

test_that("the Reference Report calculates no table that its parameters hide", {
  report <- knit_reference_report(fixture_reference_dataset())
  expect_null(report$message)
  built <- knitted_tables(report)
  expect_identical(
    setdiff(c(class_report_tables, "tbl-agent-per-infection-rate",
              "tbl-infectious-agent-detection-rate"), built),
    character(0))
  expect_identical(
    intersect(c("tbl-secondary-bsi-rates", "tbl-abr-infection-rate",
                "tbl-organism-resistance-rate", "tbl-resistance-test-rate",
                "tbl-antibiotic-utilization"), built),
    character(0))
})

# Each table under the parameter that shows it, and its caption, as the string
# resources give both.
report_tables <- c(
  "tbl-incidence-density-rates" = "includeIncidenceDensityTable",
  "tbl-device-associated-incidence-density-rates" =
    "includeDeviceAssociatedIncidenceDensityTable",
  "tbl-secondary-bsi-rates" = "includeSecondaryBsiRateTable",
  "tbl-agent-per-infection-rate" = "includeAgentPerInfectionRateTable",
  "tbl-abr-infection-rate" = "includeResistantPathogenInfectionRateTable",
  "tbl-organism-resistance-rate" = "includeOrganismResistanceRateTable",
  "tbl-infectious-agent-detection-rate" =
    "includeInfectiousAgentDetectionRateTable",
  "tbl-resistance-test-rate" = "includeAntibioticResistanceTestRateTable",
  "tbl-risk-density-rates" = "includeRiskDensityRateTable",
  "tbl-patients-exposed" = "includeRiskDensityRateTable",
  "tbl-antibiotic-utilization" = "includeAntibioticUtilisationTable",
  "tbl-surgical-procedure-rates" = "includeSurgicalProcedureRateTable",
  "tbl-ssi-rate-per-100-procedures" = "includeSsiRateTable")

report_captions <- local({
  strings <- yaml::read_yaml(report_path("common.yaml"))
  captions <- vapply(names(report_tables), function(label) {
    caption <- strings[[label]][["tbl-cap"]]
    if (is.null(caption)) NA_character_ else caption
  }, character(1))
  captions[["tbl-secondary-bsi-rates"]] <- strings$headings$secondary_bsi
  captions[["tbl-organism-resistance-rate"]] <-
    strings$headings$organism_resistance
  for (label in c("tbl-agent-per-infection-rate",
                  "tbl-infectious-agent-detection-rate")) {
    captions[[label]] <- strings[[label]]$tbl_cap_engine
  }
  captions
})

# What the introduction says of the denominators, by the table spoken of.
denominator_sentences <- c(
  "tbl-infectious-agent-detection-rate" = paste(
    "The infectious-agent figures give, for each infection type, the positive",
    "share: the share of the tested infections whose test recorded at least",
    "one infectious agent."),
  "tbl-abr-infection-rate" = paste(
    "Infection rates with resistant infectious agents are expressed per 1000",
    "patient-days."),
  "tbl-risk-density-rates" =
    "Risk and protective factor rates are expressed per patient-days.",
  "tbl-surgical-procedure-rates" =
    "Surgical procedure rates are expressed per patient.")

# The sentences on the two tables of incidence densities, one for each alone
# and one for both.
density_sentences <- c(
  "Incidence density rates are expressed per patient-days.",
  paste("Device-associated incidence density rates are expressed per",
        "device-days."),
  paste("Incidence density rates are expressed per patient-days,",
        "device-associated ones per device-days."))

contains <- function(text, sentences) {
  vapply(sentences, grepl, logical(1), x = text, fixed = TRUE,
         USE.NAMES = FALSE)
}

test_that("each table prints for its own parameter, under its own caption and with its own denominator", {
  switches <- unique(report_tables)
  # Every parameter has its own pattern of on and off over the four reports, so
  # a table that follows another one's is missing or too many in one of them.
  patterns <- vapply(seq_along(switches), bitwAnd, integer(4), 2L^(0:3)) > 0
  # The dataset with rows in every table, as if of enough departments.
  dataset <- fixture_calc_reference_dataset()
  dataset$n_departments <- 6L
  for (i in 1:4) {
    on <- stats::setNames(patterns[i, ], switches)
    report <- knit_reference_report(dataset, params = as.list(on))
    expect_null(report$message)
    expected <- names(report_tables)[on[report_tables]]
    captions <- knitted_captions(report)
    captions <- captions[names(captions) %in% names(report_tables)]
    expect_mapequal(captions, report_captions[expected])
    text <- paste(visible_lines(report), collapse = "\n")
    for (table in names(denominator_sentences)) {
      found <- grepl(denominator_sentences[[table]], text, fixed = TRUE)
      expect_identical(found, table %in% expected, info = table)
    }
    densities <- names(report_tables)[1:2] %in% expected
    expect_identical(contains(text, density_sentences),
                     if (all(densities)) c(FALSE, FALSE, TRUE) else
                       c(densities, FALSE))
    # And no text points to a table that is switched off.
    pointers <- unlist(regmatches(
      text, gregexpr("@tbl-[a-z0-9-]*[a-z0-9]", text)))
    expect_identical(
      intersect(sub("^@", "", pointers),
                setdiff(names(report_tables), expected)),
      character(0))
  }
})

test_that("the advice to compare with the median and the introduction follow each table alone", {
  # Each of these tables has a median, and prints it where it is switched on.
  medians <- c(includeIncidenceDensityTable = "incidence_density_rate_table",
               includeDeviceAssociatedIncidenceDensityTable =
                 "dev_ass_incidence_density_rate_table",
               includeSecondaryBsiRateTable = "secondary_bsi_rate_table")
  dataset <- withheld_base()$ref
  for (slot in medians) dataset[[slot]]$q2 <- 7.1
  # Each of these is a table on infectious agents in the section on
  # diagnostics, which the report may print without the section on the agents.
  diagnostics <- c("includeInfectiousAgentDetectionRateTable",
                   "includeAntibioticResistanceTestRateTable")
  switches <- unique(report_tables)
  for (switch in c(names(medians), diagnostics)) {
    report <- knit_reference_report(
      dataset, params = as.list(stats::setNames(switches == switch,
                                                switches)))
    expect_null(report$message)
    text <- paste(visible_lines(report), collapse = "\n")
    expect_identical(
      grepl("For benchmarking at unit level, the departmental median", text,
            fixed = TRUE),
      switch %in% names(medians), info = switch)
    expect_identical(
      grepl("nosocomial infections, their causative infectious agents,", text,
            fixed = TRUE),
      switch %in% diagnostics, info = switch)
  }
})

test_that("the report of a class or range needs none of the tables its dataset leaves out, and names none", {
  report <- knit_reference_report(fixture_class_edition(),
                                  preset = "class-range-edition")
  expect_null(report$message)
  expect_identical(knitted_tables(report), class_report_tables)
  lines <- visible_lines(report)
  introduction <- lines[seq(match("## Introduction", lines) + 1L,
                            match("## Methodology", lines) - 1L)]
  expect_length(grep("infectious agent|[Ss]urgical", introduction), 0L)
  expect_match(introduction, paste(
    "Rates in this report use different denominators depending on the metric.",
    density_sentences[[3L]],
    denominator_sentences[["tbl-risk-density-rates"]],
    "Where a formula stands beneath a table, it gives the exact denominator."),
    all = FALSE, fixed = TRUE)
})

test_that("a table without data prints its sentence, not the sentence's markup", {
  # knitr sets what a chunk writes as code, each line behind "## ", unless the
  # chunk prints it as it stands.
  report <- knit_reference_report(
    fixture_class_edition(), preset = "class-range-edition",
    params = list(includeOrganismResistanceRateTable = TRUE,
                  includeSurgicalProcedureRateTable = TRUE,
                  includeSsiRateTable = TRUE))
  expect_null(report$message)
  expect_no_match(report$text, "\n## [^[:alnum:]]")
  expect_no_match(report$text, "\n## No ")
  for (sentence in c(
    "No organism-specific resistance data available for these report settings.",
    "No surgical procedure data available for this report.",
    "No surgical site infection data available for these report settings.")) {
    expect_match(report$text, paste0("\n", sentence, "\n"), fixed = TRUE)
  }
})
