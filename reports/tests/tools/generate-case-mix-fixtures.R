#!/usr/bin/env Rscript
# generate-case-mix-fixtures.R
#
# Regenerates the case-mix figure fixtures the reports' case-mix figure tests
# render: a department dataset, a reference dataset whose stored curve is
# trimmed at both ends because single departments own its tails, a
# single-department reference dataset for which the engine stores no curve at
# all, and each reference joined to the department dataset through
# get_benchmark_data(). The datasets go through the public pipeline —
# calculate_department_data(), calculate_reference_data(), get_benchmark_data() —
# over synthetic imports assembled with the package's test fixture builders, so
# the fixtures carry exactly what a render reads, the join's dataset column and
# the benchmark's dataset_names slot among them; nothing mirrors the join by
# hand. What is saved is the pipeline's return untouched, the render's whole
# input with its classes, and the timestamp in its metadata's calculated field
# moves the stored bytes at every regeneration. The reference figures carry the
# same record values as an earlier generation did, with birth weight and
# gestational age now sharing one reference dataset, which is how the pipeline
# stores them.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-case-mix-fixtures.R
#
# It needs a checkout of neoipcr main sitting exactly at the commit named in
# reports/tests/fixtures/neoipcr-commit, with a clean tree, which the generator
# requires; that commit is the one whose reference case-mix figures store no
# counts. There is no default for NEOIPC_SRC: it
# would name a path that does not exist outside one machine. The reports'
# figure tests themselves read the committed fixtures and install no neoipcr.
# This generator reads neoipcr only to run its calculations, never to change
# it.
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
reports_dir <- dirname(test_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  stop("set NEOIPC_SRC to a neoipcr checkout with an R/ directory, checked out at the",
       " commit named in reports/tests/fixtures/neoipcr-commit.")
}

# The pointer file is the one name of the commit the fixtures stand at: a
# regeneration that moves it moves the checkout this generator must read along
# with the fixtures it writes.
source(file.path(tool_dir, "fixture-commit-check.R"))
require_fixture_commit(neoipcr_src,
                       file.path(test_dir, "fixtures", "neoipcr-commit"),
                       "reports/tests/fixtures")

# pkgload::load_all(helpers = TRUE) has segfaulted under some R builds, so load
# the package silently and source the fixture builders by hand. The working
# directory stays inside the checkout until the process ends, as pkgload
# resolves the package's paths against it.
cat("Loading neoipcr from", neoipcr_src, "\n")
setwd(neoipcr_src)
suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE, helpers = FALSE))
source(file.path(neoipcr_src, "tests", "testthat", "helper-fixtures.R"))

# One synthetic import: patient i carries birth weight bw[i] and completed
# gestational days ga[i], enrols once in department dept[i], and shares the
# enrolment dates that hold all imports in one surveillance period, so the
# benchmark joins their figures. Departments are given explicitly because a
# failing figure tail is a tail of few departments, and which departments the
# records span decides what the reference stores.
make_fig_ds <- function(bw, dept, ga) {
  n <- length(dept)
  n_dep <- max(dept)
  md <- read_test_metadata(
    dataset_options = dhis2_dataset_options(
      include_department = "full", include_country = "full",
      include_patient = "full", include_enrollment = "full", include_event = "full"))
  md$departments      <- make_test_metadata_departments(n_dep)
  md$hospitals        <- make_test_metadata_hospitals(n)
  md$countries        <- make_test_metadata_countries(n)
  md$worldBankClasses <- make_test_metadata_wb_classes(n)
  md$eventTypes       <- make_test_metadata_event_types()
  # Both gestational-age columns are always passed: an all-missing vector has
  # to stay missing, since dropping the override lets the builder's default
  # fill every patient with 210 days. The text carries the completed week the
  # days stand in, as in neoipcr's own figure fixtures; the figures read the
  # days wherever they stand and never consult the text.
  ds <- make_test_ds(
    metadata = md,
    patients = make_test_patients(
      n, department_key = dept, birth_weight = bw,
      total_gestation_days = ga,
      gest_age = ifelse(is.na(ga), NA_character_,
                        paste0(as.integer(ga) %/% 7L, "+0"))),
    enrollments = make_test_enrollments(n,
      patient_keys = seq_len(n), department_key = dept,
      enrolledAt = rep(as.Date("2024-01-01"), n)))
  # The calculations refuse an import whose events table lacks the
  # enrollment-and-event department pair this version writes, so the import
  # carries admission and surveillance-end events like a current one, joined
  # in the patients' own departments; the case-mix figures read none of them.
  ds$events <- make_test_events(
    n = 2L * n,
    enrollment_keys = rep(seq_len(n), each = 2L),
    patient_keys = rep(seq_len(n), each = 2L),
    event_type_keys = rep(c("adm", "end"), n),
    enrollment_department_key = rep(dept, each = 2L),
    event_department_key = rep(dept, each = 2L),
    include_department = "full")
  adm_keys <- ds$events$event_key[ds$events$event_type_key == "adm"]
  ds$admissionData <- make_test_admission_data(adm_keys)
  end_keys <- ds$events$event_key[ds$events$event_type_key == "end"]
  ds$surveillanceEndData <- make_test_surveillance_end_data(end_keys)
  ds$substanceDays <- make_test_substance_days(integer(0))
  ds
}

# The department's own cohort: 26 records of each variable and two patients
# lacking both, one department. Its figures keep the counts per bin, which the
# reports' bars draw.
own_bw <- c(1200, 1450, 1650, 1800, 1950, 2100, 2200, 2250, 2300,
            2350, 2400, 2450, 2500, 2550, 2600, 2650, 2700, 2750,
            2800, 2850, 2900, 3000, 3100, 3250, 3400, 3600,
            NA_real_, NA_real_)
own_ga <- c(161, 168, 175, 182, 189, 196, 203, 210, 217,
            224, 228, 231, 234, 238, 242, 245, 249, 252,
            255, 259, 262, 266, 270, 273, 277, 280,
            NA_real_, NA_real_)

# The trimmed reference: five departments, 31 birth weights and 27
# gestational ages over them. The lowest birth weights and the two highest
# stand in department 1 and department 5 alone, as the lowest and highest
# gestational ages do, so each tail past those points fails the department
# test and the stored curve keeps only the middle — trimmed at both ends,
# well inside the scale.
ref_trim_dept <- c(rep(1L, 7L), rep(2L, 6L), rep(3L, 6L), rep(4L, 6L),
                   rep(5L, 6L))
ref_trim_bw <- c(900, 1100, 2200, 2350, 2500, 2650, 2800,
                 2400, 2500, 2600, 2700, 2800, 2900,
                 2300, 2450, 2550, 2700, 2900, 3100,
                 2350, 2500, 2650, 2800, 2950, 3050,
                 2450, 2600, 2750, 3000, 4200, 4500)
ref_trim_ga <- c(133, 140, 231, 238, 245, 252, NA,
                 235, 242, 249, 256, 263, NA,
                 240, 247, 254, 261, 268, NA,
                 233, 244, 251, 258, 265, NA,
                 237, 246, 255, 264, 301, 315)

# The curve-less reference: one department's 20 birth weights and 18
# gestational ages. No tail spans three departments at any edge, so no trim
# point exists, the density piece stores no rows, and the marks and the scale
# stand.
ref_empty_dept <- rep(1L, 20L)
ref_empty_bw <- seq(2300L, 3250L, by = 50L)
ref_empty_ga <- c(seq(203L, 322L, by = 7L), NA_real_, NA_real_)

cat("Calculating the department dataset\n")
own_ds <- calculate_department_data(
  make_fig_ds(own_bw, rep(1L, length(own_bw)), own_ga), use_cache = FALSE)
cat("Calculating the trimmed reference dataset\n")
ref_trimmed_ds <- calculate_reference_data(
  make_fig_ds(ref_trim_bw, ref_trim_dept, ref_trim_ga), use_cache = FALSE)
cat("Calculating the curve-less reference dataset\n")
ref_empty_ds <- calculate_reference_data(
  make_fig_ds(ref_empty_bw, ref_empty_dept, ref_empty_ga), use_cache = FALSE)
cat("Joining the benchmarks\n")
bnch_trimmed <- get_benchmark_data(own = own_ds, ref = ref_trimmed_ds)
bnch_empty <- get_benchmark_data(own = own_ds, ref = ref_empty_ds)

report_figure <- function(name, piece) {
  x_col <- if ("birth_weight" %in% names(piece$density)) "birth_weight" else
    "gestational_age"
  n_row <- nrow(piece$density)
  span <- if (n_row > 1L) {
    paste0("[", min(piece$density[[x_col]]), ", ", max(piece$density[[x_col]]), "]")
  } else {
    "(none)"
  }
  cat(sprintf(
    "%-28s density rows %3d span %s scale [%s, %s] n=%s\n",
    name, n_row, span, min(piece$scale$min), max(piece$scale$max),
    max(piece$location_parameters$n)))
}

ref_bw <- ref_trimmed_ds$birth_weight_figure
ref_ga <- ref_trimmed_ds$gestational_age_figure
empty_bw <- ref_empty_ds$birth_weight_figure
empty_ga <- ref_empty_ds$gestational_age_figure
report_figure("reference.trimmed.birth_weight", ref_bw)
report_figure("reference.trimmed.gestational_age", ref_ga)
report_figure("reference.empty.birth_weight", empty_bw)
report_figure("reference.empty.gestational_age", empty_ga)
report_figure("benchmark.ref_trimmed.birth_weight", bnch_trimmed$birth_weight_figure)
report_figure("benchmark.ref_trimmed.gestational_age", bnch_trimmed$gestational_age_figure)

# Confirm the fixtures carry the states the tests render before writing, so an
# engine change that moves them fails here rather than as a green test over
# dead fixtures.
stopifnot(
  !is.null(own_ds$birth_weight_figure$frequency),
  nrow(own_ds$birth_weight_figure$density) > 1L,
  !is.null(own_ds$gestational_age_figure$frequency),
  nrow(own_ds$gestational_age_figure$density) > 1L,
  is.null(ref_bw$frequency),
  nrow(ref_bw$density) > 1L,
  min(ref_bw$density$birth_weight) > min(ref_bw$scale$min),
  max(ref_bw$density$birth_weight) < max(ref_bw$scale$max),
  is.null(ref_ga$frequency),
  nrow(ref_ga$density) > 1L,
  min(ref_ga$density$gestational_age) > min(ref_ga$scale$min),
  max(ref_ga$density$gestational_age) < max(ref_ga$scale$max),
  nrow(empty_bw$density) == 0L,
  all(c("birth_weight", "density") %in% names(empty_bw$density)),
  nrow(empty_ga$density) == 0L,
  all(c("gestational_age", "density") %in% names(empty_ga$density)))
# The join's own shape, which the figure tests read by name: both datasets
# named, each piece carrying the dataset column, the reference contributing no
# counts-per-bin rows because it stores none, and the department's marks first.
for (bnch in list(bnch_trimmed, bnch_empty)) {
  stopifnot(
    identical(bnch$dataset_names, c("own", "ref")),
    identical(as.character(bnch$birth_weight_figure$density$dataset[1]), "own"),
    identical(as.character(bnch$birth_weight_figure$location_parameters$dataset),
              c("own", "ref")),
    identical(as.character(unique(bnch$birth_weight_figure$frequency$dataset)),
              "own"),
    "dataset" %in% names(bnch$gestational_age_figure$scale))
}

fixtures <- list(
  reference = list(
    trimmed = ref_trimmed_ds,
    empty_curve = ref_empty_ds),
  benchmark = list(
    ref_trimmed = bnch_trimmed,
    ref_empty_curve = bnch_empty))

out_path <- file.path(test_dir, "fixtures", "case-mix-figures.rds")
saveRDS(fixtures, out_path, version = 2L)
cat("Wrote", out_path, "\n")
