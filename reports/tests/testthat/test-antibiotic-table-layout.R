# The days-of-therapy table prints two sets of columns side by side: the days of
# therapy and the share of patients. In the PDF, where a column's text runs over
# its neighbour instead of widening it, the table has widths of its own, and a
# landscape page where its intervals do not fit the portrait one.

# Evaluates `code` as a render for the PDF does.
for_pdf <- function(code) {
  old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
  knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
  code
}

layout_of <- function(own, reference, ..., prints = TRUE,
                      table = antibiotic_shape_reference()$antibiotic_utilization_table) {
  shown <- c(...)
  figures <- c("own", "pooled", "quartile")
  for_pdf(abx_pdf_layout(
    table, prints = prints, own = own, reference = reference,
    intervals = stats::setNames(figures %in% shown, figures)))
}

test_that("each column holds its head and its interval, on either page", {
  interval_sets <- list(NULL, "own", "pooled", "quartile",
                        c("own", "pooled", "quartile"))
  sides <- list(partner = c(own = TRUE, reference = TRUE),
                alone = c(own = TRUE, reference = FALSE),
                reference = c(own = FALSE, reference = TRUE))
  for (side in names(sides)) for (shown in interval_sets) {
    info <- paste(side, paste(shown, collapse = "+"))
    own <- sides[[side]][["own"]]
    reference <- sides[[side]][["reference"]]
    layout <- do.call(layout_of, c(list(own, reference), as.list(shown)))
    sets <- list(layout$rate, layout$share)
    total <- layout$stub + layout$aware + sum(vapply(sets, function(set) {
      set$count + own * set$own + reference * (set$pooled + 3 * set$quartile)
    }, numeric(1)))
    expect_equal(total, 100, info = info)
    # In per cent of the portrait page's text, whose width the landscape page
    # has half as much again. The needs were measured in the PDF in bold type:
    # the head "AWaRe" with its mark, "Pooled" with one, and intervals like
    # "(334.0-511.3)" of days of therapy and "(74.6-100.0)" of a share, each
    # with the marks that can stand behind it: of sparse data and of few
    # degrees of freedom behind the reference's pooled figure, and of few
    # infants behind the department's own. A share from sparse data prints
    # whole limits, which leave room for the second mark. Of the quartiles,
    # only a first one of 0 has a mark, and its interval is the shorter for it.
    page <- if (layout$landscape) 1.5 else 1
    expect_gte(layout$stub * page, 18)
    expect_gte(layout$aware * page, 6.1)
    days <- 10.3
    share <- 9.4
    first_share <- 8.5
    one_mark <- 1.6
    two_marks <- 2.8
    needs <- list(
      c(own = days + one_mark, pooled = days + two_marks, quartile = days),
      c(own = share + one_mark, pooled = share + one_mark,
        quartile = max(share, first_share + one_mark)))
    for (i in 1:2) {
      expect_gte(sets[[i]]$pooled * page, 5.9)
      for (figure in shown) {
        expect_gte(sets[[i]][[figure]] * page, needs[[i]][[figure]])
      }
    }
  }
})

test_that("the landscape page is for the quartiles' intervals", {
  expect_true(layout_of(FALSE, TRUE, "pooled", "quartile")$landscape)
  expect_true(layout_of(TRUE, TRUE, "own", "pooled", "quartile")$landscape)
  expect_false(layout_of(FALSE, TRUE, "pooled")$landscape)
  # The Partner Report's own setting: the department's intervals alone.
  expect_false(layout_of(TRUE, TRUE, "own")$landscape)
  expect_false(layout_of(TRUE, FALSE, "own")$landscape)
})

test_that("the usual widths stand in HTML, for a single set, and where no table prints", {
  expect_null(layout_of(FALSE, TRUE, "quartile", prints = FALSE))
  table <- antibiotic_shape_reference()$antibiotic_utilization_table
  expect_null(layout_of(FALSE, TRUE, "quartile", table = NULL))
  expect_null(layout_of(
    FALSE, TRUE, "quartile",
    table = table[!grepl("share", names(table), fixed = TRUE)]))
  expect_null(abx_pdf_layout(
    table, prints = TRUE, own = FALSE, reference = TRUE,
    intervals = c(own = FALSE, pooled = TRUE, quartile = TRUE)))
})

test_that("both tables take the widths over in every setting of the intervals", {
  widths_of <- function(report, ci, name, dataset) {
    for_pdf(sum(declared_widths(render_case(
      report, ci, name, dataset, label = "tbl-antibiotic-utilization"))))
  }
  for (ci in c("none", "rate", "all")) {
    expect_equal(widths_of("Partner-Report", ci, "benchmark_data",
                           antibiotic_shape_benchmark()), 100, info = ci)
    expect_equal(widths_of("Reference-Report", ci, "reference_data",
                           antibiotic_shape_reference()), 100, info = ci)
  }
})

test_that("the Reference table's intervals all stand below their figures in the PDF alone", {
  merges <- function(ci) {
    tbl <- render_case("Reference-Report", ci, "reference_data",
                       antibiotic_shape_reference(),
                       label = "tbl-antibiotic-utilization")
    vapply(tbl$`_col_merge`, `[[`, character(1), "pattern")
  }
  for (ci in c("pooled", "all")) {
    pdf <- for_pdf(merges(ci))
    # The pooled figure of each set, and each of its quartiles.
    expect_length(pdf, if (ci == "all") 8L else 2L)
    expect_match(pdf, "\\newline(", fixed = TRUE, info = ci)
    expect_identical(unique(merges(ci)), "{1} ({2})", info = ci)
  }
})

test_that("the report gives the table a landscape page, but none to the sentence in its place", {
  slot <- "antibiotic_utilization_table"
  pages <- function(dataset, intervals = "all") {
    report <- knit_reference_report(
      dataset, preset = "full", to = "latex",
      params = list(includeConfidenceIntervals = intervals))
    expect_null(report$message)
    expect_match(report$text, "Antibiotic Utilization", fixed = TRUE)
    landscape_pages(report)
  }
  label <- "[table tbl-antibiotic-utilization:"
  dataset <- withheld_marked_reference(withheld_base(), list())
  # A table whose quartiles have intervals.
  dataset[[slot]] <- antibiotic_shape_reference()[[slot]]
  expect_match(pages(dataset), label, fixed = TRUE, all = FALSE)
  expect_false(any(grepl(label, pages(dataset, "pooled"), fixed = TRUE)))
  # With 15 departments, the first quartile's interval is open below throughout.
  dataset[[slot]][c("q1_ci_lower", "q1_ci_lower_share")] <- NA_real_
  dataset[[slot]][c("q1_ci_lower_open", "q1_ci_lower_open_share")] <- TRUE
  expect_match(pages(dataset), label, fixed = TRUE, all = FALSE)
  # The infectious agents' table keeps its page.
  dataset[[slot]] <- dataset[[slot]][0L, ]
  expect_match(pages(dataset), "[table tbl-agent-per-infection-rate:",
               fixed = TRUE)
})
