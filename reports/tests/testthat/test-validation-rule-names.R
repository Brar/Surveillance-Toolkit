# The table of the records that the validation rules flagged names each rule and
# gives its number in parentheses. These tests hold the names against the rules
# of the neoipcr that the reports are tested with, so that no rule comes without
# one, and say what a rule without a name prints, which only a dataset of a
# later neoipcr can hold.
#
#   Rscript reports/tests/run-report-tests.R

test_that("every validation rule has a name of its own, and no other number has one", {
  for (report in c("Partner-Report", "Reference-Report")) {
    local((function() {
      install_render_setup(report, "none")
      names <- sR$`tbl-validation-summary`$rule_names
      expect_setequal(as.integer(names(names)), neoipcr::validation_rule_ids())
      expect_identical(anyDuplicated(tolower(unlist(names))), 0L)
      expect_true(all(nzchar(trimws(unlist(names)))))
    })())
  }
})

test_that("the table names each rule with its number, and one it does not know by its number", {
  unknown <- max(neoipcr::validation_rule_ids()) + 1L
  summary <- tibble::tibble(
    rule_id = c(49L, unknown, 3L, NA, NA, NA),
    record_kind = factor(c("events", "events", "enrollments",
                           "patients", "enrollments", "events")),
    n_removed = c(9L, 1L, 2L, 3L, 2L, 10L), n_exempted = 0L, n_warned = 0L)
  local((function() {
    install_render_setup("Reference-Report", "none")
    tbl <- format_validation_summary_table(list(summary), sR)
    # The number never stands on a line by itself, so the space before it does
    # not break.
    expect_identical(
      tbl$`_data`$label[1:3],
      c("Two different admission dates\u00a0(3)",
        "Infection repeated within 14 days\u00a0(49)",
        paste0("Rule\u00a0", unknown)))
  })())
})
