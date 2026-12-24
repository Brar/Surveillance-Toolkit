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

# The value the marked figures take, which finds their cells again wherever
# the table prints the row.
marked_value <- 77.7

# Every second standing figure as the engine stores it from few departments.
with_few_departments <- function(table, standing, name) {
  marked <- standing[c(TRUE, FALSE)]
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
  tbl <- render_pooled_figure(report, ci, case, spec, with_few_departments)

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
  for (case in pooled_figure_cases()) {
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
  for (case in tested_share_cases()) {
    test_that(
      paste("a tested share from few departments says so:", ci, case$label), {
        expect_few_departments_notes("Reference-Report", ci, case,
                                     case$figures[[1L]])
      })
  }
}
