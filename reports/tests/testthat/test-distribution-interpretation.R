# The Partner Report's `interpret_distribution()` against the engine's
# reference marks: a reference mark may stand at its bin's centre, so the
# median verdict is the department's median against the reference median's
# bin (50 g; one completed week), not a percentage share of the reference
# median. The spread comparison stands as it is.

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

test_that("a birth-weight median outside the reference mark's bin reads higher, though a share of the median would not", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The reference median at 2500 covers 2475 through 2524 g; 2620 lies in the
  # next bin, 4.8% above the reference — a smaller share than the percentage
  # comparison's 5% threshold, yet outside the bin the mark stands in.
  text <- interpret(list(q1 = 2500, q2 = 2620, q3 = 2700, mean = 2610, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2700, mean = 2570, n = 500L),
                    "birth_weight")
  expect_match(text, higher_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
})

test_that("a birth-weight median outside the reference mark's bin reads lower, though a share of the median would not", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 2390 lies below the reference median's bin 2475–2524 g, 4.4% off.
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

test_that("a gestational-age median outside the reference mark's week reads higher, though a share of the median would not", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The reference median at 178.5 marks the 25th completed week, 175 through
  # 181 days; 182 begins the next week — a 1.96% share, under the 2%
  # percentage threshold, but outside the week the mark stands in.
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

test_that("the spread comparison stands as it is", {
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

test_that("on the trimmed fixture the birth-weight verdict turns and the gestational-age verdict stands", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$benchmark$ref_trimmed$birth_weight_figure
  text <- interpret_distribution(figure, "birth_weight", sR)
  # The department's median 2525 lies in no part of the reference median
  # 2650's bin 2625 through 2674 g, so the bin verdict says lower; a share
  # of the reference median would call the 4.7% difference similar. The bin
  # rule changes this verdict on these marks, and the test records it.
  expect_match(text, lower_template("birth_weight"), fixed = TRUE)
  figure <- fixtures$benchmark$ref_trimmed$gestational_age_figure
  text <- interpret_distribution(figure, "gestational_age", sR)
  # The department's median 236 lies below the 35th completed week, 245
  # through 251 days, in which the reference median 249 stands; the share of
  # the median said lower at −5.2% before, so this verdict is as it was.
  expect_match(text, lower_template("gestational_age"), fixed = TRUE)
})
