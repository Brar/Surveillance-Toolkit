# The screen-reader description of a case-mix figure states values only of
# what the figure draws: where a note stands in for a figure too small to
# draw, the description carries the construction sentence alone, naming the
# panels that would stand, and says no patient count, quartile, mean, or
# curve span of either dataset. The finished description reaches the option
# through chunk_option_text(), whose step these tests pin by itself: it is
# the last step before the figure's `fig-alt`, so its hold on the text is
# this file's to keep.

test_that("the note that stands in a zero-record department figure states no values, though the reference clears its ten", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$benchmark$ref_trimmed
  fig <- dataset$birth_weight_figure
  fig$frequency <- dplyr::filter(fig$frequency, dataset != "own")
  marks <- fig$location_parameters
  marks$n[marks$dataset == "own"] <- 0L
  fig$location_parameters <- marks
  dataset$birth_weight_figure <- fig
  res <- run_figure_case(
    "Partner-Report", "_fig-bw.qmd", "fig-bw", "benchmark_data", dataset,
    setup_names = c("NeoIPC_pallette", "pal", "figure_record_count",
                    "case_mix_figure_marks", "case_mix_figure_panels",
                    "case_mix_figure_description", "label_bw", "week_labels",
                    "gestational_age_words", "birth_weight_words",
                    "birth_weight_figure_ref_withheld",
                    "birth_weight_figure_ref_state"))
  expect_null(res$A)
  expect_match(res$text, sR$fig_no_records, fixed = TRUE)
  # The reference still clears its ten and its panel key stands in the
  # construction sentence, as it did before the value sentences: what the
  # figure shows of nothing is no value of either dataset.
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$`bars-and-bnch`)
})

test_that("a reference figure below its ten records states no values", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$reference$empty_curve
  marks <- dataset$birth_weight_figure$location_parameters
  marks$n <- 9L
  dataset$birth_weight_figure$location_parameters <- marks
  res <- run_figure_case(
    "Reference-Report", "_fig-bw.qmd", "fig-bw", "reference_data", dataset,
    setup_names = c("figure_record_count", "case_mix_figure_description",
                    "breaks_bw", "labels_bw", "birth_weight_words"))
  expect_null(res$A)
  expect_match(res$text, sR$fig_ten_records_needed, fixed = TRUE)
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$`reference-no-curve`)
})

test_that("a fractional reference mean reaches the description at whole grams", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$reference$empty_curve
  marks <- dataset$birth_weight_figure$location_parameters
  # A mean of whole grams cannot tell rounding from the truncation
  # format_integer does, and a mean as read from stored data seldom is
  # whole; a .7 fraction tells the two readings apart.
  marks$mean <- 2789.7
  dataset$birth_weight_figure$location_parameters <- marks
  res <- run_figure_case(
    "Reference-Report", "_fig-bw.qmd", "fig-bw", "reference_data", dataset,
    setup_names = c("figure_record_count", "case_mix_figure_description",
                    "breaks_bw", "labels_bw", "birth_weight_words"))
  expect_match(res$alt, alt_birth_weight_words(2790), fixed = TRUE)
})

test_that("chunk_option_text carries a plain sentence unchanged, collapses a line break, and doubles every backslash", {
  expect_identical(
    chunk_option_text("The figure shows 26 patients in the reference data."),
    "The figure shows 26 patients in the reference data.")
  expect_identical(
    chunk_option_text("Розподіл маси тіла при народженні."),
    "Розподіл маси тіла при народженні.")
  expect_identical(
    chunk_option_text("a histogram with a smoothed density\n   curve"),
    "a histogram with a smoothed density curve")
  # The doubling is the text's only other fate: a text holding every ASCII
  # punctuation character returns with each backslash doubled and nothing
  # else moved, the expected text built character by character rather than
  # through the same gsub the function runs.
  punctuation <- intToUtf8(c(33:47, 58:64, 91:96, 123:126))
  doubled <- paste0(vapply(
    strsplit(punctuation, "")[[1L]],
    function(character) if (character == "\\") "\\\\" else character,
    character(1)), collapse = "")
  expect_identical(chunk_option_text(punctuation), doubled)
})

# The value sentences state what the caption does not: the department's
# count belongs to the caption alone, and a drawn curve spans no sentence,
# because the stored ends of a density read wider or narrower than the
# figure's own claim. Gestational ages read as weeks and whole days and
# birth weights as spelled-out grams, every value rounded to a whole unit
# first, since the axis only ever shows a completed week and the description
# has no axis to stand under.

test_that("a partner gestational-age figure reads its values in weeks and days and names only the reference's count", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$benchmark$ref_empty_curve
  fig <- dataset$gestational_age_figure
  marks <- fig$location_parameters
  # Fractions tell rounding off truncation, and the day remainders tell
  # weeks-and-days off the completed weeks the axis prints: 209.4 days is
  # 29 weeks 6 days once rounded, and 6.4 days read raw.
  own <- marks$dataset == "own"
  marks$q1[own] <- 200
  marks$q2[own] <- 210
  marks$q3[own] <- 218
  marks$mean[own] <- 209.4
  ref <- marks$dataset == "ref"
  marks$q1[ref] <- 231
  marks$q2[ref] <- 259
  marks$q3[ref] <- 287
  marks$mean[ref] <- 259.7
  fig$location_parameters <- marks
  dataset$gestational_age_figure <- fig
  res <- run_figure_case(
    "Partner-Report", "_fig-ga.qmd", "fig-ga", "benchmark_data", dataset,
    setup_names = c("NeoIPC_pallette", "pal", "figure_record_count",
                    "case_mix_figure_marks", "case_mix_figure_panels",
                    "case_mix_figure_description", "label_bw", "week_labels",
                    "gestational_age_words", "birth_weight_words",
                    "gestational_age_figure_ref_withheld",
                    "gestational_age_figure_ref_state"))
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`bnch-no-curve`,
    interp_alt("values-department",
               q1 = alt_gestational_age_words(200), q2 = alt_gestational_age_words(210),
               q3 = alt_gestational_age_words(218), mean = alt_gestational_age_words(209.4)),
    interp_alt("count-reference", count = format_integer(18L)),
    interp_alt("values-reference",
               q1 = alt_gestational_age_words(231), q2 = alt_gestational_age_words(259),
               q3 = alt_gestational_age_words(287), mean = alt_gestational_age_words(259.7))))
})

test_that("a one-record department captions its figure as one patient and
           draws no marks of its own", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$benchmark$ref_trimmed
  fig <- dataset$birth_weight_figure
  fig$frequency <- rbind(
    head(dplyr::filter(fig$frequency, dataset == "own"), 1L),
    dplyr::filter(fig$frequency, dataset != "own"))
  fig$frequency$n[fig$frequency$dataset == "own"] <- 1L
  marks <- fig$location_parameters
  marks$n[marks$dataset == "own"] <- 1L
  fig$location_parameters <- marks
  dataset$birth_weight_figure <- fig
  res <- run_figure_case(
    "Partner-Report", "_fig-bw.qmd", "fig-bw", "benchmark_data", dataset,
    setup_names = c("NeoIPC_pallette", "pal", "figure_record_count",
                    "case_mix_figure_marks", "case_mix_figure_panels",
                    "case_mix_figure_description", "label_bw", "week_labels",
                    "gestational_age_words", "birth_weight_words",
                    "birth_weight_figure_ref_withheld",
                    "birth_weight_figure_ref_state"))
  # The reference still clears its ten and draws: what the one own record
  # keeps undrawn are the department's own marks, so the description holds
  # the reference's count and values, and the caption counts one patient.
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`bars-and-bnch`,
    interp_alt("count-reference", count = format_integer(31L)),
    interp_alt("values-reference",
               q1 = alt_birth_weight_words(2450), q2 = alt_birth_weight_words(2650),
               q3 = alt_birth_weight_words(2850),
               mean = alt_birth_weight_words(2650))))
  expect_match(res$cap, "(N = 1 patient)", fixed = TRUE)
})

test_that("a reference gestational-age figure states its values in weeks and days and no count", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$reference$empty_curve
  fig <- dataset$gestational_age_figure
  marks <- fig$location_parameters
  # Whole-day counts whose remainders land on all three forms: 231 and 245
  # complete weeks, 253 is one day past 36 weeks, 240 is two days past 34.
  # Kept monotone so the quartiles read as a real distribution.
  marks$q1 <- 231
  marks$q2 <- 245
  marks$q3 <- 253
  marks$mean <- 240
  fig$location_parameters <- marks
  dataset$gestational_age_figure <- fig
  res <- run_figure_case(
    "Reference-Report", "_fig-ga.qmd", "fig-ga", "reference_data", dataset,
    setup_names = c("figure_record_count", "case_mix_figure_description",
                    "breaks_wk", "labels_wk", "gestational_age_words",
                    "birth_weight_words"))
  # The count of the data this report draws stands in the caption alone:
  # the whole description is the construction sentence and the values.
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`reference-no-curve`,
    interp_alt("values-reference",
               q1 = alt_gestational_age_words(231), q2 = alt_gestational_age_words(245),
               q3 = alt_gestational_age_words(253), mean = alt_gestational_age_words(240))))
  # The same alt rebuilt from literals the catalogue hands back by number,
  # with no round / modulo selection behind them: alt_gestational_age_words()
  # mirrors the production formatter's rule, so it alone could not tell a
  # wrong key choice from the right one. These literals pin each value to the
  # form its whole-day count must take.
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`reference-no-curve`,
    interp_alt("values-reference",
               q1 = interp_alt("weeks", weeks = format_integer(33L)),
               q2 = interp_alt("weeks", weeks = format_integer(35L)),
               q3 = interp_alt("weeks-days_day_one", weeks = format_integer(36L),
                               days = format_integer(1L)),
               mean = interp_alt("weeks-days", weeks = format_integer(34L),
                                 days = format_integer(2L)))))
})
