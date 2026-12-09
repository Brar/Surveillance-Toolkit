# The Partner Report's case-mix figures against the engine's benchmark join:
# the department's bars and curve stay as they are, the reference
# curve is scaled by count per bin (its stored span no longer matches the
# department's), an empty reference curve draws no line while the box plots
# still show both datasets, and the gestational-age axis breaks stand at the
# weeks' middles.

test_that("the trimmed reference curve stands over the department's bars by count per bin", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", fixtures$benchmark$ref_trimmed,
                         setup_names = c("NeoIPC_pallette", "pal"))
  expect_true("GeomCol" %in% layer_geoms(res$A))
  density_own <- dplyr::filter(
    fixtures$benchmark$ref_trimmed$birth_weight_figure$density,
    dataset == "own")
  density_ref <- dplyr::filter(
    fixtures$benchmark$ref_trimmed$birth_weight_figure$density,
    dataset == "ref")
  own_n <- fixtures$benchmark$ref_trimmed$birth_weight_figure$
    location_parameters$n[1L]
  built <- res$built$A
  spacing_ref <- (max(density_ref$birth_weight) -
                    min(density_ref$birth_weight)) /
    (nrow(density_ref) - 1)
  expect_equal(built$data[[2]]$y,
               density_ref$density * own_n * 50 / spacing_ref,
               tolerance = 1e-8)
  # The department's own curve keeps its current scaling.
  spacing_own <- (nrow(density_own) /
                    length(seq.int(min(density_own$birth_weight),
                                   max(density_own$birth_weight), by = 50L)))
  expect_equal(built$data[[3]]$y,
               density_own$density * own_n * spacing_own,
               tolerance = 1e-8)
  expect_true(res$check)
})

test_that("the reference curve's weeks stand at their middles, bars and box plot alike", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", fixtures$benchmark$ref_trimmed,
                         setup_names = c("NeoIPC_pallette", "pal"))
  # The panels' shared value limits, the ones the figure hands its scales.
  ga_limits <- c(
    min(fixtures$benchmark$ref_trimmed$gestational_age_figure$scale$min),
    max(fixtures$benchmark$ref_trimmed$gestational_age_figure$scale$max))
  built_a <- res$built$A
  x_breaks <- res$A$scales$get_scales("x")$breaks(ga_limits)
  y_breaks <- res$B$scales$get_scales("y")$breaks(ga_limits)
  expect_gt(length(x_breaks), 0L)
  expect_true(all(x_breaks %% 7 == 3.5))
  expect_true(all(y_breaks %% 7 == 3.5))
  density_ref <- dplyr::filter(
    fixtures$benchmark$ref_trimmed$gestational_age_figure$density,
    dataset == "ref")
  own_n <- fixtures$benchmark$ref_trimmed$gestational_age_figure$
    location_parameters$n[1L]
  spacing_ref <- (max(density_ref$gestational_age) -
                    min(density_ref$gestational_age)) /
    (nrow(density_ref) - 1)
  expect_equal(built_a$data[[2]]$y,
               density_ref$density * own_n * 7 / spacing_ref,
               tolerance = 1e-8)
})

test_that("an empty reference curve draws no line, and only what is drawn is named", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", fixtures$benchmark$ref_empty_curve,
                         setup_names = c("NeoIPC_pallette", "pal"))
  expect_false("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(sum(layer_geoms(res$A) == "GeomLine"), 1L)
  expect_true("GeomCol" %in% layer_geoms(res$A))
  # Both datasets still stand in the box plots, so the legend keeps them.
  expect_identical(res$legend_position, "bottom")
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$`bnch-no-curve`)
  expect_match(res$cap, "(N = 26", fixed = TRUE)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(26L)),
    interpolate_translation(sR$`fig-cap`$panels$`bnch-no-curve`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation)),
    interpolate_translation(sR$`fig-cap`$markers$bnch,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
  # Both box plots build, so the interpretation still has its reference marks.
  built_b <- res$built$B
  expect_gte(nrow(built_b$data[[1]]), 2L)
  expect_true(res$check)
})

test_that("a gestational-age figure with an empty reference curve draws no line", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", fixtures$benchmark$ref_empty_curve,
                         setup_names = c("NeoIPC_pallette", "pal"))
  expect_false("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(sum(layer_geoms(res$A) == "GeomLine"), 1L)
  expect_identical(res$alt, sR$`fig-alt`$`fig-ga`$`bnch-no-curve`)
  expect_match(res$cap, "(N = 26", fixed = TRUE)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-ga`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(26L)),
    interpolate_translation(sR$`fig-cap`$panels$`bnch-no-curve`,
                            step = sprintf("%i%s%s", 7L, sR$unit_separator,
                                           sR$day)),
    interpolate_translation(sR$`fig-cap`$markers$bnch,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})
