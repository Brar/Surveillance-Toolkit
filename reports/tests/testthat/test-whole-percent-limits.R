# The engine stores the limits of a reference's share that it flags as sparse
# in whole percents, rounded outwards (API-DESIGN.md §13.1.4, item 2), and
# every table prints them so: "33.3 (14–57)". A rate over days, a ratio, and
# the total of the infectious agents keep one decimal with the flag too, and
# so does a share without it.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# Every second share and every second other figure flagged as sparse, with
# limits that a dataset stored before the engine rounded them can hold, and
# whole limits in all other rows. The figures tell the four kinds of rows
# apart in the printed cells.
with_sparse_figures <- function(share) {
  function(table, standing, name) {
    is_share <- if (is.function(share)) share(table)
                else rep(share, nrow(table))
    shares <- standing[is_share[standing]]
    others <- standing[!is_share[standing]]
    sparse <- c(shares[c(TRUE, FALSE)], others[c(TRUE, FALSE)])
    table[[name("sparse_data")]] <- seq_len(nrow(table)) %in% sparse
    table[[name("pooled")]][standing] <-
      ifelse(is_share[standing], 33.3, 44.4) + 20 * !(standing %in% sparse)
    table[[name("ci_lower")]][standing] <- ifelse(standing %in% sparse, 14.2, 14)
    table[[name("ci_upper")]][standing] <- ifelse(standing %in% sparse, 56.8, 57)
    table
  }
}

sparse_share <- "33.3 (14\u201357)"
sparse_other <- "44.4 (14.2\u201356.8)"
other_rows <- c("53.3 (14.0\u201357.0)", "64.4 (14.0\u201357.0)")

expect_whole_percents <- function(report, case, spec) {
  partner <- identical(report, "Partner-Report")
  tbl <- render_pooled_figure(report, "all", case, spec,
                              with_sparse_figures(spec$share))
  column <- if (partner) spec$partner else spec$reference
  cells <- gt::extract_cells(tbl, columns = column, output = "html")
  cells <- gsub("[[:space:]]+|<br>", " ", cells)
  info <- paste(report, case$label, spec$prefix, spec$suffix)
  shares <- !isFALSE(spec$share)
  others <- !isTRUE(spec$share)
  expect_identical(sparse_share %in% cells, shares, info = info)
  expect_identical(sparse_other %in% cells, others, info = info)
  # Beside the rows without a flag, only rows without a figure stand in the
  # column.
  expect_identical(
    setdiff(cells, c(sparse_share, sparse_other, other_rows, "\u2014", NA)),
    character(0), info = info)
}

for (case in pooled_figure_cases()) {
  for (spec in Filter(\(spec) spec$interval, case$figures)) {
    for (report in c("Reference-Report", "Partner-Report")) {
      test_that(
        paste("a sparse share's limits print as whole percents:", report,
              case$label, spec$suffix), {
          expect_whole_percents(report, case, spec)
        })
    }
  }
}

for (case in tested_share_cases()) {
  test_that(
    paste("a sparse tested share's limits print as whole percents:",
          case$label), {
      expect_whole_percents("Reference-Report", case, case$figures[[1L]])
    })
}

test_that("a sparse antibiotic share's limits print as whole percents", {
  case <- list(slot = "antibiotic_utilization_table",
               label = "tbl-antibiotic-utilization")
  spec <- pooled_figure("share_pooled", suffix = "_share", share = TRUE)
  for (report in c("Reference-Report", "Partner-Report")) {
    expect_whole_percents(report, case, spec)
  }
})

test_that("a sparse share by infection type prints whole percents", {
  case <- list(slot = "infectious_agent_detection_rate_per_agent_table",
               label = "tbl-agent-per-infection-rate")
  spec <- pooled_figure("SSI", suffix = "_ssi",
                        share = \(table) table$level != 0)
  expect_whole_percents("Reference-Report", case, spec)
})
