# Withheld fixtures for the reports' tests. Every fixture is a real
# `get_benchmark_data()` output of the engine at the pinned commit, marked by
# `withhold_cells()` before the join: the generator
# `reports/tests/tools/generate-withheld-benchmark-fixtures.R` computes the
# own dataset, the marked reference, and the benchmark once per coordinate,
# and this file only reads them back. No fixture builds a slot, merges a
# benchmark table by hand, or reconstructs a withheld index: the tests supply
# coordinates, and everything else about a withheld cell is what the engine
# itself recorded and blanked at generation time.
# reports/tests/fixtures/neoipcr-commit names the commit the fixtures stand
# at; the loader refuses a fixture generated at another one. The naming rule
# lives in `reports/tests/tools/withheld-fixture-names.R`, sourced below, and
# the generator shares it verbatim — a requested coordinate resolves to
# exactly the file that carries it.

# The index-row builder of the shared rule table of
# `helper-withheld-rule.R`, in the shape neoipcr's `withheld_mark()` records
# (R/calc-api.R:2552-2569 of the commit named in
# reports/tests/fixtures/neoipcr-commit): one row per key column of each
# withheld cell, cells numbered in mark order, a cell with no row key one row
# carrying an `NA` `key_column`, and a key with a missing value keeping its
# `key_column` under an `NA` `key_value`. Those case rows are coordinates the
# two matchers answer directly — the reports' matcher in
# `test-withheld-matcher.R`, the engine's own in
# `test-withheld-engine-oracle.R`, which is what vouches them — not cells
# withheld from a dataset, so they stand as recorded rows without a dataset.
# The marks whose rows the engine's own grid holds stand on generated
# fixtures; the rule table below is the home of the cases the grid holds no
# row for (an `NA` key among real ones), which no `withhold_cells()` call can
# record.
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

# The naming rule, shared with the generator; sourced, never restated. The
# source must land in this helper's own environment, where the readers below
# find the naming functions; inside a local() wrapper the environment dies
# with the wrapper and the functions are gone.
names_file <- file.path(testthat::test_path(), "..", "tools",
                        "withheld-fixture-names.R")
if (!file.exists(names_file)) {
  stop("the withheld fixture naming rule is missing at ", names_file)
}
source(names_file, local = TRUE)

withheld_fixtures_dir <- function() {
  file.path(testthat::test_path(), "..", "fixtures", "withheld")
}

withheld_fixture_commit <- local({
  pointer <- file.path(testthat::test_path(), "..", "fixtures",
                       "neoipcr-commit")
  lines <- trimws(readLines(pointer))
  named <- lines[nzchar(lines) & !grepl("^#", lines)]
  if (length(named) == 0L) {
    stop("no commit named in ", pointer, ".")
  }
  named[1]
})

# The stored fixture for one coordinate: family plus the marks a test asks
# for, resolved through the shared hash. A fixture carries its own record of
# the commit it was generated at, read against the pointer file here, so a
# stale regeneration cannot stand under a green suite.
withheld_fixture_read <- function(family, marks) {
  dir <- withheld_fixtures_dir()
  hits <- list.files(dir, pattern = withheld_fixture_pattern(family, marks))
  if (length(hits) != 1L) {
    stop("no withheld fixture for coordinate ",
         substr(withheld_fixture_body(family, marks), 1L, 200L),
         if (length(hits) > 1L) " — the hash is not unique." else
            paste0(" — expected a file matching ",
                   withheld_fixture_pattern(family, marks),
                   "; regenerate with reports/tests/tools/",
                   "generate-withheld-benchmark-fixtures.R."))
  }
  path <- file.path(dir, hits[1])
  fixture <- jsonlite::unserializeJSON(
    rawToChar(readBin(path, raw(), file.size(path))))
  if (!identical(fixture$fixture_commit, withheld_fixture_commit)) {
    stop(basename(path), " was generated at commit ", fixture$fixture_commit,
         ", not the pointer's ", withheld_fixture_commit,
         "; regenerate the fixtures at the pointer's commit.")
  }
  fixture
}

# The stored base pair of a family — no marks — whose slot tables and clean
# datasets the unmarked render cases read: the same engine objects the
# hand-merged fixtures imitated, in the shape the benchmark hands them.
withheld_base <- function(family = "rates") {
  fixture <- withheld_fixture_read(family, list())
  structure(
    list(family = family, own = fixture$own, ref = fixture$ref,
         benchmark = fixture$benchmark),
    class = c("withheld_base", "list"))
}

# The reference dataset's own slot table, as a mark's `slots` argument wants
# it: the stored reference's slot, keys unsuffixed and measures unsuffixed,
# with the family and the slot name carried on it so
# `withheld_dataset_with_marks()` can resolve the coordinate's file. Every
# row a mark may name is an engine grid row, since the slot is the engine's
# own.
withheld_reference_slot <- function(base, table) {
  if (!inherits(base, "withheld_base")) {
    stop("withheld_reference_slot() takes a base from withheld_base().")
  }
  slot <- base$ref[[table]]
  if (is.null(slot)) {
    stop("the stored reference dataset holds no slot ", table, ".")
  }
  attr(slot, "withheld_family") <- base$family
  attr(slot, "withheld_table") <- table
  slot
}

# The stored benchmark for a coordinate: the engine marked the reference with
# exactly these marks before joining, so the returned object carries the
# engine's index in `withheld` (keyed by dataset name, as the chunks read
# it), the blanked figures in its joined slot tables, and the dataset names.
# A test hands it to the render as its `benchmark_data` and reads
# `ds$withheld` for the index. Empty `slots` and `marks` answer with nothing
# withheld — an empty index, as a dataset stored before the withheld surface
# reads.
withheld_dataset_with_marks <- function(slots = list(), marks = list()) {
  if (length(marks) == 0L && length(slots) == 0L) {
    return(structure(list(withheld = withheld_mark_cells_empty_index()),
                     class = "withheld_empty_dataset"))
  }
  first <- slots[[1]]
  family <- attr(first, "withheld_family")
  if (is.null(family)) {
    stop("withheld_dataset_with_marks() needs its slots from ",
         "withheld_reference_slot(); hand-built slots are no longer read.")
  }
  fixture <- withheld_fixture_read(family, marks)
  ds <- fixture$benchmark
  # `withheld` reads back as the reference's own index — the tibble
  # `withhold_cells()` recorded — as a marked dataset's slot does; the tests
  # name it into their benchmark list exactly as they named a dataset's.
  ds$withheld <- if (length(ds$withheld)) ds$withheld$ref else
    withheld_mark_cells_empty_index()
  ds
}

# The benchmark's joined table of one slot: the engine joined and suffixed it
# at generation time, and the withheld figures stand blank in it exactly as
# the mark left them. `ds` is the benchmark from
# `withheld_dataset_with_marks()`; `base` stays in the call shape the
# converted tests keep for readability and is not read.
withheld_reference_join <- function(base, ds, table) {
  joined <- ds[[table]]
  if (is.null(joined)) {
    stop("the withheld benchmark holds no slot ", table, ".")
  }
  joined
}

# The benchmark's table of one slot as it stands when the reference dataset
# lacks that table: the engine's join skips a dataset whose join stamp of the
# slot is NA (R/calc-api.R:696-739 of the commit named in
# reports/tests/fixtures/neoipcr-commit), so what remains is the own side it
# suffixed `_own` and no `_ref` column — not an unsuffixed dataset table,
# which the join never emits. The fixed engine grids hold every table in a
# complete reference, so no mark coordinate can produce this shape; the
# lacking-table cases strip the reference columns from the stored joined slot
# and hand the chunk exactly what the join would have emitted.
withheld_reference_lacking <- function(base, table) {
  joined <- withheld_reference_join(base, base$benchmark, table)
  joined[, !endsWith(names(joined), "_ref"), drop = FALSE]
}
