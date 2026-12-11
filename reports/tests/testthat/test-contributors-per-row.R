# The per-row contributors' statement beneath a pooled table: each printed
# row's own departments and patients from the table_contributors slot, in one
# clause per row joined in the table's print order; a row whose patients stand
# withheld carries its departments only; a row the slot carries no entry for,
# an unlabelled row, and a row with no department count stand no clause; and a
# slot holding only the whole-table entry prints nothing.
# The builder is contributors_per_row_statement(); its call site, driven
# through contributors_per_row_note(), reads the slot the dataset carries.
# These cases drive the builder over the English strings directly, so they
# need no render and no neoipcr: they read what a render reads, the shared
# helpers and get_string_resources() over a report directory. The helpers reach
# the string resources by name, so the setup leaves them where a render would
# leave them, in the global environment, and removes exactly what it added.

# Runs one case over the English resources: the helpers and the string
# resources stand in the global environment the way install_render_setup's
# `<<-` leaves them, since get_string_resources() and format_integer() read sR
# by name. Like render_case, it records the global names present on entry and
# removes every one the case added when it ends, so a case leaves no sR for the
# next to read by mistake, and restores the working directory whether the case
# finishes or an assertion throws.
with_english_resources <- function(expr) {
  before <- ls(globalenv())
  old <- setwd(report_path("Reference-Report"))
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
    setwd(old)
  })
  source("../common/helpers.R")
  assign("localeObj", list(language = "en"), envir = globalenv())
  assign("sR", get_string_resources(localeObj), envir = globalenv())
  force(expr)
}

test_that("the per-row statement names each printed row its own counts", {
  with_english_resources({
    cS <- sR$contributors
    contrib <- data.frame(
      table = rep("usage_density_rate_table", 4L),
      abr = rep(NA_character_, 4L),
      row = c("bsi", "hap", "ssi", NA_character_),
      n_departments = c(9L, 7L, 4L, NA_integer_),
      n_patients = c(247L, 198L, 5L, 1200L),
      stringsAsFactors = FALSE)
    ids <- c("bsi", "hap", "ssi")
    labs <- c("Sepsis/BSI", "Pneumonia/HAP", "Surgical site infection")

    # Literal pins for the lead and both clause texts, so wording drift in a
    # template cannot pass on both sides of a recomposed expectation.
    expect_identical(
      as.character(interpolate_translation(cS$perRow, rows = "X")),
      "Pooled, per row: X.")
    expect_identical(
      as.character(interpolate_translation(
        cS$clauseRow, row = "R", departments = "9", patients = "247")),
      "R, 9 departments, 247 patients")
    expect_identical(
      as.character(interpolate_translation(
        cS$clauseRowDepartments, row = "R", departments = "7")),
      "R, 7 departments")

    # Every row present: three clauses joined by the semicolon separator,
    # each naming its row, in the order the ids stand.
    expect_identical(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = ids, row_labels = labs),
      interpolate_translation(
        cS$perRow,
        rows = paste(
          c(interpolate_translation(cS$clauseRow, row = labs[1],
                                    departments = "9", patients = "247"),
            interpolate_translation(cS$clauseRow, row = labs[2],
                                    departments = "7", patients = "198"),
            interpolate_translation(cS$clauseRow, row = labs[3],
                                    departments = "4", patients = "5")),
          collapse = cS$separatorClauses)))

    # A withheld row prints its departments only; the rest keep both counts.
    expect_identical(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = ids, row_labels = labs,
                                     withheld = c(FALSE, TRUE, FALSE)),
      interpolate_translation(
        cS$perRow,
        rows = paste(
          c(interpolate_translation(cS$clauseRow, row = labs[1],
                                    departments = "9", patients = "247"),
            interpolate_translation(cS$clauseRowDepartments, row = labs[2],
                                    departments = "7"),
            interpolate_translation(cS$clauseRow, row = labs[3],
                                    departments = "4", patients = "5")),
          collapse = cS$separatorClauses)))

    # A row the slot carries no entry for (no "neonatal" row here) stands no
    # clause; the rows with entries still print, in their order.
    expect_identical(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = c("neonatal", "hap"),
                                     row_labels = c("NEC", "Pneumonia/HAP")),
      interpolate_translation(
        cS$perRow,
        rows = interpolate_translation(cS$clauseRow, row = "Pneumonia/HAP",
                                       departments = "7", patients = "198")))

    # A row whose label the wiring left unresolved stands no clause, even
    # though its entry is present; its labelled sibling still prints.
    expect_identical(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = c("bsi", "hap"),
                                     row_labels = c(NA_character_,
                                                    "Pneumonia/HAP")),
      interpolate_translation(
        cS$perRow,
        rows = interpolate_translation(cS$clauseRow, row = "Pneumonia/HAP",
                                       departments = "7", patients = "198")))

    # A row whose entry carries no department count to state stands no clause.
    no_dep <- data.frame(
      table = "usage_density_rate_table", abr = NA_character_, row = "bsi",
      n_departments = NA_integer_, n_patients = 247L, stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(no_dep, "usage_density_rate_table", sR,
                                     row_ids = "bsi", row_labels = "Sepsis/BSI"),
      character(0))

    # A slot holding only the whole-table entry (its row is NA) answers nothing,
    # however the printed row is named: the whole-table entry prints nowhere.
    whole_only <- data.frame(
      table = "usage_density_rate_table", abr = NA_character_,
      row = NA_character_, n_departments = 6L, n_patients = 210L,
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(whole_only, "usage_density_rate_table", sR,
                                     row_ids = "Total", row_labels = "Total"),
      character(0))

    # No contributors at all (a dataset saved before they arrived).
    expect_identical(
      contributors_per_row_statement(NULL, "usage_density_rate_table", sR,
                                     row_ids = ids, row_labels = labs),
      character(0))
  })
})

test_that("the per-row clause takes the singular of a count that is one", {
  with_english_resources({
    cS <- sR$contributors
    contrib <- data.frame(
      table = rep("resistance_test_rate_table", 3L),
      abr = c("3gcr", "3gcr", "car"),
      row = c("Total", "node_a", "node_b"),
      n_departments = c(1L, 1L, 5L),
      n_patients = c(1L, 30L, 40L),
      stringsAsFactors = FALSE)

    # "Total" prints like any other row; here its counts are both one.
    expect_identical(
      contributors_per_row_statement(contrib, "resistance_test_rate_table", sR,
                                     row_ids = "Total", row_labels = "Total",
                                     abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRow_departments_one_patients_one, row = "Total",
          departments = "1", patients = "1")))

    # One department, many patients takes the departments-only singular of
    # the both-count clause.
    expect_identical(
      contributors_per_row_statement(contrib, "resistance_test_rate_table", sR,
                                     row_ids = "node_a",
                                     row_labels = "Node A", abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRow_departments_one, row = "Node A",
          departments = "1", patients = "30")))

    # The same row id under two categories carries its own counts: the abr
    # beside the row id selects the entry, so the two categories do not merge.
    collide <- data.frame(
      table = rep("resistance_test_rate_table", 2L),
      abr = c("3gcr", "car"),
      row = c("node", "node"),
      n_departments = c(3L, 5L),
      n_patients = c(12L, 40L),
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(collide, "resistance_test_rate_table", sR,
                                     row_ids = "node", row_labels = "Node",
                                     abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(cS$clauseRow, row = "Node",
                                       departments = "3", patients = "12")))
    expect_identical(
      contributors_per_row_statement(collide, "resistance_test_rate_table", sR,
                                     row_ids = "node", row_labels = "Node",
                                     abr = "car"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(cS$clauseRow, row = "Node",
                                       departments = "5", patients = "40")))

    # A withheld row whose departments stand one takes the departments-only
    # singular.
    one_dep <- data.frame(
      table = "incidence_density_rate_table", abr = NA_character_,
      row = "bsi", n_departments = 1L, n_patients = 50L,
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(one_dep, "incidence_density_rate_table",
                                     sR, row_ids = "bsi", row_labels = "BSI",
                                     withheld = TRUE),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRowDepartments_departments_one, row = "BSI",
          departments = "1")))
  })
})
