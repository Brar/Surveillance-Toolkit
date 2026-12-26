# A table of either report prints the quartiles of a measure only where one of
# its rows shows one. Without them, the other columns fill the page, and the
# note on the departments behind the table names none that enter quartiles.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# The columns that a reader sees, and the share of the page each takes.
visible_columns <- function(tbl) {
  head <- tbl$`_boxhead`
  shown <- head$type %in% c("default", "stub")
  stats::setNames(
    as.numeric(sub("%$", "", unlist(head$column_width[shown]))),
    head$var[shown])
}

# A table of the dataset without any quartile of a figure's measure, but for
# those of the row `kept`.
without_quartiles <- function(table, figure, name, kept = integer(0)) {
  rows <- rep(TRUE, nrow(table))
  if (!is.null(figure$spec$measure)) {
    rows <- as.character(table$measure) == figure$spec$measure
  }
  rows[kept] <- FALSE
  for (quartile in c("q1", "q2", "q3")) {
    for (part in c("", "_ci_lower", "_ci_upper")) {
      table[[name(paste0(quartile, part))]][rows] <- NA_real_
    }
    for (part in c("_ci_lower_open", "_ci_upper_open")) {
      table[[name(paste0(quartile, part))]][rows] <- FALSE
    }
  }
  table[[name("q1_zero_note")]] <- rep(FALSE, nrow(table))
  table
}

for (figure in printed_pooled_figures()) {
  columns <- printed_quartiles(figure)
  if (is.null(columns)) next

  test_that(paste("the quartiles print where a row shows one:", figure$name), {
    one_row <- visible_columns(render_pooled_figure(
      figure, "all", function(table, standing, name) {
        for (quartile in c("q1", "q2", "q3")) {
          table[[name(quartile)]][standing[[1L]]] <- 50
        }
        without_quartiles(table, figure, name, kept = standing[[1L]])
      }))
    no_row <- visible_columns(render_pooled_figure(
      figure, "all", function(table, standing, name) {
        without_quartiles(table, figure, name)
      }))
    expect_true(all(columns %in% names(one_row)))
    expect_identical(setdiff(names(one_row), names(no_row)), unname(columns))
    # The others take the room that the quartiles leave. The table of infectious
    # agents is wider than its page with them and without.
    expect_gte(sum(no_row), 100 - 1e-6)
  })
}

test_that("the note beneath a table names the departments that enter quartiles
           only where it shows one", {
  base <- withheld_base()
  datasets <- list("Reference-Report" = base$ref,
                   "Partner-Report" = base$benchmark)
  for (case in pooled_figure_cases()) {
    # The table of surgical site infections never prints a quartile.
    if (case$slot == "ssi_rate_table") next
    for (report in names(datasets)) {
      dataset <- datasets[[report]]
      side <- if (report == "Partner-Report") "_ref" else ""
      quartiles <- grep(paste0("^q[1-3]_?(share|operations)?", side, "$"),
                        names(dataset[[case$slot]]), value = TRUE)
      notes <- function(value) {
        for (quartile in quartiles) {
          dataset[[case$slot]][[quartile]] <-
            rep(value, nrow(dataset[[case$slot]]))
        }
        tbl <- render_case(
          report, "none",
          if (report == "Partner-Report") "benchmark_data" else "reference_data",
          dataset, case$label)
        grep("^Pooled: ", source_note_texts(tbl), value = TRUE)
      }
      info <- paste(report, case$slot)
      expect_match(notes(50), "Quartiles: ", fixed = TRUE, info = info)
      expect_no_match(notes(NA_real_), "Quartiles: ", fixed = TRUE, info = info)
      expect_length(notes(NA_real_), 1L)
    }
  }
})

test_that("a table without widths in percent is refused, since it could not fill
           its page", {
  tbl <- gt::gt(data.frame(name = "a", q1 = NA_real_, q2 = NA_real_,
                           q3 = NA_real_))
  expect_error(leave_out_empty_quartiles(tbl, list(), list(c("q1", "q2", "q3"))),
               "width of a column in percent", fixed = TRUE)
})
