# The withheld-coordinate reader both reports share. A dataset names each cell
# it withholds by its coordinate — slot, part, and row keys — in the index the
# engine records as the dataset's `withheld` slot; a cell the dataset withholds
# and a cell it lacks are told apart only by whether the index holds the
# coordinate (the representation comment of R/calc-api.R:2498-2524 and the
# matcher of R/calc-api.R:2588-2619, neoipcr commit dce4e0b). Those lines hold
# the rule this file applies, restated for the two reports alone because that
# commit does not export the matcher, only the data it reads.

# The signature of a cell's key pairs, as the engine computes it
# (`.withheld_signature`, R/calc-api.R:2690-2698 at dce4e0b): every pair is
# self-delimiting and an NA value is named apart from an empty one, so the pair
# "inf=NA" — an unrecorded category, a real coordinate (R/calc-api.R:2661-2679
# at dce4e0b) — never matches a pair whose value is the string "NA", nor either
# a keyless coordinate.
withheld_key_signature <- function(key_column, key_value) {
  keep <- !is.na(key_column)
  kc <- key_column[keep]
  if (length(kc) == 0L) return(character())
  kv <- key_value[keep]
  n <- ifelse(is.na(kv), -1L, nchar(kv))
  sort(sprintf("%d:%d:%s:%s", nchar(kc), n, kc, ifelse(is.na(kv), "", kv)))
}

# The withheld index of one render's worth of datasets: a dataset's own slot
# `withheld`, as the engine initializes it (R/calc-api.R:244 and :477 at
# dce4e0b); or, for the Partner Report, the entry of the named list
# `benchmark_data$withheld`, which `get_benchmark_data()` records per dataset
# under the dataset's name (R/calc-api.R:715-725 at dce4e0b) — pass that name
# as `dataset_name` to read one dataset's index out of the list. A slot or an
# entry that is absent withholds nothing.
withheld_dataset_index <- function(dataset, dataset_name = NULL) {
  if (!is.null(dataset_name)) return(dataset[[dataset_name]])
  dataset[["withheld"]]
}

# Whether the index of `dataset` (resolved as in `withheld_dataset_index()`, or
# the index tibble itself) holds a withheld coordinate covering `table`, `part`,
# and the named character `keys`. A mark answers the query when it names no
# part the query does not — an empty part answers every part of its row — and
# constrains no key the query leaves open: its key pairs are a subset of the
# query's key pairs, in any order (the coverage rule, R/calc-api.R:2571-2579
# at dce4e0b). A FALSE answers "not withheld", never "the dataset has the
# figure": a caller distinguishes withheld from lacking by the coordinate's
# standing here against the figures' own presence.
withheld_is_withheld <- function(dataset, table, part = "",
                                 keys = character(),
                                 dataset_name = NULL) {
  index <- if (is.data.frame(dataset)) dataset else
    withheld_dataset_index(dataset, dataset_name)
  if (is.null(index) || !is.data.frame(index) || nrow(index) == 0L) {
    return(FALSE)
  }
  if (length(table) != 1L || length(part) != 1L ||
      is.na(table) || is.na(part)) {
    return(FALSE)
  }
  # The engine refuses a malformed query key before signing it (`.withheld_keys`,
  # R/calc-api.R:2661-2679 at dce4e0b); an unnamed or repeated one is a caller
  # bug, and answering it would read a whole-table mark as the caller's row.
  if (length(keys) > 0L &&
      (is.null(names(keys)) || anyNA(names(keys)) ||
       any(names(keys) == "") || anyDuplicated(names(keys)) > 0L)) {
    stop("withheld_is_withheld() needs every query key named with its column")
  }
  wanted <- withheld_key_signature(names(keys), unname(keys))
  rows <- !is.na(index$table) & index$table == table
  for (cell in unique(index$cell[rows])) {
    held <- index$cell == cell
    mark_part <- index$part[held][1]
    # A restored index row with a missing part or table names no coordinate
    # and answers no query (R/calc-api.R:2596 and :2600-2603 at dce4e0b).
    if (is.na(mark_part)) next
    if (identical(mark_part, "") || mark_part == part) {
      mark_keys <- withheld_key_signature(index$key_column[held],
                                          index$key_value[held])
      if (all(mark_keys %in% wanted)) return(TRUE)
    }
  }
  FALSE
}

# Which printed rows of one table the dataset withholds as whole rows.
# `key_values` is a list with one vector per key column of the table, each
# vector holding that key's value of one printed row in table order; the
# answer is TRUE for a row whose keys the index holds a mark over — the
# whole-table mark, or the mark of the row with exactly those keys. A mark
# of a part withholds no row: the table prints that row, only without the
# one figure. The row note therefore stands apart from a blanked cell the
# dataset never had. The engine names each slot's key columns in
# `.withheld_key_columns` and blanks every non-key column of a whole-row
# mark's row (R/calc-api.R:2716-2733 and :2781-2790, neoipcr commit dce4e0b).
withheld_reference_rows <- function(dataset, table, key_values,
                                    dataset_name = NULL) {
  if (length(key_values) == 0L) {
    return(logical())
  }
  # A key column of a different length means the caller's table is not what
  # its own answer is about; answering from the first column alone would
  # leave later key columns unread.
  column_lengths <- vapply(key_values, length, integer(1))
  if (any(column_lengths != column_lengths[[1]])) {
    stop("withheld_reference_rows() needs every key column as long as the others")
  }
  if (column_lengths[[1]] == 0L) {
    return(logical())
  }
  n <- column_lengths[[1]]
  vapply(seq_len(n), function(i) {
    keys <- vapply(key_values, function(column) as.character(column[[i]]),
                   character(1))
    withheld_is_withheld(dataset, table, dataset_name = dataset_name,
                         keys = keys)
  }, logical(1))
}

# Which printed reference measures a dataset withholds in whole columns.
# `parts` names the measures, by the column names of the dataset's own slot
# table; the answer is a named logical over them, TRUE where the index holds
# a mark of that part with no row keys — the mark that blanks the measure of
# every row at once (`.withheld_blank_cell`, R/calc-api.R:2832-2839, neoipcr
# commit dce4e0b). A whole-table mark, which names no part and no row,
# answers every part; a mark with row keys withholds single rows and no
# whole column, and a whole-row mark — no part, but row keys — likewise. The
# readings stand apart from `withheld_reference_rows()`: a keyless part mark
# answers only this function and a whole-row mark only that one, so a blank
# figure carries one note; a whole-table mark answers both and reads as every
# cell withheld. A whole-table mark names no part, so unlike a part mark it
# is not confined to columns of the reading's own dataset; the chunks
# therefore filter the labels the answer yields against the built table
# before placing their notes, and a withheld measure a table does not print
# stands unnoted rather than aborting the build.
withheld_reference_columns <- function(dataset, table, parts,
                                       dataset_name = NULL) {
  hit <- stats::setNames(rep(FALSE, length(parts)), parts)
  index <- if (is.data.frame(dataset)) dataset else
    withheld_dataset_index(dataset, dataset_name)
  if (is.null(index) || !is.data.frame(index) || nrow(index) == 0L) {
    return(hit)
  }
  if (length(table) != 1L || is.na(table)) {
    return(hit)
  }
  rows <- !is.na(index$table) & index$table == table
  for (cell in unique(index$cell[rows])) {
    held <- index$cell == cell
    mark_part <- index$part[held][1]
    # A restored index row with a missing part names no coordinate (as in
    # `withheld_is_withheld()`); keys name the mark's rows, and their absence
    # is what spreads the mark over every row of the measure.
    if (is.na(mark_part) || any(!is.na(index$key_column[held]))) next
    if (identical(mark_part, "")) {
      hit[] <- TRUE
      break
    }
    hit[parts == mark_part] <- TRUE
  }
  hit
}
