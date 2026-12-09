# Generates the case-mix figure fixtures the reports' figure tests render
# against, from neoipcr's own table builders over synthetic patient records.
# Run from the repository root against an installed neoipcr:
#
#   Rscript reports/tests/tools/generate-case-mix-fixtures.R
#
# It writes `reports/tests/fixtures/case-mix-figures.rds`, a binary R
# serialize file (deliberately: the fixtures are builder output, and hand
# editing them would put the reports' tests behind shapes neoipcr never
# returns). The synthetic records and the scenarios are fixed vectors, so a
# regeneration at a new commit shows only what that commit changed.
#
# The scenarios, each a patient cohort of the shape neoipcr's figures cover:
#
# 1. "own": one department's 26 birth weights and 26 gestational ages, two
#    patients lacking each value; the department's figure, bars and full
#    curve.
# 2. "ref_trimmed": 31 birth weights and 27 gestational ages over five
#    departments. The lowest birth weights and the two highest lie in a single
#    department each, as the lowest and highest gestational ages do, so the
#    curve neoipcr stores spans only the region whose tails pass the
#    department test of neoipcr's API-DESIGN.md §13.10.4: trimmed at both
#    ends, well inside the scale.
# 3. "ref_empty_curve": 20 birth weights and 18 gestational ages of one
#    department; no tail passes the department test at any edge, so neoipcr
#    stores no curve: the density piece holds no rows, while the marks and the
#    scale stand.
#
# The benchmark join mirrors what neoipcr's get_benchmark_data() in
# R/calc-api.R does with the figures: a `dataset` column before each piece,
# rows of the datasets stacked with bind_rows(); a reference dataset
# contributes no frequency piece, since it stores none.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  stop("neoipcr is required to generate the case-mix figure fixtures.",
       call. = FALSE)
}

out_path <- file.path("reports", "tests", "fixtures", "case-mix-figures.rds")

# The synthetic records, one vector per scenario and metric, grams and
# completed days. Departments are integers; every patient enrols once.
records <- list(
  own = list(
    department_key = rep(1L, 28L),
    birth_weight = c(1200, 1450, 1650, 1800, 1950, 2100, 2200, 2250, 2300,
                     2350, 2400, 2450, 2500, 2550, 2600, 2650, 2700, 2750,
                     2800, 2850, 2900, 3000, 3100, 3250, 3400, 3600,
                     NA_real_, NA_real_),
    total_gestation_days = c(161, 168, 175, 182, 189, 196, 203, 210, 217,
                             224, 228, 231, 234, 238, 242, 245, 249, 252,
                             255, 259, 262, 266, 270, 273, 277, 280,
                             NA_integer_, NA_integer_)),
  ref_trimmed = list(
    department_key = c(rep(1L, 7L), rep(2L, 6L), rep(3L, 6L), rep(4L, 6L),
                       rep(5L, 6L)),
    birth_weight = c(900, 1100, 2200, 2350, 2500, 2650, 2800,
                     2400, 2500, 2600, 2700, 2800, 2900,
                     2300, 2450, 2550, 2700, 2900, 3100,
                     2350, 2500, 2650, 2800, 2950, 3050,
                     2450, 2600, 2750, 3000, 4200, 4500)),
  ref_empty_curve = list(
    department_key = rep(1L, 20L),
    birth_weight = seq(2300L, 3250L, by = 50L))
)

# The gestational-age cohorts, their own department vectors: the trimmed
# scenario's low tail (133, 140) and high tail (301, 315) lie in single
# departments, and the empty scenario holds one department.
ga_ref_trimmed <- list(
  department_key = c(rep(1L, 6L), rep(2L, 5L), rep(3L, 5L), rep(4L, 5L),
                     rep(5L, 6L)),
  total_gestation_days = c(133, 140, 231, 238, 245, 252,
                           235, 242, 249, 256, 263,
                           240, 247, 254, 261, 268,
                           233, 244, 251, 258, 265,
                           237, 246, 255, 264, 301, 315))
ga_ref_empty <- list(
  department_key = rep(1L, 18L),
  total_gestation_days = seq(203L, 322L, by = 7L))

x_of <- function(department_key, birth_weight, total_gestation_days) {
  n <- length(department_key)
  if (is.null(birth_weight)) birth_weight <- rep(NA_real_, n)
  if (is.null(total_gestation_days)) total_gestation_days <- rep(NA_real_, n)
  list(
    patients = tibble::tibble(
      patient_key = seq_len(n),
      birth_weight = birth_weight,
      total_gestation_days = total_gestation_days),
    enrollments = tibble::tibble(
      patient_key = seq_len(n),
      department_key = department_key))
}

cat("Generating from neoipcr", as.character(utils::packageVersion("neoipcr")),
    "at", file.path(getwd()), "\n")

figures <- list(
  own_bw = neoipcr:::get_birthweight_figure_data(
    x_of(records$own$department_key, records$own$birth_weight,
         records$own$total_gestation_days)),
  own_ga = neoipcr:::get_gestational_age_figure_data(
    x_of(records$own$department_key, records$own$birth_weight,
         records$own$total_gestation_days)),
  ref_trimmed_bw = neoipcr:::get_birthweight_figure_data(
    x_of(records$ref_trimmed$department_key, records$ref_trimmed$birth_weight,
         NULL),
    reference = TRUE),
  ref_trimmed_ga = neoipcr:::get_gestational_age_figure_data(
    x_of(ga_ref_trimmed$department_key, NULL,
         ga_ref_trimmed$total_gestation_days),
    reference = TRUE),
  ref_empty_bw = neoipcr:::get_birthweight_figure_data(
    x_of(records$ref_empty_curve$department_key,
         records$ref_empty_curve$birth_weight, NULL),
    reference = TRUE),
  ref_empty_ga = neoipcr:::get_gestational_age_figure_data(
    x_of(ga_ref_empty$department_key, NULL, ga_ref_empty$total_gestation_days),
    reference = TRUE))

report_figure <- function(name, piece) {
  n_row <- nrow(piece$density)
  span <- if (n_row > 1L) {
    paste0("[", min(piece$density[[1]]), ", ", max(piece$density[[1]]), "]")
  } else {
    "(none)"
  }
  cat(sprintf(
    "%-16s density rows %3d span %s scale [%s, %s] marks n=%s freq=%s\n",
    name, n_row, span,
    piece$scale$min, piece$scale$max,
    piece$location_parameters$n,
    !is.null(piece$frequency)))
}
Map(report_figure, names(figures), figures)

stopifnot(
  !is.null(figures$own_bw$frequency), nrow(figures$own_bw$density) > 1L,
  !is.null(figures$own_ga$frequency), nrow(figures$own_ga$density) > 1L,
  is.null(figures$ref_trimmed_bw$frequency),
  nrow(figures$ref_trimmed_bw$density) > 1L,
  min(figures$ref_trimmed_bw$density$birth_weight) >
    figures$ref_trimmed_bw$scale$min,
  max(figures$ref_trimmed_bw$density$birth_weight) <
    figures$ref_trimmed_bw$scale$max,
  is.null(figures$ref_trimmed_ga$frequency),
  nrow(figures$ref_trimmed_ga$density) > 1L,
  min(figures$ref_trimmed_ga$density$gestational_age) >
    figures$ref_trimmed_ga$scale$min,
  max(figures$ref_trimmed_ga$density$gestational_age) <
    figures$ref_trimmed_ga$scale$max,
  nrow(figures$ref_empty_bw$density) == 0L,
  all(c("birth_weight", "density") %in% names(figures$ref_empty_bw$density)),
  nrow(figures$ref_empty_ga$density) == 0L,
  all(c("gestational_age", "density") %in% names(figures$ref_empty_ga$density)))

# The benchmark join, in get_benchmark_data()'s figure form: a `dataset`
# column before each piece, the datasets' rows stacked; the reference
# contributes no frequency rows because it stores none.
join_benchmark <- function(own_figure, ref_figure) {
  pieces <- list()
  for (name in union(names(own_figure), names(ref_figure))) {
    rows <- NULL
    for (dataset in c("own", "ref")) {
      figure <- switch(dataset, own = own_figure, ref = ref_figure)
      piece <- figure[[name]]
      if (is.null(piece)) next
      rows <- dplyr::bind_rows(rows,
        dplyr::bind_cols(tibble::tibble(dataset = dataset), piece))
    }
    pieces[[name]] <- rows
  }
  pieces
}

fixtures <- list(
  reference = list(
    trimmed = list(
      birth_weight_figure = figures$ref_trimmed_bw,
      gestational_age_figure = figures$ref_trimmed_ga),
    empty_curve = list(
      birth_weight_figure = figures$ref_empty_bw,
      gestational_age_figure = figures$ref_empty_ga)),
  benchmark = list(
    ref_trimmed = c(
      list(dataset_names = c("own", "ref")),
      list(
        birth_weight_figure = join_benchmark(figures$own_bw,
                                             figures$ref_trimmed_bw),
        gestational_age_figure = join_benchmark(figures$own_ga,
                                                figures$ref_trimmed_ga))),
    ref_empty_curve = c(
      list(dataset_names = c("own", "ref")),
      list(
        birth_weight_figure = join_benchmark(figures$own_bw,
                                             figures$ref_empty_bw),
        gestational_age_figure = join_benchmark(figures$own_ga,
                                                figures$ref_empty_ga)))))

dir.create(file.path("reports", "tests", "fixtures"), showWarnings = FALSE,
           recursive = TRUE)
saveRDS(fixtures, out_path, version = 2L)
cat("Wrote", out_path, "\n")
