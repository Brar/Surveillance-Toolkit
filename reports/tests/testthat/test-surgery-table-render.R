# Pins the Reference surgery table as it renders from the two-measure slot
# shape neoipcr's reference builder returns (`helper-surgery-fixtures.R`):
# each measure (the share of patients operated on, the operations per patient
# operated on) over its own "No." count, pooled figure and quartiles, the share
# carrying its intervals while the operations print bare, the row order the
# engine gives, and the no-data note where a stored dataset carries no slot.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the surgery tables these tests read")
}

test_that("the Reference surgery table renders the two measures, each over its
           own count, pooled figure and quartiles", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = fixture_surgery_rate_table_ref()),
    label = "tbl-surgical-procedure-rates")

  # The overall row first, then the three groups the fixture stands, in the
  # engine's fixed factor order: overall, neurosurgery, cardiac, abdominal.
  expect_equal(as.character(tbl$`_data`$pro_cat),
               c("Overall", "Neurosurgery", "Cardiac and great-vessel surgery",
                 "Abdominal surgery"))

  # Two measures, each headed No. / Pooled / Q1 / Q2 / Q3 in the boxhead order.
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3))

  sm <- spanner_members(tbl)
  expect_equal(names(sm),
               c("Patients operated on (%)", "Operations per patient operated on"))
  expect_equal(sm[[1]], c("count_share", "pooled", "q1", "q2", "q3"))
  expect_equal(sm[[2]], c("count_operations", "pooled_operations",
                          "q1_operations", "q2_operations", "q3_operations"))

  # Each measure's count is its own Counted: the share counts the patients
  # operated on, the operations count the procedures.
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 1L)),
               c("120", "8", "2", "70"))
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 2L)),
               c("240", "11", "3", "150"))

  # The share's pooled figure and quartiles carry their intervals; the overall
  # row pins each so a permuted rename could not pass.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[1]),
               "15.0 (12.6–17.7)")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)[1]),
               "10.0 (9.0–12.0)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[1]),
               "15.5 (13.0–17.0)")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)[1]),
               "22.0 (19.0–26.0)")

  # The neurosurgery row met no display test: its quartiles are absent, so the
  # quartile cells print bare, em-dashed, over its figures.
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)[2]), "—")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[2]),
               "6.7 (2.9–13.5)")

  # The abdominal row pins a non-overall row, so a mis-mapped row order or a
  # column bound to the wrong row would not pass.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[4]),
               "23.3 (18.7–28.5)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[4]),
               "25.0 (22.0–28.0)")

  # The operations block prints bare: no interval columns reach its cells. Every
  # quartile of the overall row is pinned (all distinct), so no operations
  # column swap survives.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]), "2.0")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)[1]), "1.5")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)[1]), "2.3")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)[1]), "2.6")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[4]), "2.1")
  ops_cells <- unlist(list(
    body_cells(tbl, header_en$pooled, nth = 2L),
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_false(any(grepl("(", ops_cells, fixed = TRUE)))

  # The footnotes: each measure's formula pinned by its full text, so an operand
  # interpolated into the wrong formula would not pass; the definition and the
  # counting rule; and the contributors' statement filled with the overall row's
  # share-quartile departments (12, distinct from the operations' 9).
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
  # The source note gives the operations rule beside the share's entering
  # count, which the engine stores the same in every row; the fixture's
  # overall row holds the operations' differing count 9, so the full text
  # pinned here fails if the note ever reads the operations' column.
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_match(source, paste0(
    "Quartiles: for the share, the 12 departments that operated in the ",
    "period with at least 5 patients; for the operations per patient ",
    "operated on, those with at least 5 patients operated on in the group, ",
    "at least 5 departments wherever quartiles show."), fixed = TRUE)

  # The sparse-data notes under the flagged measures' pooled figures: the
  # share's neurosurgery row, whose design effect pulls the effective
  # denominator under the threshold, with the interval sentence; the
  # operations' neurosurgery and cardiac rows, whose counts stand under it,
  # with the bare one.
  share_sparse <- cell_footnotes(tbl, "pooled")
  expect_setequal(names(share_sparse), "2")
  expect_true(all(share_sparse == paste0(
    "Fewer than 16 events; interpret rate and confidence interval ",
    "with caution.")))
  ops_sparse <- cell_footnotes(tbl, "pooled_operations")
  expect_setequal(names(ops_sparse), c("2", "3"))
  expect_true(all(ops_sparse ==
    "Fewer than 16 events; interpret rate with caution."))
})

test_that("the Reference surgery table drops the interval columns the
           configuration leaves out, keeping the same visible layout", {
  none <- render_case("Reference-Report", "none", "reference_data", list(
    surgery_rate_table = fixture_surgery_rate_table_ref()),
    label = "tbl-surgical-procedure-rates")

  expect_equal(shown_labels(none),
               c(header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3))
  # The share goes bare: the pooled interval leaves the cell.
  expect_equal(unname(body_cells(none, header_en$pooled, nth = 1L)[1]), "15.0")
  bare <- unlist(list(
    body_cells(none, header_en$pooled, nth = 1L),
    body_cells(none, header_en$q1, nth = 1L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))

  # The share's sparse note takes the no-interval variant once its interval
  # leaves the table.
  share_sparse <- cell_footnotes(none, "pooled")
  expect_setequal(names(share_sparse), "2")
  expect_true(all(share_sparse ==
    "Fewer than 16 events; interpret rate with caution."))
})

test_that("the Reference surgery table prints no contributors note when no
           row shows its quartiles", {
  # The engine's hidden-row shape: em-dashed quartiles and intervals, all
  # twelve interval-side flags of the two measures open, no zero note, no
  # entering or zero counts — here standing in every row, so no row shows
  # quartiles of either measure. The note explains shown quartiles, so the
  # table prints without it; the department counts stay, as the engine
  # stores them either way.
  hidden <- fixture_surgery_rate_table_ref() |>
    dplyr::mutate(
      dplyr::across(
        dplyr::matches("^q[123](_ci_(lower|upper))?_(share|operations)$"),
        ~ NA_real_),
      dplyr::across(
        dplyr::matches("^q[123]_ci_(lower|upper)_open_(share|operations)$"),
        ~ TRUE),
      dplyr::across(
        dplyr::matches("^q1_zero_note_(share|operations)$"), ~ FALSE),
      entering_departments_share = rep(NA_integer_, 4L),
      zero_departments_share = rep(NA_integer_, 4L),
      entering_departments_operations = rep(NA_integer_, 4L),
      zero_departments_operations = rep(NA_integer_, 4L))
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = hidden),
    label = "tbl-surgical-procedure-rates")
  expect_length(tbl$`_source_notes`, 0)
  q_cells <- unlist(list(
    body_cells(tbl, header_en$q1, nth = 1L),
    body_cells(tbl, header_en$q2, nth = 1L),
    body_cells(tbl, header_en$q3, nth = 1L),
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_true(all(q_cells == "—"))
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
