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

# The four tables whose reference block stands apart: the resistance-test
# table arranges its rows under the render, the antibiotic table carries a
# stub of its own, the detection table adds the Tested share, and the patients
# exposed table joins two measures into one row. Each case marks one whole
# row of the reference dataset; the resistance case takes the row the
# arrangement moves, pinning that the mask follows the arranged order.
resistance_fixture <- function() {
  data.frame(
    cond = c("routine", "routine"),
    abr = c("mrsa", "3gcr"),
    n_own = c(20L, 30L),
    pooled_own = c(50, 60),
    ci_lower_own = c(40, 50), ci_upper_own = c(60, 70),
    n_ref = c(40L, 50L),
    pooled_ref = c(55, 65),
    ci_lower_ref = c(45, 55), ci_upper_ref = c(65, 75),
    q1_ref = c(30, 40), q2_ref = c(55, 65), q3_ref = c(80, 90),
    stringsAsFactors = FALSE)
}

antibiotic_fixture <- function() {
  data.frame(
    display_name = c("Cephalosporins", "Cefotaxime"),
    aware = c("", ""),
    row_id = c("ATC5_J01DD", "J01DD04"),
    atc5_group = c("J01DD", "J01DD"),
    row_type = c("atc5", "substance"),
    n_own = c(20L, 30L),
    pooled_own = c(1.5, 2.5),
    ci_lower_own = c(1, 2), ci_upper_own = c(2, 3),
    n_ref = c(40L, 50L),
    pooled_ref = c(1.8, 2.8),
    ci_lower_ref = c(1.2, 2.2), ci_upper_ref = c(2.4, 3.4),
    q1_ref = c(1, 2), q2_ref = c(1.8, 2.8), q3_ref = c(2.5, 3.5),
    stringsAsFactors = FALSE)
}

# The engine's shape, with the tested columns; the case avoids the NEC row,
# whose note is another table's standing story.
detection_fixture <- function() {
  data.frame(
    inf = c("si", "vai"),
    n_own = c(20L, 30L), total_own = c(40L, 60L), tested_own = c(35L, 55L),
    pooled_own = c(50, 60),
    ci_lower_own = c(40, 50), ci_upper_own = c(60, 70),
    tested_pooled_own = c(85, 90),
    tested_ci_lower_own = c(80, 85), tested_ci_upper_own = c(90, 95),
    n_ref = c(40L, 60L), total_ref = c(70L, 90L), tested_ref = c(65L, 85L),
    pooled_ref = c(55, 65),
    ci_lower_ref = c(45, 55), ci_upper_ref = c(65, 75),
    tested_pooled_ref = c(88, 92),
    tested_ci_lower_ref = c(84, 88), tested_ci_upper_ref = c(92, 96),
    q1_ref = c(30, 40), q2_ref = c(55, 65), q3_ref = c(80, 90),
    stringsAsFactors = FALSE)
}

# One row per factor and measure, as the joined table arrives before the
# chunk pivots the measures into columns.
exposed_fixture <- function() {
  data.frame(
    factor = rep(c("vent", "cvp"), each = 2L),
    measure = rep(c("patients_exposed", "mean_days"), 2L),
    n_own = c(20L, 30L, 40L, 50L),
    pooled_own = c(1, 2, 3, 4),
    ci_lower_own = c(0.5, 1.5, 2.5, 3.5),
    ci_upper_own = c(1.5, 2.5, 3.5, 4.5),
    n_ref = c(25L, 35L, 45L, 55L),
    pooled_ref = c(1.2, 2.2, 3.2, 4.2),
    ci_lower_ref = c(0.6, 1.6, 2.6, 3.6),
    ci_upper_ref = c(1.8, 2.8, 3.8, 4.8),
    q1_ref = c(1, 2, 3, 4), q2_ref = c(1.2, 2.2, 3.2, 4.2),
    q3_ref = c(1.4, 2.4, 3.4, 4.4),
    q1_ci_lower_ref = c(0.9, 1.9, 2.9, 3.9),
    q1_ci_upper_ref = c(1.1, 2.1, 3.1, 4.1),
    q2_ci_lower_ref = c(1.1, 2.1, 3.1, 4.1),
    q2_ci_upper_ref = c(1.3, 2.3, 3.3, 4.3),
    q3_ci_lower_ref = c(1.3, 2.3, 3.3, 4.3),
    q3_ci_upper_ref = c(1.5, 2.5, 3.5, 4.5),
    quartile_departments_own = c(3L, 3L, 3L, 3L),
    quartile_departments_ref = c(4L, 4L, 4L, 4L),
    stringsAsFactors = FALSE)
}

test_that("the Partner resistance-test table footnotes the withheld row the
           arrangement moves, over the pooled column and the quartiles", {
  note <- "The reference dataset withholds this row."
  # The MRSA row stands first in the data and second once the chunk arranges
  # by its composite stub key; the mask must follow the arrangement.
  withheld_table <- resistance_fixture()
  withheld_table[1, c("pooled_ref", "q1_ref", "q2_ref", "q3_ref")] <- NA_real_
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    resistance_test_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = withheld_mark_cells(
      withheld_mark_cells_empty_index(), "resistance_test_rate_table",
      keys = c(cond = "routine", abr = "mrsa")))),
    label = "tbl-resistance-test-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

test_that("the Partner antibiotic-utilization table footnotes the withheld
           row and keeps the AWaRe badge first among the printed columns", {
  note <- "The reference dataset withholds this row."
  withheld_table <- antibiotic_fixture()
  withheld_table[2, c("pooled_ref", "q1_ref", "q2_ref", "q3_ref")] <- NA_real_
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = withheld_mark_cells(
      withheld_mark_cells_empty_index(), "antibiotic_utilization_table",
      keys = c(row_id = "J01DD04", atc5_group = "J01DD")))),
    label = "tbl-antibiotic-utilization")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
  # The badge stands directly after the stub: its column is the first
  # printed column of the table.
  bh <- tbl$`_boxhead`
  printed <- as.character(unlist(bh$var[
    !bh$type %in% c("hidden", "row_group", "stub")]))
  expect_equal(printed[1], "aware")
})

test_that("the Partner detection table footnotes the withheld row over the
           quartiles and the reference's Tested share", {
  note <- "The reference dataset withholds this row."
  withheld_table <- detection_fixture()
  withheld_table[2, c("pooled_ref", "q1_ref", "q2_ref", "q3_ref",
                     "tested_pooled_ref")] <- NA_real_
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = withheld_mark_cells(
      withheld_mark_cells_empty_index(),
      "infectious_agent_detection_rate_per_inf_type_table",
      keys = c(inf = "vai")))),
    label = "tbl-infectious-agent-detection-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  # The reference's Tested share carries the note too; the footnote reader
  # reads the stored column name, which is the joined name the chunk only
  # relabels for display. The department's own share carries none.
  tested <- cell_footnotes(tbl, "tested_pooled_ref")
  expect_equal(names(tested), "2")
  expect_equal(unname(tested[[1]]), note)
  own_tested <- cell_footnotes(tbl, header_en$tested)
  expect_equal(length(grep("withholds this row", own_tested, fixed = TRUE)),
               0L)
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

test_that("the Partner patients-exposed table footnotes each measure's
           withheld reference figures on their own block", {
  note <- "The reference dataset withholds this row."
  # The reference withholds the exposed share of one factor and the mean
  # days of the other: the wide row shows one blanked block each, and each
  # block's note must stand on its own rows.
  withheld_table <- exposed_fixture()
  withheld_table[withheld_table$factor == "cvp" &
                   withheld_table$measure == "patients_exposed",
                 c("pooled_ref", "q1_ref", "q2_ref", "q3_ref")] <- NA_real_
  withheld_table[withheld_table$factor == "vent" &
                   withheld_table$measure == "mean_days",
                 c("pooled_ref", "q1_ref", "q2_ref", "q3_ref")] <- NA_real_
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = {
      # Sequential marking, as the engine numbers cells in mark order:
      # starting each mark from an empty index would number both cells 1
      # and fuse them into one impossible coordinate.
      pe_mark <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                     "patients_exposed_table",
                                     keys = c(factor = "cvp",
                                              measure = "patients_exposed"))
      withheld_mark_cells(pe_mark, "patients_exposed_table",
                          keys = c(factor = "vent",
                                   measure = "mean_days"))
    })),
    label = "tbl-patients-exposed")

  # The columns keep their joined names under the shared headers.
  for (column in c("pooled_exp", "q1_exp", "q2_exp", "q3_exp")) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  for (column in c("pooled_days", "q1_days", "q2_days", "q3_days")) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "1", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  # The department's own figures carry no such note: only the eight
  # blanked reference cells above do.
  all_notes <- tbl$`_footnotes`
  all_notes <- all_notes[all_notes$locname == "data" &
                           grepl(note, all_notes$footnotes, fixed = TRUE), ]
  expect_equal(nrow(all_notes), 8L)
})

# The shape the classification engine hands the three infectious-agent
# tables: tree rows keyed by node identifiers in the engine's own key
# formats, as `helper-engine-fixtures.R` keeps them, the printed label in
# `group`, and the resistance-category tables carrying `abr` as the engine's
# factor. Two species rows; the case withholds the second.
engine_rows_fixture <- function(abr = NULL) {
  base <- list(
    node_id = c("LPSN|species/staphylococcus-aureus",
                "LPSN|species/escherichia-coli"),
    parent_id = c("NeoIPC|63", "LPSN|genus/escherichia"),
    rank = c("Species", "Species"),
    level = c(3L, 3L),
    group = c("Staphylococcus aureus", "Escherichia coli"),
    n_own = c(20L, 30L),
    total_own = c(40L, 60L),
    pooled_own = c(50, 60),
    ci_lower_own = c(40, 50), ci_upper_own = c(60, 70),
    n_ref = c(40L, 60L),
    total_ref = c(70L, 90L),
    pooled_ref = c(55, 65),
    ci_lower_ref = c(45, 55), ci_upper_ref = c(65, 75),
    q1_ref = c(30, 40), q2_ref = c(55, 65), q3_ref = c(80, 90),
    quartile_departments_ref = c(4L, 4L))
  if (!is.null(abr)) {
    base$abr <- factor(abr, levels = c("3gcr", "car", "cor", "mrsa", "vre"))
  }
  do.call(data.frame, c(base, list(stringsAsFactors = FALSE)))
}

# A whole-row mark blanks every non-key column of its row
# (`.withheld_blankable_columns`, R/calc-api.R:2781-2790 at dce4e0b); the
# key columns of these tables carry no `_ref` suffix, so marking the
# withheld second row is exactly its reference columns falling to NA.
withhold_second_row <- function(table) {
  ref <- endsWith(names(table), "_ref")
  table[2, ref] <- NA_real_
  table
}

test_that("the Partner infectious-agent-per-infection table footnotes the
           reference cells of a withheld row", {
  note <- "The reference dataset withholds this row."
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_agent_table =
      withhold_second_row(engine_rows_fixture()),
    dataset_names = c("own", "ref"),
    withheld = list(ref = withheld_mark_cells(
      withheld_mark_cells_empty_index(),
      "infectious_agent_detection_rate_per_agent_table",
      keys = c(node_id = "LPSN|species/escherichia-coli",
               group = "Escherichia coli")))),
    label = "tbl-agent-per-infection-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

test_that("the Partner resistance-category infection table footnotes the
           reference cells of a withheld row", {
  note <- "The reference dataset withholds this row."
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    abr_infection_rate_table = {
      abr_rows <- withhold_second_row(engine_rows_fixture(
        abr = c("3gcr", "3gcr")))
      abr_rows$tested_pooled_own <- c(85, 90)
      abr_rows
    },
    dataset_names = c("own", "ref"),
    withheld = list(ref = withheld_mark_cells(
      withheld_mark_cells_empty_index(), "abr_infection_rate_table",
      keys = c(abr = "3gcr", node_id = "LPSN|species/escherichia-coli",
               group = "Escherichia coli")))),
    label = "tbl-abr-infection-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

test_that("the Partner infectious-agent resistance table footnotes the
           reference cells of a withheld row", {
  note <- "The reference dataset withholds this row."
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_resistance_rate_table = {
      resistance_rows <- withhold_second_row(engine_rows_fixture(
        abr = c("3gcr", "3gcr")))
      resistance_rows$tested_pooled_own <- c(85, 90)
      resistance_rows$tested_ci_lower_own <- c(80, 85)
      resistance_rows$tested_ci_upper_own <- c(90, 95)
      resistance_rows$tested_n_own <- c(35L, 55L)
      resistance_rows$tested_total_own <- c(38L, 58L)
      resistance_rows
    },
    dataset_names = c("own", "ref"),
    withheld = list(ref = withheld_mark_cells(
      withheld_mark_cells_empty_index(),
      "infectious_agent_resistance_rate_table",
      keys = c(abr = "3gcr", node_id = "LPSN|species/escherichia-coli",
               group = "Escherichia coli")))),
    label = "tbl-organism-resistance-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

lacking_note <- "carries only the tables its report printed"
lacking_cases <- list(
  list(label = "tbl-resistance-test-rate",
       slot = "resistance_test_rate_table", fixture = resistance_fixture),
  list(label = "tbl-antibiotic-utilization",
       slot = "antibiotic_utilization_table", fixture = antibiotic_fixture),
  list(label = "tbl-infectious-agent-detection-rate",
       slot = "infectious_agent_detection_rate_per_inf_type_table",
       fixture = detection_fixture),
  list(label = "tbl-patients-exposed",
       slot = "patients_exposed_table", fixture = exposed_fixture))

test_that("the four tables printed without a reference block name the
           reference dataset as lacking the table, and go unexplained without
           a reference dataset", {
  for (case in lacking_cases) {
    own_only <- case$fixture() |>
      dplyr::select(-dplyr::ends_with("_ref"))
    benchmark <- c(
      stats::setNames(list(own_only), case$slot),
      list(dataset_names = c("own", "ref")))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_match(notes, lacking_note, fixed = TRUE, info = case$slot)

    benchmark$dataset_names <- "own"
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_equal(length(grep(lacking_note, notes, fixed = TRUE)), 0L,
                 info = case$slot)
  }
})
