# Fixtures in the shape neoipcr's two-measure surgery table returns, as
# neoipcr's `API-DESIGN.md` §4.4 gives it: a `pro_cat` of the
# procedure groups with "overall" first, the three counts, the share of patients
# operated on with its Clopper-Pearson interval, the operations per patient
# operated on with its gamma interval, the §13.1.2 flags per measure, and — for
# the reference edition — the operating departments' quartiles of both measures
# with their order-statistic intervals and the entering-department counts. They
# hold no surveillance data, only row structure, and they are a faithful subset:
# a few rows that together stand the cases the table must render. Each is a
# tibble in that shape.

# The reference table the Reference Report's surgery chunk reads from
# `reference_data$surgery_rate_table`. Rows in the engine's fixed level order —
# overall, then the groups the fixture stands (neurosurgery, cardiac,
# abdominal); the real `get_ref_surgery_rate_table()` returns every group as a
# row in this order. Together they stand every display case: the abdominal row
# stands its measures and quartiles; the neurosurgery row stands its measures
# but shows no quartiles (the display test not met — its interval columns are
# `NA`), and its share stands a design effect that pulls the denominator the
# engine's sparse flag tests under the threshold; the cardiac row stands an
# operation count so small, and without an interval, that the engine flags its
# operations sparse too. The share figures and their intervals print; the
# operations figures print bare, the operations' interval bounds being left out
# of the table. The values are deliberately distinct per measure and per
# quartile, so a swap of the pooled and quartile columns cannot render a value
# the test would still accept.
fixture_surgery_rate_table_ref <- function() {
  tibble::tribble(
    ~pro_cat, ~n_patients, ~n_patients_operated, ~n_operations,
    "overall", 800L, 120L, 240L,
    "neurosurgery", 120L, 8L, 11L,
    "cardiac_great_vessel_surgery", 60L, 2L, 3L,
    "abdominal_surgery", 300L, 70L, 150L) |>
    dplyr::mutate(
      pro_cat = factor(.data$pro_cat, levels = c(
        "overall", "neurosurgery", "cardiac_great_vessel_surgery",
        "non_cardiac_thoracic_surgery", "abdominal_surgery",
        "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
        "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery")),
      pooled_share = c(15.0, 6.7, 3.3, 23.3),
      ci_lower_share = c(12.6, 2.9, 0.4, 18.7),
      ci_upper_share = c(17.7, 13.5, 11.5, 28.5),
      pooled_operations = c(2.0, 1.4, 1.5, 2.1),
      ci_lower_operations = c(1.75, 0.70, 0.31, 1.78),
      ci_upper_operations = c(2.29, 2.54, 4.37, 2.47),
      no_interval_share = c(FALSE, FALSE, FALSE, FALSE),
      no_interval_operations = c(FALSE, FALSE, TRUE, FALSE),
      effective_value_share = c(800, 12.5, 60, 300),
      effective_value_operations = c(240, 11, 2, 150),
      ci_df_share = c(NA_real_, 5, NA_real_, NA_real_),
      ci_df_operations = c(12, 5, NA_real_, 9),
      sparse_data_share = c(FALSE, TRUE, FALSE, FALSE),
      sparse_data_operations = c(FALSE, TRUE, TRUE, FALSE),
      df_low_share = c(FALSE, FALSE, FALSE, FALSE),
      df_low_operations = c(FALSE, TRUE, FALSE, FALSE),
      few_patients_share = c(FALSE, FALSE, FALSE, FALSE),
      few_patients_operations = c(FALSE, FALSE, FALSE, FALSE),
      n_contributing_patients_share = c(NA_integer_, NA_integer_,
                                        NA_integer_, NA_integer_),
      n_contributing_patients_operations = c(NA_integer_, NA_integer_,
                                             NA_integer_, NA_integer_),
      # Distinct share quartiles and intervals, so a pooled/quartile column
      # swap moves a visibly different figure.
      q1_share = c(10.0, NA_real_, NA_real_, 20.0),
      q2_share = c(15.5, NA_real_, NA_real_, 25.0),
      q3_share = c(22.0, NA_real_, NA_real_, 33.0),
      q1_ci_lower_share = c(9.0, NA_real_, NA_real_, 18.0),
      q1_ci_upper_share = c(12.0, NA_real_, NA_real_, 23.0),
      q2_ci_lower_share = c(13.0, NA_real_, NA_real_, 22.0),
      q2_ci_upper_share = c(17.0, NA_real_, NA_real_, 28.0),
      q3_ci_lower_share = c(19.0, NA_real_, NA_real_, 28.0),
      q3_ci_upper_share = c(26.0, NA_real_, NA_real_, 40.0),
      q1_ci_lower_open_share = c(FALSE, FALSE, FALSE, FALSE),
      q1_ci_upper_open_share = c(FALSE, FALSE, FALSE, FALSE),
      q2_ci_lower_open_share = c(FALSE, FALSE, FALSE, FALSE),
      q2_ci_upper_open_share = c(FALSE, FALSE, FALSE, FALSE),
      q3_ci_lower_open_share = c(FALSE, FALSE, FALSE, FALSE),
      q3_ci_upper_open_share = c(FALSE, FALSE, FALSE, FALSE),
      q1_zero_note_share = c(FALSE, FALSE, FALSE, FALSE),
      q1_ci_lower_open_operations = c(FALSE, FALSE, FALSE, FALSE),
      q1_ci_upper_open_operations = c(FALSE, FALSE, FALSE, FALSE),
      q2_ci_lower_open_operations = c(FALSE, FALSE, FALSE, FALSE),
      q2_ci_upper_open_operations = c(FALSE, FALSE, FALSE, FALSE),
      q3_ci_lower_open_operations = c(FALSE, FALSE, FALSE, FALSE),
      q3_ci_upper_open_operations = c(FALSE, FALSE, FALSE, FALSE),
      q1_zero_note_operations = c(FALSE, FALSE, FALSE, FALSE),
      # The share's and the operations' department counts differ, so the
      # contributors' figure cannot be read off the wrong column unnoticed.
      # The share's count stands equal in every row, as the engine stores it:
      # its entry rule reads the department's patients in the period, which
      # is the same in every row.
      quartile_departments_share = rep(12L, 4L),
      entering_departments_share = c(15L, NA_integer_, NA_integer_, 8L),
      zero_departments_share = c(0L, NA_integer_, NA_integer_, 0L),
      q1_operations = c(1.5, NA_real_, NA_real_, 1.8),
      q2_operations = c(2.3, NA_real_, NA_real_, 2.4),
      q3_operations = c(2.6, NA_real_, NA_real_, 2.9),
      q1_ci_lower_operations = c(1.3, NA_real_, NA_real_, 1.5),
      q1_ci_upper_operations = c(1.7, NA_real_, NA_real_, 2.1),
      q2_ci_lower_operations = c(2.0, NA_real_, NA_real_, 2.1),
      q2_ci_upper_operations = c(2.7, NA_real_, NA_real_, 2.8),
      q3_ci_lower_operations = c(2.2, NA_real_, NA_real_, 2.4),
      q3_ci_upper_operations = c(3.1, NA_real_, NA_real_, 3.5),
      quartile_departments_operations = c(9L, 0L, 0L, 8L),
      entering_departments_operations = c(11L, NA_integer_, NA_integer_, 8L),
      zero_departments_operations = c(2L, NA_integer_, NA_integer_, 0L))
}

# The joined benchmark table the Partner Report's surgery chunk reads from
# `benchmark_data$surgery_rate_table`: `get_benchmark_data()` appends each
# dataset's name to every column, so the department's own edition of the
# two-measure surgery table carries the `_own` suffix and the reference's,
# quartiles included, the `_ref` suffix. Six rows in the engine's fixed level
# order stand the Partner display cases: the overall row between both
# measures' quartiles; neurosurgery below the reference's operations quartile
# with its own operations count under the sparse threshold; the cardiac row's
# design effect pulling the share denominator the flag tests under that
# threshold, its measures otherwise in range; the abdominal row in range on
# both measures; the hernia-repair row above the reference's share quartile;
# and the head-and-neck row over no patients, its own figures absent where the
# reference's stand — where the engine's flags test no effective value either.
# The department's figures are distinct from the
# reference's per measure and quartile, so no column swap renders a figure the
# tests would still accept.
fixture_surgery_rate_table_partner_benchmark <- function() {
  surgery_levels <- c(
    "overall", "neurosurgery", "cardiac_great_vessel_surgery",
    "non_cardiac_thoracic_surgery", "abdominal_surgery",
    "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
    "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery")
  own <- tibble::tribble(
    ~pro_cat, ~n_patients, ~n_patients_operated, ~n_operations,
    "overall", 500L, 60L, 120L,
    "neurosurgery", 80L, 6L, 6L,
    "cardiac_great_vessel_surgery", 40L, 5L, 9L,
    "abdominal_surgery", 200L, 48L, 100L,
    "inguinal_umbilical_hernia_repair", 150L, 61L, 80L,
    "head_neck_upper_airway_surgery", 0L, 0L, 0L) |>
    dplyr::mutate(
      pro_cat = factor(.data$pro_cat, levels = surgery_levels),
      pooled_share = c(12.0, 7.5, 12.5, 24.0, 40.7, NA_real_),
      ci_lower_share = c(10.4, 3.1, 5.2, 18.4, 32.5, NA_real_),
      ci_upper_share = c(13.8, 16.2, 25.4, 30.3, 49.3, NA_real_),
      pooled_operations = c(2.0, 1.0, 1.8, 2.1, 1.3, NA_real_),
      ci_lower_operations = c(1.75, 0.45, 0.90, 1.72, 1.05, NA_real_),
      ci_upper_operations = c(2.28, 2.20, 3.60, 2.53, 1.63, NA_real_),
      no_interval_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      no_interval_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      effective_value_share = c(500, 80, 8, 200, 150, 0),
      effective_value_operations = c(120, 6, 9, 100, 80, NA_real_),
      ci_df_share = c(NA_real_, NA_real_, 5, NA_real_, NA_real_, NA_real_),
      ci_df_operations = c(12, 5, 6, 9, 7, NA_real_),
      sparse_data_share = c(FALSE, FALSE, TRUE, FALSE, FALSE, TRUE),
      sparse_data_operations = c(FALSE, TRUE, TRUE, FALSE, FALSE, TRUE),
      df_low_share = c(FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
      df_low_operations = c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE),
      few_patients_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      few_patients_operations = c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE),
      n_contributing_patients_share = c(500L, 80L, 40L, 200L, 150L, 0L),
      n_contributing_patients_operations = c(60L, 6L, 5L, 48L, 61L, 0L))
  ref <- tibble::tribble(
    ~pro_cat, ~n_patients, ~n_patients_operated, ~n_operations,
    "overall", 5200L, 640L, 1300L,
    "neurosurgery", 820L, 95L, 180L,
    "cardiac_great_vessel_surgery", 410L, 55L, 110L,
    "abdominal_surgery", 2100L, 500L, 1050L,
    "inguinal_umbilical_hernia_repair", 1600L, 420L, 600L,
    "head_neck_upper_airway_surgery", 300L, 40L, 70L) |>
    dplyr::mutate(
      pro_cat = factor(.data$pro_cat, levels = surgery_levels),
      pooled_share = c(13.0, 9.0, 12.0, 25.0, 28.0, 12.0),
      ci_lower_share = c(12.0, 8.0, 10.5, 23.5, 26.0, 10.5),
      ci_upper_share = c(14.0, 10.2, 13.8, 26.6, 30.2, 13.8),
      pooled_operations = c(2.2, 1.8, 2.0, 2.3, 1.5, 1.6),
      ci_lower_operations = c(1.95, 1.55, 1.70, 2.05, 1.30, 1.40),
      ci_upper_operations = c(2.51, 2.10, 2.35, 2.62, 1.75, 1.88),
      no_interval_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      no_interval_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      effective_value_share = c(5200, 820, 410, 2100, 1600, 300),
      effective_value_operations = c(1300, 180, 110, 1050, 600, 70),
      ci_df_share = rep(NA_real_, 6),
      ci_df_operations = c(24, 10, 8, 15, 12, 5),
      sparse_data_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      sparse_data_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      df_low_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      df_low_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      few_patients_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      few_patients_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      n_contributing_patients_share = rep(NA_integer_, 6),
      n_contributing_patients_operations = rep(NA_integer_, 6),
      q1_share = c(10.0, 5.0, 10.0, 20.0, 18.0, 8.0),
      q2_share = c(15.5, 9.0, 12.5, 25.0, 25.0, 12.0),
      q3_share = c(22.0, 15.0, 15.0, 33.0, 35.0, 18.0),
      q1_ci_lower_share = c(9.0, 4.0, 9.0, 18.0, 16.0, 7.0),
      q1_ci_upper_share = c(12.0, 6.5, 11.5, 23.0, 21.0, 9.5),
      q2_ci_lower_share = c(13.0, 7.0, 11.0, 22.0, 22.0, 10.0),
      q2_ci_upper_share = c(17.0, 11.0, 14.0, 28.0, 28.0, 14.0),
      q3_ci_lower_share = c(19.0, 12.0, 13.0, 28.0, 30.0, 15.0),
      q3_ci_upper_share = c(26.0, 18.0, 17.5, 40.0, 42.0, 21.0),
      q1_ci_lower_open_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q1_ci_upper_open_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q2_ci_lower_open_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q2_ci_upper_open_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q3_ci_lower_open_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q3_ci_upper_open_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q1_zero_note_share = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q1_operations = c(1.5, 1.3, 1.5, 1.8, 1.0, 1.2),
      q2_operations = c(2.3, 1.9, 2.0, 2.4, 1.4, 1.7),
      q3_operations = c(2.6, 2.4, 2.5, 2.9, 1.8, 2.2),
      q1_ci_lower_operations = c(1.3, 1.1, 1.3, 1.6, 0.8, 1.0),
      q1_ci_upper_operations = c(1.7, 1.6, 1.8, 2.1, 1.3, 1.5),
      q2_ci_lower_operations = c(2.0, 1.6, 1.7, 2.1, 1.2, 1.4),
      q2_ci_upper_operations = c(2.7, 2.3, 2.4, 2.8, 1.7, 2.1),
      q3_ci_lower_operations = c(2.2, 2.0, 2.2, 2.4, 1.5, 1.9),
      q3_ci_upper_operations = c(3.1, 2.9, 3.0, 3.5, 2.4, 2.8),
      q1_ci_lower_open_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q1_ci_upper_open_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q2_ci_lower_open_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q2_ci_upper_open_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q3_ci_lower_open_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q3_ci_upper_open_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      q1_zero_note_operations = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
      quartile_departments_share = rep(45L, 6L),
      entering_departments_share = c(48L, 14L, 7L, 9L, 12L, 8L),
      zero_departments_share = c(2L, 0L, 0L, 1L, 0L, 0L),
      quartile_departments_operations = c(38L, 10L, 5L, 8L, 9L, 6L),
      entering_departments_operations = c(44L, 13L, 7L, 9L, 11L, 8L),
      zero_departments_operations = c(4L, 1L, 0L, 1L, 0L, 1L))
  # The join's name rule: every column of each edition but the key carries the
  # edition's suffix.
  dplyr::bind_cols(
    own |>
      dplyr::rename_with(~ paste0(.x, "_own"), -dplyr::all_of("pro_cat")),
    ref |>
      dplyr::select(-dplyr::all_of("pro_cat")) |>
      dplyr::rename_with(~ paste0(.x, "_ref")))
}
