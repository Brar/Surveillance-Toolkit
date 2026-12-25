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
                    "breaks_bw", "labels_bw"))
  expect_null(res$A)
  expect_match(res$text, sR$fig_ten_records_needed, fixed = TRUE)
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$`reference-no-curve`)
})

test_that("a fractional reference mean reaches the description at whole grams, as the axis shows it", {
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
                    "breaks_bw", "labels_bw"))
  expect_match(
    res$alt,
    paste("2790", sR$gramm_abbreviation, sep = sR$unit_separator),
    fixed = TRUE)
})

test_that("chunk_option_text carries a plain sentence unchanged, collapses a line break, and doubles every backslash", {
  expect_identical(
    chunk_option_text("The figure shows 26 patients of this department."),
    "The figure shows 26 patients of this department.")
  expect_identical(
    chunk_option_text("Розподіл маси тіла при народженні."),
    "Розподіл маси тіла при народженні.")
  expect_identical(chunk_option_text("spans 1150 g\n   to 3700 g"),
                   "spans 1150 g to 3700 g")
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
