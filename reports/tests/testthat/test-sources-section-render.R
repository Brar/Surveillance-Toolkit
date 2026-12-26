# The closing "Sources and Attributions" section as the whole render shows
# it: the section's halves follow the tables that use their sources, the
# section's heading leaves only where neither half prints, and the methods
# text on the patient population names only the case-mix figures that print.
# The chunk's own gates are proven in test-sources-attributions.R; these runs
# drive the reports' full knit, so what is proven here is the wiring: the
# flags each report's setup computes from its tables and parameters, the
# headings standing and falling with them, and the cover's third-party note
# leaving with the section it names. A withheld table or figure counts
# as not printing, which only a marked dataset can show.

# One string of the whole knitted text, whitespace collapsed, as
# `helper-report-render.R` gives it for text assertions.

full_text <- function(dataset, params = list()) {
  report <- knit_reference_report(dataset, preset = "full", params = params)
  expect_null(report$message)
  collapse_ws(report$text)
}

agent_slot_names <- c("infectious_agent_detection_rate_per_agent_table",
                      "abr_infection_rate_table",
                      "infectious_agent_resistance_rate_table")

test_that("a full edition prints the section's two halves whole", {
  # A control pin: with every table printed, the section's two halves and
  # the cover's third-party note all stand, which is what the tests beside
  # it take away one by one.
  text <- full_text(withheld_base()$ref)
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_match(text, "### Sources of the Infectious-Agent Classification",
               fixed = TRUE)
  expect_match(text, "### Sources of the Antibiotic Classification",
               fixed = TRUE)
  expect_match(text, "MycoBank", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
  # The knit harness stands each gt table as its caption and a row count, so
  # the source note's own words are asserted at the table-chunk level in
  # test-sources-attributions.R; what the whole knit can show is that the
  # cover's note points at the section whenever the section stands.
  expect_match(
    text,
    "Third-party content is reproduced under its own terms, listed under Sources and Attributions.",
    fixed = TRUE)
})

test_that("agent tables withheld whole take the infectious-agent half with them", {
  dataset <- withheld_marked_reference(
    withheld_base(), lapply(agent_slot_names, function(slot) {
      list(table = slot)
    }))
  text <- full_text(dataset)
  expect_no_match(text, "### Sources of the Infectious-Agent Classification",
                  fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "ECDC HAI-Net ICU protocol", fixed = TRUE)
  # The other half is untouched, and so is the section heading.
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_match(text, "### Sources of the Antibiotic Classification",
               fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
})

test_that("a report with none of the sources' tables printed leaves the section out", {
  text <- full_text(withheld_base()$ref, params = list(
    includeAgentPerInfectionRateTable = FALSE,
    includeResistantPathogenInfectionRateTable = FALSE,
    includeOrganismResistanceRateTable = FALSE,
    includeRiskDensityRateTable = FALSE,
    includeAntibioticUtilisationTable = FALSE))
  # The cover's licence sentence names the licence and the non-commercial
  # condition, and the risk section's own text names the AWaRe categories in
  # words; neither points at the section, so both stand always. The cover's
  # third-party note is the one sentence that names the section, and it leaves
  # with it, so nothing on the cover or in the body still refers to it.
  expect_no_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_no_match(
    text,
    "Third-party content is reproduced under its own terms, listed under Sources and Attributions.",
    fixed = TRUE)
  expect_no_match(text, "### Sources of the Infectious-Agent Classification",
                  fixed = TRUE)
  expect_no_match(text, "### Sources of the Antibiotic Classification",
                  fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "WHO AWaRe classification of antibiotics",
                  fixed = TRUE)
})

test_that("the Partner Report leaves a half out with its switches off", {
  off <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(
      includeAgentPerInfectionRateTable = FALSE,
      includeResistantPathogenInfectionRateTable = FALSE,
      includeOrganismResistanceRateTable = FALSE)))
  expect_null(off$message)
  text <- collapse_ws(off$text)
  expect_no_match(text, "### Sources of the Infectious-Agent Classification",
                  fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  # The antibiotic half follows its own switches, untouched.
  expect_match(text, "### Sources of the Antibiotic Classification",
               fixed = TRUE)
})

# ── The entries that follow one table ────────────────────────────

test_that("the ATC entry follows the utilization table alone", {
  # Swapping `show_atc_source` and `show_access_share_sources` in the section
  # must not survive the suite: the ATC index names the utilization table's
  # grouping, so it leaves when that table's switch is off alone, while the
  # AWaRe classification and the two Access share targets stand.
  text <- full_text(withheld_base()$ref, params = list(
    includeAntibioticUtilisationTable = FALSE))
  expect_no_match(text, "WHO ATC/DDD index", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
  expect_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_match(text, "resolution 79/2", fixed = TRUE)
})

test_that("the Access share entries follow the risk table alone", {
  text <- full_text(withheld_base()$ref, params = list(
    includeRiskDensityRateTable = FALSE))
  expect_no_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_no_match(text, "resolution 79/2", fixed = TRUE)
  expect_match(text, "WHO ATC/DDD index", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
})

# ── The Partner Report's own gates ───────────────────────────────

test_that("the Partner Report leaves the antibiotic half out with its switches off", {
  off <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(
      includeRiskDensityRateTable = FALSE,
      includeAntibioticUtilisationTable = FALSE)))
  expect_null(off$message)
  text <- collapse_ws(off$text)
  expect_no_match(text, "### Sources of the Antibiotic Classification",
                  fixed = TRUE)
  expect_no_match(text, "WHO AWaRe classification of antibiotics",
                  fixed = TRUE)
  expect_no_match(text, "WHO ATC/DDD index", fixed = TRUE)
  # The infectious-agent half follows its own switches, untouched, and the
  # section heading stands on it.
  expect_match(text, "### Sources of the Infectious-Agent Classification",
               fixed = TRUE)
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
})

test_that("the Partner Report leaves the section out with both halves off", {
  off <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(
      includeAgentPerInfectionRateTable = FALSE,
      includeResistantPathogenInfectionRateTable = FALSE,
      includeOrganismResistanceRateTable = FALSE,
      includeRiskDensityRateTable = FALSE,
      includeAntibioticUtilisationTable = FALSE)))
  expect_null(off$message)
  text <- collapse_ws(off$text)
  expect_no_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "WHO AWaRe classification of antibiotics",
                  fixed = TRUE)
})

# ── The methods sentence on the case-mix figures ─────────────────

test_that("the patient-population sentence names the figures that print", {
  both <- full_text(withheld_base()$ref)
  expect_match(both, "The figures show the distribution as a density curve",
               fixed = TRUE)
  # One figure withheld: the sentence names the other alone, and the withheld
  # one leaves it entirely.
  bw_held <- full_text(withheld_marked_reference(
    withheld_base(), list(list(table = "birth_weight_figure",
                              part = "density"))))
  expect_match(bw_held, "The gestational-age figure shows the distribution",
               fixed = TRUE)
  expect_no_match(bw_held, "The figures show the distribution", fixed = TRUE)
  expect_no_match(bw_held, "The birth-weight figure shows the distribution",
                  fixed = TRUE)
  ga_held <- full_text(withheld_marked_reference(
    withheld_base(), list(list(table = "gestational_age_figure",
                              part = "density"))))
  expect_match(ga_held, "The birth-weight figure shows the distribution",
               fixed = TRUE)
  expect_no_match(ga_held, "The gestational-age figure shows the distribution",
                  fixed = TRUE)
})

test_that("the patient-population sentence leaves with neither figure", {
  text <- full_text(withheld_base()$ref, params = list(
    includeBirthWeightFigure = FALSE, includeGestationalAgeFigure = FALSE))
  expect_no_match(text, "show the distribution as a density curve",
                  fixed = TRUE)
  # The rest of the methods text stands.
  expect_match(text, "primary case-mix descriptors in neonatal surveillance",
               fixed = TRUE)
})

test_that("the Partner patient-population sentence names the figures that print", {
  # The Partner Report never withholds its own figures, so its switches
  # decide the sentence alone.
  one <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(includeGestationalAgeFigure = FALSE)))
  expect_null(one$message)
  text <- collapse_ws(one$text)
  expect_match(text, "The birth-weight figure shows the distribution",
               fixed = TRUE)
  expect_no_match(text, "The figures show the distribution", fixed = TRUE)
  expect_no_match(text, "The gestational-age figure shows the distribution",
                  fixed = TRUE)
  none <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(
      includeBirthWeightFigure = FALSE, includeGestationalAgeFigure = FALSE)))
  expect_null(none$message)
  text <- collapse_ws(none$text)
  expect_no_match(text, "show the distribution as a density curve",
                  fixed = TRUE)
  expect_match(text, "primary case-mix descriptors in neonatal surveillance",
               fixed = TRUE)
})
