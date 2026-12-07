# Pins what the Partner Report's tables say about a reference dataset that
# withholds a whole printed row and about one that lacks the table: a footnote
# on the row's blanked reference figures, and a note under a table printed
# without a reference block. The withheld index answers which of the two it is;
# blanked reference figures answer neither on their own.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  stop("gt is required to build the Partner rate tables these tests read")
}

# The render harness and the table readers, `cell_footnotes()` among them,
# are `helper-report-render.R`; the hand-built marks are
# `helper-withheld-fixtures.R`.

test_that("the withheld-row reading marks exactly the rows withheld as whole
           rows", {
  row_mark <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                  "secondary_bsi_rate_table",
                                  keys = c(event_type_key = "hap"))
  keys <- list(event_type_key = c("nec", "hap", "ssi"))
  expect_equal(withheld_reference_rows(row_mark, "secondary_bsi_rate_table",
                                       keys),
               c(FALSE, TRUE, FALSE))

  # A whole-table mark answers every printed row.
  table_mark <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                    "secondary_bsi_rate_table")
  expect_equal(withheld_reference_rows(table_mark, "secondary_bsi_rate_table",
                                       keys),
               rep(TRUE, 3L))

  # A part withholds no row: the table still prints the row, only without
  # that one figure.
  part_mark <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                   "secondary_bsi_rate_table",
                                   part = "pooled",
                                   keys = c(event_type_key = "hap"))
  expect_equal(withheld_reference_rows(part_mark, "secondary_bsi_rate_table",
                                       keys),
               rep(FALSE, 3L))

  # The reference's entry of the named benchmark index is read by its name,
  # and an index holding nothing answers as nothing withheld.
  expect_equal(withheld_reference_rows(list(ref = row_mark),
                                       "secondary_bsi_rate_table", keys,
                                       dataset_name = "ref"),
               c(FALSE, TRUE, FALSE))
  expect_equal(withheld_reference_rows(list(), "secondary_bsi_rate_table",
                                       keys),
               rep(FALSE, 3L))

  # An unrecorded category is a real row key, named apart from a key whose
  # value is the string "NA" (`.withheld_keys`, R/calc-api.R:2661-2679 at
  # neoipcr commit dce4e0b).
  na_mark <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                 "secondary_bsi_rate_table",
                                 keys = c(event_type_key = NA))
  expect_equal(withheld_reference_rows(
    na_mark, "secondary_bsi_rate_table",
    list(event_type_key = c("nec", NA, "NA"))),
    c(FALSE, TRUE, FALSE))

  # A key column of a different length is the caller's bug, not a short
  # answer: it would leave later key columns unread.
  expect_error(withheld_reference_rows(
    table_mark, "secondary_bsi_rate_table",
    list(event_type_key = c("nec", "hap"),
         measure = "count")),
    "as long as the others")
})

test_that("the Partner secondary-BSI table footnotes the reference cells of a
           withheld row, its follow-up share included", {
  hap <- as.character(fixture_secbsi_own()$event_type_key) == "hap"
  # A whole-row mark blanks every non-key column of the row
  # (`.withheld_blankable_columns`, R/calc-api.R:2781-2790 at dce4e0b),
  # so every reference figure of the row stands blank in the join.
  withheld_table <- fixture_secbsi_own() |>
    dplyr::mutate(dplyr::across(
      dplyr::ends_with("_ref"),
      ~ ifelse(hap, NA_real_, .x)))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = withheld_mark_cells(
      withheld_mark_cells_empty_index(), "secondary_bsi_rate_table",
      keys = c(event_type_key = "hap")))),
    label = "tbl-secondary-bsi-rates")

  note <- "The reference dataset withholds this row."
  marked <- c(header_en$pooled, header_en$q1, header_en$q2, header_en$q3,
              "followup_pooled_ref")
  for (column in marked) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }

  # Nothing else about the table changed: the department's own columns carry
  # no such note, and the reference block stands, so nothing says the
  # reference lacks it.
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)
})

test_that("the Partner secondary-BSI table prints without a reference block
           and names that the reference dataset lacks the table", {
  own_only <- fixture_secbsi_own() |>
    dplyr::select(-dplyr::ends_with("_ref"))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = own_only,
    dataset_names = c("own", "ref")),
    label = "tbl-secondary-bsi-rates")

  notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_match(notes, "carries only the tables its report printed",
               fixed = TRUE)
  # The note renders, not only stands stored.
  expect_match(gt::as_raw_html(tbl),
               "carries only the tables its report printed", fixed = TRUE)
})

test_that("a table standing without the reference block goes unexplained when
           the render holds no reference dataset", {
  own_only <- fixture_secbsi_own() |>
    dplyr::select(-dplyr::ends_with("_ref"))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = own_only,
    dataset_names = "own"),
    label = "tbl-secondary-bsi-rates")

  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)
})

# A merged benchmark table of the rate shape the join produces: the key
# column the engine names for the slot (`.withheld_key_columns`,
# R/calc-api.R:2716-2733, neoipcr commit dce4e0b), the department's own
# figures, and the reference's pooled figure with its quartiles. `extra`
# carries a table's own guard and note columns, as the risk table's patient
# days.
merged_rate_fixture <- function(key_name, key_values, extra = list()) {
  rows <- seq_along(key_values)
  base <- c(
    stats::setNames(list(as.character(key_values)), key_name),
    list(
      n_own = 10L * rows,
      pooled_own = 5 + rows,
      ci_lower_own = 4 + rows,
      ci_upper_own = 6 + rows,
      pooled_ref = 6 + rows,
      ci_lower_ref = 5 + rows,
      ci_upper_ref = 7 + rows,
      q1_ref = 3 + rows,
      q2_ref = 6 + rows,
      q3_ref = 9 + rows))
  do.call(data.frame, c(base, extra, list(stringsAsFactors = FALSE)))
}

# The four tables that join the reference block the same way: slot, table
# chunk, the key column the engine names, the row the case withholds and
# where it stands in the data, and any extra columns of the shape. The
# incidence table gathers its rows under the infection groups and anchors its
# severe-infection stub footnote on the SI row; the risk table orders four
# row groups and anchors stub footnotes on its AWaRe and kangaroo-care rows,
# so its case carries one row per group and those anchors, with the withheld
# row the Access row — whose data position the group order moves apart from
# the display position, pinning that the row mask follows the data.
rate_table_cases <- list(
  list(label = "tbl-incidence-density-rates",
       slot = "incidence_density_rate_table", key = "inf",
       keys = c("si", "nec"), mark = "nec", at = 2L, extra = list()),
  list(label = "tbl-device-associated-incidence-density-rates",
       slot = "dev_ass_incidence_density_rate_table", key = "dev",
       keys = c("cvc", "vs"), mark = "vs", at = 2L, extra = list()),
  list(label = "tbl-surgical-procedure-rates", slot = "surgery_rate_table",
       key = "pro_cat", keys = c("row-a", "row-b"), mark = "row-b",
       at = 2L, extra = list()),
  list(label = "tbl-risk-density-rates", slot = "usage_density_rate_table",
       key = "factor",
       keys = c("cvc", "vs", "ab", "human_milk", "kangaroo_care", "a"),
       mark = "a", at = 6L,
       extra = list(days_own = as.integer(seq_along(1:6) * 100L),
                    rate_own = 5 + seq_len(6))))

test_that("the Partner rate tables footnote the reference cells of a withheld
           row over the pooled column and the quartiles", {
  for (case in rate_table_cases) {
    withheld_row <- merged_rate_fixture(case$key, case$keys, case$extra)
    withheld_row[case$at,
                 c("pooled_ref", "q1_ref", "q2_ref", "q3_ref")] <- NA_real_
    benchmark <- c(
      stats::setNames(list(withheld_row), case$slot),
      list(
        dataset_names = c("own", "ref"),
        withheld = list(ref = withheld_mark_cells(
          withheld_mark_cells_empty_index(), case$slot,
          keys = stats::setNames(case$mark, case$key)))))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)

    note <- "The reference dataset withholds this row."
    marked <- c(header_en$pooled, header_en$q1, header_en$q2,
                header_en$q3)
    for (column in marked) {
      fn <- cell_footnotes(tbl, column)
      expect_equal(names(fn), as.character(case$at), info = case$slot)
      expect_equal(unname(fn[[1]]), note, info = case$slot)
    }
    own_notes <- cell_footnotes(tbl, header_en$count)
    expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
                 0L, info = case$slot)
  }
})

test_that("the Partner rate tables printed without a reference block name the
           reference dataset as lacking the table, and go unexplained without
           a reference dataset", {
  for (case in rate_table_cases) {
    own_only <- merged_rate_fixture(case$key, case$keys, case$extra) |>
      dplyr::select(-dplyr::ends_with("_ref"))
    benchmark <- c(
      stats::setNames(list(own_only), case$slot),
      list(dataset_names = c("own", "ref")))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_match(notes, "carries only the tables its report printed",
                 fixed = TRUE, info = case$slot)

    benchmark$dataset_names <- "own"
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    expect_equal(length(unlist(tbl$`_source_notes`)), 0L, info = case$slot)
  }
})
