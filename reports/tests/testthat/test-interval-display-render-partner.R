# The Partner Report's tables read the engine columns the Reference Report's
# tests pin in `test-interval-display-render.R` joined onto the department's
# own figures: the department's stored interval merges into its cell the same
# way, the reference keeps its open quartile sides, and the stored flags —
# not the joined raw counts — choose both blocks' footnotes. Where a figure
# is a percentage over a denominator of units the note takes the share form
# and names that denominator; a rate over patient-days or a ratio of two
# counts keeps the rate form. Every fixture hands the table its `dataset_
# names`, which is how the vascular-catheter and incidence tables learn a
# reference dataset stands in the list; the others ask for a `pooled_ref`
# column.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the Partner tables these tests read")
}

# One benchmark list out of the joined table, in the shape the Partner
# Report's data step returns it.
join <- function(name, tbl) {
  c(stats::setNames(list(tbl), name),
    list(dataset_names = c("own", "ref")))
}

# The stored interval flags, prefixed and suffixed as the join names them:
# `flags = list(sparse_data = c(FALSE, TRUE))` over `n` rows becomes
# `sparse_data_own` (or `_ref`, or `tested_…_own`).
flag_cols <- function(flags, n, suffix = "_own", prefix = "") {
  tibble::as_tibble(stats::setNames(
    lapply(flags, function(v) rep_len(v, n)),
    paste0(prefix, names(flags), suffix)))
}

norm <- function(cells) gsub("[[:space:]]+|<br>", " ", cells)

notes_text <- function(tbl) {
  paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
}

# The rate form, quoted wherever a density or ratio row is flagged sparse.
rate_note <- "The equivalent of fewer than 16 independent events; the rate is uncertain, as its confidence interval shows."

share_note <- function(units) {
  paste0("The equivalent of fewer than 16 independent ", units,
         " in the denominator; the share is uncertain, ",
         "as its confidence interval shows.")
}

# The vascular-catheter table: the department's own density merges, the
# reference's quartiles keep their open sides, and both blocks' flags choose
# their notes; the reference's Q1 zero note counts its departments.
test_that("the Partner risk-density table merges both stored intervals", {
  # The rows carry every factor group the table builds, as gt refuses a
  # group order over an id no row holds; a row the interval could not be
  # estimated stands with NA bounds, as the engine stores it.
  n <- 7L
  t <- tibble::tibble(
    factor = c("cvc", "pvc", "inv", "vs", "ab", "human_milk", "w"),
    days_own = c(1200, 90, 300, 1000, 700, 300, 500),
    rate_own = c(1.5, 0.5, 0.3, 4.0, 1.5, 1.2, 0.9),
    ci_lower_own = c(0.9, 0.2, NA_real_, 2.0, 0.2, 0.8, 0.6),
    ci_upper_own = c(2.3, 0.9, NA_real_, 6.0, 12.0, 1.9, 1.4),
    n_ref = c(1200L, 110L, 800L, 1400L, 900L, 300L, 500L),
    pooled_ref = c(2.5, 0.6, 4.0, 3.2, 1.8, 1.1, 0.8),
    ci_lower_ref = c(1.2, 0.3, 2.0, 2.4, 0.5, 0.7, 0.5),
    ci_upper_ref = c(3.4, 1.0, 6.5, NA_real_, 12.0, 1.9, 1.4),
    q1_ref = c(1.0, 0.4, 2.0, 2.0, 1.0, 0.7, 0.6),
    q2_ref = c(2.0, 0.5, 3.0, 3.0, 2.2, 1.6, 1.4),
    q3_ref = c(3.0, 0.9, 4.5, 4.5, 3.3, 2.4, 2.0),
    q1_ci_lower_ref = c(0.5, 0.2, 1.4, 1.0, 0.6, 0.4, 0.3),
    q1_ci_upper_ref = c(1.5, 0.7, 2.6, 2.5, 1.4, 1.2, 1.1),
    q2_ci_lower_ref = c(1.4, 0.3, 2.2, 2.2, 1.7, 1.2, 1.0),
    q2_ci_upper_ref = c(2.6, 0.8, 3.8, 3.8, 2.8, 2.2, 1.9),
    q3_ci_lower_ref = c(2.0, 0.6, 3.2, 3.2, 2.5, 1.9, 1.6),
    q3_ci_upper_ref = c(4.1, 1.2, 5.8, NA_real_, 4.4, 3.3, 2.9),
    q3_ci_upper_open_ref = c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    q1_zero_note_ref = c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    zero_departments_ref = c(0L, 0L, 0L, 3L, 0L, 0L, 0L),
    entering_departments_ref = rep(10L, n),
    quartile_departments_ref = rep(10L, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE, FALSE, FALSE,
                                         FALSE, FALSE),
                         no_interval = c(FALSE, FALSE, TRUE, FALSE, FALSE,
                                         FALSE, FALSE),
                         df_low = FALSE, few_patients = FALSE),
                    n, suffix = "_own")) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE, FALSE, FALSE,
                                         FALSE, FALSE),
                         no_interval = FALSE,
                         df_low = c(FALSE, FALSE, FALSE, FALSE, TRUE, FALSE,
                                    FALSE),
                         few_patients = FALSE),
                    n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("usage_density_rate_table", t),
                     "tbl-risk-density-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "1.5 (0.9\u20132.3)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[3]], "0.3")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "2.5 (1.2\u20133.4)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[4]], "4.5 (3.2\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_match(text, "fewer than 8 degrees of freedom", fixed = TRUE)
  expect_match(text, "None recorded in 3 of 10 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
  # Placement of the zero note in the rendered table, not in gt's record: gt
  # resolves an integer `rows` against the stored data order and the mark
  # follows its row when `tab_row_group()` moves it, so the note must stand
  # beside the ventilatory-support row's Q1 only. The equation footnotes on
  # the column labels are dropped before the render below because this
  # machine's R library carries no katex, whose absence gt reports as a
  # missing equation renderer while building the footnote footer; the body,
  # whose marks this asserts on, is built without it.
  html_tbl <- tbl
  html_tbl$`_footnotes` <- tbl$`_footnotes`[
    !grepl("$$", as.character(tbl$`_footnotes`$footnotes), fixed = TRUE), ]
  html <- gt::as_raw_html(html_tbl)
  zero_cell <- regmatches(
    html, regexpr(
      paste0("(?s)<td class=\"gt_footnote\"[^>]*>(?:(?!</td>).)*?",
             "None recorded in 3 of 10 departments.*?</td>"),
      html, perl = TRUE))
  expect_length(zero_cell, 1L)
  mark <- sub("(?s).*?<sup>(.*?)</sup>.*", "\\1", zero_cell, perl = TRUE)
  body_q1_cells <- regmatches(
    html, gregexpr(
      paste0('(?s)<td headers="[^"]*', header_en$q1,
             '[^"]*"[^>]*>(?:(?!</td>).)*?</td>'), html,
      perl = TRUE))[[1]]
  marked <- grep(paste0("<sup>", mark, "</sup>"), body_q1_cells, fixed = TRUE)
  expect_length(marked, 1L)
  expect_match(body_q1_cells[marked], 'headers="grp_vs', fixed = TRUE)
})

# The incidence table: the department's own density merges and takes the
# rate-form note on its count; the reference's third quartile opens.
test_that("the Partner incidence table merges the joined intervals", {
  n <- 3L
  t <- tibble::tibble(
    inf = c("si", "bsi", "nec"),
    n_own = c(900L, 40L, 9L),
    pooled_own = c(1.8, 0.7, 0.4),
    ci_lower_own = c(1.1, NA_real_, 0.1),
    ci_upper_own = c(2.9, NA_real_, 1.6),
    n_ref = c(2000L, 90L, 30L),
    pooled_ref = c(1.5, 0.5, 0.3),
    ci_lower_ref = c(1.0, 0.2, 0.1),
    ci_upper_ref = c(2.2, 1.0, 0.7),
    q1_ref = c(0.8, 0.3, 0.2),
    q2_ref = c(1.5, 0.6, 0.5),
    q3_ref = c(3.0, 1.2, 0.9),
    q1_ci_lower_ref = c(0.4, 0.1, 0.05),
    q1_ci_upper_ref = c(1.1, 0.5, 0.4),
    q2_ci_lower_ref = c(1.0, 0.4, 0.3),
    q2_ci_upper_ref = c(2.1, 0.9, 0.8),
    q3_ci_lower_ref = c(2.0, 0.8, 0.6),
    q3_ci_upper_ref = c(NA_real_, 1.8, 1.4),
    q3_ci_lower_open_ref = rep(FALSE, n),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE),
    q1_ci_lower_open_ref = rep(FALSE, n),
    q1_ci_upper_open_ref = rep(FALSE, n),
    q2_ci_lower_open_ref = rep(FALSE, n),
    q2_ci_upper_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(FALSE, TRUE, FALSE)), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("incidence_density_rate_table", t),
                     "tbl-incidence-density-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "1.8 (1.1\u20132.9)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]], "0.7")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "3.0 (2.0\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The device-associated table, its own row flagged sparse on an interval it
# still carries, so the note stands; the reference opens its third quartile.
test_that("the Partner device-associated table merges the joined intervals", {
  n <- 3L
  t <- tibble::tibble(
    dev = c("cvc", "pvc", "inv"),
    n_own = c(300L, 12L, 60L),
    pooled_own = c(4.5, 1.0, 2.0),
    ci_lower_own = c(3.8, NA_real_, 1.4),
    ci_upper_own = c(5.3, NA_real_, 2.8),
    n_ref = c(900L, 40L, 200L),
    pooled_ref = c(3.5, 1.2, 2.4),
    ci_lower_ref = c(3.0, 0.6, 1.9),
    ci_upper_ref = c(4.1, 2.2, 3.0),
    q1_ref = c(2.8, 0.8, 1.6),
    q2_ref = c(3.4, 1.1, 2.3),
    q3_ref = c(4.2, 1.8, 3.1),
    q1_ci_lower_ref = c(2.2, 0.4, 1.1),
    q1_ci_upper_ref = c(3.3, 1.2, 2.0),
    q2_ci_lower_ref = c(2.8, 0.7, 1.8),
    q2_ci_upper_ref = c(4.0, 1.6, 2.8),
    q3_ci_lower_ref = c(3.5, 1.2, 2.4),
    q3_ci_upper_ref = c(NA_real_, 2.6, 4.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(FALSE, TRUE, FALSE)), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("dev_ass_incidence_density_rate_table", t),
                     "tbl-device-associated-incidence-density-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "4.5 (3.8\u20135.3)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]], "1.0")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "3.5 (3.0\u20134.1)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "4.2 (3.5\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The surgical-procedure table: the department's share of procedures is a
# ratio, so its note keeps the rate form even though its figure prints as a
# percentage; its own low-degrees-of-freedom flag notes the department's own
# interval, and the reference's Q1 zero note counts its departments.
test_that("the Partner surgical-procedure table merges the joined intervals", {
  n <- 2L
  t <- tibble::tibble(
    pro_cat = c("overall", "abdominal_surgery"),
    n_own = c(900L, 40L),
    pooled_own = c(12.5, 8.0),
    ci_lower_own = c(11.4, NA_real_),
    ci_upper_own = c(13.7, NA_real_),
    n_ref = c(1500L, 120L),
    pooled_ref = c(11.0, 7.5),
    ci_lower_ref = c(10.2, 6.0),
    ci_upper_ref = c(11.9, 9.2),
    q1_ref = c(9.0, 6.0),
    q2_ref = c(12.0, 8.0),
    q3_ref = c(15.0, 10.0),
    q1_ci_lower_ref = c(8.0, 4.0),
    q1_ci_upper_ref = c(10.0, 7.0),
    q2_ci_lower_ref = c(10.5, 6.5),
    q2_ci_upper_ref = c(13.5, 9.5),
    q3_ci_lower_ref = c(13.0, 8.5),
    q3_ci_upper_ref = c(17.0, 12.0),
    q1_ci_lower_open_ref = c(TRUE, FALSE),
    q1_zero_note_ref = c(TRUE, FALSE),
    zero_departments_ref = c(3L, 0L),
    entering_departments_ref = rep(12L, n),
    quartile_departments_ref = rep(12L, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = c(FALSE, TRUE),
                         df_low = c(TRUE, FALSE)), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("surgery_rate_table", t),
                     "tbl-surgical-procedure-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "12.5 (11.4\u201313.7)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]], "8.0")
  expect_equal(norm(body_cells(tbl, header_en$q1))[[1]], "9.0 (0.0\u201310.0)")
  text <- notes_text(tbl)
  expect_match(text, "fewer than 8 degrees of freedom", fixed = TRUE)
  expect_match(text, "None recorded in 3 of 12 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# Where the table prints no interval, the row that has none still carries the
# no-interval note, in its short form; the forced sparse flag of such a row
# (the engine marks every figure without an interval sparse, however large the
# denominator behind it) does not make the table call it sparse.
test_that("the Partner surgical-procedure table notes a no-interval row short when no interval prints", {
  n <- 2L
  t <- tibble::tibble(
    pro_cat = c("overall", "abdominal_surgery"),
    n_own = c(900L, 900L),
    pooled_own = c(12.5, 8.0),
    ci_lower_own = c(11.4, NA_real_),
    ci_upper_own = c(13.7, NA_real_),
    n_ref = c(1500L, 120L),
    pooled_ref = c(11.0, 7.5),
    ci_lower_ref = c(10.2, 6.0),
    ci_upper_ref = c(11.9, 9.2),
    q1_ref = c(9.0, 6.0),
    q2_ref = c(12.0, 8.0),
    q3_ref = c(15.0, 10.0),
    q1_ci_lower_ref = c(8.0, 4.0),
    q1_ci_upper_ref = c(10.0, 7.0),
    q2_ci_lower_ref = c(10.5, 6.5),
    q2_ci_upper_ref = c(13.5, 9.5),
    q3_ci_lower_ref = c(13.0, 8.5),
    q3_ci_upper_ref = c(17.0, 12.0),
    q1_ci_lower_open_ref = c(FALSE, FALSE),
    q1_zero_note_ref = rep(FALSE, n),
    zero_departments_ref = rep(0L, n),
    entering_departments_ref = rep(12L, n),
    quartile_departments_ref = rep(12L, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = c(FALSE, TRUE),
                         df_low = FALSE, few_patients = FALSE), n))
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("surgery_rate_table", t),
                     "tbl-surgical-procedure-rates")
  text <- notes_text(tbl)
  expect_match(text, "Its uncertainty cannot be estimated from the data.",
               fixed = TRUE)
  expect_no_match(text, "fewer than 16 independent events", fixed = TRUE)
  notes <- tbl$`_footnotes`
  body_notes <- notes[notes$locname == "data" &
                       notes$colname == header_en$rate, ]
  expect_equal(unique(as.character(body_notes$footnotes)),
               "Its uncertainty cannot be estimated from the data.")
  expect_equal(nrow(body_notes), 1L)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# Where the table prints no interval, the reference block prints its
# sparse-data note too, in the short form, as the department's own block does:
# the sparse-data rule does not depend on the interval being shown.
test_that("the Partner surgical-procedure table notes the reference's sparse row short when no interval prints", {
  n <- 2L
  t <- tibble::tibble(
    pro_cat = c("overall", "abdominal_surgery"),
    n_own = c(900L, 900L),
    pooled_own = c(12.5, 8.0),
    ci_lower_own = c(11.4, 7.2),
    ci_upper_own = c(13.7, 8.7),
    n_ref = c(1500L, 120L),
    pooled_ref = c(11.0, 7.5),
    ci_lower_ref = c(10.2, 6.0),
    ci_upper_ref = c(11.9, 9.2),
    q1_ref = c(9.0, 6.0),
    q2_ref = c(12.0, 8.0),
    q3_ref = c(15.0, 10.0),
    q1_ci_lower_ref = c(8.0, 4.0),
    q1_ci_upper_ref = c(10.0, 7.0),
    q2_ci_lower_ref = c(10.5, 6.5),
    q2_ci_upper_ref = c(13.5, 9.5),
    q3_ci_lower_ref = c(13.0, 8.5),
    q3_ci_upper_ref = c(17.0, 12.0),
    q1_ci_lower_open_ref = c(FALSE, FALSE),
    q1_zero_note_ref = rep(FALSE, n),
    zero_departments_ref = rep(0L, n),
    entering_departments_ref = rep(12L, n),
    quartile_departments_ref = rep(12L, n)) |>
    cbind(flag_cols(list(sparse_data = FALSE, no_interval = FALSE,
                         df_low = FALSE, few_patients = FALSE), n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("surgery_rate_table", t),
                     "tbl-surgical-procedure-rates")
  text <- notes_text(tbl)
  expect_match(
    text,
    "The equivalent of fewer than 16 independent events; the rate is uncertain.",
    fixed = TRUE)
  expect_no_match(text, "as its confidence interval shows", fixed = TRUE)
  notes <- tbl$`_footnotes`
  body_notes <- notes[notes$locname == "data" &
                        notes$colname == header_en$pooled, ]
  expect_equal(nrow(body_notes), 1L)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# Where the table prints no interval, the share form of the reference's
# sparse-data note takes its short wording too: the microbiological-testing
# table's reference row reads the short positive share note here.
test_that("the Partner testing table notes the reference's sparse share short when no interval prints", {
  n <- 3L
  t <- fixture_detection_own() |>
    dplyr::mutate(
      q1_ci_lower_open_ref = rep(FALSE, n),
      q1_ci_upper_open_ref = rep(FALSE, n),
      q2_ci_lower_open_ref = rep(FALSE, n),
      q2_ci_upper_open_ref = rep(FALSE, n),
      q3_ci_lower_open_ref = rep(FALSE, n),
      q3_ci_upper_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = FALSE, no_interval = FALSE), n)) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, FALSE, FALSE),
                         no_interval = FALSE), n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("infectious_agent_detection_rate_per_inf_type_table",
                          t),
                     "tbl-infectious-agent-detection-rate")
  text <- notes_text(tbl)
  expect_match(
    text,
    "Fewer than 16 tested infections; interpret the share with caution.",
    fixed = TRUE)
  expect_no_match(text, "interpret the share and its confidence interval",
                  fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The antibiotic-utilization table: a flagged row still carrying its interval
# takes the rate-form note; the row without one stands bare with the
# no-interval note.
test_that("the Partner antibiotic-utilization table merges the joined figures", {
  n <- 3L
  t <- tibble::tibble(
    row_id = c("A01", "A01AB", "G01"),
    atc5_group = c("A01", "A01", "G01"),
    row_type = c("atc5", "substance", "atc5"),
    display_name = c("STOMATOLOGICAL", "PENICILLINS", "ANTIINFECTIVES"),
    aware = c("WHO_AWARE_ACCESS", "WHO_AWARE_ACCESS", "WHO_AWARE_WATCH"),
    n_own = c(500L, 480L, 9L),
    pooled_own = c(6.0, 5.5, 0.2),
    ci_lower_own = c(5.4, 4.9, NA_real_),
    ci_upper_own = c(6.7, 6.1, NA_real_),
    n_ref = c(1200L, 1100L, 60L),
    pooled_ref = c(5.0, 4.6, 0.4),
    ci_lower_ref = c(4.5, 4.1, 0.1),
    ci_upper_ref = c(5.6, 5.2, 0.9),
    q1_ref = c(3.8, 3.4, 0.2),
    q2_ref = c(5.0, 4.6, 0.4),
    q3_ref = c(6.4, 6.0, 0.7),
    q1_ci_lower_ref = c(3.2, 2.9, 0.05),
    q1_ci_upper_ref = c(4.4, 4.0, 0.3),
    q2_ci_lower_ref = c(4.2, 3.9, 0.15),
    q2_ci_upper_ref = c(5.9, 5.4, 0.7),
    q3_ci_lower_ref = c(5.4, 5.1, 0.3),
    q3_ci_upper_ref = c(NA_real_, 7.4, 1.2),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, TRUE),
                         no_interval = c(FALSE, FALSE, TRUE)), n)) |>
    # The utilization share columns the engine stores beside the rate, as
    # `.utilization_share_columns` names them and the benchmark join suffixes
    # them; the table prints none of them.
    cbind(tibble::tibble(
      n_receiving_own = c(120L, 115L, 2L),
      n_any_antibiotic_own = c(300L, 290L, 4L),
      pooled_share_own = c(40.0, 39.5, 50.0),
      ci_lower_share_own = c(36.0, 35.1, NA_real_),
      ci_upper_share_own = c(44.2, 43.8, NA_real_),
      effective_value_share_own = c(105.0, 101.0, 1.0),
      ci_df_share_own = c(2.5, 2.4, NA_real_),
      no_interval_share_own = c(FALSE, FALSE, TRUE),
      sparse_data_share_own = c(FALSE, TRUE, TRUE),
      df_low_share_own = c(FALSE, FALSE, FALSE),
      few_patients_share_own = c(FALSE, FALSE, FALSE),
      n_contributing_patients_share_own = c(10L, 9L, 1L),
      pooled_share_ref = c(38.0, 37.2, 45.0),
      sparse_data_share_ref = c(FALSE, FALSE, TRUE),
      q1_share_ref = c(30.0, 29.5, 40.0),
      q1_ci_lower_open_share_ref = c(FALSE, FALSE, FALSE),
      quartile_departments_share_ref = c(6L, 6L, 2L)))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("antibiotic_utilization_table", t),
                     "tbl-antibiotic-utilization")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "6.0 (5.4\u20136.7)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[3]], "0.2")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "6.4 (5.4\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The resistance-test table: the department's share is a percentage over the
# infectious agents eligible for a resistance test, so its sparse-data note
# takes the share form and names that denominator.
test_that("the Partner resistance-test table merges the joined intervals", {
  n <- 2L
  t <- tibble::tibble(
    abr = c("amp", "gen"),
    i = c(1, 2),
    cond = c("none", "if_3gcr"),
    n_own = c(400L, 8L),
    pooled_own = c(72.5, 12.5),
    ci_lower_own = c(65.0, 4.1),
    ci_upper_own = c(80.1, 27.1),
    n_ref = c(900L, 60L),
    pooled_ref = c(68.0, 20.0),
    ci_lower_ref = c(64.0, 8.0),
    ci_upper_ref = c(72.1, 38.0),
    q1_ref = c(58.0, 12.0),
    q2_ref = c(68.0, 20.0),
    q3_ref = c(78.0, 30.0),
    q1_ci_lower_ref = c(52.0, 6.0),
    q1_ci_upper_ref = c(64.0, 18.0),
    q2_ci_lower_ref = c(61.0, 10.0),
    q2_ci_upper_ref = c(75.0, 28.0),
    q3_ci_lower_ref = c(70.0, 18.0),
    q3_ci_upper_ref = c(NA_real_, 44.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("resistance_test_rate_table", t),
                     "tbl-resistance-test-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "72.5 (65.0\u201380.1)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]],
               "68.0 (64.0\u201372.1)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "78.0 (70.0\u2013open)")
  expect_match(
    notes_text(tbl),
    share_note(
      "infectious agents eligible for antibiotic resistance test recording"),
    fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The secondary-BSI table: the rate's denominator is the followed-up
# infections, so its own sparse row's note names them in the share form.
test_that("the Partner secondary-BSI table merges the joined intervals", {
  n <- 3L
  t <- tibble::tibble(
    event_type_key = c("nec", "hap", "ssi"),
    n_own = c(0L, 30L, 5L),
    followup_n_own = c(0L, 40L, 8L),
    total_n_own = c(14L, 50L, 30L),
    followup_pooled_own = c(0.0, 80.0, 26.7),
    pooled_own = c(0.0, 75.0, 62.5),
    ci_lower_own = c(NA_real_, 59.1, 24.5),
    ci_upper_own = c(NA_real_, 86.1, 91.5),
    pooled_ref = c(5.0, 65.0, 55.0),
    ci_lower_ref = c(3.0, 63.0, 52.0),
    ci_upper_ref = c(8.0, 67.0, 58.0),
    q1_ref = c(2.0, 55.0, 48.0),
    q2_ref = c(5.0, 62.0, 55.0),
    q3_ref = c(8.0, 80.0, 62.0),
    q1_ci_lower_ref = c(1.0, 50.0, 42.0),
    q1_ci_upper_ref = c(4.0, 60.0, 52.0),
    q2_ci_lower_ref = c(3.0, 57.0, 49.0),
    q2_ci_upper_ref = c(7.0, 68.0, 60.0),
    q3_ci_lower_ref = c(5.0, 75.0, 55.0),
    q3_ci_upper_ref = c(12.0, NA_real_, 70.0),
    q3_ci_upper_open_ref = c(FALSE, TRUE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(TRUE, FALSE, FALSE)), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("secondary_bsi_rate_table", t),
                     "tbl-secondary-bsi-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]],
               "75.0 (59.1\u201386.1)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "5.0 (3.0\u20138.0)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[2]], "80.0 (75.0\u2013open)")
  expect_match(
    notes_text(tbl),
    share_note("infections with follow-up for secondary BSI"), fixed = TRUE)
  expect_match(notes_text(tbl), "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The resistance-category table: the engine's rate is per 1000 patient-days,
# so its own sparse row's note keeps the rate form.
test_that("the Partner resistance-category table merges the joined intervals", {
  n <- 2L
  t <- tibble::tibble(
    abr = c("3gcr", "3gcr"),
    level = c(0, 1),
    rank = c(NA_character_, "Species"),
    node_id = c("3gcr", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, "3gcr"),
    group = c("3GCR", "Escherichia coli"),
    n_own = c(250L, 12L),
    total_own = c(25000, 900),
    n_total_only_own = c(0L, NA_integer_),
    pooled_own = c(3.3, 10.0),
    ci_lower_own = c(2.4, 5.0),
    ci_upper_own = c(4.6, 18.0),
    pooled_ref = c(4.0, 12.0),
    ci_lower_ref = c(3.4, 7.0),
    ci_upper_ref = c(4.7, 20.0),
    q1_ref = c(3.0, 8.0),
    q2_ref = c(4.0, 12.0),
    q3_ref = c(6.0, 18.0),
    q1_ci_lower_ref = c(2.4, 5.0),
    q1_ci_upper_ref = c(3.8, 11.0),
    q2_ci_lower_ref = c(3.2, 8.0),
    q2_ci_upper_ref = c(5.0, 16.0),
    q3_ci_lower_ref = c(4.6, 12.0),
    q3_ci_upper_ref = c(NA_real_, 26.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE),
    q1_zero_note_ref = c(TRUE, FALSE),
    zero_departments_ref = c(4L, 0L),
    entering_departments_ref = rep(18L, n),
    quartile_departments_ref = rep(18L, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("abr_infection_rate_table", t),
                     "tbl-abr-infection-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "3.3 (2.4\u20134.6)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "4.0 (3.4\u20134.7)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "6.0 (4.6\u2013open)")
  expect_match(notes_text(tbl), rate_note, fixed = TRUE)
  expect_match(notes_text(tbl), "None recorded in 4 of 18 departments",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The infectious-agent resistance table: both the resistance rate and the
# tested share take the share form on the engine's rows, the rate naming the
# infections with a result for the agent as its denominator.
test_that("the Partner infectious-agent resistance table merges its intervals", {
  n <- 2L
  t <- tibble::tibble(
    abr = c("3gcr", "3gcr"),
    level = c(0, 1),
    rank = c(NA_character_, "Species"),
    node_id = c("3gcr", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, "3gcr"),
    group = c("3GCR", "Escherichia coli"),
    n_own = c(400L, 8L),
    total_own = c(550L, 12L),
    pooled_own = c(72.5, 12.5),
    ci_lower_own = c(65.0, 4.1),
    ci_upper_own = c(80.1, 27.1),
    tested_n_own = c(480L, 9L),
    tested_total_own = c(576L, 10L),
    tested_pooled_own = c(83.3, 90.0),
    tested_ci_lower_own = c(79.0, 40.0),
    tested_ci_upper_own = c(87.0, 99.0),
    pooled_ref = c(70.0, 15.0),
    ci_lower_ref = c(66.0, 6.0),
    ci_upper_ref = c(73.9, 29.0),
    q1_ref = c(60.0, 8.0),
    q2_ref = c(70.0, 14.0),
    q3_ref = c(80.0, 24.0),
    q1_ci_lower_ref = c(52.0, 4.0),
    q1_ci_upper_ref = c(66.0, 12.0),
    q2_ci_lower_ref = c(61.0, 8.0),
    q2_ci_upper_ref = c(76.0, 22.0),
    q3_ci_lower_ref = c(72.0, 16.0),
    q3_ci_upper_ref = c(NA_real_, 34.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE),
    q1_zero_note_ref = c(TRUE, FALSE),
    zero_departments_ref = c(2L, 0L),
    entering_departments_ref = rep(11L, n),
    quartile_departments_ref = rep(11L, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n, prefix = "tested_"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("infectious_agent_resistance_rate_table", t),
                     "tbl-organism-resistance-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "72.5 (65.0\u201380.1)")
  expect_equal(norm(body_cells(tbl, header_en$tested))[[1]],
               "83.3 (79.0\u201387.0)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "80.0 (72.0\u2013open)")
  expect_match(
    notes_text(tbl),
    share_note(paste("infections with a result for an infectious agent at",
                     "or beneath the row")),
    fixed = TRUE)
  expect_match(notes_text(tbl), "None recorded in 2 of 11 departments",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The microbiological-testing table: the positive share's note names its
# tested infections in the table's own wording, the tested share's note names
# the type's infections, and the reference's sparse pooled cell reads the
# same positive-share wording as the department's.
test_that("the Partner testing table's notes follow the stored flags", {
  n <- 3L
  t <- fixture_detection_own() |>
    dplyr::mutate(
      q3_ci_upper_ref = c(NA_real_, 85.0, 75.0),
      q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE),
      q1_ci_lower_open_ref = rep(FALSE, n),
      q1_ci_upper_open_ref = rep(FALSE, n),
      q2_ci_lower_open_ref = rep(FALSE, n),
      q2_ci_upper_open_ref = rep(FALSE, n),
      q3_ci_lower_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE),
                         no_interval = FALSE), n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = FALSE), n, prefix = "tested_")) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, FALSE, FALSE),
                         no_interval = FALSE), n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("infectious_agent_detection_rate_per_inf_type_table",
                          t),
                     "tbl-infectious-agent-detection-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "66.7 (53.6\u201378.2)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]],
               "60.0 (57.0\u201363.0)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "75.0 (70.0\u2013open)")
  text <- notes_text(tbl)
  expect_match(
    text,
    "Fewer than 16 tested infections; interpret the share and its confidence interval with caution.",
    fixed = TRUE)
  expect_match(
    text,
    "Fewer than 16 infections of this type; interpret the share and its confidence interval with caution.",
    fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The infectious-agent table over the typed tree, the department's own rows:
# its engine share is over microbiologically confirmed infections, so its
# sparse-data note takes the share form naming them, and a row the engine
# could not draw an interval for stands bare with the no-interval note.
test_that("the Partner infectious-agent table merges the own intervals", {
  t <- fixture_agent_per_infection_typed_own() |>
    dplyr::mutate(
      ci_lower_bsi_own = c(15.0, 28.0, 8.0),
      ci_upper_bsi_own = c(50.0, 55.0, 30.0),
      ci_lower_hap_own = rep(NA_real_, 3L),
      ci_upper_hap_own = rep(NA_real_, 3L),
      ci_lower_nec_own = rep(NA_real_, 3L),
      ci_upper_nec_own = rep(NA_real_, 3L),
      ci_lower_ssi_own = rep(NA_real_, 3L),
      ci_upper_ssi_own = rep(NA_real_, 3L),
      # The engine stores no bounds on a row whose interval it could not
      # estimate; the department's row with the flag stands as it stores it.
      ci_lower_own = c(10.2, NA_real_, 5.1),
      ci_upper_own = c(37.8, NA_real_, 42.9)) |>
    cbind(flag_cols(list(sparse_data = TRUE, no_interval = c(FALSE, TRUE,
                                                              FALSE)), 3L))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("infectious_agent_detection_rate_per_agent_table", t),
                     "tbl-agent-per-infection-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "20.0 (10.2\u201337.8)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]], "24.0")
  expect_match(
    notes_text(tbl),
    share_note("microbiologically confirmed infections"), fixed = TRUE)
  expect_match(notes_text(tbl), "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The patients-exposed table: each block carries its own mean-days footnote,
# the department's on its count and the reference's on the pooled figure, and
# both stand in the interval-free form the engine stores for the mean.
test_that("the Partner patients-exposed table notes both sparse means", {
  n <- 4L
  t <- tibble::tibble(
    factor = rep(c("cvc", "pvc"), each = 2),
    measure = rep(c("patients_exposed", "mean_days"), 2),
    n_own = c(120L, 300L, 8L, 20L),
    pooled_own = c(50.0, 2.5, 12.5, 4.0),
    ci_lower_own = c(45, NA_real_, 10, NA_real_),
    ci_upper_own = c(55, NA_real_, 15, NA_real_),
    n_ref = c(1200L, 3000L, 60L, 90L),
    pooled_ref = c(48.0, 3.2, 11.0, 3.8),
    ci_lower_ref = c(43, NA_real_, 6, NA_real_),
    ci_upper_ref = c(53, NA_real_, 17, NA_real_),
    q1_ref = c(38, 2.4, 8, 3.1),
    q2_ref = c(48, 3.2, 11, 3.8),
    q3_ref = c(58, 4.0, 14, 4.5),
    q1_ci_lower_ref = c(33, 1.9, 5, 2.5),
    q1_ci_upper_ref = c(43, 3.0, 10, 3.6),
    q2_ci_lower_ref = c(42, 2.6, 9, 3.2),
    q2_ci_upper_ref = c(54, 4.0, 13, 4.5),
    q3_ci_lower_ref = c(52, 3.3, 12, 3.9),
    q3_ci_upper_ref = c(64, 4.9, 17, 5.3),
    q1_ci_lower_open_ref = rep(FALSE, n),
    q1_ci_upper_open_ref = rep(FALSE, n),
    q2_ci_lower_open_ref = rep(FALSE, n),
    q2_ci_upper_open_ref = rep(FALSE, n),
    q3_ci_lower_open_ref = rep(FALSE, n),
    q3_ci_upper_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE, FALSE),
                         no_interval = c(FALSE, TRUE, TRUE, TRUE),
                         df_low = FALSE, few_patients = FALSE),
                    n, suffix = "_own")) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE, FALSE),
                         no_interval = c(FALSE, TRUE, TRUE, TRUE),
                         df_low = FALSE, few_patients = FALSE),
                    n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("patients_exposed_table", t),
                     "tbl-patients-exposed")
  notes <- unlist(tbl$`_footnotes`$footnotes)
  expect_equal(sum(grepl("the mean is uncertain.", notes, fixed = TRUE)), 2)
  expect_equal(
    sum(grepl("as its confidence interval shows", notes, fixed = TRUE)), 0)
  expect_equal(engine_workings_shown(tbl), character(0))
})
