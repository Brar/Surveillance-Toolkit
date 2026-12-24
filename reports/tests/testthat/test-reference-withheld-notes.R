# What the Reference Report says about the rows, columns, figures, tables, and
# case-mix figures that its own dataset withholds. The marks are the engine's,
# set by its `withhold_cells()` on the stored reference
# (`withheld_marked_reference()`).

row_note <- "This report withholds this row."
column_note <- "This report withholds this column."
figure_note <- "This report withholds this figure."
table_note <- paste("This report withholds this table, so that no",
                    "department's figures can be worked out from it.")

rates <- c("N", "Pooled", "Q₁", "Q₂", "Q₃")

# Each table with one of its rows, by the keys the engine names it with, and
# the printed columns of that row's figures. The exposed patients and their
# mean days are two rows of the dataset and one of the table.
noted_tables <- list(
  list(label = "tbl-incidence-density-rates",
       slot = "incidence_density_rate_table",
       keys = c(inf = "hap"), columns = rates),
  list(label = "tbl-device-associated-incidence-density-rates",
       slot = "dev_ass_incidence_density_rate_table",
       keys = c(dev = "vs"), columns = rates),
  list(label = "tbl-risk-density-rates", slot = "usage_density_rate_table",
       keys = c(factor = "human_milk"), columns = rates),
  list(label = "tbl-secondary-bsi-rates", slot = "secondary_bsi_rate_table",
       keys = c(event_type_key = "hap"), columns = c(rates, "Followed up")),
  list(label = "tbl-infectious-agent-detection-rate",
       slot = "infectious_agent_detection_rate_per_inf_type_table",
       keys = c(inf = "hap"), columns = c(rates, "Tested")),
  list(label = "tbl-agent-per-infection-rate",
       slot = "infectious_agent_detection_rate_per_agent_table",
       keys = c(node_id = "gram_reaction|negative"),
       columns = c(rates, "Primary sepsis/BSI", "Pneumonia",
                   "Necrotizing enterocolitis", "SSI")),
  list(label = "tbl-patients-exposed", slot = "patients_exposed_table",
       keys = c(factor = "ab", measure = "patients_exposed"),
       columns = c("count_exp", "pooled_exp", "q1_exp", "q2_exp", "q3_exp")),
  list(label = "tbl-patients-exposed", slot = "patients_exposed_table",
       keys = c(factor = "ab", measure = "mean_days"),
       columns = c("count_days", "pooled_days", "q1_days", "q2_days",
                   "q3_days")))

reference_table <- function(case, marks, ci = "all") {
  render_case("Reference-Report", ci, "reference_data",
              withheld_marked_reference(withheld_base(), marks), case$label)
}

# The number of the printed row that a case names.
printed_row <- function(case) {
  stored <- withheld_base()$ref[[case$slot]]
  key <- names(case$keys)[[1]]
  which(unique(as.character(stored[[key]])) == case$keys[[1]])
}

notes_of <- function(tbl) {
  unlist(tbl$`_footnotes`$footnotes)
}

test_that("a withheld row is noted on each of its figures and on no other", {
  for (case in noted_tables) {
    info <- paste(case$label, paste(case$keys, collapse = " "))
    row <- printed_row(case)
    expect_length(row, 1L)
    tbl <- reference_table(case, list(
      list(table = case$slot, keys = case$keys)))
    for (column in case$columns) {
      fn <- cell_footnotes(tbl, column)
      expect_identical(names(fn)[fn == row_note], as.character(row),
                       info = paste(info, column))
      # No note on the data stands beside it, whose figure is gone.
      expect_identical(unname(fn[names(fn) == row]), row_note, info = info)
    }
    expect_identical(sum(notes_of(tbl) == row_note), length(case$columns),
                     info = info)
    expect_false(any(notes_of(tbl) %in% c(column_note, figure_note)),
                 info = info)
  }
})

test_that("a withheld figure is noted at its own cell", {
  for (case in noted_tables) {
    info <- paste(case$label, paste(case$keys, collapse = " "))
    pooled <- grep("^[Pp]ooled", case$columns, value = TRUE)
    tbl <- reference_table(case, list(
      list(table = case$slot, part = "pooled", keys = case$keys)))
    fn <- cell_footnotes(tbl, pooled)
    expect_identical(names(fn)[fn == figure_note],
                     as.character(printed_row(case)), info = info)
    expect_identical(sum(notes_of(tbl) == figure_note), 1L, info = info)
    expect_false(any(notes_of(tbl) %in% c(column_note, row_note)), info = info)
  }
})

test_that("a withheld column is noted at its label", {
  for (case in noted_tables[!duplicated(vapply(noted_tables, `[[`, "", "slot"))]) {
    tbl <- reference_table(case, list(list(table = case$slot, part = "n")))
    count <- if (case$slot == "patients_exposed_table")
      c("count_exp", "count_days") else "N"
    fn <- column_footnotes(tbl)
    expect_setequal(names(fn)[fn == column_note], count)
    expect_false(any(notes_of(tbl) %in% c(row_note, figure_note)),
                 info = case$label)
  }
})

test_that("a withheld interval is noted only where the table prints intervals", {
  case <- noted_tables[[1]]
  marks <- list(list(table = case$slot, part = "ci_upper", keys = case$keys))
  fn <- cell_footnotes(reference_table(case, marks), "Pooled")
  expect_true(figure_note %in% fn)
  expect_false(figure_note %in%
                 notes_of(reference_table(case, marks, ci = "none")))
})

test_that("a dataset that withholds nothing gives no table such a note", {
  for (case in noted_tables) {
    tbl <- reference_table(case, list())
    expect_false(any(c(row_note, column_note, figure_note) %in%
                       notes_of(tbl)), info = case$label)
  }
})

test_that("a table of which every row is withheld gives way to a sentence", {
  for (case in noted_tables) {
    expect_output(
      expect_null(reference_table(case, list(list(table = case$slot)))),
      table_note, fixed = TRUE)
  }
  # Marks over each row, which is how a class withholds its exposures.
  usage <- withheld_base()$ref$usage_density_rate_table
  marks <- lapply(as.character(usage$factor), function(factor) {
    list(table = "usage_density_rate_table", keys = c(factor = factor))
  })
  exposures <- noted_tables[[3]]
  expect_output(expect_null(reference_table(exposures, marks)), table_note,
                fixed = TRUE)
  # With one row left, the table stands.
  tbl <- reference_table(exposures, marks[-1])
  expect_s3_class(tbl, "gt_tbl")
  expect_identical(sum(notes_of(tbl) == row_note),
                   length(rates) * (nrow(usage) - 1L))
})

test_that("an empty table is withheld only where the dataset says so", {
  rows <- withheld_base()$ref$abr_infection_rate_table
  removal <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                 "abr_infection_rate_table",
                                 part = "row_removed")
  empty <- list(abr_infection_rate_table = rows[0, ])
  expect_false(withheld_table_whole(empty, "abr_infection_rate_table"))
  empty$withheld <- removal
  expect_true(withheld_table_whole(empty, "abr_infection_rate_table"))
  expect_false(withheld_table_whole(empty, "resistance_test_rate_table"))
  # A removal recorded under the keys of its row says the same.
  empty$withheld <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "abr_infection_rate_table",
    part = "row_removed",
    keys = c(abr = "mrsa", node_id = "total", group = "Total"))
  expect_true(withheld_table_whole(empty, "abr_infection_rate_table"))
  # The same record beside standing rows says that others left the table.
  standing <- list(abr_infection_rate_table = rows, withheld = removal)
  expect_false(withheld_table_whole(
    standing, "abr_infection_rate_table",
    lapply(rows[c("abr", "node_id", "group")], as.character)))
})

test_that("the report whose surgical site infection rate is withheld says so wherever it takes figures along", {
  # The calculation withholds the rows beneath the overall one with it.
  ssi_row <- function(row_kind, level) {
    list(table = "ssi_rate_table",
         keys = c(row_kind = row_kind, level = level, parent_group = NA))
  }
  dataset <- withheld_marked_reference(withheld_base(), c(
    lapply(c("superficial_incisional", "deep_incisional", "organ_space"),
           \(depth) ssi_row("depth", depth)),
    list(ssi_row("overall", NA))))
  report <- knit_reference_report(dataset, preset = "full")
  expect_null(report$message)
  text <- collapse_ws(report$text)
  # The tables of the resistance and of the surgical site infections.
  expect_identical(lengths(regmatches(text, gregexpr(table_note, text,
                                                     fixed = TRUE))), 4L)
  expect_identical(
    intersect(c("tbl-abr-infection-rate", "tbl-organism-resistance-rate",
                "tbl-resistance-test-rate", "tbl-ssi-rate-per-100-procedures"),
              knitted_tables(report)),
    character(0))
  expect_no_match(text, "An empty table indicates", fixed = TRUE)
  expect_no_match(text, "Resistance testing completeness is reported",
                  fixed = TRUE)
  expect_match(text, paste(
    "In total, no figures are given, because this report withholds the",
    "counts of infectious agents, so that no department's figures can be",
    "worked out from them."), fixed = TRUE)
  expect_no_match(text, "incomplete or inconsistent", fixed = TRUE)

  # Nothing of it stands in the report of the same dataset unmarked.
  report <- knit_reference_report(withheld_base()$ref, preset = "full")
  text <- collapse_ws(report$text)
  expect_no_match(text, "This report withholds", fixed = TRUE)
  expect_match(text, "An empty table indicates", fixed = TRUE)
  expect_match(text, "Resistance testing completeness is reported",
               fixed = TRUE)
})

test_that("a report whose every infectious agent leaves with the surgical site infections says so", {
  # Where these infections alone have an infectious agent, the calculation
  # takes every row out of the table of the agents, the Total with them.
  base <- withheld_base()
  for (slot in c("infectious_agent_detection_rate_per_agent_table",
                 "infectious_agent_detection_rate_per_agent_ontology_table")) {
    base$ref[[slot]][c("n_bsi", "n_hap", "n_nec")] <- 0L
  }
  dataset <- withheld_marked_reference(base, list(list(
    table = "ssi_rate_table",
    keys = c(row_kind = "overall", level = NA, parent_group = NA))))
  slot <- "infectious_agent_detection_rate_per_agent_table"
  expect_identical(nrow(dataset[[slot]]), 0L)
  report <- knit_reference_report(dataset, preset = "full")
  expect_null(report$message)
  expect_false("tbl-agent-per-infection-rate" %in% knitted_tables(report))
  expect_match(collapse_ws(report$text), paste(
    "In total, no figures are given, because this report withholds the",
    "counts of infectious agents"), fixed = TRUE)
})

test_that("the text points to no table without figures and to no median that none prints", {
  pointer <- "enterocolitis, as well as the composite endpoint 'severe infection',"
  devices <- "Device-associated infections can be found in"
  guidance <- "the departmental median (Q₂) is generally more representative"
  text_of <- function(dataset) {
    report <- knit_reference_report(dataset, preset = "class-range-edition")
    expect_null(report$message)
    collapse_ws(report$text)
  }
  dataset <- withheld_marked_reference(withheld_base(), list())
  dataset[class_edition_missing_tables] <- list(NULL)
  text <- text_of(dataset)
  expect_match(text, pointer, fixed = TRUE)
  expect_match(text, devices, fixed = TRUE)
  expect_match(text, guidance, fixed = TRUE)
  # A reference of fewer than 15 departments has no quartile in any row.
  few <- dataset
  for (slot in c("incidence_density_rate_table",
                 "dev_ass_incidence_density_rate_table")) {
    few[[slot]][paste0("q", 1:3)] <- NA_real_
  }
  text <- text_of(few)
  expect_match(text, pointer, fixed = TRUE)
  expect_no_match(text, guidance, fixed = TRUE)
  withheld <- withheld_marked_reference(
    withheld_base(), list(list(table = "incidence_density_rate_table")))
  withheld[class_edition_missing_tables] <- list(NULL)
  text <- text_of(withheld)
  expect_no_match(text, pointer, fixed = TRUE)
  expect_match(text, devices, fixed = TRUE)
})

test_that("a class that withholds its patients prints neither figure nor table of them", {
  marks <- c(
    lapply(c("n_patients", "n_enrollments", "n_patient_days",
             "birth_weight_figure", "gestational_age_figure",
             "incidence_density_rate_table", "patients_exposed_table",
             "usage_density_rate_table"), function(table) list(table = table)),
    list(list(table = "dev_ass_incidence_density_rate_table",
              keys = c(dev = "niv"))))
  dataset <- withheld_marked_reference(withheld_base(), marks)
  dataset[class_edition_missing_tables] <- list(NULL)
  report <- knit_reference_report(dataset, preset = "class-range-edition")
  expect_null(report$message)
  text <- collapse_ws(report$text)
  for (variable in c("birth weights", "gestational ages")) {
    expect_match(text, paste0(
      "This report withholds the distribution of ", variable,
      ", so that no department's figures can be worked out from it. ",
      "Distribution of ", variable,
      " of the infants included in this report."), fixed = TRUE)
  }
  expect_no_match(text, "Not enough data", fixed = TRUE)
  expect_identical(knitted_tables(report),
                   "tbl-device-associated-incidence-density-rates")
  expect_identical(lengths(regmatches(text, gregexpr(table_note, text,
                                                     fixed = TRUE))), 3L)
})
