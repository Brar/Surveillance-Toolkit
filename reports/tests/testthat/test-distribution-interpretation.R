# The Partner Report's `interpret_distribution()` against the engine's
# reference marks: a reference mark may stand at its bin's centre or at the
# exact median, so the median verdict is the department's median against the
# bin the reference median stands in — a 50 g bin for birth weight, one
# completed week for gestational age.

lp <- function(own, ref) {
  tibble::tibble(
    dataset = c("own", "ref"),
    q1 = c(own$q1, ref$q1),
    q2 = c(own$q2, ref$q2),
    q3 = c(own$q3, ref$q3),
    mean = c(own$mean, ref$mean),
    n = c(own$n, ref$n),
    n_unrecorded = c(0L, 0L))
}

interpret <- function(own, ref, metric) {
  interpret_distribution(list(location_parameters = lp(own, ref)), metric, sR)
}

similar_template <- function(metric) trimws(sR$figure_interpretation[[paste0(metric, "_similar_median")]])
higher_template <- function(metric) trimws(sR$figure_interpretation[[paste0(metric, "_higher_median")]])
lower_template <- function(metric) trimws(sR$figure_interpretation[[paste0(metric, "_lower_median")]])

test_that("a birth-weight median above the reference mark's bin reads higher", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The reference median at 2500 marks the bin 2475 through 2524 g; 2620
  # stands two bins above it, outside the bin the mark stands in.
  text <- interpret(list(q1 = 2500, q2 = 2620, q3 = 2700, mean = 2610, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2700, mean = 2570, n = 500L),
                    "birth_weight")
  expect_match(text, higher_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
})

test_that("a birth-weight median below the reference mark's bin reads lower", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 2390 lies below the bin the reference median at 2500 marks, 2475
  # through 2524 g.
  text <- interpret(list(q1 = 2300, q2 = 2390, q3 = 2500, mean = 2400, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2700, mean = 2570, n = 500L),
                    "birth_weight")
  expect_match(text, lower_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
})

test_that("a birth-weight median inside the reference mark's bin reads similar", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 2510 stands in the bin the reference median 2500 marks: 2475 through 2524 g.
  text <- interpret(list(q1 = 2400, q2 = 2510, q3 = 2600, mean = 2510, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2700, mean = 2570, n = 500L),
                    "birth_weight")
  expect_match(text, similar_template("birth_weight"), fixed = TRUE)
})

test_that("a gestational-age median above the reference mark's week reads higher", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The reference median at 178.5 marks the 25th completed week, 175
  # through 181 days; 182 begins the next week.
  text <- interpret(list(q1 = 170, q2 = 182, q3 = 195, mean = 183, n = 30L),
                    list(q1 = 168, q2 = 178.5, q3 = 190, mean = 179, n = 500L),
                    "gestational_age")
  expect_match(text, higher_template("gestational_age"), fixed = TRUE)
  expect_false(grepl(similar_template("gestational_age"), text, fixed = TRUE))
})

test_that("a gestational-age median inside the reference mark's week reads similar", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 175 lies in the 25th completed week, the first day of the week the
  # reference median at 178.5 marks.
  text <- interpret(list(q1 = 170, q2 = 175, q3 = 190, mean = 178, n = 30L),
                    list(q1 = 168, q2 = 178.5, q3 = 190, mean = 179, n = 500L),
                    "gestational_age")
  expect_match(text, similar_template("gestational_age"), fixed = TRUE)
})

test_that("the spread comparison reads narrower and wider than the reference's", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  text <- interpret(list(q1 = 2490, q2 = 2500, q3 = 2510, mean = 2500, n = 30L),
                    list(q1 = 2400, q2 = 2500, q3 = 2600, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, similar_template("birth_weight"), fixed = TRUE)
  expect_match(text, trimws(sR$figure_interpretation$narrower_distribution),
               fixed = TRUE)
  text <- interpret(list(q1 = 2300, q2 = 2500, q3 = 2800, mean = 2550, n = 30L),
                    list(q1 = 2450, q2 = 2500, q3 = 2550, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
})

test_that("the trimmed fixture's medians read outside the reference marks' bins", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$benchmark$ref_trimmed$birth_weight_figure
  text <- interpret_distribution(figure, "birth_weight", sR)
  # The department's median 2525 lies in no part of the reference median
  # 2650's bin 2625 through 2674 g, so the verdict says lower.
  expect_match(text, lower_template("birth_weight"), fixed = TRUE)
  figure <- fixtures$benchmark$ref_trimmed$gestational_age_figure
  text <- interpret_distribution(figure, "gestational_age", sR)
  # The department's median 236 lies below the 35th completed week, 245
  # through 251 days, in which the reference median 249 stands, so the
  # verdict says lower.
  expect_match(text, lower_template("gestational_age"), fixed = TRUE)
})

test_that("a reference median stored off its bin's centre verdicts against the bin that holds it", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The engine rounds a reference mark to its bin's centre unless that bin
  # holds records of at least three departments, so a stored median may be
  # the exact one: 2620 g stands in the bin 2575 through 2624 g, so 2600
  # reads similar and 2630 higher, against the bin and not the value.
  text <- interpret(list(q1 = 2500, q2 = 2600, q3 = 2700, mean = 2610, n = 30L),
                    list(q1 = 2550, q2 = 2620, q3 = 2700, mean = 2620, n = 15L),
                    "birth_weight")
  expect_match(text, similar_template("birth_weight"), fixed = TRUE)
  text <- interpret(list(q1 = 2500, q2 = 2630, q3 = 2700, mean = 2610, n = 30L),
                    list(q1 = 2550, q2 = 2620, q3 = 2700, mean = 2620, n = 15L),
                    "birth_weight")
  expect_match(text, higher_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
  # The gestational-age median 182 days stands in the 26th completed week,
  # 182 through 188 days: 185 reads similar, 181 below the week reads lower.
  text <- interpret(list(q1 = 170, q2 = 185, q3 = 195, mean = 184, n = 30L),
                    list(q1 = 178, q2 = 182, q3 = 190, mean = 183, n = 15L),
                    "gestational_age")
  expect_match(text, similar_template("gestational_age"), fixed = TRUE)
  text <- interpret(list(q1 = 170, q2 = 181, q3 = 190, mean = 180, n = 30L),
                    list(q1 = 178, q2 = 182, q3 = 190, mean = 183, n = 15L),
                    "gestational_age")
  expect_match(text, lower_template("gestational_age"), fixed = TRUE)
  expect_false(grepl(similar_template("gestational_age"), text, fixed = TRUE))
})
