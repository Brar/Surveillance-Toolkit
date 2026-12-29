# What the quartile cells of both reports' tables print: each quartile with the
# limits of its own interval, and under a first quartile of 0 how many of the
# departments recorded nothing, on that row and on no other.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# Each quartile with its two limits, no two of them alike.
quartile_values <- list(q1 = c(20, 11, 29), q2 = c(50, 41, 59),
                        q3 = c(80, 71, 89))

# These values on every row in which the figure stands, with closed intervals.
with_quartiles <- function(table, standing, name) {
  for (quartile in names(quartile_values)) {
    part <- function(suffix) name(paste0(quartile, suffix))
    values <- quartile_values[[quartile]]
    table[[part("")]][standing] <- values[[1]]
    table[[part("_ci_lower")]][standing] <- values[[2]]
    table[[part("_ci_upper")]][standing] <- values[[3]]
    table[[part("_ci_lower_open")]][standing] <- FALSE
    table[[part("_ci_upper_open")]][standing] <- FALSE
  }
  table[[name("q1_zero_note")]] <- rep(FALSE, nrow(table))
  table
}

numbers_of <- function(cell) {
  as.numeric(regmatches(cell, gregexpr("[0-9]+(\\.[0-9]+)?", cell))[[1]])
}

quartile_cells <- function(tbl, column) {
  as.character(gt::extract_cells(tbl, columns = column, output = "html"))
}

for (figure in printed_pooled_figures()) {
  columns <- printed_quartiles(figure)
  if (is.null(columns)) next

  test_that(paste("each quartile prints its own interval:", figure$name), {
    tbl <- render_pooled_figure(figure, "quartiles", with_quartiles)
    standing <- list()
    for (quartile in names(columns)) {
      cells <- quartile_cells(tbl, columns[[quartile]])
      values <- quartile_values[[quartile]]
      rows <- which(vapply(cells, function(cell) {
        values[[1]] %in% numbers_of(cell)[1]
      }, logical(1)))
      expect_gt(length(rows), 0L)
      for (cell in cells[rows]) {
        expect_identical(numbers_of(cell), values, info = quartile)
      }
      standing[[quartile]] <- rows
    }
    expect_length(unique(unname(lapply(standing, unname))), 1L)
  })

  # A patient operated on had at least one operation, so no quartile is 0 there.
  if (figure$spec$suffix == "_operations") next

  # The first and the last row, since a table may hold a column that the row's
  # number could be taken from.
  for (which_row in c("first", "last")) {
    test_that(paste("a first quartile of 0 says why, on the", which_row,
                    "row:", figure$name), {
      tbl <- render_pooled_figure(
        figure, "quartiles", function(table, standing, name) {
          table <- with_quartiles(table, standing, name)
          row <- if (which_row == "first") standing[[1]] else
            standing[[length(standing)]]
          table[[name("q1")]][row] <- 0
          table[[name("q1_ci_lower")]][row] <- 0
          table[[name("q1_zero_note")]][row] <- TRUE
          table[[name("zero_departments")]][row] <- 10L
          table[[name("entering_departments")]][row] <- 16L
          table
        })
      notes <- tbl$`_footnotes`[tbl$`_footnotes`$locname == "data", ]
      notes <- notes[grepl("None recorded in", as.character(notes$footnotes),
                           fixed = TRUE), ]
      expect_identical(as.character(notes$footnotes),
                       "None recorded in 10 of 16 departments.")
      expect_identical(as.character(notes$colname), columns[["q1"]])
      first <- vapply(quartile_cells(tbl, columns[["q1"]]), function(cell) {
        numbers_of(cell)[1]
      }, numeric(1), USE.NAMES = FALSE)
      expect_identical(as.integer(notes$rownum), which(first %in% 0))
    })
  }
}
