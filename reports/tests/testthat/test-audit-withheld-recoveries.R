# The withheld-recovery audit of the rehearsal's datasets: the core under
# `reports/common/audit-withheld.R` reads a published dataset (its `withheld`
# index and blanked cells) beside the unwithheld twin of the same calculation,
# and reports every withheld figure the printed figures give back exactly.
# The fixtures are synthetic and in the engine's real shapes — one-row summary
# tibbles with a `total` column, the infections-by-type table keyed `inf_type`
# with its count column `total`, case-mix figures with their axis pieces, and
# scalar counts — provided by `helper-audit-fixtures.R`; the pins against the
# installed engine stand in `test-audit-engine-pins.R`, which requires the
# engine rather than skipping without it. One fixture plants a leak: a
# withheld count the declared division sum hands back to the reader, which the
# audit must catch.

audit_common <- "../../common"
if (!dir.exists(audit_common)) {
  audit_common <- "reports/common"
}
source(file.path(audit_common, "audit-withheld.R"), local = TRUE)

# The entry script and the example identity file for the command-line smoke:
# found by walking up from wherever the suite is driven (testthat runs a file
# from its own directory; a runner may stand anywhere in the repository).
audit_resolve <- function(relative) {
  dir <- normalizePath(getwd(), winslash = "/")
  repeat {
    candidate <- file.path(dir, relative)
    if (file.exists(candidate)) {
      return(candidate)
    }
    parent <- dirname(dir)
    if (identical(parent, dir)) {
      rlang::abort(sprintf("cannot find %s above %s", relative, dir),
                   class = "audit_fixture_path")
    }
    dir <- parent
  }
}
audit_entry <- audit_resolve("scripts/Audit-WithheldRecoveries.R")
audit_example <- audit_resolve("scripts/audit-identities-example.R")

# Runs the entry script in a fresh R session: `system2` reports a zero exit
# as a `NULL` status attribute and a non-zero exit as a warning carrying the
# status; both read here as one integer exit code.
audit_run_entry <- function(args) {
  output <- withCallingHandlers(
    system2(file.path(R.home("bin"), "Rscript"),
            c("--vanilla", shQuote(audit_entry), args),
            stdout = TRUE, stderr = TRUE),
    warning = function(w) invokeRestart("muffleWarning"))
  status <- attr(output, "status")
  list(status = if (is.null(status)) 0L else as.integer(status),
       output = output)
}

# --- Fixture builders -------------------------------------------------------

# The four birth-weight parts and one gestational-age edition of the fixture
# division sum: the overall row of infections by type splits over the two
# published classes and the rest, every figure standing at the edition's own
# count, except where a mark withholds. The overall edition prints its row;
# bw500's row is withheld by a whole-row mark; bw1000 and bwrest print.
audit_fx_division <- function(overall_n, rest_prints = TRUE,
                              bw1000_withheld = FALSE, ga24_n = 21,
                              bw500_part = "", ga24_withheld = FALSE) {
  bw500_marks <- list(audit_fx_mark("n_infections", bw500_part,
                                    c(inf_type = "bsi")))
  bw1000_marks <- if (bw1000_withheld)
    list(audit_fx_mark("n_infections", "", c(inf_type = "bsi")))
  else list()
  bwrest_marks <- if (!rest_prints)
    list(audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  else list()
  ga24_marks <- if (ga24_withheld)
    list(audit_fx_mark("n_infections", "", c(inf_type = "bsi")))
  else list()

  editions <- list(
    list(name = "overall", count = overall_n, patients = overall_n,
         marks = list()),
    list(name = "bw500", count = 17L, patients = 17L, marks = bw500_marks),
    list(name = "bw1000", count = 8L, patients = 8L, marks = bw1000_marks),
    list(name = "bwrest", count = 0L, patients = 0L, marks = bwrest_marks),
    list(name = "ga24", count = ga24_n, patients = ga24_n,
         marks = ga24_marks))
  built <- lapply(editions, function(e) {
    twin <- list(n_patients = audit_fx_patients(e$patients),
                 n_infections = audit_fx_infections(e$count))
    audit_fx_pair(e$name, twin, e$marks)
  })
  names(built) <- vapply(built, function(e) e$name, character(1))
  built
}

# The division sum of the infections count: the overall row equals the two
# published classes and the rest, so the withheld class figure follows from
# what prints, once every component prints.
audit_fx_identities <- list(
  list(
    name = "bw-division-n-infections-bsi",
    target = list(edition = "bw500", table = "n_infections", part = "total",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list(
      list(edition = "bw1000", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")),
      list(edition = "bwrest", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")))))

audit_fx_run <- function(editions, identities,
                         printed_equal = TRUE,
                         slot_keys = audit_fx_slot_keys) {
  audit_recoveries(
    editions, identities,
    slot_keys = slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces,
    printed_equal = printed_equal)
}

audit_fx_figure_identity <- function(name, total_edition, component_editions,
                                      bin = "1000") {
  coord <- function(edition) {
    list(edition = edition, table = "birth_weight_figure",
         part = "frequency", keys = c(birth_weight_cat = bin))
  }
  list(
    name = name,
    target = list(edition = "bw500", table = "birth_weight_figure",
                  part = "frequency", keys = c(birth_weight_cat = bin)),
    total = coord(total_edition),
    components = lapply(component_editions, coord))
}

# --- The planted leak -------------------------------------------------------

test_that("the audit catches a withheld figure a printed division sum gives back exactly", {
  findings <- audit_fx_run(audit_fx_division(overall_n = 25L),
                           audit_fx_identities)
  rows <- findings[findings$status == "recovered", ]
  expect_identical(nrow(rows), 1L)
  target <- rows[rows$table == "n_infections" & rows$measure == "total" &
                   rows$edition == "bw500", ]
  expect_identical(target$true_value, 17)
  expect_identical(target$candidate, 17)
  expect_identical(target$identity, "bw-division-n-infections-bsi")
  # The engine stores every count in a one-row or keyed summary with a
  # `total` column; the identity's recovery reads that column, and the
  # findings' `cell` carries the withheld index's own identifier.
  expect_identical(target$cell, 1L)
})

test_that("the audit reports no recovery where the arithmetic misses, and records what it evaluated", {
  # The same fixture with the overall row at 27: the sum evaluates to 19, not
  # the withheld 17, and the audit must say so — while still proving the
  # identity fired, because a finding that never evaluated cannot be told
  # from a check that never ran.
  findings <- audit_fx_run(audit_fx_division(overall_n = 27L),
                           audit_fx_identities)
  target <- findings[findings$edition == "bw500" &
                       findings$table == "n_infections" &
                       findings$measure == "total", ]
  expect_identical(nrow(target), 1L)
  expect_identical(target$status, "not-given-back")
  expect_identical(target$candidate, 19)
  expect_identical(sum(findings$status == "recovered"), 0L)
})

test_that("the audit lists every measure a whole-row mark withholds, and only the one a part mark withholds", {
  findings <- audit_fx_run(audit_fx_division(overall_n = 27L),
                           audit_fx_identities)
  whole_row <- findings[findings$edition == "bw500" &
                          findings$table == "n_infections", ]
  expect_identical(sort(whole_row$measure),
                   c("pooled_mean", "q1", "q2", "q3", "total"))
  expect_identical(whole_row$true_value[whole_row$measure == "total"], 17)

  part_findings <- audit_fx_run(
    audit_fx_division(overall_n = 27L, bw500_part = "total"),
    audit_fx_identities)
  bw <- part_findings[part_findings$edition == "bw500" &
                        part_findings$table == "n_infections", ]
  expect_identical(bw$measure, "total")
})

# --- Coverage: a withheld component makes an identity inert ------------------

test_that("an identity never fires over a component its own edition withholds", {
  # bw1000's row stands withheld as well: a reader cannot subtract a blank, so
  # the sum cannot give bw500's count back and the audit must not claim it did.
  findings <- audit_fx_run(
    audit_fx_division(overall_n = 25L, bw1000_withheld = TRUE),
    audit_fx_identities)
  expect_identical(sum(findings$status == "recovered"), 0L)
  bw <- findings[findings$edition == "bw500" & findings$measure == "total" &
                   findings$table == "n_infections", ]
  expect_true(is.na(bw$candidate))
})

test_that("a rest whose figure is withheld leaves the identity inert, as the reader is left without it", {
  findings <- audit_fx_run(
    audit_fx_division(overall_n = 25L, rest_prints = FALSE),
    audit_fx_identities)
  expect_identical(sum(findings$status == "recovered"), 0L)
})

test_that("an identity with a printed value missing evaluates to nothing, not to NA", {
  # bw1000's component stands blank without a mark of its own — the reader
  # cannot subtract a blank either, so the identity must read as inert rather
  # than hand the comparison an NA it would branch on.
  overall <- list(n_infections = audit_fx_infections(25L))
  bw1000 <- list(n_infections = audit_fx_infections(8L))
  bw1000$n_infections$total[[1]] <- NA_integer_
  bwrest <- list(n_infections = audit_fx_infections(0L))
  bw500_marks <- list(audit_fx_mark("n_infections", "total",
                                    c(inf_type = "bsi")))
  bw500 <- list(n_infections = audit_fx_infections(17L))
  editions <- list(
    overall = audit_fx_edition("overall", overall, overall, audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", bw1000, bw1000, audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", bwrest, bwrest, audit_fx_index()),
    bw500 = audit_fx_edition(
      "bw500", audit_fx_publish(bw500, bw500_marks), bw500,
      do.call(audit_fx_index, bw500_marks)))

  expect_null(audit_identity_value(
    audit_fx_identities[[1]], editions,
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))

  findings <- audit_fx_run(editions, audit_fx_identities)
  bw <- findings[findings$edition == "bw500" & findings$measure == "total", ]
  expect_identical(nrow(bw), 1L)
  expect_identical(bw$status, "not-given-back")
  expect_true(is.na(bw$candidate))
})

test_that("a whole-row or whole-table mark covers a narrower query of its coordinate", {
  # The engine's coverage rule: a mark answers a query when it names no part
  # the query does not and its key pairs are a subset of the query's. The
  # audit reads printed values under exactly this rule, so a blank it could
  # reach through a whole-row mark must never pass as printed.
  index <- audit_fx_index(audit_fx_mark("n_patients"))
  expect_true(audit_index_covers(index, "n_patients", "", character()))
  expect_true(audit_index_covers(index, "n_patients", "total", character()))
  expect_false(audit_index_covers(index, "n_infections", "",
                                  c(inf_type = "bsi")))
  # A part mark answers its part in every row its (sub)set of keys matches; it
  # names a part the query does not when the query asks for another measure.
  subset_mark <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  expect_false(audit_index_covers(subset_mark, "n_infections", "q1",
                                  c(inf_type = "bsi")))
  expect_true(audit_index_covers(subset_mark, "n_infections", "total",
                                 c(inf_type = "bsi", other = "x")))
  expect_false(audit_index_covers(subset_mark, "n_infections", "total",
                                  c(inf_type = "si")))
  # The engine compares a mark's key pairs over ALL its index rows, as a set:
  # a two-key mark must not answer a query that leaves one key open, and it
  # answers the full key in any column order.
  two_key <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi", ward = "k")))
  expect_false(audit_index_covers(two_key, "n_infections", "total",
                                  c(inf_type = "bsi")))
  expect_true(audit_index_covers(two_key, "n_infections", "total",
                                 c(inf_type = "bsi", ward = "k")))
  expect_true(audit_index_covers(two_key, "n_infections", "total",
                                 c(ward = "k", inf_type = "bsi")))
  # An index row whose part is missing (a row a cross-version read left
  # half-restored) names no coordinate and answers no query — where the
  # engine's own matcher skips such rows; a stored index that lost a
  # coordinate is refused wherever the engine refuses it (the test "an
  # index that lost its shape is refused where the engine refuses it, at
  # every reading site").
  half_restored <- rbind(
    audit_fx_index(audit_fx_mark("n_patients")),
    data.frame(cell = 9L, table = "n_infections", part = NA_character_,
               key_column = NA_character_, key_value = NA_character_,
               stringsAsFactors = FALSE))
  expect_false(audit_index_covers(half_restored, "n_infections", "total",
                                  c(inf_type = "bsi")))
  expect_true(audit_index_covers(half_restored, "n_patients", "",
                                 character()))
  # A key value left unrecorded names the row whose key is unrecorded; the
  # text "NA" is a different coordinate. The engine's `.withheld_keys()`
  # takes an all-missing logical — the bare `NA` left for an unrecorded
  # key — as the `NA` of the character index column, and a factor
  # by its label; it refuses any other non-character type, an integer among
  # them, before it is signed.
  na_key <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = NA_character_)))
  expect_true(audit_index_covers(na_key, "n_infections", "total",
                                 c(inf_type = NA_character_)))
  expect_false(audit_index_covers(na_key, "n_infections", "total",
                                  c(inf_type = "NA")))
  expect_true(audit_index_covers(na_key, "n_infections", "total",
                                 c(inf_type = NA)))
  expect_true(audit_index_covers(
    audit_fx_index(audit_fx_mark("n_infections", "total",
                                 c(inf_type = "bsi"))),
    "n_infections", "total", c(inf_type = factor("bsi"))))
  expect_error(audit_index_covers(na_key, "n_infections", "total",
                                  c(inf_type = 3L)),
               class = "audit_coordinate_keys")
  # The engine's `.withheld_keys()` also refuses a query key that names no
  # column before signing it; an unnamed key must not fall through into a
  # keyless coincidence.
  expect_error(audit_index_covers(
    audit_fx_index(audit_fx_mark("n_infections", "total",
                                 c(inf_type = "bsi"))),
    "n_infections", "total", "bsi"),
    class = "audit_coordinate_keys")
})

test_that("a multi-key identity reaches its row whichever order it names the keys in", {
  # The engine reads a coordinate's keys as a set (the coverage rule of the
  # test above) and declares multi-key slots of its own, so a reader who
  # lists a two-key coordinate in another order than the declarations
  # enumerate it must reach the same row, not silently check nothing. The
  # pair is stored-shape here — the engine declares no two-key table this
  # file's fixtures hold, so the marks stay hand-built as for every stored
  # shape — and the caller injects the slot-key map as it does in every run.
  profile <- data.frame(
    inf_type = c("bsi", "bsi", "si"),
    abr = c("MEM", "NONE", "CAZ"),
    total = c(17L, 0L, 5L),
    stringsAsFactors = FALSE)
  slot_keys <- c(audit_fx_slot_keys,
                 list(resistance_profile = c("inf_type", "abr")))
  all_twin <- list(resistance_profile = profile)
  marks <- list(
    audit_fx_mark("resistance_profile", "total",
                  c(inf_type = "bsi", abr = "MEM")),
    audit_fx_mark("resistance_profile", "total",
                  c(abr = "CAZ", inf_type = "si"), cell = 2L))
  editions <- list(
    overall = audit_fx_pair("overall", all_twin, marks, slot_keys = slot_keys),
    all = audit_fx_edition("all", all_twin, all_twin, audit_fx_index()))
  withheld_coord <- function(keys) {
    list(edition = "overall", table = "resistance_profile", part = "total",
         keys = keys)
  }
  printed_coord <- function(keys) {
    list(edition = "all", table = "resistance_profile", part = "total",
         keys = keys)
  }
  identities <- list(
    list(name = "forward",
         target = withheld_coord(c(inf_type = "bsi", abr = "MEM")),
         total = printed_coord(c(inf_type = "bsi", abr = "MEM")),
         components = list(printed_coord(c(inf_type = "bsi", abr = "NONE")))),
    list(name = "reversed",
         target = withheld_coord(c(abr = "CAZ", inf_type = "si")),
         total = printed_coord(c(abr = "CAZ", inf_type = "si")),
         components = list(printed_coord(c(abr = "NONE", inf_type = "bsi")))))
  findings <- audit_recoveries(
    editions, identities, slot_keys = slot_keys,
    layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces, printed_equal = TRUE)
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(sort(recovered$identity), c("forward", "reversed"))
  expect_identical(recovered$candidate[recovered$identity == "forward"], 17)
  expect_identical(recovered$candidate[recovered$identity == "reversed"], 5)
})

test_that("an identity naming its row by part of the key is credited like one naming it in full", {
  # `audit_check_identity_targets()` accepts a target that names its one row
  # by a subset of the slot's key columns, as `withhold_cells()` does; the
  # credit must reach the same row through that subset. Compared against the
  # key text over every declared key column, a partial key never equals the
  # row's full text: the withheld figure stands reported `not-given-back`
  # and the identity is warned away as having checked nothing.
  profile <- data.frame(
    inf_type = c("bsi", "bsi", "si"),
    abr = c("MEM", "NONE", "CAZ"),
    total = c(17L, 0L, 5L),
    stringsAsFactors = FALSE)
  slot_keys <- c(audit_fx_slot_keys,
                 list(resistance_profile = c("inf_type", "abr")))
  all_twin <- list(resistance_profile = profile)
  marks <- list(audit_fx_mark("resistance_profile", "total",
                              c(inf_type = "si", abr = "CAZ")))
  editions <- list(
    overall = audit_fx_pair("overall", all_twin, marks, slot_keys = slot_keys),
    all = audit_fx_edition("all", all_twin, all_twin, audit_fx_index()))
  partial <- list(
    name = "partial-abr",
    target = list(edition = "overall", table = "resistance_profile",
                  part = "total", keys = c(abr = "CAZ")),
    total = list(edition = "all", table = "resistance_profile",
                 part = "total", keys = c(abr = "CAZ")),
    components = list())
  findings <- NULL
  warn <- NULL
  withCallingHandlers(
    findings <- audit_recoveries(
      editions, list(partial), slot_keys = slot_keys,
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces, printed_equal = TRUE),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        warn <<- w
        invokeRestart("muffleWarning")
      }
    })
  expect_null(warn)
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "recovered")
  expect_identical(findings$identity, "partial-abr")
  expect_identical(findings$true_value, 5)
})

test_that("a key column named twice is refused, not signed twice", {
  # The engine's `.withheld_key_names()` refuses a repeated key name
  # (`R/calc-api.R:2648-2651` at dce4e0b): a name given twice locates no
  # single value, and a signature that read it twice would turn one row's
  # value into a coincidence with another row's. At coordinate level the
  # refusal carries the engine's mirror class; at identity level validation
  # answers, so the message names the identity that carries the duplicate.
  dup <- c(inf_type = "bsi", inf_type = "si")
  expect_error(audit_normalize_keys(dup),
               class = "audit_coordinate_keys_duplicate")
  expect_error(audit_index_covers(
    audit_fx_index(audit_fx_mark("n_infections", "total",
                                 c(inf_type = "bsi"))),
    "n_infections", "total", dup),
    class = "audit_coordinate_keys_duplicate")
  id <- list(
    name = "dup-key-identity",
    target = list(table = "n_infections", part = "total", keys = dup),
    total = list(edition = "overall", table = "n_infections",
                 part = "total", keys = c(inf_type = "bsi")),
    components = list())
  expect_error(audit_validate_identities(list(id)),
               class = "audit_identity_spec")
  expect_error(audit_validate_identities(list(id)),
               regexp = paste0("identity 'dup-key-identity' is malformed: ",
                               "coordinate n_infections\\$total: a key ",
                               "column named twice"))
  # The duplicate reaches validation through the entry's normalization,
  # which shapes the keys but answers nothing about them.
  expect_identical(audit_normalize_identities(list(id))[[1]]$target$keys, dup)
})

test_that("a key vector with two problems answers the engine's first refusal", {
  # The engine's `.withheld_keys()` runs its name checks before the
  # non-character type refusal (`.withheld_key_names()` at `R/calc-api.R:2664`
  # at the pin, the type refusal at 2673-2677): a key vector both
  # non-character and named twice is refused as a duplicate, and an unnamed
  # non-character vector as unnamed.
  dup_typed <- list(
    name = "dup-typed-identity",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = 1L, inf_type = 2L)),
    total = list(edition = "overall", table = "n_infections",
                 part = "total", keys = c(inf_type = "bsi")),
    components = list())
  expect_error(audit_validate_identities(list(dup_typed)),
               class = "audit_identity_spec")
  expect_error(audit_validate_identities(list(dup_typed)),
               paste0("identity 'dup-typed-identity' is malformed: ",
                      "coordinate n_infections\\$total: a key column ",
                      "named twice"))
  unnamed_typed <- dup_typed
  unnamed_typed$name <- "unnamed-typed-identity"
  unnamed_typed$target$keys <- c(1L, 2L)
  expect_error(audit_validate_identities(list(unnamed_typed)),
               paste0("identity 'unnamed-typed-identity' is malformed: ",
                      "coordinate n_infections\\$total: a key names ",
                      "no column"))
})

test_that("a factor key column labels its coordinate as the engine matches it", {
  # The engine's declared key columns include factors (`abr` of the
  # resistance-rate slots, `factor` of `usage_density_rate_table`), which
  # serializeJSON preserves as factors; the engine reads a factor key by its
  # label (`.withheld_keys()`) and matches rows with `as.character`
  # (`.withheld_row_matches()`), so the audit labels rows the same way.
  expect_identical(audit_keys_text(c(abr = factor("vanco"))), "abr=vanco")
  slot <- data.frame(abr = factor(c("vanco", "coli")), total = c(4L, 7L),
                     stringsAsFactors = TRUE)
  values <- audit_cell_values(
    list(resistance_slot = slot), "resistance_slot", "", character(),
    slot_keys = list(resistance_slot = "abr"),
    layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces)
  expect_identical(sort(unique(values$row)), c("abr=coli", "abr=vanco"))
})

test_that("publishing a mark on a slot the dataset does not hold is refused", {
  # A fixture mark on a table the twin lacks would otherwise invent that
  # slot in the published side and trip the twin pairing guard, blaming the
  # fixture's shape for a wrong mark.
  twin <- list(n_patients = audit_fx_patients(25L))
  expect_error(audit_fx_publish(twin, list(audit_fx_mark("no_such_slot"))),
               "no slot", fixed = TRUE)
})

test_that("an index that lost its shape is refused where the engine refuses it, at every reading site", {
  # The engine reads a stored index through `.withheld_index_cells()`, which
  # refuses an index that is not the one it writes, or whose rows lost
  # `cell`, `table`, or `part`; splitting silently would drop such a row and
  # read it as marking nothing, letting a withheld figure stand unchecked.
  valid <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  lost_table <- rbind(valid, data.frame(
    cell = 9L, table = NA_character_, part = NA_character_,
    key_column = NA_character_, key_value = NA_character_,
    stringsAsFactors = FALSE))
  wrong_names <- valid
  names(wrong_names) <- c("cell", "slot", "part", "key_column", "key_value")
  missing_column <- valid[, c("cell", "table", "part")]
  lost_cell <- valid
  lost_cell$cell[[1]] <- NA_integer_
  for (bad in list(lost_table, wrong_names, missing_column, lost_cell)) {
    expect_error(audit_index_cells(bad), class = "audit_malformed_index")
  }
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  edition <- audit_fx_edition("bw500",
                              audit_fx_publish(twin, list(
                                audit_fx_mark("n_infections", "total",
                                              c(inf_type = "bsi")))),
                              twin, lost_table)
  expect_error(
    audit_fx_run(list(bw500 = edition), list()),
    class = "audit_malformed_index")
  # Coverage of a half-restored index keeps answering the intact marks, where
  # the engine's matcher skips such rows rather than refusing: the refusal
  # sits at the reading sites that enumerate or run the index.
  expect_true(audit_index_covers(lost_table, "n_infections", "total",
                                 c(inf_type = "bsi")))
})

test_that("the empty index reads as the engine's empty typed index, at both reading sites", {
  # `get_benchmark_data()` leaves `withheld = list()`; the engine answers no
  # cell for any empty index before the shape question
  # (`.withheld_index_cells()`, and `withheld_mark()` starts from the empty
  # typed index written by `withheld_index()`), so the audit reads such a
  # list as that 0-row index instead of handing `nrow()`'s `NULL` to the
  # next test.
  expect_identical(audit_validate_index(list()), audit_fx_index())
  expect_identical(audit_index_cells(list()), list())
  expect_false(audit_index_covers(list(), "n_patients", "", character()))
  empty_twin <- list(n_patients = audit_fx_patients(25L))
  expect_identical(
    audit_recoveries(
      list(overall = audit_fx_edition("overall", empty_twin, empty_twin,
                                      list())),
      list(), slot_keys = audit_fx_slot_keys,
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    audit_empty_findings())
  # The engine's early return answers before the shape question: an index
  # that marks nothing marks nothing whatever its columns, so the wrong-
  # shape refusal belongs to non-empty indexes only.
  wrong_names_empty <- data.frame(nothing = character())
  expect_identical(audit_validate_index(wrong_names_empty),
                   wrong_names_empty)
  expect_identical(audit_index_cells(wrong_names_empty), list())
})

test_that("the coverage question answers in the engine's order", {
  # The engine answers an index that marks nothing and a query whose
  # `table` or `part` is not one non-missing string before it reads any
  # keys (`withheld_is_withheld()`, `R/calc-api.R:2590-2593` at the pin),
  # and the audit stands its own keys gate behind both answers. A
  # non-empty index that is no data frame is a shape only a direct call
  # can hand coverage, and is refused with the reading sites' class.
  expect_false(audit_index_covers(audit_fx_index(), "n_patients", "",
                                  c(inf_type = 3L)))
  expect_false(audit_index_covers(list(), "n_patients", "", "bsi"))
  part_mark <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  expect_false(audit_index_covers(part_mark, NA_character_, "", character()))
  expect_false(audit_index_covers(part_mark, "n_infections",
                                  NA_character_, character()))
  expect_false(audit_index_covers(part_mark, c("n_infections", "n_patients"),
                                  "", character()))
  expect_false(audit_index_covers(part_mark, "n_infections",
                                  c("total", "q1"), character()))
  expect_error(audit_index_covers(list(1), "n_patients", "", character()),
               class = "audit_malformed_index")
})

test_that("a later edition's malformed index is refused before any figure is read", {
  # The core answers each edition's dataset question — the stored index and
  # the twin pairing — before any figure is read, as the entry does: the
  # first edition's cells must not let the printed-equal scan read a later
  # edition's malformed index into an error of its own.
  twin <- list(n_patients = audit_fx_patients(25L))
  mark <- audit_fx_mark("n_patients")
  err <- expect_error(
    audit_recoveries(
      list(good = audit_fx_edition(
             "good", audit_fx_publish(twin, list(mark)), twin,
             audit_fx_index(mark)),
           broken = audit_fx_edition("broken", twin, NULL, list(1))),
      list(), slot_keys = audit_fx_slot_keys,
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_malformed_index")
  expect_match(conditionMessage(err), "broken", fixed = TRUE)
})

test_that("an edition with two withheld cells is enumerated under both", {
  twin <- list(n_departments = 4L,
               n_infections = audit_fx_infections(17L))
  marks <- list(audit_fx_mark("n_departments"),
                audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  edition <- audit_fx_edition("bw500", audit_fx_publish(twin, marks), twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(findings$cell, c(1L, 2L))
  expect_identical(findings$measure, c("n_departments", "total"))
})

test_that("the findings carry the index's own cell identifier, not an enumeration position", {
  # A stored index numbers its cells as `withheld_mark()` recorded them; the
  # findings name a cell by that identifier, so a report line points back at
  # the index row it was read from — whatever numbers the index carries and
  # whether an earlier cell produced findings at all.
  twin <- list(n_infections = audit_fx_infections(17L))
  marks <- list(
    audit_fx_mark("n_cases", cell = 4L),
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi"), cell = 7L))
  # The cell 4 mark sits in the index beside cell 7; the published dataset
  # blanks only what the twin holds, so the enumeration must still read cell
  # 7's own identifier, not its position behind a skipped cell.
  edition <- audit_fx_edition("bw500", audit_fx_publish(twin, list(marks[[2]])),
                              twin, do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$cell, 7L)
})

# --- The twin pairing guard --------------------------------------------------

test_that("a twin from another calculation aborts the edition it was paired with", {
  # The published dataset of one edition standing beside the twin of another
  # would fabricate true values silently; the guard names the edition and the
  # first mismatches instead.
  a <- list(n_patients = audit_fx_patients(17L),
            n_infections = audit_fx_infections(17L))
  b <- list(n_patients = audit_fx_patients(17L),
            n_infections = audit_fx_infections(17L, n_si = 999L))
  marks <- list(audit_fx_mark("n_patients"))
  edition <- audit_fx_edition(
    "bw500", audit_fx_publish(a, marks), b,
    do.call(audit_fx_index, marks))
  err <- expect_error(
    audit_fx_run(list(bw500 = edition), list()),
    class = "audit_twin_mismatch")
  expect_match(conditionMessage(err), "bw500")
  expect_match(conditionMessage(err), "n_infections", fixed = TRUE)
})

test_that("a twin with different dataset options aborts even where every value agrees", {
  published <- list(n_patients = audit_fx_patients(5L),
                    metadata = list(dataset_options = list(period = "q1")))
  twin <- list(n_patients = audit_fx_patients(5L),
               metadata = list(dataset_options = list(period = "q2")))
  edition <- audit_fx_edition("bw500", published, twin, audit_fx_index())
  expect_error(
    audit_fx_run(list(bw500 = edition), list()),
    class = "audit_twin_mismatch")
})

test_that("a pair mixing marks the engine records with marks it refuses is refused", {
  # The pair indexes its edition by one record for the whole batch: the
  # engine's index when the engine recorded every mark, a hand-built index
  # when it refused all of them. A batch that mixes the two would carry a
  # hand-blanked cell no row of the engine index names, so it is refused
  # rather than rehearsed against an index that misses a withheld figure.
  twin <- list(n_infections = audit_fx_infections(17L),
               birth_weight_figure = audit_fx_figure("1000" = 9))
  marks <- list(audit_fx_mark("n_infections", "total", c(inf_type = "bsi")),
                audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2000")))
  expect_error(audit_fx_pair("bw500", twin, marks),
               class = "audit_fx_mixed")
})

# --- The declared identities against the run ----------------------------------

test_that("identity edition names the run does not supply are warned, naming every one", {
  identities <- list(
    list(name = "one", total = list(edition = "overall"),
         components = list(list(edition = "bw1000"),
                           list(edition = "ga-rest"))),
    list(name = "two", total = list(edition = "ga28"), components = list()))
  supplied <- list(overall = list(name = "overall"),
                   bw1000 = list(name = "bw1000"))
  warn <- NULL
  withCallingHandlers(
    audit_check_identity_editions(supplied, identities),
    warning = function(w) {
      warn <<- w
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_edition_missing")
  warning_text <- conditionMessage(warn)
  expect_match(warning_text, "ga-rest", fixed = TRUE)
  expect_match(warning_text, "ga28", fixed = TRUE)
  expect_silent(audit_check_identity_editions(
    c(supplied, list("ga-rest" = list(name = "ga-rest"),
                     "ga28" = list(name = "ga28"))), identities))
})

test_that("a target naming an edition the run does not supply is warned too", {
  # The target is one of the identity's three reads: an identity whose
  # target names an edition no `--edition` supplies can never fire, exactly
  # like one whose total or component does, and must be named by the same
  # warning rather than fall through to the generic unused-identity one.
  identities <- list(
    list(name = "one",
         target = list(edition = "nope", table = "n_patients",
                       part = "total", keys = character()),
         total = list(edition = "overall", table = "n_patients",
                      part = "total", keys = character()),
         components = list()))
  warn <- NULL
  withCallingHandlers(
    audit_check_identity_editions(list(overall = list(name = "overall")),
                                  identities),
    warning = function(w) {
      warn <<- w
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_edition_missing")
  expect_match(conditionMessage(warn), "nope", fixed = TRUE)
})

test_that("an identity that names no concrete coordinate is refused before any figure is read", {
  # An identity is a statement about one figure at a time: a part or table
  # that stands for nothing, or a key that names no column, cannot name a
  # figure, and the audit refuses it by name rather than crash mid-run or
  # read a different coordinate than the identity means.
  bad_part <- list(
    name = "null-part",
    target = list(table = "n_infections", part = NULL,
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  unnamed_key <- list(
    name = "unnamed-key",
    target = list(table = "n_infections", part = "total", keys = "bsi"),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  integer_key <- list(
    name = "integer-key",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = 3L)),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  for (identity in list(bad_part, unnamed_key, integer_key)) {
    err <- expect_error(audit_validate_identities(list(identity)),
                        class = "audit_identity_spec")
    expect_match(conditionMessage(err), identity$name, fixed = TRUE)
  }
  expect_error(
    audit_fx_run(audit_fx_division(overall_n = 25L), list(bad_part)),
    class = "audit_identity_spec")
  expect_null(audit_validate_identities(audit_fx_identities))
})

test_that("a coordinate spec holding a missing text is refused, not crashed on", {
  # `nzchar(NA_character_)` answers TRUE on R 4.6, so a missing name, table,
  # part or edition passes the emptiness checks and reaches the next reading
  # site unclassified; a missing text names no figure, and the malformed
  # identity's refusal is its own.
  base <- list(
    name = "na-shape",
    target = list(edition = "bw500", table = "n_infections",
                  part = "total", keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  na_name <- base
  na_name$name <- NA_character_
  na_part <- base
  na_part$target$part <- NA_character_
  na_table <- base
  na_table$target$table <- NA_character_
  na_edition <- base
  na_edition$total$edition <- NA_character_
  for (bad in list(na_name, na_part, na_table, na_edition)) {
    expect_error(audit_validate_identities(list(bad)),
                 class = "audit_identity_spec")
  }
})

test_that("identity keys the engine's `.withheld_keys()` takes are normalized, not refused", {
  # A key value left unrecorded arrives as a bare `NA`, hence logical, and
  # a sourced identity may carry factor keys; the engine takes both, so the
  # audit normalizes them before its gates read them. An integer key stays
  # refused, and the refusal names the identity and the coordinate.
  id <- list(
    name = "na-key-identity",
    target = list(edition = "bw500", table = "n_infections",
                  part = "total", keys = c(inf_type = NA)),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = factor("bsi"))),
    components = list())
  expect_null(audit_validate_identities(list(id)))
  normalized <- audit_normalize_identities(list(id))
  expect_identical(normalized[[1]]$target$keys, c(inf_type = NA_character_))
  expect_identical(normalized[[1]]$total$keys, c(inf_type = "bsi"))
  integer_id <- id
  integer_id$target$keys <- c(inf_type = 3L)
  expect_error(audit_validate_identities(list(integer_id)),
               class = "audit_identity_spec")
  expect_error(audit_validate_identities(list(integer_id)),
               paste0("identity 'na-key-identity' is malformed: coordinate ",
                      "n_infections\\$total: its keys are not character"))
})

test_that("an identity that matched no withheld cell in the run is reported, not silent", {
  divisions <- audit_fx_division(overall_n = 25L)
  inert <- list(
    name = "ga-rest-n-patients",
    target = list(edition = "bw500", table = "n_departments", part = "",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list())
  warn <- NULL
  withCallingHandlers(
    audit_fx_run(divisions, list(inert)),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        warn <<- w
      }
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_unused")
  expect_match(conditionMessage(warn), "ga-rest-n-patients", fixed = TRUE)
  expect_silent(audit_fx_run(divisions, audit_fx_identities))
})

test_that("two identities carrying one name are refused, where the unused warning could hide", {
  # The warning that an identity checked nothing names it; a second identity
  # of the same name can answer for it, so a name must name exactly one
  # identity and the refusal comes before the run.
  first <- audit_fx_identities[[1]]
  second <- first
  err <- expect_error(audit_validate_identities(list(first, second)),
                      class = "audit_identity_spec")
  expect_match(conditionMessage(err), first$name, fixed = TRUE)
  renamed <- second
  renamed$name <- paste0(second$name, "-other")
  expect_null(audit_validate_identities(list(first, renamed)))
})

test_that("an identity targeting a non-integer figure is refused; a whole count passes", {
  density_twin <- list(birth_weight_figure = audit_fx_density_figure())
  density_edition <- audit_fx_edition(
    "overall", density_twin, density_twin, audit_fx_index())
  density_identity <- list(
    name = "density-bin-400",
    target = list(edition = "overall", table = "birth_weight_figure",
                  part = "density", keys = c(birth_weight = "400")),
    total = list(edition = "overall", table = "birth_weight_figure",
                 part = "density", keys = c(birth_weight = "400")),
    components = list())
  expect_error(
    audit_check_identity_targets(
      list(overall = density_edition), list(density_identity),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")

  count_twin <- list(n_patients = audit_fx_patients(25L))
  count_edition <- audit_fx_edition(
    "overall", count_twin, count_twin, audit_fx_index())
  count_identity <- list(
    name = "division-n-patients",
    target = list(edition = "overall", table = "n_patients", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list())
  expect_silent(audit_check_identity_targets(
    list(overall = count_edition), list(count_identity),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))

  # A target column that is no number at all is refused by the same rule,
  # in the same check: skipping it would leave the identity silently inert,
  # `%% 1` never reached, and an inert identity indistinguishable from a
  # satisfied one. The one text measure stands where the whole-cell target
  # reads it: part marks on non-numeric columns already enumerate nothing.
  label_slot <- data.frame(abr = "vanco", label = "Alpha",
                           stringsAsFactors = FALSE)
  label_twin <- list(resistance_share_table = label_slot)
  label_edition <- audit_fx_edition("overall", label_twin, label_twin,
                                    audit_fx_index())
  label_identity <- list(
    name = "agent-label",
    target = list(edition = "overall", table = "resistance_share_table",
                  part = "", keys = character()),
    total = list(edition = "overall", table = "resistance_share_table",
                 part = "", keys = character()),
    components = list())
  err <- expect_error(
    audit_check_identity_targets(
      list(overall = label_edition), list(label_identity),
      slot_keys = c(audit_fx_slot_keys,
                    list(resistance_share_table = "abr")),
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "agent-label", fixed = TRUE)
})

test_that("the target's integer rule answers the edition the identity names, that one only", {
  # An identity is one equation about one edition: the target is weighed
  # against the named edition's twin. An integer at the coordinate of
  # another edition neither rescues a quotient in the named one nor is it
  # itself refused for what a different edition holds.
  count_twin <- list(n_departments = 3L)
  fraction_twin <- list(n_departments = 0.5)
  editions <- list(
    count = audit_fx_edition("count", count_twin, count_twin,
                             audit_fx_index()),
    fraction = audit_fx_edition("fraction", fraction_twin, fraction_twin,
                                audit_fx_index()))
  named_fraction <- list(
    name = "division-n-departments",
    target = list(edition = "fraction", table = "n_departments", part = "",
                  keys = character()),
    total = list(edition = "count", table = "n_departments", part = "",
                 keys = character()),
    components = list())
  err <- expect_error(
    audit_check_identity_targets(
      editions, list(named_fraction),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "division-n-departments", fixed = TRUE)
  named_count <- named_fraction
  named_count$name <- "division-n-departments-count"
  named_count$target$edition <- "count"
  expect_silent(audit_check_identity_targets(
    editions, list(named_count),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))
})

test_that("an identity whose target names no row, or several rows, is refused by name", {
  # A target must name the one figure the sum recovers: an identity reading
  # no figure or several compares a sum against the wrong coordinate, and a
  # silent inert or arbitrary-row identity is indistinguishable from a
  # satisfied one.
  twin <- list(n_infections = audit_fx_infections(17L))
  edition <- audit_fx_edition("overall", twin, twin, audit_fx_index())
  no_row <- list(
    name = "absent-row",
    target = list(edition = "overall", table = "n_infections", part = "total",
                  keys = c(inf_type = "absent")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  several <- list(
    name = "several-rows",
    target = list(edition = "overall", table = "n_infections", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  for (identity in list(no_row, several)) {
    err <- expect_error(
      audit_check_identity_targets(
        list(overall = edition), list(identity),
        slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
        figure_axis_pieces = audit_fx_axis_pieces),
      class = "audit_identity_target")
    expect_match(conditionMessage(err), identity$name, fixed = TRUE)
  }
  expect_error(
    audit_check_identity_targets(
      list(overall = edition), list(no_row),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_no_row")
  expect_error(
    audit_check_identity_targets(
      list(overall = edition), list(several),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_multiple")
})

# --- Case-mix figures --------------------------------------------------------

audit_fx_figure_division <- function() {
  overall <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                        "1500" = 2))
  bw1000 <- list(birth_weight_figure = audit_fx_figure("1000" = 2))
  bwrest <- list(birth_weight_figure = audit_fx_figure("1000" = 3))
  bw500 <- list(birth_weight_figure = audit_fx_figure("1000" = 4,
                                                      "1500" = 2))
  ga24 <- list(birth_weight_figure = audit_fx_figure("1000" = 4, "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency"))
  editions <- list(
    overall = audit_fx_edition("overall", overall, overall, audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", bw1000, bw1000, audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", bwrest, bwrest, audit_fx_index()),
    bw500 = audit_fx_pair("bw500", bw500, marks),
    ga24 = audit_fx_edition("ga24", ga24, ga24, audit_fx_index()))
  list(
    editions = editions,
    identity = audit_fx_figure_identity(
      "bw-division-frequency-bin-1000", "overall", c("bw1000", "bwrest")))
}

test_that("a withheld figure bin is recovered by a per-bin division sum", {
  fx <- audit_fx_figure_division()
  findings <- audit_fx_run(fx$editions, list(fx$identity))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$identity, "bw-division-frequency-bin-1000")
  expect_identical(recovered$measure, "n")
  expect_identical(recovered$row, "1000")
  expect_identical(recovered$cell, 1L)
  expect_identical(recovered$true_value, 4)
  expect_identical(recovered$candidate, 4)
})

test_that("a withheld bin is recovered although the component editions hold no row for it", {
  # The engine's frequency piece holds no row for a bin without infants, and
  # a reader of the figure takes the absent bar as 0; a division sum over
  # editions that never printed the bin therefore gives the withheld count
  # back exactly, and neither the target check nor the component reading may
  # treat the row's absence as an unknown.
  fx <- audit_fx_figure_division()
  bin_1500 <- audit_fx_figure_identity(
    "bw-division-frequency-bin-1500", "overall", c("bw1000", "bwrest"),
    bin = "1500")
  findings <- audit_fx_run(fx$editions, list(fx$identity, bin_1500))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 2L)
  row <- recovered[recovered$row == "1500", ]
  expect_identical(row$identity, "bw-division-frequency-bin-1500")
  expect_identical(row$true_value, 2)
  expect_identical(row$candidate, 2)
})

test_that("a withheld bin standing equal to another edition's printed bin is named at its full piece coordinate", {
  fx <- audit_fx_figure_division()
  findings <- audit_fx_run(fx$editions, list())
  row <- findings[findings$edition == "bw500" & findings$row == "1000", ]
  expect_identical(row$status, "printed-equal")
  expect_identical(
    row$given_by,
    "ga24: birth_weight_figure$frequency[birth_weight_cat=1000]")
})

test_that("a withheld coordinate a figure piece holds no row for is reported, not skipped", {
  # The keyed figure mark is a shape the engine itself never records — its
  # figure slots declare no key columns — so a pair like this arrives only as
  # a stored index of an older version; both sides stay hand-built. A density
  # piece holds no bar at x 999 and the audit cannot read one: unlike a
  # frequency bin, whose absence reads 0, a missing density bar is unknown.
  twin <- list(birth_weight_figure = list(
    density = data.frame(birth_weight = c(400, 800), density = c(0.5, 0.25))))
  marks <- list(audit_fx_mark("birth_weight_figure", "density",
                              c(birth_weight = "999")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$density[birth_weight=999]")
})

test_that("a stored frequency mark on a bin the edition holds no row for reads as the zero it withheld", {
  # A pair of this shape cannot come from the engine, which refuses to mark a
  # figure row that is not there; a stored index of an older version may
  # carry it, and the reader's rule answers it: the bin had no infants.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2000")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "not-given-back")
  expect_identical(findings$true_value, 0)
  expect_identical(findings$row, "2000")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=2000]")
})

test_that("a stored frequency mark keyed on a column other than the axis is reported, not read as a zero", {
  # The zero reading belongs to the figure's axis: the engine's frequency
  # piece holds one row per bin its first column names, so an absent bar
  # reads 0 only at a bin coordinate. A stored mark whose keys name another
  # column names no bin a reader could see as absent, and the audit must
  # report it as it reports any coordinate the piece holds no row for —
  # never invent a zero at a coordinate no real row carries.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(n = "5")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[n=5]")
})

test_that("a stored frequency mark on a bin off the observed ladder is reported, not read as a zero", {
  # The absent bar reads 0 only at a bin the engine's ladder could print:
  # the engine bins the axis at a fixed width (`bw50()` and `ga7()`,
  # R/scales.R at the pin), so the bins the piece holds stand on a ladder
  # and a coordinate off it names no bar — a week written where the engine
  # counts days, or a typo. Reading such a key as 0 enters a wrong zero into
  # the subtraction without a word.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2025")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=2025]")
})

test_that("a stored frequency mark on a negative bin is reported, not read as a zero", {
  # No bin of a case-mix axis lies below zero, however it sits on the ladder.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "-500")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=-500]")
})

test_that("a stored frequency mark keyed by no number is reported, not read as a zero", {
  # A typo — the column's name where its value belongs, or any other text
  # that coerces to no number — names no bar of the axis. It must report
  # like every other key off the ladder, and must not stop the audit.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "birth_weight_cat")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=birth_weight_cat]")
})

test_that("a stored frequency mark keyed by an infinite value is reported, not read as a zero", {
  # A key that coerces to an infinite value passes no whole-number test on
  # its own: `Inf == floor(Inf)` holds. `Inf %% width` is `NaN`; comparing
  # that answers FALSE in silence and truth-testing it aborts the whole
  # audit, so the ladder rule must refuse infinity as no bar before any
  # arithmetic reads it.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "Inf")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=Inf]")
})

test_that("axis labels beyond the integer range answer the ladder rule without aborting it", {
  # The audit reads stored datasets as they stand: an axis column can carry
  # whole labels past `.Machine$integer.max`, which no real binning prints
  # but nothing forbids in a stored frame. The ladder rule answers them as
  # the labels they are and must not abort the run over their coercion.
  twin <- list(birth_weight_figure = list(frequency = data.frame(
    birth_weight_cat = c("1000", "3000000000"),
    n = c(9L, 1L), stringsAsFactors = FALSE)))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "7")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=7]")
})

test_that("the target check reads a frequency bin on the ladder as the zero it is, and refuses one off it", {
  # The zero reading is the reader's rule for a coordinate, and the target
  # check reads the target through the same rule: a bin the twin holds no
  # row for is a well formed target exactly where its ladder admits it.
  freq_twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                          "1500" = 1))
  freq_edition <- audit_fx_edition("overall", freq_twin, freq_twin,
                                   audit_fx_index())
  on_ladder <- list(
    name = "bin-2000",
    target = list(edition = "overall", table = "birth_weight_figure",
                  part = "frequency", keys = c(birth_weight_cat = "2000")),
    total = list(edition = "overall", table = "birth_weight_figure",
                 part = "frequency", keys = c(birth_weight_cat = "2000")),
    components = list())
  expect_silent(audit_check_identity_targets(
    list(overall = freq_edition), list(on_ladder),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))
  off_ladder <- on_ladder
  off_ladder$name <- "bin-2025"
  off_ladder$target$keys <- c(birth_weight_cat = "2025")
  off_ladder$total$keys <- c(birth_weight_cat = "2025")
  err <- expect_error(audit_check_identity_targets(
    list(overall = freq_edition), list(off_ladder),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_no_row")
  expect_match(conditionMessage(err), "2025", fixed = TRUE)
})

test_that("a withheld coordinate on a table the twin does not hold produces no finding", {
  twin <- list(n_patients = audit_fx_patients(17L))
  marks <- list(audit_fx_mark("n_cases"))
  edition <- audit_fx_edition("bw500", twin, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 0L)
})

test_that("a stored frequency piece of no columns reports its coordinate, and no invented zero", {
  # A piece without columns holds no axis and no counts at all: there is no
  # bin for the zero reading to belong to. The audit reads such a coordinate
  # as it reads any other the piece holds no row for.
  twin <- list(birth_weight_figure = list(frequency = data.frame()))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2000")))
  edition <- audit_fx_edition("bw500", twin, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=2000]")
})

test_that("a keyless mark on a table slot without its declared key column is read unkeyed", {
  # The declarations name a key column the stored slot does not hold. A
  # keyless mark needs no key column to find its rows, and the engine blanks
  # such a slot under a keyless mark: the published file withholds a figure
  # the twin holds, and the audit must list it as it lists any cell not
  # given back.
  published <- list(n_orphan = data.frame(count = NA_integer_))
  twin <- list(n_orphan = data.frame(count = 5L))
  marks <- list(audit_fx_mark("n_orphan"))
  edition <- audit_fx_edition("bw500", published, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list(),
                           slot_keys = c(audit_fx_slot_keys,
                                         list(n_orphan = "cat")))
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "not-given-back")
  expect_identical(findings$true_value, 5)
})

test_that("a keyed mark on a table slot without its declared key column is reported under its own status", {
  # A keyed mark cannot be located in a slot that holds no such column: the
  # coordinate's row is beyond reach, and the audit says so under its own
  # status, as it reports an absent figure bin under `figure-not-in-twin`,
  # rather than dropping the withheld cell without a word.
  twin <- list(n_orphan = data.frame(count = 5L))
  marks <- list(audit_fx_mark("n_orphan", keys = c(cat = "x")))
  edition <- audit_fx_edition("bw500", twin, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list(),
                           slot_keys = c(audit_fx_slot_keys,
                                         list(n_orphan = "cat")))
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "key-column-not-in-twin")
  expect_identical(findings$coordinate, "n_orphan[cat=x]")
})

test_that("a target on a slot without declared key columns credits nothing by row text", {
  # The row texts render over the declared key columns; on a slot the
  # declarations give no key column every row renders the empty text, which
  # names no row. An identity whose target names one row of such a slot by
  # a plain column key must therefore credit no row at all — the coincident
  # figures below would otherwise credit it at both rows of the keyless
  # mark, naming the row its target does not — and the identity must report
  # as unused, exactly as it does when its target names no mark at all.
  slot <- data.frame(inf_type = c("bsi", "si"), count = c(5L, 5L),
                     stringsAsFactors = FALSE)
  marks <- list(audit_fx_mark("type_counts"))
  published <- list(type_counts = data.frame(
    inf_type = c("bsi", "si"), count = c(NA_integer_, NA_integer_),
    stringsAsFactors = FALSE))
  editions <- list(
    bw500 = audit_fx_edition("bw500", published, list(type_counts = slot),
                              do.call(audit_fx_index, marks)),
    overall = audit_fx_edition(
      "overall", list(n_patients = audit_fx_patients(5)),
      list(n_patients = audit_fx_patients(5)), audit_fx_index()))
  identity <- list(
    name = "bsi-only-count",
    target = list(edition = "bw500", table = "type_counts", part = "",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list())
  cnd <- NULL
  findings <- NULL
  withCallingHandlers(
    findings <- audit_fx_run(editions, list(identity)),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        cnd <<- w
        invokeRestart("muffleWarning")
      }
    })
  expect_false(is.null(cnd))
  expect_identical(nrow(findings[findings$status == "recovered", ]), 0L)
  # With no key column declared the slot offers no row identity at all, so
  # the whole table's withheld cells report: both columns as measures over
  # the mark's two rows.
  expect_identical(nrow(findings), 4L)
  expect_identical(unique(findings$status), "not-given-back")
})

test_that("two figure pieces sharing a measure name are matched piece by piece", {
  # A whole-figure mark's withheld rows are read per piece; a printed figure
  # from another piece of the same name must not answer for it.
  bw500 <- list(birth_weight_figure = list(
    location_parameters = data.frame(mean = 4, q1 = 2),
    extra = data.frame(mean = 4)))
  ga24 <- list(birth_weight_figure = list(
    location_parameters = data.frame(mean = 5, q1 = 2),
    extra = data.frame(mean = 4)))
  marks <- list(audit_fx_mark("birth_weight_figure"))
  edition <- audit_fx_pair("bw500", bw500, marks)
  findings <- audit_fx_run(list(
    bw500 = edition,
    ga24 = audit_fx_edition("ga24", ga24, ga24, audit_fx_index())), list())
  mean_rows <- findings[findings$measure == "mean", ]
  loc <- mean_rows[mean_rows$piece == "location_parameters", ]
  extra <- mean_rows[mean_rows$piece == "extra", ]
  expect_identical(loc$status, "not-given-back")
  expect_identical(extra$status, "printed-equal")
  expect_identical(extra$given_by, "ga24: birth_weight_figure$extra")
})

# --- Printed-equal exactness --------------------------------------------------

test_that("a withheld figure standing equal to another edition's printed figure is named at its full coordinate", {
  # Without an identity to recover it, bw500's withheld bsi row still stands
  # equal to the gestational edition's printed row at 17 — the coincidence a
  # rest of zero turns into an exact recovery, reported under its own status
  # and named at the mark's own coordinate, not a composed measure path.
  findings <- audit_fx_run(
    audit_fx_division(overall_n = 25L, ga24_n = 17L), list())
  rows <- findings[findings$edition == "bw500" & findings$table == "n_infections", ]
  expect_identical(nrow(rows), 5L)
  expect_identical(rows$status, rep("printed-equal", 5L))
  expect_identical(rows$given_by, rep("ga24: n_infections[inf_type=bsi]", 5L))
})

# --- The identity belongs to one edition and one row ------------------------

test_that("an identity is never credited with another edition's withheld cell", {
  # The gestational edition's withheld bsi row happens to stand at exactly
  # the figure the birth-weight division sum computes (25 − 8 − 0). The
  # identity names bw500, so only bw500's row may be given back under it;
  # the gestational row keeps its own status.
  editions <- audit_fx_division(overall_n = 25L, ga24_n = 17L,
                                ga24_withheld = TRUE)
  findings <- audit_fx_run(editions, audit_fx_identities)
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$edition, "bw500")
  expect_identical(recovered$identity, "bw-division-n-infections-bsi")
  ga_row <- findings[findings$edition == "ga24", ]
  expect_identical(nrow(ga_row), 5L)
  expect_identical(ga_row$status, rep("not-given-back", 5L))
})

test_that("a keyless figure mark yields an identity to the bin its target names alone", {
  # A whole-piece mark covers both bins of the withheld figure, and both
  # happen to stand at 4 while the overall bin 1000 gives the division sum
  # 9 − 2 − 3; the identity names bin 1000 and must not be credited with the
  # bin 1500 row it happens to equal.
  overall <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                       "1500" = 2))
  bw1000 <- list(birth_weight_figure = audit_fx_figure("1000" = 2))
  bwrest <- list(birth_weight_figure = audit_fx_figure("1000" = 3))
  bw500 <- list(birth_weight_figure = audit_fx_figure("1000" = 4,
                                                      "1500" = 4))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency"))
  findings <- audit_fx_run(list(
    overall = audit_fx_edition("overall", overall, overall,
                               audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", bw1000, bw1000, audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", bwrest, bwrest, audit_fx_index()),
    bw500 = audit_fx_pair("bw500", bw500, marks)),
    list(audit_fx_figure_identity(
      "bw-division-frequency-bin-1000", "overall",
      c("bw1000", "bwrest"))))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$row, "1000")
  bin_1500 <- findings[findings$row == "1500", ]
  expect_identical(nrow(bin_1500), 1L)
  expect_identical(bin_1500$status, "not-given-back")
})

test_that("the text NA and an unrecorded key credit their own rows, not each other's", {
  # `cat=<NA>` names a key stored as a missing value; `cat=NA` names the key
  # stored as the text "NA". The credit comparison reads rows by their key
  # text, so the two must not render alike: an identity for the text row
  # would otherwise be credited with the unrecorded row it renders like.
  na_rows <- function(count) {
    data.frame(cat = c(NA_character_, "NA"), count = count,
               stringsAsFactors = FALSE)
  }
  na_slot_keys <- c(audit_fx_slot_keys, list(n_na = "cat"))
  marks <- list(audit_fx_mark("n_na"))
  identity <- list(
    name = "na-text-row-n-count",
    target = list(edition = "bw500", table = "n_na", part = "",
                  keys = c(cat = "NA")),
    total = list(edition = "overall", table = "n_na", part = "",
                 keys = c(cat = "NA")),
    components = list())
  # The published side must carry the blanking under exactly the
  # declarations this run injects: the key column those declarations name
  # stays printed, the count blanks — the fixture's hand-blanking gives
  # that under those same declarations, and the index rows come from the
  # same keyless mark the stored pair carries.
  editions <- list(
    bw500 = audit_fx_edition(
      "bw500",
      audit_fx_publish_hand(list(n_na = na_rows(c(7L, 5L))),
                            audit_fx_mark_parts(marks[[1]]), na_slot_keys),
      list(n_na = na_rows(c(7L, 5L))), do.call(audit_fx_index, marks)),
    overall = audit_fx_edition(
      "overall", list(n_na = na_rows(c(NA_integer_, 5L))),
      list(n_na = na_rows(c(NA_integer_, 5L))), audit_fx_index()))
  findings <- audit_fx_run(editions, list(identity),
                           slot_keys = na_slot_keys)
  expect_identical(sort(findings$row), c("cat=<NA>", "cat=NA"))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$row, "cat=NA")
  expect_identical(recovered$true_value, 5)
  expect_identical(recovered$identity, "na-text-row-n-count")
})

test_that("a printed-equal reading does not cross the text NA and an unrecorded key", {
  # The printed-equal comparison names the row by the same key text; an
  # unrecorded key in the withheld edition must not find its value printed
  # at the row another edition keys by the text "NA".
  marks <- list(audit_fx_mark("n_na"))
  na_slot_keys <- c(audit_fx_slot_keys, list(n_na = "cat"))
  na_twin <- list(n_na = data.frame(cat = c(NA_character_, "NA"),
                                    count = c(7L, 4L),
                                    stringsAsFactors = FALSE))
  editions <- list(
    bw500 = audit_fx_edition(
      "bw500",
      audit_fx_publish_hand(na_twin, audit_fx_mark_parts(marks[[1]]),
                            na_slot_keys),
      na_twin, do.call(audit_fx_index, marks)),
    overall = audit_fx_edition(
      "overall",
      list(n_na = data.frame(cat = "NA", count = 7L)),
      list(n_na = data.frame(cat = "NA", count = 7L)),
      audit_fx_index()))
  findings <- audit_fx_run(editions, list(), slot_keys = na_slot_keys)
  expect_identical(nrow(findings), 2L)
  expect_identical(findings$status, rep("not-given-back", 2L))
})

test_that("a scalar cell marked under the engine's part n answers the identity reading the slot whole", {
  # The engine writes either spelling for a scalar's single count
  # (R/calc-api.R:1608-1618 at dce4e0b); the identity reads the slot whole
  # under an empty part and the mark was recorded as part n, and the audit
  # must know they name the one figure.
  editions <- list(
    overall = audit_fx_edition("overall", list(n_departments = 4L),
                               list(n_departments = 4L), audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", list(n_departments = 2L),
                               list(n_departments = 2L), audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", list(n_departments = 1L),
                               list(n_departments = 1L), audit_fx_index()),
    bw500 = audit_fx_pair(
      "bw500", list(n_departments = 1L),
      list(audit_fx_mark("n_departments", "n"))))
  identity <- list(
    name = "bw-division-n-departments",
    target = list(edition = "bw500", table = "n_departments", part = "",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list(
      list(edition = "bw1000", table = "n_departments", part = "",
           keys = character()),
      list(edition = "bwrest", table = "n_departments", part = "",
           keys = character())))
  findings <- audit_fx_run(editions, list(identity))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$edition, "bw500")
  expect_identical(recovered$true_value, 1)
  expect_identical(recovered$candidate, 1)
  expect_identical(recovered$identity, "bw-division-n-departments")
})

test_that("a scalar identity naming the part n over a mark recorded under n recovers", {
  # The engine writes a scalar's single count under either spelling; an
  # identity may name the one its mark was recorded under.
  editions <- list(
    overall = audit_fx_edition("overall", list(n_departments = 4L),
                               list(n_departments = 4L), audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", list(n_departments = 2L),
                               list(n_departments = 2L), audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", list(n_departments = 1L),
                               list(n_departments = 1L), audit_fx_index()),
    bw500 = audit_fx_pair(
      "bw500", list(n_departments = 1L),
      list(audit_fx_mark("n_departments", "n"))))
  identity <- list(
    name = "bw-division-n-departments-n",
    target = list(edition = "bw500", table = "n_departments", part = "n",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list(
      list(edition = "bw1000", table = "n_departments", part = "",
           keys = character()),
      list(edition = "bwrest", table = "n_departments", part = "",
           keys = character())))
  findings <- audit_fx_run(editions, list(identity))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$identity, "bw-division-n-departments-n")
})

test_that("a scalar identity naming another part stays unused, not credited through the slot", {
  # A scalar slot is marked whole or under `n`, and those are the two
  # spellings the engine accepts for its single count; `total` names a table
  # column, never a figure of a scalar. An identity naming any other part
  # for a scalar's cell stands for no figure the audit could read, and falls
  # to the unused-identity warning like any identity that matches nothing.
  editions <- list(
    overall = audit_fx_edition("overall", list(n_departments = 4L),
                               list(n_departments = 4L), audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", list(n_departments = 2L),
                               list(n_departments = 2L), audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", list(n_departments = 1L),
                               list(n_departments = 1L), audit_fx_index()),
    bw500 = audit_fx_pair(
      "bw500", list(n_departments = 1L),
      list(audit_fx_mark("n_departments", "n"))))
  identity <- list(
    name = "bw-division-n-departments-total",
    target = list(edition = "bw500", table = "n_departments", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list(
      list(edition = "bw1000", table = "n_departments", part = "",
           keys = character()),
      list(edition = "bwrest", table = "n_departments", part = "",
           keys = character())))
  warn <- NULL
  findings <- withCallingHandlers(
    audit_fx_run(editions, list(identity)),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) warn <<- w
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_unused")
  expect_false("recovered" %in% findings$status)
})

test_that("an edition without a twin is reported under its own status, per cell", {
  twin <- list(n_patients = audit_fx_patients(17L),
               n_infections = audit_fx_infections(17L))
  marks <- list(audit_fx_mark("n_patients"),
                audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  edition <- audit_fx_edition("bw500", audit_fx_publish(twin, marks), NULL,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(findings$status, rep("no-unwithheld-twin", 2L))
  expect_identical(findings$cell, c(1L, 2L))
  expect_true(all(is.na(findings$candidate)))
})

# --- Measure types the blanking keeps ------------------------------------------

# A table with the engine's shape plus a logical and a text measure: the
# engine blanks a whole row whatever the column's type, reads a logical
# measure as 1 and 0, and takes a part mark only for a numeric measure.
audit_fx_flags <- function(n_bsi, flagged) {
  data.frame(inf_type = c("bsi", "si"),
             total = c(n_bsi, 3L),
             flag = c(flagged, FALSE),
             notes = c("first", "second"),
             stringsAsFactors = FALSE)
}

test_that("a whole-row mark withholds a logical and a text measure; the logical reads as 1 and 0", {
  keys <- c(audit_fx_slot_keys, list(n_flags = "inf_type"))
  overall <- list(n_flags = audit_fx_flags(17L, TRUE))
  bw1000 <- list(n_flags = audit_fx_flags(8L, FALSE))
  bw500 <- list(n_flags = audit_fx_flags(17L, TRUE))
  marks <- list(audit_fx_mark("n_flags", "", c(inf_type = "bsi")))
  editions <- list(
    overall = audit_fx_edition(
      "overall", audit_fx_publish(overall, list(), slot_keys = keys),
      overall, audit_fx_index()),
    bw1000 = audit_fx_edition(
      "bw1000", audit_fx_publish(bw1000, list(), slot_keys = keys), bw1000,
      audit_fx_index()),
    bw500 = audit_fx_edition(
      "bw500", audit_fx_publish(bw500, marks, slot_keys = keys), bw500,
      do.call(audit_fx_index, marks)))
  findings <- audit_recoveries(
    editions, list(), slot_keys = keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces)
  rows <- findings[findings$edition == "bw500", ]
  expect_identical(sort(rows$measure), c("flag", "notes", "total"))
  expect_identical(rows$true_value[rows$measure == "flag"], 1)
  expect_identical(rows$status[rows$measure == "flag"], "printed-equal")
  # The text measure stands withheld too, but no number was taken from it.
  expect_identical(rows$status[rows$measure == "notes"], "not-given-back")
  expect_true(is.na(rows$true_value[rows$measure == "notes"]))
})

test_that("a part mark naming a non-numeric measure withholds nothing and enumerates nothing", {
  # The engine refuses a part that names no numeric non-layout column, so no
  # published dataset can carry such a mark; where the audit is handed one
  # anyway, it must find no blank and enumerate no figure — never read a
  # text or logical column as a withheld measure.
  keys <- c(audit_fx_slot_keys, list(n_flags = "inf_type"))
  twin <- list(n_flags = audit_fx_flags(17L, TRUE))
  part_mark <- audit_blankable_columns(
    twin$n_flags, part = "flag", slot_keys = "inf_type",
    layout_columns = audit_fx_layout)
  expect_identical(part_mark, character())
  part_text <- audit_blankable_columns(
    twin$n_flags, part = "notes", slot_keys = "inf_type",
    layout_columns = audit_fx_layout)
  expect_identical(part_text, character())
  marks <- list(audit_fx_mark("n_flags", "flag", c(inf_type = "bsi")))
  edition <- audit_fx_edition(
    "bw500", audit_fx_publish(twin, marks, slot_keys = keys), twin,
    do.call(audit_fx_index, marks))
  findings <- audit_recoveries(
    list(bw500 = edition), list(), slot_keys = keys,
    layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces)
  expect_identical(nrow(findings), 0L)
})

# --- The structural key-column guard -------------------------------------------

# The key columns a coordinate text names, taken from the `[...]` bracket of
# `table$part[col=value,...]`.
audit_fx_coordinate_key_columns <- function(coordinate) {
  open <- regexpr("[", coordinate, fixed = TRUE)
  if (open < 0) {
    return(character())
  }
  pairs <- strsplit(substr(coordinate, open + 1, nchar(coordinate) - 1), ",",
                    fixed = TRUE)[[1]]
  sub("=.*$", "", pairs)
}

test_that("no finding names a coordinate keyed by a column the engine does not withhold that table by", {
  # A coordinate may name key columns only from the engine's declared key
  # columns of its table; a figure's axis piece is keyed by its first column,
  # which the axis-piece declaration pins. A key column invented by a measure
  # name or a fixture slip would check the wrong coordinate.
  keys <- c(audit_fx_slot_keys, list(n_flags = "inf_type"))
  allowed_key_columns <- function(table, piece, editions) {
    if (!is.null(keys[[table]]) && length(keys[[table]]) > 0L) {
      return(keys[[table]])
    }
    if (!is.na(piece) && piece %in% audit_fx_axis_pieces) {
      for (edition in editions) {
        slot <- edition$twin[[table]]
        if (!is.null(slot) && audit_fx_is_figure(slot) &&
            piece %in% names(slot)) {
          return(names(slot[[piece]])[[1]])
        }
      }
    }
    character()
  }
  division <- audit_fx_division(overall_n = 25L)
  figure <- audit_fx_figure_division()
  flags_twin <- list(n_flags = audit_fx_flags(17L, TRUE))
  flags_marks <- list(audit_fx_mark("n_flags", "", c(inf_type = "bsi")))
  flags_editions <- list(
    overall = audit_fx_edition("overall", flags_twin, flags_twin,
                               audit_fx_index()),
    bw500 = audit_fx_edition(
      "bw500", audit_fx_publish(flags_twin, flags_marks, slot_keys = keys),
      flags_twin, do.call(audit_fx_index, flags_marks)))
  runs <- list(
    list(editions = division,
         findings = audit_fx_run(division, audit_fx_identities)),
    list(editions = figure$editions,
         findings = audit_fx_run(figure$editions, list())),
    list(editions = flags_editions,
         findings = audit_recoveries(
           flags_editions, list(), slot_keys = keys,
           layout_columns = audit_fx_layout,
           figure_axis_pieces = audit_fx_axis_pieces)))
  checked <- 0L
  for (run in runs) {
    for (row_number in seq_len(nrow(run$findings))) {
      finding <- run$findings[row_number, ]
      allowed <- allowed_key_columns(finding$table, finding$piece,
                                     run$editions)
      named <- audit_fx_coordinate_key_columns(finding$coordinate)
      expect_true(all(named %in% allowed),
                  info = finding$coordinate)
      checked <- checked + 1L
    }
  }
  expect_true(checked > 0L)
  # The infections table is keyed by `inf_type` only: a finding on it names
  # that column and no measure's name stands in its place.
  infections <- runs[[1]]$findings[runs[[1]]$findings$table == "n_infections", ]
  expect_true(nrow(infections) > 0L)
  expect_true(all(vapply(
    infections$coordinate,
    function(coordinate) {
      all(audit_fx_coordinate_key_columns(coordinate) == "inf_type")
    },
    logical(1))))
})

# --- The CSV -------------------------------------------------------------------

test_that("the findings CSV is written LF, UTF-8 without a byte-order mark", {
  findings <- audit_fx_run(audit_fx_division(overall_n = 25L),
                           audit_fx_identities)
  path <- withr::local_tempfile(fileext = ".csv")
  audit_write_csv(findings, path)
  bytes <- readBin(path, what = "raw", n = file.info(path)$size)
  expect_false(identical(bytes[1:3], as.raw(c(0xef, 0xbb, 0xbf))))
  expect_false(13L %in% as.integer(bytes))
  lines <- readLines(path)
  expect_identical(lines[[1]], paste(
    "edition", "cell", "table", "part", "coordinate", "measure", "piece",
    "row", "true_value", "status", "identity", "candidate", "given_by",
    sep = ","))
  expect_identical(length(lines), nrow(findings) + 1L)
})

test_that("the findings CSV carries a decimal value back at full precision", {
  # A row-wise format would coerce the row to one common text and round the
  # computed figures to seven significant digits; each column is written on
  # its own, so a value read back from the file equals what the audit held.
  findings <- audit_fx_run(audit_fx_division(overall_n = 25L),
                           audit_fx_identities)
  findings$true_value[[1]] <- 0.1 + 0.2
  findings$candidate[[1]] <- 1 / 3
  path <- withr::local_tempfile(fileext = ".csv")
  audit_write_csv(findings, path)
  read_back <- utils::read.csv(path, stringsAsFactors = FALSE,
                               check.names = FALSE)
  expect_identical(read_back$true_value[[1]], 0.1 + 0.2)
  expect_identical(read_back$candidate[[1]], 1 / 3)
})

# --- The example identity file over the example's editions ----------------------

test_that("the example file declares the identities that close on the five published editions", {
  # The published editions store the overall count and each class's own, and
  # each class edition prints both case-mix figures: the two rest-empty
  # identities, one bin across the birth-weight division, and the class's
  # count from the overall edition's bars are what a reader can run. An
  # identity naming a rest edition could not be run on the published
  # datasets at all.
  env <- new.env(parent = baseenv())
  source(audit_example, local = env)
  identities <- get("audit_identities", envir = env)
  expect_identical(
    vapply(identities, function(identity) identity$name, character(1)),
    c("bw-rest-empty-n-patients", "ga-rest-empty-n-patients",
      "bw500-999-ga-figure-bin-175", "ga24-27-n-patients-from-bars"))
  published <- c("overall", "bw500-999", "bw1000-1499", "ga24-27", "ga28-31")
  cited <- unlist(lapply(identities, function(identity) {
    vapply(c(list(identity$target), list(identity$total),
             identity$components),
           function(spec) spec$edition, character(1))
  }))
  expect_true(all(cited %in% published))
  for (identity in identities[1:2]) {
    expect_identical(
      identity$total,
      list(edition = "overall", table = "n_patients", part = "total",
           keys = character()))
    expect_identical(length(identity$components), 1L)
    expect_identical(
      identity$target,
      list(edition = identity$target$edition, table = "n_patients",
           part = "total", keys = character()))
  }
  bw <- identities[[1]]
  expect_identical(bw$target$edition, "bw500-999")
  expect_identical(bw$components[[1]]$edition, "bw1000-1499")
  ga <- identities[[2]]
  expect_identical(ga$target$edition, "ga24-27")
  expect_identical(ga$components[[1]]$edition, "ga28-31")
  # The bin across the division: one bar of the gestational-age figure, the
  # smaller class's bar withheld, the overall bar the total, the other
  # class's bar the single component.
  ga_bar <- function(edition) {
    list(edition = edition, table = "gestational_age_figure",
         part = "frequency", keys = c(gestational_age_cat = "175"))
  }
  bin <- identities[[3]]
  expect_identical(bin$target, ga_bar("bw500-999"))
  expect_identical(bin$total, ga_bar("overall"))
  expect_identical(bin$components, list(ga_bar("bw1000-1499")))
  # The class's count from the overall edition's bars: every bar of the
  # overall figure outside weeks 24 to 27 — a boundary of the engine's
  # seven-day ladder below 168 or at or above 196 days — each read from the
  # overall edition, none named twice.
  bars <- identities[[4]]
  expect_identical(
    bars$target,
    list(edition = "ga24-27", table = "n_patients", part = "total",
         keys = character()))
  expect_identical(
    bars$total,
    list(edition = "overall", table = "n_patients", part = "total",
         keys = character()))
  expect_true(all(vapply(bars$components, function(spec) {
    identical(spec$edition, "overall") &&
      identical(spec$table, "gestational_age_figure") &&
      identical(spec$part, "frequency") &&
      identical(names(spec$keys), "gestational_age_cat")
  }, logical(1))))
  bar_days <- vapply(bars$components,
                     function(spec) as.integer(spec$keys[[1]]), integer(1))
  expect_identical(bar_days, sort(bar_days))
  expect_identical(length(unique(bar_days)), length(bar_days))
  expect_true(all(bar_days %% 7L == 0L))
  expect_true(all(bar_days < 168L | bar_days >= 196L))
})

test_that("the example's identities give the withheld figures back from the five editions", {
  env <- new.env(parent = baseenv())
  source(audit_example, local = env)
  identities <- get("audit_identities", envir = env)
  ga_fx <- function(...) {
    counts <- c(...)
    counts <- counts[!is.na(counts) & counts > 0]
    list(frequency = data.frame(
      gestational_age_cat = as.integer(names(counts)),
      n = as.integer(counts), stringsAsFactors = FALSE))
  }
  fx_built <- function(name, patients, marks = list(), ga_figure = NULL) {
    twin <- list(n_patients = audit_fx_patients(patients))
    if (!is.null(ga_figure)) {
      twin$gestational_age_figure <- ga_figure
    }
    audit_fx_pair(name, twin, marks)
  }
  # The rest stands empty, so the overall count is the two classes' exactly:
  # 25 = 17 + 8 for the birth weights and for the gestational ages, and the
  # withheld class count follows as the overall count less the other class.
  # The overall edition's gestational-age figure holds its 25 infants: the
  # bars at 168, 175, and 182 days fall within weeks 24 to 27 and sum to its
  # 8, the bars at 161, 217, and 224 fall outside them and sum to 17. The
  # 500 to 999 g edition's own figure withholds its bar at 175, which holds
  # 3; the overall bar there holds 4 and the 1000 to 1499 g bar 1, so the
  # bin's rest stands empty and the bar follows across the division.
  bw_twin <- list(n_patients = audit_fx_patients(17),
                  gestational_age_figure =
                    ga_fx("168" = 1, "175" = 3, "182" = 1))
  bw_marks <- list(audit_fx_mark("n_patients", cell = 1L),
                   audit_fx_mark("gestational_age_figure", "frequency",
                                 c(gestational_age_cat = "175"), cell = 2L))
  bw_routes <- audit_fx_publish_routes(bw_twin, bw_marks)
  expect_identical(bw_routes$hand, c(FALSE, TRUE))
  editions <- list(
    overall = fx_built("overall", 25,
                       ga_figure = ga_fx("161" = 9, "168" = 2, "175" = 4,
                                         "182" = 2, "217" = 2, "224" = 6)),
    "bw500-999" = audit_fx_edition(
      "bw500-999", bw_routes$published, bw_twin,
      rbind(bw_routes$published$withheld, audit_fx_index(bw_marks[[2]]))),
    "bw1000-1499" = fx_built("bw1000-1499", 8,
                             ga_figure = ga_fx("168" = 2, "175" = 1)),
    "ga24-27" = fx_built("ga24-27", 8,
                         list(audit_fx_mark("n_patients", cell = 1L))),
    "ga28-31" = fx_built("ga28-31", 17))
  cnd <- NULL
  findings <- withCallingHandlers(
    audit_fx_run(editions, identities),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        cnd <<- w
        invokeRestart("muffleWarning")
      } else {
        # The run over the reader's own example must warn no one else either:
        # only the expected identity-unused warning is held aside for the
        # assertion below, and any other warning ends the test.
        rlang::abort(
          paste0("unexpected warning while the audit ran over the example ",
                 "identities: ", conditionMessage(w)),
          parent = w)
      }
    })
  expect_null(cnd)
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 3L)
  expect_identical(
    sort(recovered$identity),
    c("bw-rest-empty-n-patients", "bw500-999-ga-figure-bin-175",
      "ga-rest-empty-n-patients"))
  bw <- recovered[recovered$edition == "bw500-999" &
                    recovered$table == "n_patients", ]
  expect_identical(bw$true_value, 17)
  expect_identical(
    bw$given_by,
    paste("overall: n_patients$total", "bw1000-1499: n_patients$total",
          sep = " - "))
  ga <- recovered[recovered$edition == "ga24-27", ]
  expect_identical(ga$true_value, 8)
  expect_identical(
    ga$given_by,
    paste("overall: n_patients$total", "ga28-31: n_patients$total",
          sep = " - "))
  bar <- recovered[recovered$identity == "bw500-999-ga-figure-bin-175", ]
  expect_identical(bar$true_value, 3)
  expect_match(bar$given_by, "overall", fixed = TRUE)
  expect_match(bar$given_by, "bw1000-1499", fixed = TRUE)
  # Each withheld slot prints its four measures other than `total` unchanged
  # in the editions whose counts stand equal, so those measures report as
  # printed-equal; the identities recover the withheld figures alone.
  expect_identical(sum(findings$status == "printed-equal"), 8L)
  expect_identical(nrow(findings), 11L)
})

test_that("the class count from the overall bars answers on its own, and only on its condition", {
  # The example's fourth identity never runs in the run above: the credit
  # loop names the row through the rest-empty identity that precedes it, so
  # the bars identity's own arithmetic — every outside bar of the overall
  # piece read, the held ones as printed and the absent ones as the zero of
  # a bar their ladder admits — must show in a run of that identity alone.
  # And it closes on a condition, not on the five editions alone: an
  # infant the class counts although a bar the identity subtracts holds
  # that infant's bin breaks the equation, and the run must then report the
  # withheld count as not given back rather than name a wrong one.
  env <- new.env(parent = baseenv())
  source(audit_example, local = env)
  bars <- get("audit_identities", envir = env)[[4]]
  ga_fx <- function(...) {
    counts <- c(...)
    counts <- counts[!is.na(counts) & counts > 0]
    list(frequency = data.frame(
      gestational_age_cat = as.integer(names(counts)),
      n = as.integer(counts), stringsAsFactors = FALSE))
  }
  overall_twin <- list(
    n_patients = audit_fx_patients(25),
    gestational_age_figure = ga_fx("161" = 9, "168" = 2, "175" = 4,
                                   "182" = 2, "217" = 2, "224" = 6))
  editions <- list(
    overall = audit_fx_edition("overall", overall_twin, overall_twin,
                               audit_fx_index()),
    "ga24-27" = audit_fx_pair(
      "ga24-27", list(n_patients = audit_fx_patients(8)),
      list(audit_fx_mark("n_patients", cell = 1L))))
  findings <- audit_fx_run(editions, list(bars))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$identity, "ga24-27-n-patients-from-bars")
  expect_identical(recovered$true_value, 8)
  expect_identical(recovered$candidate, 8)
  # The citation names the bars as read: the held ones from their rows, and
  # bars 98 and 287 from the zero reading the ladder admits — the piece
  # holds no row at either.
  expect_match(recovered$given_by, "gestational_age_cat=98]", fixed = TRUE)
  expect_match(recovered$given_by, "gestational_age_cat=287]", fixed = TRUE)
  editions[["ga24-27"]] <- audit_fx_pair(
    "ga24-27", list(n_patients = audit_fx_patients(9)),
    list(audit_fx_mark("n_patients", cell = 1L)))
  findings <- audit_fx_run(editions, list(bars))
  expect_identical(nrow(findings[findings$status == "recovered", ]), 0L)
  total_row <- findings[findings$measure == "total", ]
  expect_identical(total_row$status, "not-given-back")
})

# --- The engine declarations resolver ----------------------------------------------

test_that("the resolver refuses to invent the declarations without an installed engine", {
  skip_if(requireNamespace("neoipcr", quietly = TRUE),
          "the declarations path only arises without an installed engine")
  expect_error(audit_engine_declarations(), "neoipcr")
})

# --- The entry's argument parsing --------------------------------------------------

test_that("edition arguments are collected as they stand, and a trailing one is refused", {
  split <- audit_split_edition_args(
    c("--edition", "overall=p.json,t.json", "--output", "findings.csv"))
  expect_identical(split$editions, "overall=p.json,t.json")
  expect_identical(split$rest, c("--output", "findings.csv"))
  expect_identical(audit_split_edition_args(character())$editions,
                   character())
  expect_error(audit_split_edition_args(c("--edition")),
               class = "audit_edition_argument")
  expect_error(audit_split_edition_args(c("--output", "x.csv", "--edition")),
               class = "audit_edition_argument")
})

test_that("an edition spec splits at its first comma; the published path may not contain one", {
  # The principal investigator's form is `name=published,twin`: the first
  # comma after the name separates the published path, so a published path
  # cannot carry a comma; a twin path keeps any later commas.
  one <- audit_parse_edition_spec("overall=published.json")
  expect_identical(one$name, "overall")
  expect_identical(one$published, "published.json")
  expect_null(one$twin)
  pair <- audit_parse_edition_spec("bw-500=/a/published.json,/a/twin.json")
  expect_identical(pair$name, "bw-500")
  expect_identical(pair$published, "/a/published.json")
  expect_identical(pair$twin, "/a/twin.json")
  twin_comma <- audit_parse_edition_spec("bw=p.json,/a/b,c/twin.json")
  expect_identical(twin_comma$twin, "/a/b,c/twin.json")
  expect_error(audit_parse_edition_spec("overall"),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("=published.json"),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("overall="),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("overall=,twin.json"),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("overall=published.json,"),
               class = "audit_edition_argument")
})

test_that("a duplicated edition name is refused at collection, naming it", {
  expect_null(audit_check_edition_names(c("overall", "bw-500")))
  err <- expect_error(audit_check_edition_names(c("overall", "bw-500",
                                                  "overall")),
                      class = "audit_duplicate_edition")
  expect_match(conditionMessage(err), "overall", fixed = TRUE)
})

test_that("the entry refuses bad arguments before reading a single dataset", {
  help <- audit_run_entry("--help")
  expect_identical(help$status, 0L)
  expect_true(any(grepl("Usage:", help$output, fixed = TRUE)))
  no_editions <- audit_run_entry(character())
  expect_identical(no_editions$status, 2L)
  expect_true(any(grepl("Usage:", no_editions$output, fixed = TRUE)))
  # The trailing bare `--edition` and the duplicate name abort before any
  # file is read, so paths that do not exist still reach them.
  bare <- audit_run_entry("--edition")
  expect_identical(bare$status, 1L)
  duplicate <- audit_run_entry(c("--edition", "a=missing-published.json",
                                 "--edition", "a=also-missing.json"))
  expect_identical(duplicate$status, 1L)
  expect_true(any(grepl("duplicate", duplicate$output, ignore.case = TRUE)))
})

test_that("the entry reads twins and identities in the order that blames rightly", {
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  marks <- list(audit_fx_mark("n_patients"))
  published <- audit_fx_publish(twin, marks)
  write_pair <- function(pub, tw) {
    published_path <- withr::local_tempfile(fileext = ".json",
                                            .local_envir = parent.frame())
    twin_path <- withr::local_tempfile(fileext = ".json",
                                       .local_envir = parent.frame())
    audit_write_lines_lf(jsonlite::serializeJSON(pub, pretty = FALSE),
                         published_path)
    audit_write_lines_lf(jsonlite::serializeJSON(tw, pretty = FALSE),
                         twin_path)
    c(published_path, twin_path)
  }
  write_identities <- function(body) {
    path <- withr::local_tempfile(fileext = ".R",
                                  .local_envir = parent.frame())
    audit_write_lines_lf(c("audit_identities <- list(", body, ")"), path)
    path
  }
  # A twin whose printed figures disagree with its published side is blamed
  # before any identity is weighed against it: the pairing guard answers the
  # datasets, and only then do the identity checks read them.
  mismatched <- published
  tampered <- mismatched$n_infections
  tampered$total[[1]] <- tampered$total[[1]] + 7L
  mismatched$n_infections <- tampered
  paths <- write_pair(mismatched, twin)
  blame <- write_identities(paste0(
    "  list(name = 'blame-test', ",
    "target = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = c(ward = 'no-such-ward')), ",
    "total = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = character()), components = list())"))
  run <- audit_run_entry(c("--edition",
                           shQuote(paste0("overall=", paths[[1]], ",",
                                          paths[[2]])),
                           "--identities", shQuote(blame)))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("does not match its published", run$output,
                        fixed = TRUE)))
  expect_false(any(grepl("no row of", run$output, fixed = TRUE)))
  # A malformed identity is refused with the malformed identity's refusal
  # through the entry too: the entry reads its datasets first, then runs
  # the identities through the same reading `audit_recoveries()` applies —
  # the NULL filter, the normalization, and the validation — before the
  # edition and target checks, so a broken identity never reaches a figure
  # check.
  paths <- write_pair(published, twin)
  malformed <- write_identities(paste0(
    "  list(name = 'malformed-component', ",
    "target = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = character()), ",
    "total = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = character()), components = 'not a list')"))
  run <- audit_run_entry(c("--edition",
                           shQuote(paste0("overall=", paths[[1]], ",",
                                          paths[[2]])),
                           "--identities", shQuote(malformed)))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("malformed", run$output, fixed = TRUE)))
})

test_that("one unusable edition reports itself by name and file while the others are audited", {
  # An edition whose twin does not match its published dataset ends its own
  # audit alone: it stands in the findings as one `unusable-edition` row
  # naming the refusal, the other editions keep every finding the reading
  # gives them, and the run ends non-zero so the partial audit never reads
  # as a clean one.
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list(audit_fx_mark("n_patients")))
  tampered <- published
  tampered$n_infections$total[[1]] <- tampered$n_infections$total[[1]] + 7L
  pair_path <- function(obj) {
    path <- withr::local_tempfile(fileext = ".json",
                                  .local_envir = parent.frame())
    audit_write_lines_lf(jsonlite::serializeJSON(obj, pretty = FALSE), path)
    path
  }
  published_path <- pair_path(published)
  twin_path <- pair_path(twin)
  tampered_path <- pair_path(tampered)
  out_csv <- withr::local_tempfile(fileext = ".csv")
  run <- audit_run_entry(c(
    "--edition", shQuote(paste0("bwrest=", published_path, ",", twin_path)),
    "--edition", shQuote(paste0("ga24=", published_path)),
    "--edition", shQuote(paste0("bw500=", tampered_path, ",", twin_path)),
    "--output", shQuote(out_csv)))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("edition 'bw500'", run$output, fixed = TRUE)))
  expect_true(any(grepl("does not match its published", run$output,
                        fixed = TRUE)))
  rows <- utils::read.csv(out_csv, stringsAsFactors = FALSE,
                          check.names = FALSE)
  bad <- rows[rows$edition == "bw500", ]
  expect_identical(bad$status, "unusable-edition")
  expect_true(grepl("does not match its published", bad$given_by[[1]],
                    fixed = TRUE))
  expect_true(any(rows$edition == "bwrest" &
                  rows$status == "not-given-back"))
  expect_true(any(rows$edition == "ga24" &
                  rows$status == "no-unwithheld-twin"))
})

test_that("a malformed withheld index names its edition and its file", {
  # The refusal comes from the edition's own reading, not from a later
  # check that leaves the reader guessing which file was refused; and, like
  # the mismatched twin, it ends that edition's audit alone.
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list(audit_fx_mark("n_patients")))
  pair_path <- function(obj) {
    path <- withr::local_tempfile(fileext = ".json",
                                  .local_envir = parent.frame())
    audit_write_lines_lf(jsonlite::serializeJSON(obj, pretty = FALSE), path)
    path
  }
  published_path <- pair_path(published)
  twin_path <- pair_path(twin)
  bad_published <- list(
    n_patients = audit_fx_patients(25L),
    withheld = data.frame(cell = 1L, slot = "n_patients",
                          stringsAsFactors = FALSE))
  bad_path <- pair_path(bad_published)
  run <- audit_run_entry(c(
    "--edition", shQuote(paste0("overall=", published_path, ",", twin_path)),
    "--edition", shQuote(paste0("ga24=", bad_path))))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("edition 'ga24'", run$output, fixed = TRUE)))
  expect_true(any(grepl(bad_path, run$output, fixed = TRUE)))
  expect_true(any(grepl("malformed", run$output, fixed = TRUE)))
  expect_true(any(grepl("overall:", run$output, fixed = TRUE)))
})

test_that("a twin that cannot be parsed is reported against the twin file", {
  # The help names the refused file; jsonlite's parse errors name no file
  # themselves, so the entry must not wrap every failure of the reading
  # block with the published file's name — a broken twin read as a broken
  # published file sends the reader to the wrong file.
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list(audit_fx_mark("n_patients")))
  pair_path <- function(obj, text = NULL) {
    path <- withr::local_tempfile(fileext = ".json",
                                  .local_envir = parent.frame())
    audit_write_lines_lf(
      if (is.null(text)) jsonlite::serializeJSON(obj, pretty = FALSE) else text,
      path)
    path
  }
  published_path <- pair_path(published)
  twin_path <- pair_path(twin, text = "{ this is no dataset json")
  run <- audit_run_entry(c(
    "--edition",
    shQuote(paste0("overall=", published_path, ",", twin_path))))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("edition 'overall'", run$output, fixed = TRUE)))
  expect_true(any(grepl(twin_path, run$output, fixed = TRUE)))
  expect_false(any(grepl(paste0("published file '", twin_path), run$output,
                         fixed = TRUE)))
})
