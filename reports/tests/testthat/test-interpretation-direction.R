# What the Partner Report's comparison says when a rate and its partner move
# together or apart: that the two agree or disagree, and which advice follows.
# A burden, a device's use, agrees with a rate on the same side of the
# reference; a protection, human milk or probiotics, agrees with a rate on
# the other side. The cases read the report's own strings and its own
# functions, so a flag, a clause, or an advice turned the wrong way shows
# here in the words a department would read.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the tables whose row labels these tests read",
    class = "neoipc_test_package_missing")
}

setup_code <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                          quiet = TRUE, output = tempfile(fileext = ".R"))

# Installs the interpretation's functions as the render does, hands the
# strings to `edit` first where a case plays another language, runs `code`,
# and leaves the global environment as it was.
with_interpretation <- function(code, edit = identity) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  for (name in c("coarse_state", "classify_concordance", "select_clause",
                 "select_action", "assemble_interpretation",
                 "is_pooled_state", "compose_opening",
                 "compose_interpretation", "compose_grouped_dev_ass",
                 "catheter_pair_state", "interpret_severe_infection",
                 "interpret_nec", "interp", "interpret_antibiotic_rates",
                 "interpret_dev_ass_vascular_catheter",
                 "interpret_dev_ass_ventilatory_support",
                 "render_outlier_section", "format_outlier_text"))
    setup_definition("Partner-Report", name, src = setup_code)
  # The render writes each pairing's table reference into the strings, empty
  # where the report leaves the table out, as it is here.
  for (name in grep("^pairing_", names(sR$outlier), value = TRUE))
    for (ref in c("paired_ref", "primary_paired_ref", "secondary_paired_ref",
                  "fallback_paired_ref"))
      sR$outlier[[name]][[ref]] <<- ""
  sR <<- edit(sR)
  code()
}

states <- function(...) factor(c(...), levels = metric_state_levels)
# A table's states: every row in the ordinary range but the ones named.
table_states <- function(rows, ...) {
  named <- c(...)
  states(c(named, setNames(rep("q2_to_q3", length(rows)), rows)[setdiff(rows, names(named))]))
}
severe_rows <- c("si", "bsi", "hap")
device_rows <- c("cvc", "pvc", "vs", "inv", "niv")
rates <- c(high = "above_q3", low = "below_q1")

# An advice as the reader sees it: the cross-references it may carry are
# empty here, as no table stands beside the text.
advice <- function(pairing, key) {
  text <- sR$outlier[[pairing]][[key]]
  if (is.null(text)) stop(pairing, " has no ", key)
  gsub("{ref_detection_table}", "", text, fixed = TRUE)
}

expect_reads <- function(text, clause, advice) {
  text <- paste(text, collapse = " ")
  testthat::expect_match(text, clause, fixed = TRUE)
  testthat::expect_true(endsWith(text, paste0(". ", advice)), info = text)
}

devices <- list(
  cvc = list(interpret = "interpret_dev_ass_vascular_catheter",
             use = "CVC utilization"),
  pvc = list(interpret = "interpret_dev_ass_vascular_catheter",
             use = "PVC utilization"),
  vs = list(interpret = "interpret_dev_ass_ventilatory_support",
            use = "ventilatory support utilization"),
  inv = list(interpret = "interpret_dev_ass_ventilatory_support",
             use = "INV utilization"),
  niv = list(interpret = "interpret_dev_ass_ventilatory_support",
             use = "NIV utilization"))

for (device in names(devices)) {
  test_that(paste("a device-associated rate agrees with the use of its device:",
                  device), {
    with_interpretation(function() {
      use <- devices[[device]]$use
      pairing <- paste0("pairing_dev_ass_", device)
      says <- function(rate, utilization)
        get(devices[[device]]$interpret)(
          table_states(device_rows, setNames(rates[[rate]], device)), sR,
          list(usage_density_rate_table =
                 states(setNames(rates[[utilization]], device))))

      expect_reads(says("high", "high"), paste("consistent with elevated", use),
                   advice(pairing, "action_elevated"))
      expect_reads(says("high", "low"), paste("despite low", use),
                   advice(pairing, "action_elevated_narrowed"))
      # Little use explains a low rate; much use does not, so there the care
      # itself is what the low rate may reflect.
      expect_reads(says("low", "low"), paste("consistent with low", use),
                   advice(pairing, "action_low_concordant"))
      expect_reads(says("low", "high"), paste("despite elevated", use),
                   advice(pairing, "action_low"))
    })
  })

  test_that(paste("a low rate is not laid to little use where the use is",
                  "ordinary or unknown:", device), {
    with_interpretation(function() {
      says <- function(registry)
        paste(get(devices[[device]]$interpret)(
          table_states(device_rows, setNames("below_q1", device)), sR, registry),
          collapse = " ")
      use <- function(state)
        list(usage_density_rate_table = states(setNames(state, device)))
      explained <- advice(paste0("pairing_dev_ass_", device),
                          "action_low_concordant")
      for (registry in list(use("q2_to_q3"), use("no_benchmark"),
                            use("reference_withheld"), list()))
        expect_no_match(says(registry), explained, fixed = TRUE)
    })
  })
}

test_that("necrotizing enterocolitis agrees with little human milk, which protects", {
  with_interpretation(function() {
    says <- function(rate, milk)
      interpret_nec(states(nec = rates[[rate]]), sR, list(
        usage_density_rate_table = states(human_milk = rates[[milk]],
                                          probiotic = "q2_to_q3")))
    expect_reads(says("high", "low"), "consistent with low human milk exposure",
                 advice("pairing_nec", "action_elevated"))
    expect_reads(says("high", "high"), "despite elevated human milk exposure",
                 advice("pairing_nec", "action_elevated_narrowed"))
    expect_reads(says("low", "high"), "consistent with elevated human milk exposure",
                 advice("pairing_nec", "action_low"))
    expect_reads(says("low", "low"), "despite low human milk exposure",
                 advice("pairing_nec", "action_low"))
  })
})

test_that("probiotics decide the enterocolitis text where human milk does not,
           and each partner is compared with the rate alone", {
  with_interpretation(function() {
    says <- function(rate, probiotic, milk)
      paste(interpret_nec(states(nec = rates[[rate]]), sR, list(
        usage_density_rate_table = states(human_milk = milk,
                                          probiotic = rates[[probiotic]]))),
        collapse = " ")
    opening <- "The necrotizing enterocolitis rate is above the reference range"
    # The comparison follows the rate it speaks of, not the sentence that
    # tells where the human milk stands.
    text <- says("high", "low", "q2_to_q3")
    expect_true(startsWith(text, paste0(
      opening, ", consistent with low probiotic exposure")), info = text)
    expect_match(text, "human milk exposure within the reference range", fixed = TRUE)
    expect_reads(text, "", advice("pairing_nec", "action_elevated_secondary"))
    text <- says("high", "high", "no_benchmark")
    expect_true(startsWith(text, paste0(
      opening, " despite elevated probiotic exposure")), info = text)
    expect_match(text, "human milk exposure are not yet available", fixed = TRUE)
    expect_reads(text, "", advice("pairing_nec", "action_elevated_narrowed"))
    expect_match(says("low", "high", "q2_to_q3"),
                 "consistent with elevated probiotic exposure", fixed = TRUE)
    expect_match(says("low", "low", "q2_to_q3"),
                 "despite low probiotic exposure", fixed = TRUE)
  })
})

test_that("pneumonia falls back to the use of ventilatory support and says where it stands", {
  with_interpretation(function() {
    says <- function(rate, state)
      interpret_severe_infection(table_states(severe_rows, hap = rates[[rate]]), sR, list(
        usage_density_rate_table = states(vs = state)))
    use <- "ventilatory support utilization is"
    range <- "the reference range"
    expect_reads(says("high", "above_q3"), paste(use, "above", range),
                 advice("pairing_hap", "action_elevated"))
    expect_reads(says("high", "below_q1"), paste(use, "below", range),
                 advice("pairing_hap", "action_elevated_narrowed"))
    expect_reads(says("high", "q1_to_q2"), paste(use, "within", range),
                 advice("pairing_hap", "action_elevated"))
    expect_reads(says("low", "below_q1"), paste(use, "below", range),
                 advice("pairing_hap", "action_low"))
    expect_reads(says("low", "above_q3"), paste(use, "above", range),
                 advice("pairing_hap", "action_low_narrowed"))
  })
})

test_that("the pneumonia text names the row it reads, any ventilatory support", {
  with_interpretation(function() {
    text <- interpret_severe_infection(table_states(severe_rows, hap = "above_q3"), sR, list(
      dev_ass_incidence_density_rate_table =
        states(cvc = "q1_to_q2", pvc = "q1_to_q2", vs = "below_q1")))
    expect_match(text, "despite low ventilatory support-associated pneumonia rates",
                 fixed = TRUE)
    expect_no_match(text, "ventilator-associated", fixed = TRUE)
  })
})

# What a sentence has to say for each state, whatever pairing it speaks of:
# where the rate stands, and how its partner stands to it. A state judged by
# the pooled rate has no reference range, and one without a figure of the
# department's own has nothing to be said of it.
rate_words <- c(
  above_q3 = "is above the reference range",
  extreme_above_pooled = "is above the pooled reference rate",
  below_q1 = "is below the reference range",
  zero = "is below the reference range",
  extreme_below_pooled = "is below the pooled reference rate")
side <- c(above_q3 = "high", extreme_above_pooled = "high", below_q1 = "low",
          zero = "low", extreme_below_pooled = "low",
          q1_to_q2 = "mid", q2_to_q3 = "mid")
reservation <- "noting that reference quartiles for this metric are not yet available"

expect_states <- function(says, partner, burden, unpaired = character(0),
                          states = metric_state_levels) {
  wrong <- character(0)
  for (rate in names(rate_words)) for (state in states) {
    text <- paste(says(rate, state), collapse = " ")
    has <- function(words) grepl(words, text, fixed = TRUE)
    where <- if (state %in% names(side)) side[[state]] else "nowhere"
    agrees <- if (where %in% c("high", "low")) (where == side[[rate]]) == burden
    measure <- paste(c(high = "elevated", low = "low")[where], partner)
    holds <- c(
      "the rate's place" = has(rate_words[[rate]]),
      "a placeholder left" = !grepl("[{}]", text),
      "agreement" = has(paste("consistent with", measure)) == isTRUE(agrees),
      "contradiction" = has(paste("despite", measure)) == isFALSE(agrees),
      "a comparison without one" = !is.null(agrees) ||
        !grepl("(consistent with|despite) (elevated|low)", text),
      "the reservation" = has(reservation) == startsWith(state, "extreme_"),
      "the partner within its range" =
        has(paste(partner, "within the reference range")) == (where == "mid"),
      "the partner's name" = has(partner) == !state %in% c("na", unpaired))
    if (!all(holds))
      wrong <- c(wrong, paste0(rate, " with ", state, ", ",
                               paste(names(holds)[!holds], collapse = ", "),
                               ": ", text))
  }
  expect_identical(wrong, character(0))
}

test_that("a device's rate and its use are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) interpret_dev_ass_vascular_catheter(
      table_states(device_rows, cvc = rate), sR,
      list(usage_density_rate_table = states(cvc = state))),
    "CVC utilization", burden = TRUE))
})

test_that("enterocolitis and human milk are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) interpret_nec(states(nec = rate), sR, list(
      usage_density_rate_table = states(human_milk = state, probiotic = "q2_to_q3"))),
    "human milk exposure", burden = FALSE))
})

test_that("enterocolitis and probiotics are described by where each stands", {
  # The text speaks of probiotics where human milk does not decide and where
  # they stand outside their range.
  with_interpretation(function() expect_states(
    function(rate, state) interpret_nec(states(nec = rate), sR, list(
      usage_density_rate_table = states(human_milk = "na", probiotic = state))),
    "probiotic exposure", burden = FALSE,
    states = names(side)[side != "mid"]))
})

test_that("pneumonia and its ventilated part are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) interpret_severe_infection(
      table_states(severe_rows, hap = rate), sR,
      list(dev_ass_incidence_density_rate_table =
             table_states(device_rows, vs = state))),
    "ventilatory support-associated pneumonia rates", burden = TRUE,
    # Without quartiles for the partner, and without the use of ventilatory
    # support to stand in for it, the text speaks of the rate alone.
    unpaired = "no_benchmark"))
})

test_that("sepsis/BSI and its catheter-associated part are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) interpret_severe_infection(
      table_states(severe_rows, bsi = rate), sR,
      list(dev_ass_incidence_density_rate_table =
             table_states(device_rows, cvc = state, pvc = state))),
    "device-associated sepsis/BSI rates", burden = TRUE))
})

test_that("two catheters stand for one partner of the sepsis/BSI rate", {
  with_interpretation(function() {
    says <- function(rate, cvc, pvc) interpret_severe_infection(
      table_states(severe_rows, bsi = rate), sR,
      list(dev_ass_incidence_density_rate_table =
             table_states(device_rows, cvc = cvc, pvc = pvc)))
    rates <- "device-associated sepsis/BSI rates"
    # Neither explains the rate where both stand on its other side.
    expect_reads(says("above_q3", "below_q1", "zero"), paste("despite low", rates),
                 advice("pairing_bsi", "action_elevated_narrowed"))
    expect_reads(says("below_q1", "above_q3", "above_q3"),
                 paste("despite elevated", rates),
                 advice("pairing_bsi", "action_low_narrowed"))
    # One on its side explains it, and one within the range leaves it open.
    expect_reads(says("above_q3", "below_q1", "above_q3"),
                 paste("consistent with elevated", rates),
                 advice("pairing_bsi", "action_elevated"))
    expect_reads(says("above_q3", "below_q1", "q1_to_q2"),
                 paste(rates, "within the reference range"),
                 advice("pairing_bsi", "action_elevated"))
    # A catheter that was not used says nothing, and the other speaks alone.
    expect_reads(says("above_q3", "na", "below_q1"), paste("despite low", rates),
                 advice("pairing_bsi", "action_elevated_narrowed"))
    # Where both explain it, the one with quartiles speaks, without the
    # reservation that the other's clause carries.
    expect_no_match(says("above_q3", "extreme_above_pooled", "above_q3"),
                    reservation, fixed = TRUE)
    # The reason that keeps one from its comparison stands for both.
    expect_match(says("above_q3", "above_q3", "reference_withheld"),
                 "withheld", fixed = TRUE)
  })
})

test_that("pneumonia without a ventilated infant is compared with the use itself", {
  with_interpretation(function() {
    says <- function(use) interpret_severe_infection(
      table_states(severe_rows, hap = "above_q3"), sR,
      list(dev_ass_incidence_density_rate_table = table_states(device_rows, vs = "na"),
           usage_density_rate_table = states(vs = use)))
    text <- says("zero")
    expect_reads(text, "despite low ventilatory support utilization",
                 advice("pairing_hap", "action_elevated_narrowed"))
    expect_no_match(text, "not yet available", fixed = TRUE)
  })
})

test_that("a use judged by the pooled rate is set against no reference range", {
  with_interpretation(function() {
    text <- interpret_severe_infection(
      table_states(severe_rows, hap = "extreme_above_pooled"), sR,
      list(usage_density_rate_table = states(vs = "extreme_above_pooled")))
    expect_match(text, "is above the pooled reference rate", fixed = TRUE)
    expect_match(text, paste0("consistent with elevated ventilatory support ",
                              "utilization, ", reservation), fixed = TRUE)
    expect_no_match(text, "reference range", fixed = TRUE)
  })
})

test_that("the text on any ventilatory support speaks only for the kinds that compare alike", {
  with_interpretation(function() {
    says <- function(rate, vs, inv, niv) interpret_dev_ass_ventilatory_support(
      table_states(device_rows, vs = rate, inv = rate, niv = rate), sR,
      list(usage_density_rate_table = states(vs = vs, inv = inv, niv = niv)))
    alike <- says("above_q3", "above_q3", "above_q3", "above_q3")
    expect_length(alike, 1L)
    expect_match(alike, paste("(including the INV-associated pneumonia rate and",
                              "NIV-associated pneumonia rate)"), fixed = TRUE)

    apart <- says("above_q3", "above_q3", "below_q1", "above_q3")
    expect_length(apart, 2L)
    expect_match(apart[[1]], "(including the NIV-associated pneumonia rate)", fixed = TRUE)
    expect_reads(apart[[2]], "despite low INV utilization",
                 advice("pairing_dev_ass_inv", "action_elevated_narrowed"))

    apart <- says("below_q1", "below_q1", "below_q1", "above_q3")
    expect_length(apart, 2L)
    expect_reads(apart[[2]], "despite elevated NIV utilization",
                 advice("pairing_dev_ass_niv", "action_low"))
  })
})

test_that("the AWaRe gradient sets the Access group apart from both others", {
  with_interpretation(function() {
    text <- function(key) sR$outlier[[paste0("antibiotic_rate_interpretation_", key)]]
    position <- c(low = 1, mid = 2, high = 3)
    state <- c(low = "below_q1", mid = "q2_to_q3", high = "above_q3")
    for (a in names(state)) for (w in names(state)) for (r in names(state)) {
      says <- interpret_antibiotic_rates(
        states(a = state[[a]], w = state[[w]], r = state[[r]]), sR)
      info <- paste(a, w, r)
      others <- position[c(w, r)]
      if (text("gradient_ascending") %in% says)
        expect_true(all(others > position[[a]]), info = info)
      if (text("gradient_descending") %in% says)
        expect_true(all(others < position[[a]]), info = info)
    }
    expect_true(text("gradient_ascending") %in% interpret_antibiotic_rates(
      states(a = "below_q1", w = "q2_to_q3", r = "above_q3"), sR))
    expect_true(text("gradient_descending") %in% interpret_antibiotic_rates(
      states(a = "above_q3", w = "q2_to_q3", r = "q2_to_q3"), sR))
  })
})

test_that("two catheters share one text only where their use tells the same", {
  with_interpretation(function() {
    says <- function(cvc_use, pvc_use)
      interpret_dev_ass_vascular_catheter(
        table_states(device_rows, cvc = "above_q3", pvc = "above_q3"), sR,
        list(usage_density_rate_table = states(cvc = cvc_use, pvc = pvc_use)))
    alike <- says("above_q3", "above_q3")
    expect_length(alike, 1L)
    expect_match(alike, "A similar pattern is observed for the PVC-associated sepsis/BSI rate.",
                 fixed = TRUE)
    apart <- says("above_q3", "below_q1")
    expect_length(apart, 2L)
    expect_match(apart[[1L]], "consistent with elevated CVC utilization", fixed = TRUE)
    expect_match(apart[[2L]], "despite low PVC utilization", fixed = TRUE)
    # A use judged by the pooled rate carries a reservation of its own.
    expect_length(says("above_q3", "extreme_above_pooled"), 2L)
  })
})

test_that("a comparison holds no English word that the strings do not carry", {
  # A language that keeps none of the English words: whatever Latin word then
  # stands in the text comes from the code.
  foreign <- function(node) {
    if (is.list(node)) return(lapply(node, foreign))
    if (!is.character(node)) return(node)
    # The words go, the placeholders stay.
    kept <- gregexpr("[{][^}]*[}]", node)
    placeholders <- regmatches(node, kept)
    regmatches(node, kept) <- lapply(placeholders, function(p) rep("□", length(p)))
    node <- gsub("[A-Za-z]+", "Ж", node)
    regmatches(node, gregexpr("□", node)) <- placeholders
    node
  }
  with_interpretation(edit = function(x) {
    x$outlier <- foreign(x$outlier)
    x$headerList[c("and", "listJoin", "listSeparator")] <-
      foreign(x$headerList[c("and", "listJoin", "listSeparator")])
    x
  }, code = function() {
    all_high <- function(...) states(setNames(rep("above_q3", ...length()), c(...)))
    usage <- function(state) list(usage_density_rate_table =
      states(c(cvc = state, pvc = state, vs = state, inv = state, niv = state,
               human_milk = state, probiotic = "above_q3")))
    for (state in c("above_q3", "below_q1", "q1_to_q2", "no_benchmark")) {
      texts <- c(
        interpret_dev_ass_vascular_catheter(all_high("cvc", "pvc"), sR, usage(state)),
        interpret_dev_ass_ventilatory_support(all_high("vs", "inv", "niv"), sR, usage(state)),
        interpret_nec(all_high("nec"), sR, usage(state)),
        interpret_severe_infection(all_high("si", "bsi", "hap"), sR, usage(state)))
      expect_true(all(nzchar(texts)))
      expect_no_match(texts, "[A-Za-z]")
    }
    text <- format_outlier_text(list(
      grouped_text = list(), table_name = NULL,
      labels = c(x1 = "Ж1", x2 = "Ж2", x3 = "Ж3"),
      ungrouped = list(below_q1 = character(0), above_q3 = c("x1", "x2", "x3"))), sR)
    expect_match(text, "\"Ж1\"", fixed = TRUE)
    expect_no_match(text, "[A-Za-z]")
  })
})

test_that("a listed measure begins with a capital in every script that has one", {
  with_interpretation(function() {
    localeObj <<- list(language = "uk")
    expect_match(render_outlier_section("Ж:", c("інвазивна ШВЛ", "ЦВК")),
                 "- Інвазивна ШВЛ\n- ЦВК", fixed = TRUE)
    localeObj <<- list(language = "tr")
    expect_match(render_outlier_section("Ж:", "invaziv ventilasyon"),
                 "- İnvaziv ventilasyon", fixed = TRUE)
  })
})

# A language that writes a device out instead of abbreviating it: the term
# stands in the glossary in lower case and heads a table row with a capital.
row_labels <- function(report, name, value, label) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, "none")
  sR$inv <<- "invasive Beatmung"
  sR$inv_sc <<- "Invasive Beatmung"
  assign(name, value, envir = globalenv())
  setup_definition(report, "sparse_threshold")
  as.character(build_table_chunk(report, label)$`_data`$factor)
}

test_that("a device written out heads its table row with a capital", {
  for (case in list(
    list("Reference-Report", "reference_data", fixture_reference_dataset(),
         "tbl-risk-density-rates"),
    list("Reference-Report", "reference_data", list(
      patients_exposed_table = fixture_patients_exposed_reference_only()),
      "tbl-patients-exposed"),
    list("Partner-Report", "benchmark_data", fixture_calc_benchmark_dataset(),
         "tbl-risk-density-rates"),
    list("Partner-Report", "benchmark_data", list(
      patients_exposed_table = fixture_patients_exposed_benchmark_with_reference()),
      "tbl-patients-exposed"))) {
    labels <- do.call(row_labels, case)
    expect_true("Invasive Beatmung" %in% labels, info = paste(case[[1]], case[[4]]))
    expect_false("invasive Beatmung" %in% labels, info = paste(case[[1]], case[[4]]))
  }
})
