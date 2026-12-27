# The English tables print their figures at the string resource's group mark
# from five digits and no mark at four, as the text formats them; gt's
# locale path would replace that with the locale's own marks and group even
# four digits. The merged interval takes the mark and the threshold of the
# figure beside it, in every language: where a real locale stands, gt
# ignores what the reports pass and the locale decides both.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the Partner tables these tests read")
}

thin_mark <- "\u202F"

# The device table carries the shape the benchmark join hands the Partner
# Report; its first row's own figures stand large enough to cross the
# grouping's border, the second's print bare under the stored no-interval
# flag, and the reference keeps its open upper quartile.
test_that("the Partner device table groups its decimal and its interval at the resource's mark from five digits", {
  n <- 3L
  t <- tibble::tibble(
    dev = c("cvc", "pvc", "inv"),
    n_own = c(300L, 12L, 60L),
    pooled_own = c(50531.3, 9999.5, 2.0),
    ci_lower_own = c(1234.5, NA_real_, 1.4),
    ci_upper_own = c(60000.7, NA_real_, 2.8),
    n_ref = c(900L, 40L, 200L),
    pooled_ref = c(3.5, 1.2, 2.4),
    ci_lower_ref = c(3.0, 0.6, 1.9),
    ci_upper_ref = c(4.1, 2.2, 3.0),
    q1_ref = c(2.8, 0.8, 1.6),
    q2_ref = c(3.4, 1.1, 2.3),
    q3_ref = c(4.2, 1.8, 3.1),
    q1_ci_lower_ref = c(2.2, 0.4, 1.1),
    q1_ci_upper_ref = c(3.3, 1.2, 2.0),
    q2_ci_lower_ref = c(2.8, 0.7, 1.8),
    q2_ci_upper_ref = c(4.0, 1.6, 2.8),
    q3_ci_lower_ref = c(3.5, 1.2, 2.4),
    q3_ci_upper_ref = c(NA_real_, 2.6, 4.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(FALSE, TRUE, FALSE)), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     c(stats::setNames(list(t),
                                        "dev_ass_incidence_density_rate_table"),
                       list(dataset_names = c("own", "ref"),
                            sparse_threshold = 16)),
                     "tbl-device-associated-incidence-density-rates")
  # Five digits take the thin mark and four stand together, in the figure
  # and in each limit of its merged interval alike; gt extracts the cells
  # without footnote marks, so the texts compare as the page prints them.
  expect_identical(body_cells(tbl, header_en$rate)[[1]],
                   paste0("50", thin_mark, "531.3 (1234.5\u201360",
                          thin_mark, "000.7)"))
  expect_identical(body_cells(tbl, header_en$rate)[[2]], "9999.5")
})

test_that("format_ci_number groups by the mark the table passes where no locale stands", {
  install_render_setup("Partner-Report", "all")
  # The English reports give gt no locale in the call or in its option; the
  # limits then take the mark the table passes and the tables' threshold-2
  # grouping: 999.96 rounds to 1000.0, four digits that stand together.
  expect_identical(
    format_ci_number(c(999.96, 1234.5, 9999.5, 12345.6), locale = NULL,
                     sep_mark = thin_mark),
    c("1000.0", "1234.5", "9999.5", paste0("12", thin_mark, "345.6")))
  # Where a locale stands, it decides marks and grouping and gt ignores the
  # passed mark, so the interval keeps the marks of the figure beside it in
  # every language.
  expect_identical(
    format_ci_number(c(2.5, 1234.5), locale = "de", sep_mark = thin_mark),
    c("2,5", "1.234,5"))
})

test_that("the decimal mark stands where the setups hand gt no locale", {
  install_render_setup("Partner-Report", "all")
  # An English setup hands gt no locale, and the dot is what gt prints
  # without one; the reader answers it without consulting the formatter.
  expect_identical(table_decimal_mark(NULL), ".")
})
