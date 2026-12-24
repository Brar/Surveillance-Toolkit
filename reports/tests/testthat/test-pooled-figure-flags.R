# The engine stores beside every pooled figure of a reference whether its data
# are sparse and whether its interval rests on few degrees of freedom
# (API-DESIGN.md §13.1.2). Every table says so on the rows it flags, and on no
# other: a figure that prints beside others with a note reads as certain
# without one. A share is sparse in its denominator and every other figure in
# its events, and the note says which.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# The value the flagged figures take, which finds their rows again wherever
# the table prints them.
flagged_value <- 77.7

# Every second standing figure flagged with `flag`, with limits of its own.
# The rows alternate within the shares and within the other figures, so that a
# table of both flags some of each.
with_flag <- function(flag, spec) {
  function(table, standing, name) {
    is_share <- pooled_share_rows(table, spec)[standing]
    flagged <- c(standing[is_share][c(TRUE, FALSE)],
                 standing[!is_share][c(TRUE, FALSE)])
    flagged <- flagged[!is.na(flagged)]
    table[[name(flag)]] <- seq_len(nrow(table)) %in% flagged
    table[[name("pooled")]][flagged] <- flagged_value
    if (length(spec$interval) == 0L) {
      # A mean, which the engine stores without an interval and says so.
      table[[name("no_interval")]][standing] <- TRUE
    } else {
      table[[name("ci_lower")]][standing] <- 14
      table[[name("ci_upper")]][standing] <- 97
    }
    table
  }
}

# The notes on uncertainty that a rendered table holds in its cells, with
# their rows; every flag but the one under test is off.
uncertainty_notes <- function(tbl, pattern) {
  notes <- tbl$`_footnotes`[tbl$`_footnotes`$locname == "data", ]
  notes <- notes[notes$colname != header_en$followed_up, ]
  notes <- notes[grepl(pattern, as.character(notes$footnotes)), ]
  data.frame(row = as.integer(notes$rownum),
             text = as.character(notes$footnotes))
}

flagged_rows <- function(tbl, figure) {
  cells <- gt::extract_cells(tbl, columns = figure$column, output = "html")
  which(startsWith(cells, format(flagged_value)))
}

# The two settings that print one kind of interval alone, so that a table which
# asks for the wrong kind shows.
for (figure in printed_pooled_figures()) {
  for (ci in c("pooled", "quartiles")) {
    test_that(paste("a sparse figure says so:", ci, figure$name), {
      tbl <- render_pooled_figure(figure, ci,
                                  with_flag("sparse_data", figure$spec))
      rows <- flagged_rows(tbl, figure)
      expect_gt(length(rows), 0L)
      notes <- uncertainty_notes(tbl, "fewer than 16 independent")
      expect_identical(sort(notes$row), rows)
      shares <- !isFALSE(figure$spec$share)
      others <- !isTRUE(figure$spec$share)
      in_denominator <- grepl("in the denominator", notes$text, fixed = TRUE)
      expect_identical(any(in_denominator), shares)
      expect_identical(any(!in_denominator), others)
      # The note points at an interval only where one prints.
      long <- figure$interval && ci == "pooled"
      expect_identical(
        unique(grepl("confidence interval shows", notes$text, fixed = TRUE)),
        long)
    })
  }

  test_that(paste("an interval on few degrees of freedom says so:",
                  figure$name), {
    flag <- with_flag("df_low", figure$spec)
    pattern <- "fewer than 8 degrees of freedom"
    tbl <- render_pooled_figure(figure, "pooled", flag)
    rows <- flagged_rows(tbl, figure)
    expect_gt(length(rows), 0L)
    expect_identical(sort(uncertainty_notes(tbl, pattern)$row),
                     if (figure$interval) rows else integer(0))
    tbl <- render_pooled_figure(figure, "quartiles", flag)
    expect_identical(nrow(uncertainty_notes(tbl, pattern)), 0L)
  })
}
