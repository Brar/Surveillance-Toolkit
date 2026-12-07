# Hand-built withheld indices, in the shape neoipcr's `withheld_mark()`
# records them (R/calc-api.R:2552-2569 of commit dce4e0b of the neoipcr
# repository): one row per key column of each withheld cell, cells numbered in
# mark order, a cell with no row key one row carrying an `NA` `key_column`, and
# a key with a missing value keeping its `key_column` under an `NA`
# `key_value`. The engine's own marking needs neoipcr, which the reports'
# helper suite does not install; these fixtures stand in the same way the
# shapes of `helper-engine-fixtures.R` do, documented against the engine at
# that commit. `withheld_mark_cells()` is that marking rebuilt for the
# fixtures alone, never a call into the engine.

withheld_mark_cells <- function(index, table, part = "", keys = character()) {
  if (is.null(index)) index <- withheld_mark_cells_empty_index()
  if (is.null(part)) part <- ""
  if (is.null(keys)) keys <- character()
  key_column <- names(keys)
  n <- length(key_column)
  cell <- if (nrow(index) == 0L) 1L else max(index$cell) + 1L
  rbind(index, data.frame(
    cell = rep(cell, max(n, 1L)),
    table = rep(table, max(n, 1L)),
    part = rep(part, max(n, 1L)),
    key_column = if (n == 0L) NA_character_ else key_column,
    key_value = if (n == 0L) NA_character_ else unname(keys),
    stringsAsFactors = FALSE))
}

withheld_mark_cells_empty_index <- function() {
  data.frame(cell = integer(), table = character(), part = character(),
             key_column = character(), key_value = character(),
             stringsAsFactors = FALSE)
}

# A dataset standing in for one of the engine's calculated datasets for the
# matcher's dataset-level reading: a list whose `withheld` slot holds the
# index, as `calculate_reference_data()` and `calculate_department_data()`
# write it (R/calc-api.R:244 and :477 at dce4e0b).
withheld_dataset_with_index <- function(index) {
  list(withheld = index)
}
