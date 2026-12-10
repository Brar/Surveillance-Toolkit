#!/usr/bin/env Rscript
# generate-surgery-fixtures.R
#
# Regenerates the surgery fixture the reports' surgery table chunks render
# against: a department dataset whose surgical procedures fill only some of the
# procedure groups, a reference dataset whose surgery table shows quartiles on
# some procedure-group rows and no quartiles on others, a reference dataset
# whose surgery table shows no quartiles on any row, and the benchmark joins of
# the department dataset with and without a reference. The datasets go through
# the public pipeline — calculate_department_data(), calculate_reference_data(),
# get_benchmark_data() — over synthetic imports assembled with the package's
# test fixture builders, so the fixture carries exactly what a render reads, the
# join's dataset column and the benchmark's dataset_names slot among them;
# nothing mirrors the join by hand. What is saved is the pipeline's return
# untouched, the render's whole input with its classes, and the timestamp in its
# metadata's calculated field moves the stored bytes at every regeneration.
#
# The scenarios, by the name each object is saved under:
#   1. department.operations_in_some_groups — one department of six infants,
#      three operations on two of them: neurosurgery and
#      inguinal_umbilical_hernia_repair hold procedures, every other
#      procedure-group row holds none.
#   2. reference.mixed_quartiles — seven departments of six infants, hernia
#      repairs in four of them and neurosurgery in four: the overall and the
#      hernia row show their share quartiles, each with only the two
#      centre-facing interval limits standing — the first quartile's upper and
#      the third quartile's lower, the other ten open — while every other row,
#      the neurosurgery row among them, shows no quartiles; no row carries
#      operations quartiles, no department operating on five infants in a group.
#   3. reference.no_quartiles — five departments, too few of them entering the
#      quartiles: every row of the surgery table shows no quartiles.
#   4. benchmark.with_reference — the department dataset joined to the mixed
#      reference, both sides suffixed and the reference contributing no quartiles
#      for the rows that show none.
#   5. benchmark.without_reference — the department dataset benchmarked alone,
#      its table carrying no reference side at all.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-surgery-fixtures.R
#
# It needs a checkout of neoipcr main sitting exactly at the commit named in
# reports/tests/fixtures/neoipcr-commit, with a clean tree, which the generator
# requires; that commit is the one whose surgery table holds the two measures of
# operated infants. There is no default for NEOIPC_SRC: it would name a path
# that does not exist outside one machine. The fixture is pure data: a test
# reading it installs no neoipcr. This generator reads neoipcr only to run its
# calculations, never to change it.
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)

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
suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE))
source(file.path(neoipcr_src, "tests", "testthat", "helper-fixtures.R"))

# One synthetic import over `n_depts` departments: department d holds
# dept_pats[d] patients, one stay each; the first dept_operated[d] of them
# carry the department's dept_ops[d] surgical procedures in all, one to each
# operated infant and every surplus procedure to the first of them, so the
# first dept_operated[d] patients of department d are the ones operated on.
# op_codes cycles through the main codes of the forms over the procedures in
# order, which is how one import places procedures in several classifier
# groups. Every stay shares the enrolment and event dates that hold all
# imports of this fixture in one surveillance period; the benchmark joins
# their tables because every dataset from one engine commit carries the same
# rate-definition stamp, the one thing the join checks.
make_surgery_import <- function(dept_pats, dept_operated, dept_ops,
                                op_codes = "PAM.MK.AA") {
  stopifnot(all(dept_pats >= 1L), all(dept_operated <= dept_pats),
            all(dept_ops >= dept_operated),
            all(ifelse(dept_ops > 0, dept_operated >= 1, TRUE)))
  n_depts <- length(dept_pats)
  patient_key <- unlist(lapply(seq_len(n_depts), function(d)
    seq(sum(dept_pats[seq_len(d - 1L)]) + 1L, sum(dept_pats[seq_len(d)]))))
  dept_of_patient <- rep(seq_len(n_depts), times = dept_pats)

  # One admission and one surveillance-end form per stay; the procedures
  # follow, the first operated patient of a department carrying the surplus.
  event_type_keys <- character(0)
  enrollment_keys <- integer(0)
  patient_keys <- integer(0)
  dept_of_event <- integer(0)
  pro_positions <- integer(0)
  event_key <- 0L
  for (d in seq_len(n_depts)) {
    pats <- patient_key[dept_of_patient == d]
    for (p in pats) {
      event_key <- event_key + 1L
      event_type_keys <- c(event_type_keys, "adm")
      enrollment_keys <- c(enrollment_keys, p)
      patient_keys <- c(patient_keys, p)
      dept_of_event <- c(dept_of_event, d)
      event_key <- event_key + 1L
      event_type_keys <- c(event_type_keys, "end")
      enrollment_keys <- c(enrollment_keys, p)
      patient_keys <- c(patient_keys, p)
      dept_of_event <- c(dept_of_event, d)
    }
    if (dept_ops[d] > 0) {
      ops <- dept_ops[d] - (dept_operated[d] - 1L)
      operated_patients <- pats[seq_len(dept_operated[d])]
      for (j in seq_along(operated_patients)) {
        n_here <- if (j == 1) ops else 1L
        for (k in seq_len(n_here)) {
          event_key <- event_key + 1L
          event_type_keys <- c(event_type_keys, "pro")
          enrollment_keys <- c(enrollment_keys, operated_patients[j])
          patient_keys <- c(patient_keys, operated_patients[j])
          dept_of_event <- c(dept_of_event, d)
          pro_positions <- c(pro_positions, event_key)
        }
      }
    }
  }

  md <- read_test_metadata(
    dataset_options = dhis2_dataset_options(
      include_department = "full", include_country = "full"))
  md$departments      <- make_test_metadata_departments(n_depts)
  md$hospitals        <- make_test_metadata_hospitals(n_depts)
  md$countries        <- make_test_metadata_countries(n_depts)
  md$worldBankClasses <- make_test_metadata_wb_classes(n_depts)
  md$eventTypes       <- make_test_metadata_event_types()
  md$dataset_options  <- dhis2_dataset_options(
    include_department = "full",
    include_country    = "full",
    include_patient    = "full",
    include_enrollment = "full",
    include_event      = "full")

  make_test_ds(
    metadata = md,
    patients = make_test_patients(
      length(patient_key), department_key = dept_of_patient,
      birth_weight = rep(1200L, length(patient_key)),
      gest_age = rep("30+0", length(patient_key)),
      total_gestation_days = rep(210L, length(patient_key))),
    enrollments = make_test_enrollments(
      length(patient_key), patient_keys = patient_key,
      department_key = dept_of_patient,
      enrolledAt = rep(as.Date("2024-01-01"), length(patient_key))),
    events = make_test_events(
      n = length(event_type_keys),
      enrollment_keys = enrollment_keys, patient_keys = patient_keys,
      event_type_keys = event_type_keys,
      occurredAt = rep(as.Date("2024-01-10"), length(event_type_keys)),
      department_key = dept_of_event),
    admissionData = make_test_admission_data(
      which(event_type_keys == "adm")),
    surveillanceEndData = make_test_surveillance_end_data(
      which(event_type_keys == "end"),
      patient_days = rep(100L, sum(event_type_keys == "end"))),
    surgeryData = make_test_surgery_data(
      pro_positions,
      main_procedure_code = rep_len(op_codes, length(pro_positions))))
}

cat("Calculating the department dataset\n")
own_ds <- calculate_department_data(
  make_surgery_import(6L, 2L, 3L, op_codes = c("MAA.FA.AA", "PAM.MK.AA")),
  use_cache = FALSE)
cat("Calculating the mixed reference dataset\n")
ref_mixed_ds <- calculate_reference_data(
  make_surgery_import(
    dept_pats = rep(6L, 7L),
    dept_operated = c(3L, 3L, 1L, 1L, 1L, 1L, 3L),
    dept_ops = c(3L, 3L, 1L, 1L, 1L, 1L, 3L),
    op_codes = c(rep("PAM.MK.AA", 7L), rep("MAA.FA.AA", 3L),
                 "PAM.MK.AA", "PAM.MK.AA", "MAA.FA.AA")),
  use_cache = FALSE)
cat("Calculating the quartile-less reference dataset\n")
ref_none_ds <- calculate_reference_data(
  make_surgery_import(
    dept_pats = c(4L, 6L, 6L, 6L, 6L),
    dept_operated = c(3L, 4L, 5L, 5L, 6L),
    dept_ops = c(5L, 6L, 7L, 5L, 6L)),
  use_cache = FALSE)
cat("Joining the benchmarks\n")
bnch_with <- get_benchmark_data(own = own_ds, ref = ref_mixed_ds)
bnch_without <- get_benchmark_data(own = own_ds)

q_columns <- function(tbl, suffix = "") {
  grep(paste0("^q[123]_.*", suffix, "$"), names(tbl), value = TRUE)
}

# The quartile points of both measures, per row, of the reference editions and
# of the joined table under its suffix; the department edition carries none.
report_quartiles <- function(name, tbl, suffix = "") {
  share <- paste0("q1_share", suffix)
  ops <- paste0("q1_operations", suffix)
  ci_cols <- grep(paste0("^q[123]_ci_(lower|upper)_(share|operations)", suffix, "$"),
                  names(tbl), value = TRUE)
  body <- if (all(c(share, ops) %in% names(tbl))) {
    standing <- if (length(ci_cols)) rowSums(!is.na(as.matrix(tbl[ci_cols]))) else 0L
    paste(sprintf("%s[s=%s,o=%s,%d/%d ci]", tbl$pro_cat,
                  ifelse(is.na(tbl[[share]]), "-", "+"),
                  ifelse(is.na(tbl[[ops]]), "-", "+"),
                  standing, length(ci_cols)),
          collapse = " ")
  } else {
    "(no quartile columns)"
  }
  cat(sprintf("%-32s %d rows %s\n", name, nrow(tbl), body))
}

own_tbl <- own_ds$surgery_rate_table
ref_mixed_tbl <- ref_mixed_ds$surgery_rate_table
ref_none_tbl <- ref_none_ds$surgery_rate_table
report_quartiles("department", own_tbl)
report_quartiles("reference.mixed_quartiles", ref_mixed_tbl)
report_quartiles("reference.no_quartiles", ref_none_tbl)
report_quartiles("benchmark.with_reference", bnch_with$surgery_rate_table, "_ref")
report_quartiles("benchmark.without_reference", bnch_without$surgery_rate_table)

# Confirm the fixture carries the states the chunks must survive before
# writing, so an engine change that moves them fails here rather than as a
# green render over dead fixtures.
hernia <- "inguinal_umbilical_hernia_repair"
neuro <- "neurosurgery"
h <- ref_mixed_tbl$pro_cat == hernia
n <- ref_mixed_tbl$pro_cat == neuro
mixed_q_cols <- q_columns(ref_mixed_tbl)
mixed_ci_cols <- mixed_q_cols[grepl("_ci_", mixed_q_cols)]
cat("hernia interval limits standing: ",
    paste(mixed_ci_cols[!is.na(unlist(ref_mixed_tbl[h, mixed_ci_cols]))],
          collapse = ", "),
    " (of ", length(mixed_ci_cols), ")\n", sep = "")
shown_rows <- h | ref_mixed_tbl$pro_cat == "overall"
inner_ci_cols <- c("q1_ci_upper_share", "q3_ci_lower_share")
bnch_tbl <- bnch_with$surgery_rate_table
stopifnot(
  # Scenario 1: the department's operations fill two procedure groups, the
  # table keeps all nine rows, and no other group holds any.
  nrow(own_tbl) == 9L,
  identical(as.character(own_tbl$pro_cat[own_tbl$n_operations > 0L]),
            c("overall", neuro, hernia)),
  all(own_tbl$n_operations[!(own_tbl$pro_cat %in% c("overall", neuro, hernia))] == 0L),
  # Scenario 2: the overall and the hernia row of the mixed reference show
  # their share quartiles with exactly the centre-facing interval limits
  # standing, and the neurosurgery row, whose presence the same selection
  # checks, shows no quartile at all.
  nrow(ref_mixed_tbl) == 9L,
  sum(h) == 1L,
  sum(n) == 1L,
  all(!is.na(unlist(ref_mixed_tbl[shown_rows, c("q1_share", "q2_share", "q3_share")]))),
  all(!is.na(unlist(ref_mixed_tbl[shown_rows, inner_ci_cols]))),
  all(is.na(unlist(ref_mixed_tbl[shown_rows,
                                 setdiff(mixed_ci_cols, inner_ci_cols)]))),
  all(is.na(unlist(ref_mixed_tbl[n, mixed_q_cols]))),
  # Scenario 3: the quartile-less reference shows no quartile of either
  # family on any row, the quartile columns of the reference edition
  # standing empty.
  nrow(ref_none_tbl) == 9L,
  length(q_columns(ref_none_tbl)) > 0L,
  all(is.na(unlist(ref_none_tbl[q_columns(ref_none_tbl)]))),
  # Scenarios 4 and 5: the join with a reference carries both sides by
  # suffix and keeps the mixed state, the reference's inner limits among
  # it; the join without one carries no reference side.
  identical(bnch_with$dataset_names, c("own", "ref")),
  all(c("n_patients_own", "pooled_share_ref") %in% names(bnch_tbl)),
  !is.na(bnch_tbl$q1_share_ref[bnch_tbl$pro_cat == hernia]),
  !is.na(bnch_tbl$q1_share_ref[bnch_tbl$pro_cat == "overall"]),
  all(!is.na(unlist(bnch_tbl[bnch_tbl$pro_cat %in% c("overall", hernia),
                             paste0(inner_ci_cols, "_ref")]))),
  is.na(bnch_tbl$q1_share_ref[bnch_tbl$pro_cat == neuro]),
  identical(bnch_without$dataset_names, "own"),
  !any(grepl("_ref$", names(bnch_without$surgery_rate_table))))

fixtures <- list(
  department = list(
    operations_in_some_groups = own_ds),
  reference = list(
    mixed_quartiles = ref_mixed_ds,
    no_quartiles = ref_none_ds),
  benchmark = list(
    with_reference = bnch_with,
    without_reference = bnch_without))

out_path <- file.path(test_dir, "fixtures", "surgery-tables.rds")
saveRDS(fixtures, out_path, version = 2L)
cat("Wrote", out_path, "\n")
