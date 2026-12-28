# Abbreviations are explained where the reader can see them: a table the
# report switches off marks nothing, so the first table that stands and
# prints an abbreviation owes the reader its explanation. A test that builds
# one chunk cannot see this, since the switched-off tables run all the same
# in the full render and are hidden afterwards; only a whole-knit Partner
# Report shows which tables explain. These whole-render cases stand on the
# fixture's reconciliation summaries being all zeros: a summary that had
# repaired a record prints its table before every clinical one and takes the
# first BSI explanation from them.
#
#   Rscript reports/tests/run-report-tests.R

# The notes the report's reader gets: the knitted tables' note lines from
# outside the hidden divisions.
knit_with_notes <- function(params = list()) {
  knit_partner_report(withheld_base()$benchmark, params, emit_notes = TRUE)
}

visible_notes <- function(report) {
  lines <- Filter(nzchar, visible_lines(report))
  knitted_notes(list(text = paste(lines, collapse = "\n")))
}

test_that("with every table on, the first printer of each abbreviation explains it", {
  report <- knit_with_notes()
  expect_null(report$message)
  notes <- visible_notes(report)
  expect_match(notes[["tbl-incidence-density-rates"]],
               "BSI, bloodstream infection", fixed = TRUE)
  expect_no_match(notes[["tbl-device-associated-incidence-density-rates"]],
                  "BSI,", fixed = TRUE)
  expect_match(notes[["tbl-device-associated-incidence-density-rates"]],
               "CVC, central venous catheter", fixed = TRUE)
  expect_match(notes[["tbl-agent-per-infection-rate"]],
               "SSI, surgical site infection", fixed = TRUE)
  expect_no_match(notes[["tbl-ssi-rate-per-100-procedures"]],
                  "SSI,", fixed = TRUE)
})

test_that("the first table that stands takes the switched-off table's explanation", {
  report <- knit_with_notes(list(includeIncidenceDensityTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  # The hidden incidence-density table printed BSI first; the device table
  # now stands as the first visible printer and must explain it.
  expect_match(notes[["tbl-device-associated-incidence-density-rates"]],
               "BSI, bloodstream infection", fixed = TRUE)
  # The detection table prints NEC in its source note on the tested share and
  # stands as the first visible printer of it: the hidden incidence table
  # consumed nothing, so the explanation lands where the reader sees it first.
  expect_match(notes[["tbl-infectious-agent-detection-rate"]],
               "NEC, necrotizing enterocolitis", fixed = TRUE)
})

test_that("two switched-off tables hand the explanation to the third", {
  report <- knit_with_notes(list(
    includeIncidenceDensityTable = FALSE,
    includeDeviceAssociatedIncidenceDensityTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  expect_match(notes[["tbl-secondary-bsi-rates"]],
               "BSI, bloodstream infection", fixed = TRUE)
})

test_that("the detection table explains SSI when the agent table is switched off", {
  report <- knit_with_notes(list(includeAgentPerInfectionRateTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  # Of the visible tables, the detection table prints SSI first, in the
  # footnote of its tested share, so its note carries the entry.
  expect_match(notes[["tbl-infectious-agent-detection-rate"]],
               "SSI, surgical site infection", fixed = TRUE)
  # The entry stands in exactly one visible table, where the hidden agent
  # table printed nothing.
  expect_equal(sum(vapply(notes, function(note)
    grepl("SSI, surgical site infection", note, fixed = TRUE), logical(1))), 1L)
})

test_that("the surgical table explains when every earlier SSI printer is off", {
  report <- knit_with_notes(list(
    includeAgentPerInfectionRateTable = FALSE,
    includeInfectiousAgentDetectionRateTable = FALSE,
    includeSsiRateTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  expect_match(notes[["tbl-surgical-procedure-rates"]],
               "SSI, surgical site infection", fixed = TRUE)
})
