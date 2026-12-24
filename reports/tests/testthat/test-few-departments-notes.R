# A pooled figure to which fewer than 5 departments contribute has no
# confidence interval, whatever its data would allow, and the engine marks it
# with `few_departments` beside `no_interval` and `sparse_data`
# (API-DESIGN.md §13.1.2 and §13.1.4, item 2). Every table that prints pooled
# figures says so under the figure and prints no other note on its
# uncertainty there: the sparse-data flag stands for the number of the
# departments then, not for the figure's counts, and a text that points at the
# figure's interval would point at nothing.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

few_departments_long <- paste(
  "Fewer than 5 departments contribute to this figure, so it is given",
  "without a confidence interval.")
few_departments_short <- "Fewer than 5 departments contribute to this figure."

# The pooled figures of every table: the prefix or suffix its columns carry in
# the dataset, the variable the built table prints it under in each report,
# and whether the measure can have an interval at all.
figure <- function(reference, partner = reference, prefix = "", suffix = "",
                   interval = TRUE) {
  list(reference = reference, partner = partner, prefix = prefix,
       suffix = suffix, interval = interval)
}
pooled <- header_en$pooled
few_departments_cases <- list(
  list(slot = "incidence_density_rate_table",
       label = "tbl-incidence-density-rates", figures = list(figure(pooled))),
  list(slot = "dev_ass_incidence_density_rate_table",
       label = "tbl-device-associated-incidence-density-rates",
       figures = list(figure(pooled))),
  list(slot = "usage_density_rate_table",
       label = "tbl-risk-density-rates", figures = list(figure(pooled))),
  list(slot = "patients_exposed_table",
       label = "tbl-patients-exposed",
       figures = list(
         c(figure("pooled_exp"), measure = "patients_exposed"),
         c(figure("pooled_days", interval = FALSE), measure = "mean_days"))),
  list(slot = "antibiotic_utilization_table",
       label = "tbl-antibiotic-utilization", figures = list(figure(pooled))),
  list(slot = "surgery_rate_table",
       label = "tbl-surgical-procedure-rates",
       figures = list(
         figure("pooled", "pooled_ref", suffix = "_share"),
         figure("pooled_operations", "pooled_ref_operations",
                suffix = "_operations", interval = FALSE))),
  list(slot = "ssi_rate_table",
       label = "tbl-ssi-rate-per-100-procedures",
       figures = list(figure(header_en$rate, "pooled_ref"))),
  list(slot = "infectious_agent_detection_rate_per_inf_type_table",
       label = "tbl-infectious-agent-detection-rate",
       figures = list(figure(pooled))),
  list(slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate", figures = list(figure(pooled))),
  list(slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate", figures = list(figure(pooled))),
  list(slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate", figures = list(figure(pooled))),
  list(slot = "resistance_test_rate_table",
       label = "tbl-resistance-test-rate", figures = list(figure(pooled))),
  list(slot = "secondary_bsi_rate_table",
       label = "tbl-secondary-bsi-rates", figures = list(figure(pooled))))

# The tested share stands in the Reference Report's two tables alone; the
# Partner Report prints the department's own.
tested_cases <- list(
  list(slot = "infectious_agent_detection_rate_per_inf_type_table",
       label = "tbl-infectious-agent-detection-rate",
       figures = list(figure(header_en$tested, prefix = "tested_"))),
  list(slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate",
       figures = list(figure(header_en$tested, prefix = "tested_"))))

# The value the marked figures take, which finds their cells again wherever
# the table prints the row.
marked_value <- 77.7

# The table with every second standing value of one pooled figure as the engine
# stores it from few departments, and with no flag on any other.
with_few_departments <- function(table, spec, side) {
  name <- function(column) paste0(spec$prefix, column, spec$suffix, side)
  flags <- grep(paste0("(no_interval|few_departments|sparse_data|df_low|",
                       "few_patients).*", side, "$"), names(table),
                value = TRUE)
  table[flags] <- FALSE
  standing <- !is.na(table[[name("pooled")]])
  if (!is.null(spec$measure)) {
    standing <- standing & as.character(table$measure) == spec$measure
  }
  marked <- which(standing)[c(TRUE, FALSE)]
  is_marked <- seq_len(nrow(table)) %in% marked
  table[[name("few_departments")]] <- is_marked
  table[[name("no_interval")]] <- is_marked
  table[[name("sparse_data")]] <- is_marked
  table[[name("pooled")]][marked] <- marked_value
  for (bound in name(c("ci_lower", "ci_upper"))) {
    table[[bound]][marked] <- NA_real_
  }
  table
}

expect_few_departments_notes <- function(report, ci, case, spec) {
  partner <- identical(report, "Partner-Report")
  side <- if (partner) "_ref" else ""
  base <- withheld_base()
  ssi <- identical(case$slot, "ssi_rate_table")
  data <- if (ssi) {
    list(ssi_rate_table = if (partner) fixture_ssi_rate_benchmark()
                          else fixture_ssi_rate_reference())
  } else if (partner) {
    c(base$benchmark[case$slot], list(dataset_names = c("own", "ref")))
  } else {
    structure(base$ref[case$slot],
              class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
  }
  data[[case$slot]] <- with_few_departments(data[[case$slot]], spec, side)
  tbl <- render_case(report, ci,
                     if (partner) "benchmark_data" else "reference_data",
                     data, case$label)

  info <- paste(report, ci, case$label, spec$prefix, spec$suffix)
  column <- if (partner) spec$partner else spec$reference
  cells <- gt::extract_cells(tbl, columns = column, output = "html")
  marked <- which(startsWith(cells, format(marked_value)))
  expect_gt(length(marked), 0L)
  notes <- cell_footnotes(tbl, column)
  long <- spec$interval && ci %in% c("all", "pooled")
  text <- if (long) few_departments_long else few_departments_short
  expect_identical(sort(as.integer(names(notes)[notes == text])), marked,
                   info = info)
  data_notes <- tbl$`_footnotes`[tbl$`_footnotes`$locname == "data", ]
  uncertainty <- grepl(
    "independent|cannot be estimated|degrees of freedom",
    as.character(data_notes$footnotes)) & data_notes$rownum %in% marked
  # Other figures of the row keep notes of their own: the department's in the
  # Partner Report, where only the reference's column answers, and the share
  # followed up for a secondary bloodstream infection in the Reference Report.
  uncertainty <- uncertainty &
    if (partner) data_notes$colname == column
    else data_notes$colname != header_en$followed_up
  expect_false(any(uncertainty), info = info)
  expect_identical(engine_workings_shown(tbl), character(0), info = info)
}

for (ci in c("all", "none")) {
  for (case in few_departments_cases) {
    for (spec in case$figures) {
      for (report in c("Reference-Report", "Partner-Report")) {
        test_that(
          paste("a pooled figure from few departments says so:", report, ci,
                case$label, spec$suffix, spec$measure), {
            expect_few_departments_notes(report, ci, case, spec)
          })
      }
    }
  }
  for (case in tested_cases) {
    test_that(
      paste("a tested share from few departments says so:", ci, case$label), {
        expect_few_departments_notes("Reference-Report", ci, case,
                                     case$figures[[1L]])
      })
  }
}
