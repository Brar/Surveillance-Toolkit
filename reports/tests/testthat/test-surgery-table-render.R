# Pins the Reference surgery table as it renders from the engine-built
# two-measure table (`helper-surgery-engine-fixtures.R`, scenario
# mixed_quartiles): each measure (the share of patients operated on, the
# operations per patient operated on) over its own "No." count, pooled figure
# and quartiles, the share carrying its intervals while the operations print
# bare, the row order the engine gives, and the no-data note where a stored
# dataset carries no slot. In this scenario the share's quartiles stand in the
# rows that show them, each interval with one side open, so every quartile
# cell prints bare; the operations show no quartiles anywhere. Over the
# operations_quartiles scenario, whose overall row and four groups show their
# operations quartiles, the contributors' note instead names both measures; a
# note over the share alone stands where the operations contribute no clause.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the surgery tables these tests read")
}

# The contributors' entry a real reference dataset carries for the surgery
# table, as `neoipcr` writes it at commit 54a594b: `R/calc-rates.R:1407` stores
# the surgery entry over the population's departments and patients, the risk
# population's departments holding a patient and its patients
# (`R/calc-rates.R:1078-1081`), the same entry as the patients-exposed table —
# not the surgical pool. The render tests pass it so the note reads the same
# slot a live dataset gives it; the no-note cases keep it present, so they fail
# if the note ever stands over an empty table.
surgery_contributors_entry <- function(pool) {
  pop_patients <- pool$n_patients
  data.frame(
    table = "surgery_rate_table",
    abr = NA_character_,
    row = NA_character_,
    n_departments = pool$n_departments,
    n_patients = if (is.list(pop_patients)) pop_patients$total
                 else pop_patients,
    stringsAsFactors = FALSE)
}

test_that("the Reference surgery table renders the two measures, each over its
           own count, pooled figure and quartiles", {
  pool <- surgery_engine_fixtures$reference$mixed_quartiles
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = pool$surgery_rate_table,
    table_contributors = surgery_contributors_entry(pool)),
    label = "tbl-surgical-procedure-rates")

  # All nine groups of the engine's fixed factor order, overall first.
  expect_equal(as.character(tbl$`_data`$pro_cat),
               c("Overall", "Neurosurgery", "Cardiac and great-vessel surgery",
                 "Non-cardiac thoracic surgery", "Abdominal surgery",
                 "Abdominal wall surgery", "Inguinal and umbilical hernia repair",
                 "Head, neck, and upper airway surgery",
                 "Skin, soft tissue, perineal, and urogenital surgery"))

  # Two measures, each headed No. / Pooled / Q1 / Q2 / Q3 in the boxhead order.
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3))

  # The declared fixed widths sum to 100: gt's LaTeX writer turns each width
  # into a fraction of \linewidth and never scales them up to table.width, so
  # an unused share becomes space between the columns.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  sm <- spanner_members(tbl)
  expect_equal(names(sm),
               c("Patients operated on (%)", "Operations per patient operated on"))
  expect_equal(sm[[1]], c("count_share", "pooled", "q1", "q2", "q3"))
  expect_equal(sm[[2]], c("count_operations", "pooled_operations",
                          "q1_operations", "q2_operations", "q3_operations"))

  # Each measure's count is its own Counted: the share counts the patients
  # operated on, the operations count the procedures. One patient operated on
  # in department 1 stands under two hernia procedures, so the two columns
  # differ on the overall and the hernia row; the neurosurgery row, four
  # procedures for four patients operated on, stands equal.
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 1L)),
               c("13", "4", "0", "0", "0", "0", "9", "0", "0"))
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 2L)),
               c("14", "4", "0", "0", "0", "0", "10", "0", "0"))

  # The share's pooled figure carries its interval wherever the engine stored
  # one; the groups without patients carry no interval, and their zero pooled
  # figure prints bare — not a pair of parentheses around substituted dashes.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)),
               c("31.0 (14.7–51.6)", "9.5 (1.7–27.1)", "0.0", "0.0", "0.0",
                 "0.0", "21.4 (4.8–50.4)", "0.0", "0.0"))

  # The share's quartiles stand in the overall and the hernia rows, each of
  # their intervals with one side left open, so every quartile cell prints
  # bare; a merged one-sided interval would print the substitution text
  # inside the parentheses.
  dashed <- rep("—", 5)
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)),
               c("16.7", dashed, "0.0", "—", "—"))
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)),
               c("16.7", dashed, "16.7", "—", "—"))
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)),
               c("50.0", dashed, "41.7", "—", "—"))

  # The operations block prints bare: no interval columns reach its cells.
  # This scenario shows no operations quartiles anywhere, so their cells
  # stand em-dashed wherever the row itself is shown.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)),
               c("1.1", "1.0", rep("—", 4), "1.1", rep("—", 2)))
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)),
               rep("—", 9L))
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)),
               rep("—", 9L))
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)),
               rep("—", 9L))
  ops_cells <- unlist(list(
    body_cells(tbl, header_en$pooled, nth = 2L),
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_false(any(grepl("(", ops_cells, fixed = TRUE)))

  # The footnotes: each measure's formula pinned by its full text, so an operand
  # interpolated into the wrong formula would not pass; the definition and the
  # counting rule; and the contributors' statement filled with the overall row's
  # share-quartile departments (7, its count pinned in full below).
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
               "Patients operated on (%) = patients with at least one surgical procedure of the group / all patients × 100",
               fixed = TRUE)
  expect_match(notes,
               "Operations per patient operated on = procedures of the group / patients operated on in the group",
               fixed = TRUE)
  expect_match(notes, "A surgical procedure makes at least 1 incision", fixed = TRUE)
  expect_match(notes, "Each procedure counts once, by all its codes", fixed = TRUE)
  # Each measure's "No." footnote: the share's count names the patients and the
  # overall row's any-group reading; the
  # operations' count names the procedures. A wrong interpolation into either
  # would not match.
  expect_match(notes,
               "of the row's group, of any group in the overall row", fixed = TRUE)
  expect_match(notes,
               "surgical procedures of the row's group, each counted once",
               fixed = TRUE)
  # The contributors' source note states the pooled figures, then the share's
  # entering departments over its own rule. The scenario shows no operations
  # quartiles anywhere, so the operations measure contributes no clause. This is
  # the contributors note alone (the table's only source note), so it is matched
  # whole: an appended operations clause, or any other measure named, fails it —
  # a substring of the expected text would not.
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_identical(
    source,
    "Pooled: 7 departments, 42 patients. Quartiles: 7 departments, those with at least 5 patients and a surgical procedure in the period.")
  expect_false(grepl("for the operations per patient operated on", source, fixed = TRUE))

  # The notes under the flagged measures' pooled figures: the hernia row's
  # share, whose interval stands, is sparse, with the interval sentence in this
  # configuration; every zero group's share prints without an interval, and
  # its note says why in place of a sentence that would point at one. Of the
  # three rows that show an operations pooled figure at all, the overall row
  # takes the bare event wording, while the two groups stand on fewer than 5
  # operating departments, which is what their note says. The share's
  # denominator is patients, not events, so it stands on its own sentence,
  # naming the threshold and the unit.
  share_notes <- cell_footnotes(tbl, "pooled")
  expect_setequal(names(share_notes), as.character(3:9))
  expect_identical(share_notes[["7"]], paste0(
    "The equivalent of fewer than 16 independent patients in the ",
    "denominator; the share is uncertain, as its confidence interval ",
    "shows."))
  expect_identical(
    unique(unname(share_notes[names(share_notes) != "7"])),
    paste("Its uncertainty cannot be estimated from the data, so it has no",
          "confidence interval."))
  ops_notes <- cell_footnotes(tbl, "pooled_operations")
  few_departments <- "Fewer than 5 departments contribute to this figure."
  expect_identical(
    ops_notes[c("1", "2", "7")],
    c("1" = paste("The equivalent of fewer than 16 independent events;",
                  "the rate is uncertain."),
      "2" = few_departments, "7" = few_departments))
  expect_length(ops_notes, 3L)
})

test_that("the Reference surgery table names both measures in its contributors
           note when the operations quartiles show", {
  # The engine-built operations_quartiles reference: the overall row and four
  # groups show their operations quartiles, the same rows show their share
  # quartiles, and the overall row carries both department counts. Unlike
  # mixed_quartiles, whose operations contribute no clause, the note here names
  # BOTH measures — the share over its
  # own rule, then the operations over the patients-operated count. A wiring that
  # built only the share, or composed the operations clause from the wrong rule
  # or unit, fails the whole note. The numbers (six departments, 108 population
  # patients, six entering departments for each measure) are the engine's, read
  # from the regenerated fixture, not shaped here.
  pool <- surgery_engine_fixtures$reference$operations_quartiles
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = pool$surgery_rate_table,
    table_contributors = surgery_contributors_entry(pool)),
    label = "tbl-surgical-procedure-rates")

  # The operations quartiles genuinely show (not all em-dashed), so the second
  # clause names a measure that prints, distinguishing this from mixed_quartiles.
  # The operations clause reads each row's own count: the five groups that show
  # operations quartiles name six, and the four that do not name nought.
  expect_true(any(unname(body_cells(tbl, header_en$q1, nth = 2L)) != "—"))

  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_identical(source, paste0(
    "Pooled: 6 departments, 108 patients. Quartiles: 6 departments, ",
    "those with at least 5 patients and a surgical procedure in the period; ",
    "for the operations per patient operated on, for each row, the ",
    "departments with at least 5 patients operated on in the group: ",
    "Overall 6, Neurosurgery 0, Cardiac and great-vessel surgery 6, ",
    "Non-cardiac thoracic surgery 0, Abdominal surgery 0, Abdominal wall ",
    "surgery 6, Inguinal and umbilical hernia repair 6, Head, neck, and ",
    "upper airway surgery 6, Skin, soft tissue, perineal, and urogenital ",
    "surgery 0."))
})

test_that("the operations clause names its own department count, not the share's", {
  # The engine-built differing_measure_counts reference: ten departments of
  # twenty infants, department d operating on d of them, so the overall row
  # shows both measures' quartiles while the two entering-department counts
  # differ — ten clear the share's five-patient minimum, six the operations'
  # five patients operated on. Where operations_quartiles has both counts at
  # six and a wrong-column read is invisible, here the share's count is ten:
  # a wiring that worded the operations clause from quartile_departments_share
  # would print "10 departments" there and fail this whole-note match. The
  # numbers are the engine's, read from the regenerated fixture, not shaped here.
  pool <- surgery_engine_fixtures$reference$differing_measure_counts
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = pool$surgery_rate_table,
    table_contributors = surgery_contributors_entry(pool)),
    label = "tbl-surgical-procedure-rates")

  # Both measures genuinely show on the overall row, so the operations clause
  # stands beside the share's and the two counts are both in play. The
  # operations clause reads each row's own count, not the overall row's: here
  # only the overall row and the hernia group clear the operations minimum, so
  # those two name six and every other group names nought. A wiring that worded
  # the operations clause from the overall row's count alone would name six for
  # every row and fail this whole-note match.
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_identical(source, paste0(
    "Pooled: 10 departments, 200 patients. Quartiles: 10 departments, ",
    "those with at least 5 patients and a surgical procedure in the period; ",
    "for the operations per patient operated on, for each row, the ",
    "departments with at least 5 patients operated on in the group: ",
    "Overall 6, Neurosurgery 0, Cardiac and great-vessel surgery 0, ",
    "Non-cardiac thoracic surgery 0, Abdominal surgery 0, Abdominal wall ",
    "surgery 0, Inguinal and umbilical hernia repair 6, Head, neck, and ",
    "upper airway surgery 0, Skin, soft tissue, perineal, and urogenital ",
    "surgery 0."))
})

test_that("the operations clause stays when cell withholding blanks the
           overall row's operations count, naming the groups that remain", {
  # Cell withholding can blank one row's entering-department count with that
  # row, and the overall row is no exception. The operations clause reads every
  # row's own count, so blanking the overall row's drops only it from the list:
  # the groups that show operations quartiles still name their counts, and the
  # clause stands. Under the old read of the overall row alone this count was
  # the measure's one number, so blanking it left no count to state and dropped
  # the whole clause. The pooled half still reads the entry's own stored totals,
  # untouched by the row-level blank.
  pool <- surgery_engine_fixtures$reference$operations_quartiles
  blanked <- pool$surgery_rate_table
  overall <- blanked$pro_cat == "overall"
  blanked$quartile_departments_operations[overall] <- NA
  expect_true(is.na(blanked$quartile_departments_operations[overall]))
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = blanked,
    table_contributors = surgery_contributors_entry(pool)),
    label = "tbl-surgical-procedure-rates")

  # The operations quartiles still show on the group rows, so the clause is
  # earned by them even though the overall row no longer carries its count.
  expect_true(any(unname(body_cells(tbl, header_en$q1, nth = 2L)) != "—"))

  # The clause lists the eight groups that remain and names no Overall row; the
  # numbers are the engine's, read from the regenerated fixture.
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_identical(source, paste0(
    "Pooled: 6 departments, 108 patients. Quartiles: 6 departments, ",
    "those with at least 5 patients and a surgical procedure in the period; ",
    "for the operations per patient operated on, for each row, the ",
    "departments with at least 5 patients operated on in the group: ",
    "Neurosurgery 0, Cardiac and great-vessel surgery 6, ",
    "Non-cardiac thoracic surgery 0, Abdominal surgery 0, Abdominal wall ",
    "surgery 6, Inguinal and umbilical hernia repair 6, Head, neck, and ",
    "upper airway surgery 6, Skin, soft tissue, perineal, and urogenital ",
    "surgery 0."))
})

test_that("the Reference surgery table drops the interval columns the
           configuration leaves out, keeping the same visible layout", {
  pool <- surgery_engine_fixtures$reference$mixed_quartiles
  none <- render_case("Reference-Report", "none", "reference_data", list(
    surgery_rate_table = pool$surgery_rate_table,
    table_contributors = surgery_contributors_entry(pool)),
    label = "tbl-surgical-procedure-rates")

  expect_equal(shown_labels(none),
               c(header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3))
  # The share goes bare: the pooled interval leaves the cell.
  expect_equal(unname(body_cells(none, header_en$pooled, nth = 1L)),
               c("31.0", "9.5", "0.0", "0.0", "0.0", "0.0", "21.4", "0.0", "0.0"))
  bare <- unlist(list(
    body_cells(none, header_en$pooled, nth = 1L),
    body_cells(none, header_en$q1, nth = 1L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))

  # Both of the share's notes take their short variants once the intervals
  # leave the table, dropping the clause that speaks of one.
  share_notes <- cell_footnotes(none, "pooled")
  expect_setequal(names(share_notes), as.character(3:9))
  expect_identical(
    share_notes[["7"]],
    "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain.")
  expect_identical(unique(unname(share_notes[names(share_notes) != "7"])),
                   "Its uncertainty cannot be estimated from the data.")
})

test_that("the Reference surgery table prints the pooled contributors sentence
           when no row shows its quartiles", {
  # The engine's no_quartiles scenario: every row meets no display test, with
  # em-dashed quartiles and intervals, no entering or zero counts, and the
  # department counts the engine stores either way. A contributors statement
  # describes the figures its table stands under, and a table with rows has
  # figures, so the note stands. Its pooled half reads the entry's own stored
  # totals; no measure earns a Quartiles clause, because none shows a
  # first quartile.
  pool <- surgery_engine_fixtures$reference$no_quartiles
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = pool$surgery_rate_table,
    table_contributors = surgery_contributors_entry(pool)),
    label = "tbl-surgical-procedure-rates")
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_identical(source, "Pooled: 5 departments, 28 patients.")
  q_cells <- unlist(list(
    body_cells(tbl, header_en$q1, nth = 1L),
    body_cells(tbl, header_en$q2, nth = 1L),
    body_cells(tbl, header_en$q3, nth = 1L),
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_true(all(q_cells == "—"))
})

test_that("the Reference surgery table keeps its department count when cell withholding blanks the overall row", {
  # Cell withholding blanks the cells of a small row, and the overall row of
  # a sparse scenario is such a row; it carries the department count the
  # engine stores the same in every row, blanked with the rest. The count
  # stands in the group rows, and the source note reads the first row that
  # carries it, so the blanked overall row never turns the note's number into
  # NA.
  pool <- surgery_engine_fixtures$reference$mixed_quartiles
  stored <- pool$surgery_rate_table
  blanked <- stored
  overall <- blanked$pro_cat == "overall"
  blanked$quartile_departments_share[overall] <- NA
  blanked$pooled_share[overall] <- NA_real_
  expect_true(is.na(blanked$quartile_departments_share[overall]))
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = blanked,
                          table_contributors = surgery_contributors_entry(pool)),
                     label = "tbl-surgical-procedure-rates")
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  # The note is unchanged from the unblanked scenario: the count read past the
  # blanked overall row is the same seven departments, and this scenario shows no
  # operations quartiles, so the operations measure contributes no clause. Matched
  # whole, with the operations clause asserted absent.
  expect_identical(
    source,
    "Pooled: 7 departments, 42 patients. Quartiles: 7 departments, those with at least 5 patients and a surgical procedure in the period.")
  expect_false(grepl("for the operations per patient operated on", source, fixed = TRUE))
})

test_that("the Reference surgery table prints the pooled contributors sentence
           when cell withholding blanks the department count in every row", {
  # Every small row withheld: the engine blanks the department count with the
  # measures of each row, so no row carries a count behind a quartile. The note
  # stands for the table's rows, and its pooled half reads the entry's stored
  # totals, not the blanked row counts; with no department count behind any
  # quartile, no measure earns a Quartiles clause. The note never prints an NA
  # count read as a figure.
  pool <- surgery_engine_fixtures$reference$mixed_quartiles
  blanked <- pool$surgery_rate_table
  blanked$quartile_departments_share[] <- NA
  expect_true(all(is.na(blanked$quartile_departments_share)))
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = blanked,
                          table_contributors = surgery_contributors_entry(pool)),
                     label = "tbl-surgical-procedure-rates")
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_identical(source, "Pooled: 7 departments, 42 patients.")
})

test_that("the Reference surgery table renders a two-measure stored table that
           carries no rows", {
  # A shaped table can carry the two measure families' columns without a
  # single row. A contributors statement describes the figures the table it
  # stands under prints, and a table with no rows prints none, so no note
  # stands — the count behind the quartiles would in any case be read from no
  # row at all. The table renders.
  pool <- surgery_engine_fixtures$reference$mixed_quartiles
  empty <- pool$surgery_rate_table[0, ]
  expect_identical(nrow(empty), 0L)
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = empty,
                          table_contributors = surgery_contributors_entry(pool)),
                     label = "tbl-surgical-procedure-rates")
  expect_length(tbl$`_source_notes`, 0)
})

test_that("the Reference surgery table renders with rows and no contributors
           note when the dataset carries no contributors slot", {
  # A dataset stored before the engine wrote the contributors slot, or one the
  # engine withheld the entry from, carries a surgery table with rows but no
  # table_contributors. The statement has no entry to read, so no note stands —
  # the rows render on their own. This is the absent slot, not an empty table:
  # the table here has rows and shows its quartiles, so the missing note can
  # only come from the absent entry.
  pool <- surgery_engine_fixtures$reference$mixed_quartiles
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = pool$surgery_rate_table),
                     label = "tbl-surgical-procedure-rates")
  expect_gt(nrow(tbl$`_data`), 0L)
  expect_length(tbl$`_source_notes`, 0)
})

test_that("the Reference surgery table prints its no-data note for a stored
           dataset it cannot read a table from", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data", list(),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Reference surgery table prints its no-data note for a stored
           dataset whose slot holds the single-rate table", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The engine that stored this shape filled the slot with the one measure of
  # rate over procedures, its quartiles and intervals; the two measure columns
  # the reading needs are absent.
  old_shape <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n = c(30L, 4L),
    pooled = c(11.2, 11.2),
    ci_lower = c(8.0, 1.1), ci_upper = c(14.7, 25.5),
    q1 = c(9.0, 9.0), q2 = c(11.0, 11.0), q3 = c(14.0, 14.0),
    q1_ci_lower = c(7.5, 7.5), q1_ci_upper = c(10.4, 10.4),
    q2_ci_lower = c(9.6, 9.6), q2_ci_upper = c(12.4, 12.4),
    q3_ci_lower = c(11.8, 11.8), q3_ci_upper = c(16.2, 16.2))
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data",
                       list(surgery_rate_table = old_shape),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Reference surgery table prints its no-data note for a slot
           holding a two-measure department edition without the quartiles", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The department edition of the same two measures: it carries the pooled
  # columns a shape check first meets, but not the quartile and department-
  # count columns the reading renames and pulls — the shape check must reach
  # every column the reading reads, or the print aborts on a missing one
  # instead of printing the note.
  department_edition <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n_patients = c(50L, 6L),
    n_patients_operated = c(30L, 4L),
    n_operations = c(33L, 5L),
    pooled_share = c(60.0, 8.0),
    ci_lower_share = c(44.3, 2.3),
    ci_upper_share = c(74.3, 19.3),
    pooled_operations = c(1.1, 1.3),
    ci_lower_operations = c(1.0, 1.1),
    ci_upper_operations = c(1.2, 1.4),
    sparse_data_share = c(FALSE, FALSE),
    sparse_data_operations = c(FALSE, FALSE))
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data",
                       list(surgery_rate_table = department_edition),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("a share quartile splices its own interval, not the first
           quartile's bound", {
  # The stored mixed scenario carries no row whose second quartile stands on
  # its own two bounds while the first is left open, the case that tells a
  # per-quartile gate from one gating every interval on the first quartile's
  # bounds. The hernia row is amended to hold it: its second quartile gets
  # both bounds closed, its first keeps the open side the engine left it.
  stored <-
    surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table
  hernia <- which(stored$pro_cat == "inguinal_umbilical_hernia_repair")
  stored$q2_ci_lower_share[hernia] <- 20
  stored$q2_ci_upper_share[hernia] <- 30
  stored$q2_ci_lower_open_share[hernia] <- FALSE
  stored$q2_ci_upper_open_share[hernia] <- FALSE
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = stored),
                     label = "tbl-surgical-procedure-rates")
  cells_q1 <- unname(body_cells(tbl, header_en$q1, nth = 1L))
  cells_q2 <- unname(body_cells(tbl, header_en$q2, nth = 1L))
  cells_q3 <- unname(body_cells(tbl, header_en$q3, nth = 1L))
  # The first quartile prints bare on its own open side while the second
  # splices the bounds it was given: a gate reading the first quartile's
  # bounds for all three would leave the second cell bare as well.
  expect_equal(cells_q1[7L], "0.0")
  expect_equal(cells_q2[7L], "16.7 (20.0–30.0)")
  expect_equal(cells_q3[7L], "41.7")
})

test_that("the Reference surgery table prints its no-data note for a slot
           holding a two-measure reference edition without the sparse-data
           flags", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The first two-measure release stored the table without the sparse-data
  # flag columns; the shape check names them, so this shape prints the note.
  stored <-
    surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table
  expect_true(all(c("sparse_data_share", "sparse_data_operations") %in%
                    names(stored)))
  no_flags <- dplyr::select(
    stored, -dplyr::any_of(c("sparse_data_share", "sparse_data_operations")))
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data",
                       list(surgery_rate_table = no_flags),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})
