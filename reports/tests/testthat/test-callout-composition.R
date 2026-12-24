# What a "Comparison with reference data" callout holds as a whole. Every metric
# outside the reference stands once in the list of its direction, a total among
# them, under the name its own table gives it, and is then spoken of by a text
# of its group or by the general sentence, so that no excess passes without a
# word. A text says "reference range" only of metrics that the range judges, and
# nothing of a metric whose place is unknown. The cases read the report's own
# strings, functions, and grouping registry.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the tables these tests read",
    class = "neoipc_test_package_missing")
}

setup_code <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                          quiet = TRUE, output = tempfile(fileext = ".R"))
setup_functions <- local({
  assigned <- Filter(function(x) is.call(x) && identical(x[[1]], as.name("<-")) &&
                       is.name(x[[2]]) && is.call(x[[3]]) &&
                       identical(x[[3]][[1]], as.name("function")),
                     as.list(parse(setup_code)))
  vapply(assigned, function(x) as.character(x[[2]]), character(1))
})

# Installs every function of the report's setup with the grouping registry, runs
# `code`, and leaves the global environment as it was.
with_callouts <- function(code) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  for (name in c(setup_functions, "outlier_groupings"))
    setup_definition("Partner-Report", name, src = setup_code)
  detection_rate_engine <<- TRUE
  for (name in grep("^pairing_", names(sR$outlier), value = TRUE))
    for (ref in c("paired_ref", "primary_paired_ref", "secondary_paired_ref",
                  "fallback_paired_ref"))
      sR$outlier[[name]][[ref]] <<- ""
  code()
}

states <- function(...) factor(c(...), levels = metric_state_levels)
callout <- function(table, ...) format_outlier_text(
  group_outliers(states(...), table, sR, list()), sR)
usage <- "usage_density_rate_table"

# The lines of `text` that are bullets, without their dash.
bullets <- function(text)
  sub("^- ", "", grep("^- ", strsplit(text, "\n", fixed = TRUE)[[1]], value = TRUE))
general <- function(...) paste0(
  "The values for ", paste0('"', c(...), '"', collapse = " and "),
  " are notably different from the reference population")

# ── Lists and the general sentence ──────────────────────────────────

test_that("an excess in a total stands in the callout beside whatever its parts do", {
  with_callouts(function() {
    text <- callout(usage, vs = "above_q3", inv = "below_q1", niv = "q1_to_q2")
    expect_setequal(bullets(text), c("Any ventilatory support", "INV"))
    expect_match(text, general("Any ventilatory support", "INV"), fixed = TRUE)
    # A text on the parts does not speak of the total.
    text <- callout(usage, ab = "above_q3", a = "below_q1", w = "q1_to_q2",
                    r = "q1_to_q2")
    expect_setequal(bullets(text), c("Any antibiotic", "Access"))
    expect_match(text, sR$outlier$antibiotic_rate_interpretation_gradient_ascending,
                 fixed = TRUE)
    expect_match(text, general("Any antibiotic"), fixed = TRUE)
  })
})

test_that("each table names its metrics itself", {
  with_callouts(function() {
    # The names of the rows that the callout can list, as each table prints
    # them, "Any" under "Ventilatory support" written out.
    printed <- list(
      usage_density_rate_table = c(
        cvc = "CVC", pvc = "PVC", vs = "Any ventilatory support", inv = "INV",
        niv = "NIV", human_milk = "Human milk", probiotic = "Probiotics",
        kangaroo_care = "Kangaroo care", ab = "Any antibiotic", a = "Access",
        w = "Watch", r = "Reserve", nc = "Not classified",
        access_share = "Access share"),
      dev_ass_incidence_density_rate_table = c(
        cvc = "CVC-associated sepsis/BSI", pvc = "PVC-associated sepsis/BSI",
        vs = "Any ventilatory support-associated pneumonia",
        inv = "INV-associated pneumonia", niv = "NIV-associated pneumonia"))
    for (table in names(printed)) {
      rows <- names(printed[[table]])
      expect_setequal(
        bullets(callout(table, stats::setNames(rep("above_q3", length(rows)), rows))),
        printed[[table]])
    }
    # A name that only another table gives is no name of this one's row.
    expect_identical(
      localize_metric_name("vs", list(`tbl-risk-density-rates` = list(vs = "use")),
                           "dev_ass_incidence_density_rate_table"), "vs")
  })
})

test_that("a row that two names of the registry reach is listed once", {
  with_callouts(function() {
    expect_identical(
      bullets(callout("infectious_agent_detection_rate_per_agent_table",
                      enterobacterales = "above_q3")), "Enterobacterales")
  })
})

test_that("the lists stand in the order of the directions, each under its own text", {
  with_callouts(function() {
    text <- callout("incidence_density_rate_table", nec = "extreme_below_pooled",
                    si = "below_q1", hap = "extreme_above_pooled", bsi = "above_q3")
    heads <- unlist(sR$outlier[paste0("framing_", names(outlier_directions))])
    expect_length(heads, 4L)
    at <- vapply(heads, function(head) regexpr(head, text, fixed = TRUE)[1L], 1)
    expect_true(all(at > 0) && !is.unsorted(at))
    expect_identical(bullets(text), c("Primary sepsis/BSI", "Pneumonia",
                                      "Severe infection", "NEC"))
    # A rate judged by the pooled rate has a callout even where it is alone.
    expect_true(has_outliers(states(hap = "extreme_above_pooled")))
  })
})

test_that("a total of zero is told as the fact and what it depends on", {
  with_callouts(function() {
    text <- callout("incidence_density_rate_table", si = "zero", bsi = "zero",
                    hap = "zero", nec = "q1_to_q2")
    expect_identical(text, paste(
      "No severe infections (primary sepsis/BSI or pneumonia) were recorded",
      "during the surveillance period. How much this says depends on how",
      "completely infections were recorded, on the number of patients, and on",
      "how long surveillance has run."))
    text <- callout("dev_ass_incidence_density_rate_table", vs = "zero",
                    inv = "zero", niv = "zero")
    expect_identical(text, paste(
      "No infections associated with ventilatory support were recorded during",
      "the surveillance period. How much this says depends on how completely",
      "infections were recorded and on the number of days of ventilatory",
      "support."))
  })
})

# ── Every state of every group ──────────────────────────────────────

# The groups with the rows that decide their texts. Severe infections, NEC, and
# the devices read other tables too; `test-interpretation-direction.R` plays
# those.
group_rows <- list(
  usage_density_rate_table = list(
    c("cvc", "pvc"), c("vs", "inv", "niv"), c("human_milk", "probiotic"),
    c("ab", "a", "w", "r"), "kangaroo_care"),
  secondary_bsi_rate_table = list(c("nec", "hap", "ssi")),
  infectious_agent_detection_rate_per_inf_type_table = list(c("bsi", "hap", "ssi")),
  infectious_agent_detection_rate_per_agent_ontology_table = list(
    c("neoipc|63", "neoipc|64", "lpsn|species/staphylococcus-aureus"),
    c("lpsn|order/enterobacterales", "lpsn|genus/klebsiella")),
  abr_infection_rate_table = list(
    c("3gcr:total", "car:total", "cor:total"),
    c("mrsa:gram-positive-cocci", "vre:gram-positive-cocci")),
  resistance_test_rate_table = list(c("3gcr:routine", "car:routine", "car:if_3gcr")))

test_that("no metric outside the reference passes unlisted or without a word", {
  with_callouts(function() {
    outside <- unlist(outlier_directions)
    played <- c("above_q3", "below_q1", "q1_to_q2", "extreme_above_pooled",
                "extreme_below_pooled", "no_benchmark")
    wrong <- character(0)
    for (table in names(group_rows)) for (rows in group_rows[[table]]) {
      cases <- expand.grid(rep(list(played), length(rows)), stringsAsFactors = FALSE)
      groups <- Filter(function(g) any(rows %in% ia_fold_identifier(g$metrics)),
                       outlier_groupings[[table]])
      expect_length(groups, 1L)
      names_of <- vapply(rows, localize_metric_name, "", sR = sR, table_name = table)
      for (i in seq_len(nrow(cases))) {
        state <- stats::setNames(unlist(cases[i, ]), rows)
        out <- names(state)[state %in% outside]
        composed <- compose_group_text(groups[[1L]], states(state), sR, list(), table)
        texts <- groups[[1L]]$interpret(states(state), sR, list())
        spoken <- if (length(texts) == 0L) character(0) else
          attr(texts, "metrics") %||% rows
        holds <- c(
          "listed" = setequal(unlist(composed$listed), names_of[out]),
          "listed once" = !anyDuplicated(unlist(composed$listed)),
          "explained or named" =
            setequal(composed$unexplained, names_of[setdiff(out, spoken)]),
          "a range only where one judges" =
            !any(grepl("reference range", texts, fixed = TRUE)) ||
            all(state[intersect(spoken, rows)] %in%
                  c("above_q3", "below_q1", "q1_to_q2")))
        if (!all(holds))
          wrong <- c(wrong, paste(table, paste(rows, state, collapse = ", "), ":",
                                  paste(names(holds)[!holds], collapse = ", ")))
      }
    }
    expect_identical(wrong, character(0))
  })
})

# ── What a text may claim ───────────────────────────────────────────

test_that("the text on 3GCR draws no conclusion on carbapenems", {
  with_callouts(function() {
    says <- function(car) paste(interpret_abr_gram_negative(
      states("3gcr:total" = "above_q3", "car:total" = car), sR), collapse = " ")
    for (car in metric_state_levels) {
      coarse <- coarse_state(car)
      expect_identical(
        grepl("without a corresponding elevation of carbapenem resistance",
              says(car), fixed = TRUE), coarse %in% c("low", "mid"), info = car)
      expect_identical(
        grepl("could not be compared with the reference", says(car), fixed = TRUE),
        is.na(coarse), info = car)
    }
    expect_no_match(unlist(sR$outlier), "remain effective for", fixed = TRUE)
  })
})

test_that("the texts on antibiotics speak of groups whose place they know", {
  with_callouts(function() {
    text <- function(key) sR$outlier[[paste0("antibiotic_rate_interpretation_", key)]]
    played <- c("above_q3", "below_q1", "q1_to_q2", "no_benchmark")
    cases <- expand.grid(a = played, w = played, r = played, stringsAsFactors = FALSE)
    for (i in seq_len(nrow(cases))) {
      case <- unlist(cases[i, ])
      says <- interpret_antibiotic_rates(states(case), sR)
      place <- stats::setNames(coarse_state(case), names(case))
      info <- paste(case, collapse = " ")
      expect_identical(
        text("reserve_isolated_high") %in% says,
        place[["r"]] %in% "high" && all(place[c("a", "w")] %in% c("low", "mid")),
        info = info)
      # The reason that the note gives is one for the Watch and Reserve groups,
      # and the text on all three groups gives it itself.
      expect_identical(
        text("review_resistance") %in% says,
        any(place[c("w", "r")] %in% "high") && !all(place %in% "high"), info = info)
      # A gradient between the groups has said already what the texts on the
      # Watch group say.
      expect_identical(
        text("watch_low") %in% says,
        place[["w"]] %in% "low" && place[["a"]] %in% c("mid", "high") &&
          !text("gradient_descending") %in% says, info = info)
      expect_identical(
        text("watch_high") %in% says,
        place[["w"]] %in% "high" && !text("gradient_ascending") %in% says, info = info)
      # Any of the texts can stand first, so none refers to one before it.
      expect_no_match(says, "^(This|That|These|It) ", info = info)
    }
  })
})

test_that("a text on two uses says where each of them stands", {
  with_callouts(function() {
    # How the text begins by where the first and the second use stand; any other
    # pair of places has no text on both.
    pairs <- list(
      list(c("cvc", "pvc"), interpret_vascular_catheter, c(
        "high high" = "Both CVC and PVC utilization are above the reference range",
        "low low" = "Both CVC and PVC utilization are below the reference range",
        "high low" = "CVC utilization is above the reference range while PVC utilization is below it",
        "low high" = "PVC utilization is above the reference range while CVC utilization is below it")),
      list(c("inv", "niv"), interpret_ventilatory_support, c(
        "high high" = "Both non-invasive and invasive ventilation are above the reference range",
        "low low" = "Both non-invasive and invasive ventilation are below the reference range",
        "high low" = "Invasive ventilation is above the reference range while non-invasive ventilation is below it",
        "high mid" = "Invasive ventilation is above the reference range while non-invasive ventilation is within it",
        "low high" = "Non-invasive ventilation is above the reference range while invasive ventilation is below it",
        "mid high" = "Non-invasive ventilation is above the reference range while invasive ventilation is within it")),
      list(c("human_milk", "probiotic"), interpret_intestinal_microbiome, c(
        "high high" = "Human milk feeding and probiotic use are both above the reference range",
        "low low" = "Human milk feeding and probiotic use are both below the reference range",
        "high low" = "Human milk feeding is above the reference range while probiotic use is below it",
        "low high" = "Human milk feeding is below the reference range while probiotic use is above it")))
    for (pair in pairs) for (first in metric_state_levels) for (second in metric_state_levels) {
      state <- stats::setNames(c(first, second), pair[[1]])
      place <- ifelse(startsWith(state, "extreme_"), NA, coarse_state(state))
      expected <- pair[[3]][paste(place, collapse = " ")]
      says <- paste(pair[[2]](states(state), sR), collapse = " ")
      info <- paste(pair[[1]], state, collapse = ", ")
      if (is.na(expected))
        expect_no_match(says, "reference range", fixed = TRUE, info = info)
      else expect_true(startsWith(says, expected), info = info)
    }
  })
})

test_that("the text on several primary infection types needs more than one", {
  with_callouts(function() {
    rows <- c("nec", "hap", "ssi")
    cases <- expand.grid(rep(list(c("above_q3", "q1_to_q2", "extreme_above_pooled")), 3),
                         stringsAsFactors = FALSE)
    for (i in seq_len(nrow(cases))) {
      state <- stats::setNames(unlist(cases[i, ]), rows)
      expect_identical(length(interpret_secondary_bsi(states(state), sR)) > 0L,
                       sum(state == "above_q3") >= 2L,
                       info = paste(rows, state, collapse = ", "))
    }
  })
})

test_that("one infection type is not all of them", {
  with_callouts(function() {
    says <- function(...) interpret_agent_detection_per_inf_type(states(...), sR)
    across <- "across infection types"
    expect_no_match(says(bsi = "above_q3", hap = "no_benchmark"), across, fixed = TRUE)
    expect_no_match(says(bsi = "below_q1"), across, fixed = TRUE)
    expect_match(says(bsi = "above_q3", hap = "above_q3", ssi = "no_benchmark"),
                 across, fixed = TRUE)
  })
})

# ── A department without a recorded infection ───────────────────────

# The benchmark of the calc fixtures with no infection recorded in the
# department, as neoipcr gives it: a count and a rate of 0 over its days.
without_infections <- function(table) {
  benchmark <- fixture_calc_benchmark_dataset()
  rows <- benchmark[[table]]
  recorded <- !is.na(rows$pooled_own)
  rows$n_own[recorded] <- 0L
  rows$pooled_own[recorded] <- 0
  benchmark[[table]] <- rows
  benchmark
}

test_that("a department without a recorded infection gets the table with its zeros", {
  for (case in list(
    c("tbl-incidence-density-rates", "incidence_density_rate_table"),
    c("tbl-device-associated-incidence-density-rates",
      "dev_ass_incidence_density_rate_table"))) {
    benchmark <- without_infections(case[[2]])
    expect_gt(sum(benchmark[[case[[2]]]]$pooled_own == 0, na.rm = TRUE), 0L)
    built <- render_case("Partner-Report", "rate", "benchmark_data", benchmark,
                         label = case[[1]])
    expect_s3_class(built, "gt_tbl")
    expect_true(all(c("Q\u2081", "Q\u2083") %in% names(built$`_data`)), info = case[[1]])
    # Without days there is no rate, and the table stays away.
    benchmark[[case[[2]]]]$pooled_own <- NA_real_
    output <- utils::capture.output(built <- render_case(
      "Partner-Report", "rate", "benchmark_data", benchmark, label = case[[1]]))
    expect_match(paste(output, collapse = " "), "No data.", fixed = TRUE)
  }
})
