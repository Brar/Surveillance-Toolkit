# The reference's pooled figures that the reports' tables print, for the tests
# that hold one rule over all of them: each table's slot in a dataset, the
# label of its chunk, and its figures. A figure names
#
# * the variable that the built table prints it under in each report,
# * the prefix or suffix of its columns in the dataset (`tested_pooled`,
#   `pooled_share`) and, in a slot that holds two measures in rows of their
#   own, the `measure` of its rows,
# * whether the measure can have an interval at all, and
# * which of its rows are shares, as `whole_percent_rows()` takes the word:
#   `TRUE`, `FALSE`, or a function of the slot's table that answers one value
#   per row.

pooled_figure <- function(reference, partner = reference, prefix = "",
                          suffix = "", interval = TRUE, share = FALSE,
                          measure = NULL) {
  list(reference = reference, partner = partner, prefix = prefix,
       suffix = suffix, interval = interval, share = share, measure = measure)
}

# A function and no list, since testthat sources the helpers by name and
# `header_en` stands in a later one.
pooled_figure_cases <- function() {
  pooled <- header_en$pooled
  list(
    list(slot = "incidence_density_rate_table",
         label = "tbl-incidence-density-rates",
         figures = list(pooled_figure(pooled))),
    list(slot = "dev_ass_incidence_density_rate_table",
         label = "tbl-device-associated-incidence-density-rates",
         figures = list(pooled_figure(pooled))),
    list(slot = "usage_density_rate_table",
         label = "tbl-risk-density-rates",
         figures = list(pooled_figure(
           pooled, share = \(table) table$factor %in% "access_share"))),
    list(slot = "patients_exposed_table",
         label = "tbl-patients-exposed",
         figures = list(
           pooled_figure("pooled_exp", share = TRUE,
                         measure = "patients_exposed"),
           pooled_figure("pooled_days", interval = FALSE,
                         measure = "mean_days"))),
    list(slot = "antibiotic_utilization_table",
         label = "tbl-antibiotic-utilization",
         figures = list(
           pooled_figure(pooled),
           pooled_figure("share_pooled", suffix = "_share", share = TRUE))),
    list(slot = "surgery_rate_table",
         label = "tbl-surgical-procedure-rates",
         figures = list(
           pooled_figure("pooled", "pooled_ref", suffix = "_share",
                         share = TRUE),
           pooled_figure("pooled_operations", "pooled_ref_operations",
                         suffix = "_operations", interval = FALSE))),
    list(slot = "ssi_rate_table",
         label = "tbl-ssi-rate-per-100-procedures",
         figures = list(pooled_figure(header_en$rate, "pooled_ref"))),
    list(slot = "infectious_agent_detection_rate_per_inf_type_table",
         label = "tbl-infectious-agent-detection-rate",
         figures = list(pooled_figure(pooled, share = TRUE))),
    list(slot = "infectious_agent_detection_rate_per_agent_table",
         label = "tbl-agent-per-infection-rate",
         figures = list(pooled_figure(
           pooled, share = \(table) table$level != 0))),
    list(slot = "abr_infection_rate_table",
         label = "tbl-abr-infection-rate",
         figures = list(pooled_figure(pooled))),
    list(slot = "infectious_agent_resistance_rate_table",
         label = "tbl-organism-resistance-rate",
         figures = list(pooled_figure(pooled, share = TRUE))),
    list(slot = "resistance_test_rate_table",
         label = "tbl-resistance-test-rate",
         figures = list(pooled_figure(pooled, share = TRUE))),
    list(slot = "secondary_bsi_rate_table",
         label = "tbl-secondary-bsi-rates",
         figures = list(pooled_figure(pooled, share = TRUE))))
}

# The tested share stands in the Reference Report's two tables alone; the
# Partner Report prints the department's own.
tested_share_cases <- function() {
  tested <- list(pooled_figure(header_en$tested, prefix = "tested_",
                               share = TRUE))
  list(
    list(slot = "infectious_agent_detection_rate_per_inf_type_table",
         label = "tbl-infectious-agent-detection-rate", figures = tested),
    list(slot = "infectious_agent_resistance_rate_table",
         label = "tbl-organism-resistance-rate", figures = tested))
}

# One table of one report over the unwithheld base of the withheld fixtures,
# its slot rewritten by `rewrite`, a function of
#
# * the slot's table, in which no figure of the reference keeps a flag,
# * the rows in which the figure `spec` stands, and
# * a function that gives the figure's column of a name.
render_pooled_figure <- function(report, ci, case, spec, rewrite) {
  partner <- identical(report, "Partner-Report")
  side <- if (partner) "_ref" else ""
  base <- withheld_base()
  data <- if (identical(case$slot, "ssi_rate_table")) {
    list(ssi_rate_table = if (partner) fixture_ssi_rate_benchmark()
                          else fixture_ssi_rate_reference())
  } else if (partner) {
    c(base$benchmark[case$slot], list(dataset_names = c("own", "ref")))
  } else {
    structure(base$ref[case$slot],
              class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
  }
  table <- data[[case$slot]]
  flags <- grep(paste0("(no_interval|few_departments|sparse_data|df_low|",
                       "few_patients).*", side, "$"), names(table),
                value = TRUE)
  table[flags] <- FALSE
  name <- function(column) paste0(spec$prefix, column, spec$suffix, side)
  standing <- !is.na(table[[name("pooled")]])
  if (!is.null(spec$measure)) {
    standing <- standing & as.character(table$measure) == spec$measure
  }
  data[[case$slot]] <- rewrite(table, which(standing), name)
  render_case(report, ci, if (partner) "benchmark_data" else "reference_data",
              data, case$label)
}
