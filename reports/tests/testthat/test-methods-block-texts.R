# The shared methods block states, in both reports: what the reports of the
# birth-weight classes and gestational-age ranges keep private and what the
# edition accepts of a read-back of them, the price of comparing a department
# with patients like its own, the classes that hold no reference of their own,
# the floor of five departments under which no report appears, that the rates
# are crude and the NeoIPC Core Protocol's stratified comparison and
# standardized infection rate are not yet implemented, how a figure whose
# uncertainty cannot be estimated prints, the records taken from the German
# forms as they stand, and — for the tables — what each rate counts, over
# what, and per how many: the incidence-density, device-associated,
# secondary-BSI, risk-density, antibiotic, SSI and exposed-patients texts.
# Every text stands in `reports/common.yaml` under `methods:`; these tests
# pin each text's full wording in the shared resources and, per report, that
# the methods files knit print it entire.

collapse_ws <- function(x) {
  gsub("[[:space:]]+", " ", paste(x, collapse = " "))
}

# The methods files print their text through inline R over what the setup
# left in the environment; knitting the file's own line reads what a render
# prints.
methods_text <- function(report, file) {
  src <- paste0(readLines(report_path(report, "content", file), warn = FALSE),
                collapse = "\n")
  knitr::knit(text = src, quiet = TRUE)
}

methods_files <- c("Partner-Report", "Reference-Report")

# The decided wording of each text, held once here; the resources hold it
# under `methods:`, and each report's methods file prints it entire.
expected_texts <- list(
  crude_rates = paste(
    "The rates of this edition are crude: they carry no adjustment for the",
    "differences in case mix between the departments they compare. The",
    "NeoIPC Core Protocol's stratified comparison and its standardized",
    "infection rate (version 1.2, pp. 43 and 46) are not yet implemented."),
  class_reports_protection = paste(
    "The reports of the birth-weight classes and gestational-age ranges,",
    "the overall report among them, keep a guarantee: no reader, a",
    "participating department included with its own figures subtracted, can",
    "work out from the edition's reports together a single department's",
    "events, days, or patients in a class or range, or attribute a row's",
    "events there to one department. Two limits belong to the edition:",
    "where only two departments contribute to a span of birth weights or",
    "gestational ages, either can work out from the case-mix figures how",
    "many of the other's infants fall in each bin of it, and where one",
    "alone contributes, anyone can work out how many of its infants do. In",
    "neither case can a reader tell, from the reports alone, which",
    "department it is. The overall report protects only how its own rows",
    "divide among the classes and ranges: the SSI rate's minimum cell",
    "aside, it prints its rows in every case, a row that every report of a",
    "division withholds included, flagged where the figure is small."),
  class_reports_read_back = paste(
    "Where only one or two departments contribute to a case-mix chart, the",
    "overall report's charts give that chart's counts per bin back, and a",
    "report of a range gives its patient records back as the overall sum.",
    "The edition accepts this, because no chart singles out the individual",
    "infant closer than its bin."),
  class_reference_price = paste(
    "Comparing a department with patients like its own comes at a price in",
    "statistical power: with fewer departments and patients, its intervals",
    "widen, more quartiles fail the display test, and more rows carry a",
    "flag or are withheld."),
  classes_without_report = paste(
    "The protocol's birth-weight classes below 500 g and of 1500 g or more",
    "hold too few patients for a reference of their own, so no report is",
    "published for them. A department in one of these classes compares",
    "with the overall reference."),
  report_floor_departments = paste(
    "No Reference Report is published unless at least five actively",
    "participating departments contribute patient records with a stay",
    "ending in the period to what it covers; where a report is not",
    "published, its reference dataset is not uploaded either."),
  no_interval_rule = paste(
    "Where the uncertainty of a figure cannot be estimated from the data,",
    "the figure prints without a confidence interval and its row carries a",
    "note that says so. Where a table prints no interval, the flags on",
    "small counts call the figure uncertain without reference to an",
    "interval."),
  surgical_procedures = paste(
    "The table gives the share of patients with at least one surgical",
    "procedure of the group and the operations per patient operated on, by",
    "procedure group."),
  german_form_records = paste(
    "The reports count the records from the German forms as they stand: the",
    "departments were not asked to check what they had recorded on forms",
    "whose texts were partly wrong, among them help texts for the days with",
    "a central or a peripheral venous catheter that did not say at least 12",
    "hours per day, and an admission date labelled \"Registrierungsdatum\",",
    "registration date."),
  incidence_density = paste(
    "Incidence density rates count the episodes of the infection type of",
    "the row per 1000 patient-days, allowing comparison between departments",
    "with different patient volumes and lengths of stay. The primary",
    "sepsis/BSI category includes both clinical sepsis and",
    "laboratory-confirmed bloodstream infections."),
  device_associated = paste(
    "Device-associated infections are defined by a time-based association",
    "according to the NeoIPC Core Protocol: an infection is associated with",
    "a device if the device was in place on the day of infection (the",
    "infection date) or on the day before, and on that day it was at least",
    "the device's day 3, the day of placement counting as day 1",
    "(version 1.2, p. 20). This represents a",
    "temporal rather than a proven causal relationship. The department",
    "records the association on the infection's form, whose description",
    "states this rule; the protocol's note on device-associated pneumonia,",
    "which also asks for at least 4 calendar days of ventilation, differs",
    "from it only where ventilation lasted exactly 3 calendar days, where a",
    "department that followed the note recorded no association. Version 1.2",
    "states no rule for a gap between days with the device or for a device",
    "replaced by another of the same kind; the protocol's next version",
    "states both, as clarifications of the count. The denominator is",
    "device-days — only days on which the device was present, the device's",
    "first two days included, which cannot carry an associated infection —",
    "and the rate is given per 1000 device-days."),
  secondary_bsi = paste(
    "For each infection type, the table gives, as a percentage, the share",
    "of the infections followed up for a secondary BSI — answered Yes or",
    "No — that answered Yes and recorded a secondary-BSI finding naming an",
    "infectious agent, and, beside it, the share of all infections of the",
    "type that follow-up reached. A secondary bloodstream infection is a",
    "laboratory-confirmed bloodstream infection whose blood specimen was",
    "collected from 3 days before to 13 days after the day of the primary",
    "infection; where an infectious agent was identified at the primary",
    "site, it has to hold a matching one, and where none was — always so",
    "for NEC — any laboratory-confirmed bloodstream infection of that",
    "window counts. Catheter-associated infections are excluded. The",
    "reports count the association the department recorded on the",
    "infection's form, whose help text gives the window alone until",
    "production's migration to the canonical metadata corrects it.",
    "Secondary BSI rates tend to have small event counts, which frequently",
    "leads to quartile suppression."),
  risk_density = paste(
    "Exposure density rates measure the number of days a risk or protective",
    "factor was present per 100 patient-days. A catheter day requires the",
    "catheter to be in place for at least 12 hours on that calendar day. A",
    "stay's days of ventilatory support count as the forms on which its",
    "surveillance-end form was completed define them: at least 12 hours of",
    "the support before production's migration to the canonical metadata",
    "{migration} and more than 12 hours from it. A human milk day requires",
    "that the patient's enteral feeding exclusively consists of human milk",
    "(including donor milk and fortified breast milk). Probiotic days",
    "require an oral probiotic containing Lactobacillus spp. or",
    "Bifidobacterium spp. A kangaroo care day is recorded when the patient",
    "received intensive skin-to-skin contact for at least 2 hours on a",
    "given calendar day. Antibiotic days are counted from the first dose to",
    "the last dose of a therapy inclusive, including days where doses were",
    "skipped, but not days after the last dose. Antibiotic exposure is",
    "recorded per individual substance. For reporting, substance-days are",
    "aggregated into the 2025 WHO AWaRe categories (Access, Watch, Reserve,",
    "and Not classified); the row of each category counts its substance-days",
    "per 100 patient-days, and the Access share gives the Access",
    "substance-days as a percentage of all substance-days, the Not",
    "classified included; combination therapy means a single patient-day",
    "may contribute substance-days to multiple categories."),
  antibiotic_utilization = paste(
    "Antibiotic utilization is reported per individual substance, the",
    "substances grouped by their ATC 4th level. Days of therapy are counted",
    "per {scale} patient-days, and the patients receiving a substance or",
    "group are given as a share of the patients given any antibiotic",
    "(NeoIPC Core Protocol version 1.2, p. 44). Antibiotic days are counted",
    "from the first dose to the last dose of a therapy inclusive. Each",
    "substance is counted separately; a patient receiving two antibiotics",
    "on the same day contributes one day to each substance's tally."),
  ssi_rate = paste(
    "The table gives, per 100 surgical procedures of the row, the surgical",
    "site infections attributed to a surgical procedure the row counts. An",
    "infection is attributed by date to the most recent surgical procedure",
    "whose follow-up window holds it; an infection already present at the",
    "time of surgery leaves the rate together with its procedure, and its",
    "number stands in a column of its own."),
  patients_exposed = paste(
    "For each factor, the table gives the share of all patients with at",
    "least one day of the factor and the mean days of the factor per",
    "patient exposed to it. Exposures are skewed, so a few long ones raise",
    "the mean above the typical exposed patient's days.")
)

# Which methods file prints each text.
methods_printed_in <- list(
  "_methods-patient-population.Rmd" = c(
    "crude_rates", "german_form_records", "class_reports_protection",
    "class_reports_read_back", "class_reference_price",
    "classes_without_report", "report_floor_departments"),
  "_methods.Rmd" = "no_interval_rule",
  "_methods-surgical-procedures.Rmd" = "surgical_procedures",
  "_methods-incidence-density.Rmd" = "incidence_density",
  "_methods-device-associated.Rmd" = "device_associated",
  "_methods-secondary-bsi.Rmd" = "secondary_bsi",
  "_methods-ssi-rate.Rmd" = "ssi_rate",
  "_methods-patients-exposed.Rmd" = "patients_exposed"
)

test_that("the shared resources hold the decided wording of every methods text here", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      for (key in names(expected_texts)) {
        expect_identical(sR$methods[[key]], expected_texts[[key]], info = key)
      }
    })())
  }
})

test_that("both reports print every methods text entire", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      for (file in names(methods_printed_in)) {
        out <- collapse_ws(methods_text(report, file))
        for (key in methods_printed_in[[file]]) {
          expect_match(out, expected_texts[[key]], fixed = TRUE,
                       info = paste(report, file, key))
        }
      }
      # The retired wording of the single rate per 100 patients must not
      # stand beside the two measures.
      surgery <- collapse_ws(
        methods_text(report, "_methods-surgical-procedures.Rmd"))
      expect_no_match(surgery, "calculated per 100 patients", fixed = TRUE)
    })())
  }
})

test_that("both reports' risk-factor methods name the AWaRe classification's 2025 edition", {
  for (report in methods_files) {
    local((function() {
      leaked <- c("sR", "risk_density_methods")
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      setup_definition(report, "risk_density_methods")
      out <- collapse_ws(methods_text(report, "_methods-risk-density.Rmd"))
      expect_match(
        out,
        paste("For reporting, substance-days are aggregated into the 2025",
              "WHO AWaRe categories (Access, Watch, Reserve, and Not",
              "classified); the row of each category counts its",
              "substance-days per 100 patient-days, and the Access share",
              "gives the Access substance-days as a percentage of all",
              "substance-days, the Not classified included; combination",
              "therapy means a single patient-day may contribute",
              "substance-days to multiple categories."),
        fixed = TRUE)
      # The methods name the classification and print nothing more of it:
      # no digital object identifier, no licence terms.
      expect_no_match(out, "10.2471", fixed = TRUE)
      expect_no_match(out, "licen[cs]e|CC BY|ShareAlike|Creative Commons")
    })())
  }
})

test_that("the ventilation-day text names the migration date once the report knows it", {
  for (report in methods_files) {
    local((function() {
      leaked <- c("sR", "params", "risk_density_methods")
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      setup_definition(report, "risk_density_methods")
      out <- collapse_ws(methods_text(report, "_methods-risk-density.Rmd"))
      expect_match(
        out,
        paste("before production's migration to the canonical metadata",
              "and more than 12 hours from it"),
        fixed = TRUE, info = report)
      expect_no_match(out, "{migration}", fixed = TRUE, info = report)
      # A caller that passes the date sees it in the sentence; the harness
      # passes it as the render's front matter would.
      assign("params", modifyList(get("params", envir = globalenv()),
                                  list(metadataMigrationDate = "2027-01-18")),
             envir = globalenv())
      setup_definition(report, "risk_density_methods")
      out_dated <- collapse_ws(methods_text(report, "_methods-risk-density.Rmd"))
      expect_match(
        out_dated,
        paste("before production's migration to the canonical metadata",
              "(on 2027-01-18) and more than 12 hours from it"),
        fixed = TRUE, info = report)
    })())
  }
})

test_that("the methods texts that changed leave their retired wording behind", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      device <- collapse_ws(methods_text(report, "_methods-device-associated.Rmd"))
      expect_no_match(device, "three consecutive days", fixed = TRUE)
      expect_no_match(device, "four calendar days", fixed = TRUE)
      secondary <- collapse_ws(methods_text(report, "_methods-secondary-bsi.Rmd"))
      expect_no_match(secondary, "same organism", fixed = TRUE)
      incidence <- collapse_ws(methods_text(report, "_methods-incidence-density.Rmd"))
      expect_no_match(incidence, "are calculated per", fixed = TRUE)
    })())
  }
})

test_that("touched methods texts write their thousands without a comma", {
  for (report in methods_files) {
    local((function() {
      leaked <- c("sR", "risk_density_methods")
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      setup_definition(report, "risk_density_methods")
      for (file in c("_methods-incidence-density.Rmd",
                     "_methods-device-associated.Rmd",
                     "_methods-secondary-bsi.Rmd",
                     "_methods-risk-density.Rmd",
                     "_methods-ssi-rate.Rmd",
                     "_methods-patients-exposed.Rmd")) {
        out <- collapse_ws(methods_text(report, file))
        expect_no_match(out, "1,000", fixed = TRUE,
                        info = paste(report, file))
      }
    })())
  }
})

test_that("both reports' SSI-rate and exposed-patients tables include their methods texts", {
  for (report in methods_files) {
    for (pair in list(c("_tbl-ssi-rate-per-100-procedures.qmd",
                        "_methods-ssi-rate.Rmd"),
                      c("_tbl-patients-exposed.qmd",
                        "_methods-patients-exposed.Rmd"))) {
      src <- paste(readLines(report_path(report, "tables", pair[[1]]),
                             warn = FALSE), collapse = "\n")
      expect_match(src, ".show(params$includeMethodsTexts)", fixed = TRUE,
                   info = paste(report, pair[[1]]))
      include_pos <- regexpr(paste0("include_localised(\"", pair[[2]], "\")"),
                             src, fixed = TRUE)
      expect_gt(include_pos, 0, label = paste(report, pair[[1]], "include"))
      # The .show() opener starts a fenced div that only .end() closes, and
      # pandoc keeps a div with no matching close swallowing every following
      # block; the closer must therefore stand after the include.
      expect_gt(regexpr(".end()", src, fixed = TRUE), include_pos,
                label = paste(report, pair[[1]], "closer"))
    }
  }
})
