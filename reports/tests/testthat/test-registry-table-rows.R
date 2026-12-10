# The Partner Report's outlier-grouping registry must name exactly the rows the
# engine writes for three tables that are keyed by a flat metric identity: the
# resistance-test rate table, the agent-detection table by infection type, and
# the secondary-BSI rate table. A metric the registry names but the engine
# never writes is dead — its outlier text drops from the report without a word;
# a row the engine writes but the registry omits goes untexted. Like
# test-registry-resolves.R, this takes the registry from the report's own setup
# source, never a copy kept here, and the engine's row sets from its own row
# definitions; the report's test suite is hermetic and holds the engine's row
# structure as fixtures rather than running it.

setup_exprs <- as.list(parse(knitr::purl(
  normalizePath("../../Partner-Report/_setup.qmd"),
  quiet = TRUE, output = tempfile(fileext = ".R"))))

grab_rhs <- function(name) {
  hits <- Filter(function(e) {
    is.call(e) && identical(as.character(e[[1]]), "<-") &&
      identical(as.character(e[[2]]), name)
  }, setup_exprs)
  stopifnot(length(hits) == 1L)
  hits[[1]][[3]]
}

# The registry, evaluated with the interpret functions stubbed; only the metric
# vectors matter here.
og_expr <- grab_rhs("outlier_groupings")
stub_env <- new.env()
for (sym in unique(unlist(regmatches(
    deparse(og_expr), gregexpr("interpret_[a-z0-9_]+", deparse(og_expr))))))
  assign(sym, function(...) NULL, envir = stub_env)
og <- eval(og_expr, stub_env)

# The metric identities a slot's grouping entries name, across every entry of
# the slot.
slot_metrics <- function(slot) {
  stopifnot(slot %in% names(og))
  unlist(lapply(og[[slot]], `[[`, "metrics"), use.names = FALSE)
}

# The engine's row identities for the three tables, from neoipcr's own row
# definitions. The resistance-test table is keyed by the categories in
# `resistance_test_rows` (the five, with an `if_3gcr` variant of `car` and an
# `if_3gcr&car` variant of `cor`), which the report flattens to `abr:cond`; its
# own table chunk lists the same seven rows. The agent-detection table by
# infection type is keyed by `testing_infection_types` (bsi, hap, ssi — no NEC,
# which records no primary infectious agent). The secondary-BSI table is keyed by
# the infections a secondary BSI is followed up from, the set its getter
# documents as "the share of the NECs, pneumonias, or SSIs followed up for a
# secondary BSI" (nec, hap, ssi).
engine_resistance_rows <- local({
  abr <- c("3gcr", "car", "car", "cor", "cor", "mrsa", "vre")
  cond <- c("routine", "routine", "if_3gcr", "routine", "if_3gcr&car",
            "routine", "routine")
  paste0(abr, ":", cond)
})
engine_inf_type_rows <- c("bsi", "hap", "ssi")
engine_secondary_bsi_rows <- c("nec", "hap", "ssi")

test_that("the resistance-test registry names exactly the rows the engine writes", {
  named <- slot_metrics("resistance_test_rate_table")
  # A metric no resistance-test row carries (a wrong category, or an `if_3gcr`
  # on a category the engine gives no such variant for) drops its text silently;
  # a row the engine writes but the registry omits leaves that row's outliers
  # ungrouped. Both directions are checked.
  expect_setequal(named, engine_resistance_rows)
})

test_that("the agent-detection-by-infection-type registry names the testing types", {
  named <- slot_metrics("infectious_agent_detection_rate_per_inf_type_table")
  # NEC records no primary infectious agent, so the engine writes no NEC row
  # here; a registry `nec` is dead and no real row is omitted without it.
  expect_setequal(named, engine_inf_type_rows)
})

test_that("the secondary-BSI registry names the rows the engine follows up", {
  named <- slot_metrics("secondary_bsi_rate_table")
  # NEC is a real secondary-BSI row (a secondary BSI followed up from an NEC),
  # unlike in the agent-detection table, where it has no row to name.
  expect_setequal(named, engine_secondary_bsi_rows)
})

test_that("each table's registry has at least one named metric", {
  # Guards the extraction from degrading to nothing: a slot whose metrics all
  # vanish would satisfy the setequal above only if the engine wrote no rows.
  expect_gt(length(slot_metrics("resistance_test_rate_table")), 0L)
  expect_gt(length(slot_metrics("infectious_agent_detection_rate_per_inf_type_table")), 0L)
  expect_gt(length(slot_metrics("secondary_bsi_rate_table")), 0L)
})
