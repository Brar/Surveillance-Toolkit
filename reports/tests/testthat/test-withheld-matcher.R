# The reports' matcher answers the coverage rule of neoipcr's internal
# `withheld_is_withheld()` (R/calc-api.R:3049-3080 of the commit named in
# reports/tests/fixtures/neoipcr-commit) over the cases the two sides share in
# `helper-withheld-rule.R`; the engine itself answers the same table in
# `test-withheld-engine-oracle.R`. `withheld.R` names the rule's lines.

test_that("the matcher answers the shared rule's cases", {
  for (case in withheld_rule_cases()) {
    index <- withheld_rule_case_index(case)
    expect_equal(
      withheld_is_withheld(index, case$table, part = case$part,
                           keys = case$keys),
      case$expect,
      info = case$label)
  }
})

# The engine records every coordinate the dataset cases below mark, so
# it is required where they begin: without it a green file would vouch for
# marking that never happened. The CI reports-test step installs the pinned
# commit; a local run names a library carrying it on the library path. The
# rule cases above answer the reports' matcher alone and stand without it.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures; the CI ",
           "reports-test step installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

test_that("the matcher reads a dataset's own slot and a benchmark's named entry", {
  dataset <- withheld_dataset_with_marks(
    list(n_patients = withheld_reference_slot(withheld_base(),
                                              "n_patients")),
    list(list(table = "n_patients", part = "total")))
  index <- dataset$withheld
  expect_true(withheld_is_withheld(dataset, "n_patients", part = "total"))
  expect_false(withheld_is_withheld(dataset, "n_patients",
                                    part = "severe_infection"))
  benchmark <- list(ref = index)
  expect_true(withheld_is_withheld(benchmark, "n_patients", part = "total",
                                   dataset_name = "ref"))
  # A dataset named in no entry of the exported index withholds nothing
  # (R/calc-api.R:743-753 at the pinned commit: the entry appears only for
  # a dataset with rows in its index).
  expect_false(withheld_is_withheld(benchmark, "n_patients", part = "total",
                                    dataset_name = "own"))
})

test_that("an empty or absent index answers nothing", {
  expect_false(withheld_is_withheld(withheld_mark_cells_empty_index(),
                                    "n_patients", part = "total"))
  expect_false(withheld_is_withheld(list(), "n_patients", part = "total"))
  expect_false(withheld_is_withheld(
    withheld_dataset_with_marks(list()), "n_patients", part = "total"))
})

test_that("a malformed query key is refused, as the engine refuses it", {
  index <- withheld_dataset_with_marks(
    list(n_patients = withheld_reference_slot(withheld_base(),
                                              "n_patients")),
    list(list(table = "n_patients", part = "total")))$withheld
  # An unnamed key would sign as no key at all and let a whole-table mark
  # answer for a row; the engine refuses the same query (`.withheld_keys`,
  # R/calc-api.R:3122-3140 at the pinned commit).
  expect_error(withheld_is_withheld(index, "n_patients", part = "total",
                                    keys = c("si")),
               class = "neoipc_withheld_unnamed_keys")
  expect_error(withheld_is_withheld(index, "n_patients", part = "total",
                                    keys = c(inf = "si", inf = "bsi")),
               class = "neoipc_withheld_unnamed_keys")
  # A well-formed query is answered by the rule, not refused: the index's
  # keyless mark over `n_patients` constrains no key of the table, so it
  # covers a fuller key inside that table as the coverage rule gives it.
  expect_true(withheld_is_withheld(index, "n_patients", part = "total",
                                   keys = c(inf = "si")))
})

# Which printed rows the reference quartiles are withheld from, as the
# Partner setup reads it (`reports/Partner-Report/_setup.qmd`, state
# `reference_withheld`): the reading answers each printed row through the
# matcher at the quartile parts alone, so a row taken on one of its
# quartiles is covered and its neighbours are not. The marks name two
# rows of the incidence table's engine grid, one on its third quartile
# and one on its first.
test_that("the quartile reading covers a printed row withheld on one of its
           quartiles alone", {
  slot <- "incidence_density_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q3", keys = c(inf = "nec")),
         list(table = slot, part = "q1", keys = c(inf = "si"))))
  table_data <- data.frame(inf = c("si", "bsi", "nec"),
                           stringsAsFactors = FALSE)
  covered <- withheld_reference_quartile_rows(ds$withheld, slot, table_data)
  expect_equal(covered, c(TRUE, FALSE, TRUE))
})

# A joined table of the infectious agents detected: the reference prints the
# first row, lacks the second and the fourth, and stands withheld in its
# overall figures on the third, whose sepsis count prints.
removal_joined <- function() {
  data.frame(
    node_id = c("1", "2", "3", "4"),
    group = c("Bacteria", "E. coli", "S. aureus", "Fungi"),
    n_own = c(9L, 4L, 3L, 1L),
    n_ref = c(40L, NA, NA, NA),
    q1_ref = c(1, NA, NA, NA),
    q3_ref = c(3, NA, NA, NA),
    n_bsi_ref = c(12L, NA, 7L, NA),
    stringsAsFactors = FALSE)
}

removal_index <- function(slot, keys = character()) {
  withheld_mark_cells(NULL, slot, part = "row_removed", keys = keys)
}

# neoipcr records the rows it takes out of a reference's table without a key,
# since a key would name what the removal hides. In a joined table the removed
# rows are those on which the reference has no figure at all, so that a row
# the reference prints, one of whose figures it withholds, stands apart.
test_that("a keyless removal covers the joined rows the reference lacks", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  joined <- removal_joined()
  keys <- list(node_id = joined$node_id, group = joined$group)
  index <- removal_index(slot)
  expect_identical(
    withheld_reference_rows(index, slot, keys, joined = joined),
    c(FALSE, TRUE, FALSE, TRUE))
  # The figures of a standing row are not covered by it: a mark of their own
  # would have to name them.
  expect_identical(
    withheld_reference_measure(index, slot, "q1", keys), rep(FALSE, 4))
  expect_identical(
    unname(withheld_reference_columns(index, slot, c("n", "q1"))),
    c(FALSE, FALSE))
  expect_identical(
    withheld_reference_quartile_rows(index, slot, joined),
    c(FALSE, TRUE, FALSE, TRUE))
  # Another table's removal reaches no row of this one.
  expect_identical(
    withheld_reference_rows(removal_index("resistance_test_rate_table"), slot,
                            keys, joined = joined),
    rep(FALSE, 4))
  # Without a removal in the index, a row the reference lacks is not withheld.
  expect_identical(
    withheld_reference_rows(withheld_mark_cells_empty_index(), slot, keys,
                            joined = joined),
    rep(FALSE, 4))
})

test_that("a table removed whole is withheld in every joined row", {
  slot <- "resistance_test_rate_table"
  joined <- data.frame(cond = c("routine", "routine"), abr = c("3gcr", "mrsa"),
                       n_own = c(5L, 2L), pooled_ref = NA_real_,
                       q1_ref = NA_real_, q3_ref = NA_real_,
                       stringsAsFactors = FALSE)
  index <- removal_index(slot)
  expect_identical(
    withheld_reference_rows(index, slot,
                            list(cond = joined$cond, abr = joined$abr),
                            joined = joined),
    c(TRUE, TRUE))
  expect_identical(withheld_reference_quartile_rows(index, slot, joined),
                   c(TRUE, TRUE))
  # A caller without the joined table in hand cannot tell the rows apart and
  # takes the engine's own answer, which covers them all.
  expect_identical(
    withheld_reference_rows(index, slot,
                            list(cond = joined$cond, abr = joined$abr)),
    c(TRUE, TRUE))
})

# NEOIPC-PERMANENT(dataset-format): this test pins a removal recorded under
# the row's keys, as some stored datasets hold it; see
# `withheld_removed_row_part` in reports/common/withheld.R.
test_that("a keyed removal covers its row alone", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  joined <- removal_joined()
  keys <- list(node_id = joined$node_id, group = joined$group)
  index <- removal_index(slot, c(node_id = "2", group = "E. coli"))
  expect_identical(
    withheld_reference_rows(index, slot, keys, joined = joined),
    c(FALSE, TRUE, FALSE, FALSE))
  expect_identical(
    withheld_reference_quartile_rows(index, slot, joined),
    c(FALSE, TRUE, FALSE, FALSE))
})

# The reports' mirror of the engine's key columns: the reading above locates
# marks by these columns, and the engine keys each slot's marks by
# `.withheld_key_columns` (R/calc-api.R:3177-3194 at the pin). The mirror
# and the engine must agree slot for slot, or a mark locates rows the
# reading never finds. The engine's internal list answers through the
# installed pin, which the CI reports-test step installs.
test_that("the reports' slot key columns mirror the engine's at the pin", {
  expect_identical(withheld_slot_key_columns,
                   neoipcr:::.withheld_key_columns)
})
