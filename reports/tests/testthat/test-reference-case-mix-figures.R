# The Reference Report's case-mix figures against the reference figure pieces
# as the engine's builders store them: bars and a curve stored only between the
# reference's trim points (so possibly no rows at all), marks at their bins
# carrying the record count, and a gestational-age axis whose breaks stand at
# the middle of the completed week. Of the older stored formats, one holds no
# bars, and its curve stands alone; an earlier one holds the counts of every
# bin and no record count in its marks, so the count falls back to these counts
# and no bar is drawn. A figure below the ten records that marks, bars, and
# curve need prints a two-block note, whose caption carries the condition and
# its reason. The screen-reader name says which parts stand and the quartiles
# and mean of the dataset it draws; the patient count stands in the caption
# alone.

if (!requireNamespace("ggplot2", quietly = TRUE) ||
    !requireNamespace("patchwork", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the figures these tests build would silently go unprotected
  # wherever either package is absent, so its absence fails the suite
  # instead.
  rlang::abort(paste0("ggplot2 and patchwork are required to build the ",
                     "case-mix figures these tests read"))
}

# The caption of a reference figure of `n` records with the panel sentence
# `panel`.
reference_caption <- function(which, n, panel) {
  paste(
    sR$`fig-cap`[[paste0("fig-", which)]],
    interpolate_translation(sR$fig_sample_size, count = format_integer(n)),
    panel,
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR)))
}

# The curve's values as counts per bin of `width`: the stored mass per grid
# point times the records and the bin over the points' spacing.
expected_curve <- function(figure, width, n = figure$location_parameters$n) {
  stored_x <- figure$density[[1L]]
  spacing <- (max(stored_x) - min(stored_x)) / (length(stored_x) - 1)
  figure$density$density * n * width / spacing
}

test_that("the birth-weight figure draws the reference's bars beneath its curve", {
  install_render_setup("Reference-Report", "none")
  dataset <- case_mix_fixtures()$reference$trimmed
  figure <- dataset$birth_weight_figure
  res <- run_reference_figure("bw", dataset)
  expect_identical(layer_geoms(res$A), c("GeomCol", "GeomLine"))
  bars <- res$built$A$data[[1L]]
  expect_equal(bars$x, figure$frequency$birth_weight_cat)
  expect_equal(bars$y, figure$frequency$n)
  # Each bar takes its bin's width, whatever bins beside it hold no patient.
  expect_equal(bars$xmax - bars$xmin, rep(50, nrow(bars)))
  # The bars leave out the reference's ends, whose patients the marks count.
  expect_lt(sum(bars$y), figure$location_parameters$n)
  expect_equal(built_curve(res$built$A)$y, expected_curve(figure, 50),
               tolerance = 1e-8)
  expect_equal(coord_x_limits(res$A),
               c(figure$scale$min, figure$scale$max))
  # The stored figure itself, not the reader: the curve stands at a height over
  # all the reference's records, so its values sum below one. A curve summing
  # to exactly one is an engine that gave its span unit area.
  expect_lt(sum(figure$density$density), 1)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`reference-bars`,
    interp_alt("values-reference",
               q1 = alt_birth_weight_words(2450, reference = TRUE),
               q2 = alt_birth_weight_words(2650, reference = TRUE),
               q3 = alt_birth_weight_words(2850, reference = TRUE),
               mean = alt_birth_weight_words(2650, reference = TRUE))))
  expect_equal(res$cap, reference_caption("bw", 31L, interpolate_translation(
    sR$`fig-cap`$panels$`reference-bars`,
    step = sprintf("%i%s%s", 50L, sR$unit_separator, sR$gramm_abbreviation))))
  expect_match(res$cap, "histogram in 50", fixed = TRUE)
})

test_that("the gestational-age figure draws the reference's bars beneath its curve", {
  install_render_setup("Reference-Report", "none")
  dataset <- case_mix_fixtures()$reference$trimmed
  figure <- dataset$gestational_age_figure
  res <- run_reference_figure("ga", dataset)
  expect_identical(layer_geoms(res$A), c("GeomCol", "GeomLine"))
  bars <- res$built$A$data[[1L]]
  expect_equal(bars$x, figure$frequency$gestational_age_cat)
  expect_equal(bars$y, figure$frequency$n)
  expect_equal(bars$xmax - bars$xmin, rep(7, nrow(bars)))
  expect_lt(sum(bars$y), figure$location_parameters$n)
  expect_equal(built_curve(res$built$A)$y, expected_curve(figure, 7),
               tolerance = 1e-8)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`reference-bars`,
    interp_alt("values-reference",
               q1 = alt_gestational_age_words(239),
               q2 = alt_gestational_age_words(249),
               q3 = alt_gestational_age_words(259),
               mean = alt_gestational_age_words(245))))
  expect_equal(res$cap, reference_caption("ga", 27L, interpolate_translation(
    sR$`fig-cap`$panels$`reference-bars`,
    step = sprintf("%i%s%s", 7L, sR$unit_separator, sR$day))))
})

# A range's report holds 4 weeks, and the engine leaves the outer 2 out of its
# bars and curve however many patients they hold: here 35 of the 70, those of
# the fullest week among them. So the texts call these weeks its lowest and
# highest values, not sparse ones.
test_that("the figure of a gestational-age range leaves out its lowest and highest week", {
  install_render_setup("Reference-Report", "none")
  dataset <- case_mix_fixtures()$reference$range
  figure <- dataset$gestational_age_figure
  res <- run_reference_figure("ga", dataset)
  expect_identical(layer_geoms(res$A), c("GeomCol", "GeomLine"))
  bars <- res$built$A$data[[1L]]
  # The middles of weeks 25 and 26.
  expect_equal(bars$x, c(178.5, 185.5))
  expect_equal(bars$y, c(15, 20))
  expect_equal(built_curve(res$built$A)$y, expected_curve(figure, 7),
               tolerance = 1e-8)
  expect_equal(res$cap, reference_caption("ga", 70L, interpolate_translation(
    sR$`fig-cap`$panels$`reference-bars`,
    step = sprintf("%i%s%s", 7L, sR$unit_separator, sR$day))))
  expect_match(res$cap, paste(
    "Panel A leaves out the lowest and the highest values, whose patients",
    "count in the boxplot and in N."), fixed = TRUE)
  expect_match(res$alt, "without the lowest and the highest values;",
               fixed = TRUE)
})

# NEOIPC-PERMANENT(dataset-format): a reference stored without counts per bin
# exists in stored data and must keep drawing its curve — see the marker on
# figure_bars() in reports/Reference-Report/_setup.qmd.
test_that("a reference stored without bars draws its curve alone and says so", {
  install_render_setup("Reference-Report", "none")
  dataset <- case_mix_fixtures()$reference$trimmed
  for (which in c("bw", "ga")) {
    slot <- c(bw = "birth_weight_figure", ga = "gestational_age_figure")[[which]]
    figure <- dataset[[slot]]
    figure$frequency <- NULL
    dataset[[slot]] <- figure
    res <- run_reference_figure(which, dataset)
    expect_identical(layer_geoms(res$A), "GeomLine", label = which)
    expect_equal(built_curve(res$built$A)$y,
                 expected_curve(figure, c(bw = 50, ga = 7)[[which]]),
                 tolerance = 1e-8)
    expect_equal(res$cap, reference_caption(
      which, figure$location_parameters$n, sR$`fig-cap`$panels$reference))
    expect_no_match(res$cap, "histogram", fixed = TRUE)
    expect_true(startsWith(
      res$alt, sR$`fig-alt`[[paste0("fig-", which)]]$reference), label = which)
  }
})

test_that("the gestational-age breaks stand at the weeks' middles", {
  install_render_setup("Reference-Report", "none")
  breaks_wk <- setup_definition("Reference-Report", "breaks_wk")
  labels_wk <- setup_definition("Reference-Report", "labels_wk")
  # A trimmed gestational-age scale and a full one, both spanning weeks.
  for (span in list(c(133, 322), c(238, 259))) {
    b <- breaks_wk(span)
    expect_gt(length(b), 0L)
    expect_true(all(b %% 7 == 3.5),
                label = paste("breaks at week middles for span",
                              paste(span, collapse = "..")))
    # "25 wk" then stands under the 25th completed week.
    weeks <- (b - 3.5) / 7
    expect_identical(labels_wk(b),
                     paste(format(as.integer(weeks),
                                  big.mark = sR$digit_group_separator),
                           sR$week_abbreviation, sep = sR$unit_separator))
  }
})

test_that("the reference figure keeps its week labels beneath its bars", {
  install_render_setup("Reference-Report", "none")
  # The bars stand at the middles of their completed weeks, the curve on the
  # scale's bounds, and the marks on the records' days, so the labels stand at
  # the middles, each beneath its bar.
  dataset <- case_mix_fixtures()$reference$trimmed
  fig <- dataset$gestational_age_figure
  expect_true(all(fig$frequency$gestational_age_cat %% 7 == 3.5))
  res <- run_reference_figure("ga", dataset)
  ga_limits <- c(min(fig$scale$min), max(fig$scale$max))
  x_breaks <- res$A$scales$get_scales("x")$breaks(ga_limits)
  expect_gt(length(x_breaks), 0L)
  expect_true(all(x_breaks %% 7 == 3.5),
              label = paste("A-panel breaks at week middles, got",
                            paste(x_breaks, collapse = " ")))
  x_breaks_b <- res$B$scales$get_scales("x")$breaks(ga_limits)
  expect_true(all(x_breaks_b %% 7 == 3.5),
              label = paste("B-panel breaks at week middles, got",
                            paste(x_breaks_b, collapse = " ")))
})

test_that("a birth-weight figure with neither bars nor a curve draws its marks", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$reference$empty_curve$birth_weight_figure
  res <- run_reference_figure("bw", fixtures$reference$empty_curve)
  expect_length(res$A$layers, 0L)
  built_b <- res$built$B
  expect_gte(nrow(built_b$data[[1]]), 1L)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`reference-no-curve`,
    interp_alt("values-reference",
               q1 = alt_birth_weight_words(2550, reference = TRUE),
               q2 = alt_birth_weight_words(2800, reference = TRUE),
               q3 = alt_birth_weight_words(3000, reference = TRUE),
               mean = alt_birth_weight_words(2800, reference = TRUE))))
  expect_equal(res$cap, reference_caption(
    "bw", 20L, sR$`fig-cap`$panels$`reference-no-curve`))
  # The marks stand where neoipcr stored them, at their bins' centres.
  box_data <- built_b$data[[1]]
  expect_equal(unname(box_data$xlower), figure$location_parameters$q1)
  expect_equal(unname(box_data$xmiddle), figure$location_parameters$q2)
})

test_that("a gestational-age figure with neither bars nor a curve draws its marks", {
  install_render_setup("Reference-Report", "none")
  res <- run_reference_figure("ga", case_mix_fixtures()$reference$empty_curve)
  expect_length(res$A$layers, 0L)
  built_b <- res$built$B
  expect_gte(nrow(built_b$data[[1]]), 1L)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`reference-no-curve`,
    interp_alt("values-reference",
               q1 = alt_gestational_age_words(234.5),
               q2 = alt_gestational_age_words(262.5),
               q3 = alt_gestational_age_words(290.5),
               mean = alt_gestational_age_words(262.5))))
  expect_equal(res$cap, reference_caption(
    "ga", 18L, sR$`fig-cap`$panels$`reference-no-curve`))
})

# NEOIPC-PERMANENT(dataset-format): a figure serialized before the record
# count moved into the marks exists in stored data and must keep counting
# from its frequency table — see the markers on figure_record_count() and
# figure_bars() in reports/Reference-Report/_setup.qmd.
test_that("a figure stored before the count moved into the marks counts from its frequency and draws none of it", {
  install_render_setup("Reference-Report", "none")
  dataset <- case_mix_fixtures()$reference$trimmed
  figure <- dataset$birth_weight_figure
  marks <- figure$location_parameters
  marks$n <- NULL
  # The stored shape this stands for: no n in the marks, the reference's
  # counts per bin in the frequency table alone — the same 31 records, those
  # of the bins at both ends among them, which no report prints.
  bins <- seq(from = marks$q2 - 475, to = marks$q2 + 475, by = 50)
  figure$location_parameters <- marks
  figure$frequency <- tibble::tibble(
    birth_weight_cat = bins,
    n = c(rep(2L, 11), rep(1L, 9)))
  dataset$birth_weight_figure <- figure
  res <- run_reference_figure("bw", dataset)
  expect_identical(layer_geoms(res$A), "GeomLine")
  expect_equal(res$cap,
               reference_caption("bw", 31L, sR$`fig-cap`$panels$reference))
  expect_equal(built_curve(res$built$A)$y, expected_curve(figure, 50, n = 31),
               tolerance = 1e-8)
})

test_that("a birth-weight figure of nine records prints the note, the tenth draws", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  # `dataset` as if its figure counted `n` records.
  counting <- function(dataset, n) {
    dataset$birth_weight_figure$location_parameters$n <- n
    dataset
  }
  # A figure with bars and a curve, whose ninth record keeps them away, and one
  # with neither.
  for (state in c("trimmed", "empty_curve")) {
    res <- run_reference_figure("bw", counting(fixtures$reference[[state]], 9L))
    expect_null(res$A)
    expect_null(res$B)
    expect_match(res$text, "{#fig-bw}", fixed = TRUE)
    expect_match(res$text, sR$fig_ten_records_needed, fixed = TRUE)
    # The finding and its reason stand as two blocks: Quarto reads the
    # figure's caption from a div of more than one paragraph, so a one-block
    # note would leave the numbered figure without one.
    expect_match(res$text, paste0(sR$fig_not_enough_data, "\n\n"),
                 fixed = TRUE)
  }
  res <- run_reference_figure(
    "bw", counting(fixtures$reference$empty_curve, 10L))
  expect_length(res$A$layers, 0L)
  expect_gte(nrow(res$built$B$data[[1]]), 1L)
  expect_match(res$cap, "(N = 10", fixed = TRUE)
  res <- run_reference_figure("bw", counting(fixtures$reference$trimmed, 10L))
  expect_identical(layer_geoms(res$A), c("GeomCol", "GeomLine"))
})

test_that("a gestational-age figure of nine records prints the note", {
  install_render_setup("Reference-Report", "none")
  dataset <- case_mix_fixtures()$reference$empty_curve
  dataset$gestational_age_figure$location_parameters$n <- 9L
  res <- run_reference_figure("ga", dataset)
  expect_null(res$A)
  expect_null(res$B)
  expect_match(res$text, "{#fig-ga}", fixed = TRUE)
  expect_match(res$text, sR$fig_ten_records_needed, fixed = TRUE)
  # Two blocks, so the note keeps the caption the base's note had.
  expect_match(res$text, paste0(sR$fig_not_enough_data, "\n\n"),
               fixed = TRUE)
})
