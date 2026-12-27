# Where a wide table takes a landscape page, the heading and the texts that
# open its section ride onto that page with the table: the reader gets the
# section's opening and its table on one page, with no turning between
# portrait and landscape back and forth. A section whose table fits the
# portrait page keeps every line there, exactly as before.

# Whether one landscape page holds every line of `needles` together.
on_one_page <- function(pages, needles) {
  any(vapply(pages, function(page) all(vapply(
    needles, grepl, logical(1), page, fixed = TRUE)), logical(1)))
}

# How often `needle` stands in `text`.
count_in <- function(text, needle) {
  length(regmatches(text, gregexpr(needle, text, fixed = TRUE))[[1]])
}

test_that("the Reference report opens the infectious agents on the agent table's landscape page", {
  report <- knit_reference_report(
    withheld_marked_reference(withheld_base(), list()),
    preset = "full", to = "latex")
  expect_null(report$message)
  pages <- landscape_pages(report)
  # The section heading, the table's own heading and the table stand on one
  # landscape page together.
  expect_true(any(grepl(
    "[table tbl-agent-per-infection-rate:", pages, fixed = TRUE)))
  expect_true(on_one_page(pages, c(
    "### Infectious Agents",
    "#### Infectious Agents Detected in Nosocomial Infections",
    "[table tbl-agent-per-infection-rate:")))
})

test_that("the Partner report opens the infectious agents on the agent table's landscape page", {
  show_all <- as.list(
    stats::setNames(rep(list(TRUE), length(report_tables)),
                    names(report_tables)))
  report <- knit_partner_report(
    withheld_base()$benchmark,
    params = c(show_all, list(includeOutlierInterpretation = FALSE)),
    to = "latex")
  expect_null(report$message)
  expect_true(on_one_page(landscape_pages(report), c(
    "### Infectious Agents",
    "#### Infectious Agents Detected in Nosocomial Infections",
    "[table tbl-agent-per-infection-rate:")))
})

# The antibiotic table takes a landscape page only where the intervals of
# its quartiles leave the portrait page no room; the heading rides with the
# table in both turns of that condition.
test_that("the Reference report opens the antibiotic use on its landscape page", {
  slot <- "antibiotic_utilization_table"
  dataset <- withheld_marked_reference(withheld_base(), list())
  dataset[[slot]] <- antibiotic_shape_reference()[[slot]]
  report <- knit_reference_report(
    dataset, preset = "full", to = "latex",
    params = list(includeConfidenceIntervals = "all"))
  expect_null(report$message)
  expect_true(on_one_page(landscape_pages(report), c(
    "### Antibiotic Utilization",
    "[table tbl-antibiotic-utilization:")))
})

test_that("the antibiotic heading stays portrait where its table does", {
  slot <- "antibiotic_utilization_table"
  dataset <- withheld_marked_reference(withheld_base(), list())
  dataset[[slot]] <- antibiotic_shape_reference()[[slot]]
  report <- knit_reference_report(
    dataset, preset = "full", to = "latex",
    params = list(includeConfidenceIntervals = "pooled"))
  expect_null(report$message)
  # The heading stands in the document, just not on a landscape page.
  expect_true(grepl("### Antibiotic Utilization", report$text, fixed = TRUE))
  pages <- landscape_pages(report)
  expect_false(any(grepl("[table tbl-antibiotic-utilization:", pages,
                        fixed = TRUE)))
  expect_false(any(grepl("### Antibiotic Utilization", pages, fixed = TRUE)))
})

test_that("the Partner report opens the antibiotic use on its landscape page", {
  show_all <- as.list(
    stats::setNames(rep(list(TRUE), length(report_tables)),
                    names(report_tables)))
  report <- knit_partner_report(
    withheld_base()$benchmark,
    params = c(show_all, list(includeOutlierInterpretation = FALSE,
                              includeConfidenceIntervals = "all")),
    to = "latex")
  expect_null(report$message)
  expect_true(on_one_page(landscape_pages(report), c(
    "### Antibiotic Utilization",
    "[table tbl-antibiotic-utilization:")))
})

# A table the dataset withholds gives way to a sentence, and the sentence
# takes no landscape page: with the heading now on the page, the heading
# must go portrait with the sentence rather than stand alone above an
# empty landscape page.
test_that("the withheld infectious agents table leaves its heading portrait", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  dataset <- withheld_marked_reference(
    withheld_base(), list(list(table = slot)))
  report <- knit_reference_report(dataset, preset = "full", to = "latex")
  expect_null(report$message)
  expect_true(grepl("### Infectious Agents", report$text, fixed = TRUE))
  pages <- landscape_pages(report)
  expect_false(any(grepl("[table tbl-agent-per-infection-rate:", pages,
                        fixed = TRUE)))
  expect_false(any(grepl("### Infectious Agents", pages, fixed = TRUE)))
})

# The fences belong to the table: the report that switches the agent table
# off by its parameter must neither open a landscape page nor close one. The
# include of the table file is plain text, taken into the document whole, so
# the chunk of the close fence is knitted even when the parameter suppresses
# the section; only the identical guard on both fences keeps the pair
# together, as an unmatched close fence would end a landscape environment
# the render never opened.
test_that("the Partner report opens no landscape page with the agent table switched off", {
  show_all <- as.list(
    stats::setNames(rep(list(TRUE), length(report_tables)),
                    names(report_tables)))
  show_all$includeAgentPerInfectionRateTable <- FALSE
  report <- knit_partner_report(
    withheld_base()$benchmark,
    params = c(show_all, list(includeOutlierInterpretation = FALSE,
                              includeConfidenceIntervals = "pooled")),
    to = "latex")
  expect_null(report$message)
  # Both fences stand in the knitted text when the section is on; with the
  # parameter off neither may stand anywhere in it.
  expect_equal(count_in(report$text, "\\begin{landscape}"), 0)
  expect_equal(count_in(report$text, "\\end{landscape}"), 0)
  expect_true(grepl("### Infectious Agents", report$text, fixed = TRUE))
  expect_false(any(grepl(
    "### Infectious Agents", landscape_pages(report), fixed = TRUE)))
})
