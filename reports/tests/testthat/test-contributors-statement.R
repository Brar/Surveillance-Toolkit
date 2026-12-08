# The contributors' statement beneath a pooled table:
# the table's entry of the dataset's table_contributors slot words itself
# through contributors_statement(); a withheld number of patients leaves the
# patients out of the sentence, and an absent slot — a dataset saved before
# the contributors arrived, or a Partner Report benchmarked without a
# reference dataset beside it — leaves the statement out entirely. The
# patients_withheld argument opens the departments-only sentence; the table
# files' call, contributors_note(), answers it unwithheld, as no dataset
# representation marks contributors' patients withheld today.
test_that("the contributors' statement words the table's entry and leaves out what it lacks", {
  contrib <- data.frame(
    table = c("usage_density_rate_table", "abr_infection_rate_table",
              "abr_infection_rate_table"),
    abr = c(NA_character_, "3gcr", NA_character_),
    row = c(NA_character_, "Total", NA_character_),
    n_departments = c(6L, 5L, 7L),
    n_patients = c(210L, 190L, 205L),
    stringsAsFactors = FALSE)
  local((function() {
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    cS <- sR$contributors
    expect_identical(
      contributors_statement(NULL, "usage_density_rate_table", FALSE, sR),
      character(0))
    expect_identical(
      contributors_statement(contrib, "surgery_rate_table", FALSE, sR),
      character(0))
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", FALSE, sR),
      interpolate_translation(cS$pooledPatients,
                              departments = "6", patients = "210"))
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", TRUE, sR),
      interpolate_translation(cS$pooledOnly, departments = "6"))
    days <- list(rule = "days", units = "patient-days", departments = 5L)
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", FALSE, sR,
                             inclusion = days),
      interpolate_translation(
        cS$pooledPatientsQuartiles,
        departments = "6", patients = "210", quartile_departments = "5",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "patient-days")))
    count <- list(rule = "count", units = "infections", departments = 6L)
    expect_identical(
      contributors_statement(contrib, "abr_infection_rate_table", FALSE, sR,
                             abr = "3gcr", row = "Total", inclusion = count),
      interpolate_translation(
        cS$pooledPatientsQuartiles,
        departments = "5", patients = "190", quartile_departments = "6",
        inclusion_rule = interpolate_translation(cS$inclusionCount,
                                                 units = "infections")))
    # A patient count reaching the separator thousands prints with it.
    contrib2 <- contrib
    contrib2$n_patients[1] <- 12345L
    expect_match(
      contributors_statement(contrib2, "usage_density_rate_table", FALSE, sR),
      paste0("12", sR$digit_group_separator, "345"), fixed = TRUE)
  })())
})

# A missing patient count reads as one not to print, the way a withheld one
# does: the sentence never names "NA patients".
test_that("a missing patient count leaves the statement departments-only", {
  contrib <- data.frame(
    table = "usage_density_rate_table",
    abr = NA_character_, row = NA_character_,
    n_departments = 6L, n_patients = NA_integer_,
    stringsAsFactors = FALSE)
  local((function() {
    install_render_setup("Reference-Report", "none")
    cS <- sR$contributors
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", FALSE, sR),
      interpolate_translation(cS$pooledOnly, departments = "6"))
  })())
})

# The table files attach the statement through contributors_note(): a
# dataset without the contributors renders without the line, and an entry
# whose patients stand withheld gives the departments-only form.
test_that("the infectious-agent resistance table carries the reference's contributors", {
  contrib <- data.frame(
    table = "infectious_agent_resistance_rate_table",
    abr = NA_character_, row = NA_character_,
    n_departments = 6L, n_patients = 210L, stringsAsFactors = FALSE)
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  gt_tbl <- render_case("Reference-Report", "none", "reference_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_ref(),
    table_contributors = contrib), label = "tbl-organism-resistance-rate")
  expect_match(notes_of(gt_tbl),
               "Pooled: 6 departments, 210 patients.", fixed = TRUE)
  gt_tbl <- render_case("Reference-Report", "none", "reference_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_ref()),
    label = "tbl-organism-resistance-rate")
  expect_no_match(notes_of(gt_tbl), "Pooled:", fixed = TRUE)
})

# The exposed-patients table pools two measures whose departments differ
# between them, so its statement carries one clause per measure: the share's
# rows enter alike and name their shared count, the mean days' rows differ
# and name every row that carries a count, at nought included, so the blank
# quartiles print their reason. A row whose count is missing stands no name.
test_that("the exposed-patients table gives its contributors one clause per measure", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    pe <- sR$`tbl-patients-exposed`
    expected <- as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures,
      departments = "18", patients = "311",
      clauses = paste0(
        interpolate_translation(
          cS$measureShared, measure = pe$measure_exposed,
          quartile_departments = "5",
          inclusion_rule = interpolate_translation(cS$inclusionCount,
                                                   units = cS$unitsPatients)),
        "; ",
        interpolate_translation(
          cS$measurePerRow, measure = pe$measure_mean_days,
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsExposedPatients),
          counts = paste(paste0(
            c(sR$cvc, sR$pvc, sR$inv, sR$niv,
              sR$`tbl-risk-density-rates`$any_antibiotic,
              sR$human_milk_sc, sR$probiotics_sc, sR$kangaroo_care_sc),
            " ", c(1, 0, 0, 0, 0, 5, 0, 0)),
            collapse = ", ")))))
    contrib <- data.frame(
      table = "patients_exposed_table",
      abr = NA_character_, row = NA_character_,
      n_departments = 18L, n_patients = 311L, stringsAsFactors = FALSE)
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
      patients_exposed_table = fixture_patients_exposed_reference_only(),
      table_contributors = contrib),
      label = "tbl-patients-exposed")
    expect_identical(notes_of(gt_tbl), expected)
  })())
})

# The Partner Report's statement stands beneath its own table but names the
# reference's contributors, read from the reference dataset — never from the
# benchmark join, which carries no contributors of its own.
test_that("the Partner exposed-patients table carries the reference's contributors", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    pe <- sR$`tbl-patients-exposed`
    expected <- as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures,
      departments = "18", patients = "311",
      clauses = paste0(
        interpolate_translation(
          cS$measureShared, measure = pe$measure_exposed,
          quartile_departments = "5",
          inclusion_rule = interpolate_translation(cS$inclusionCount,
                                                   units = cS$unitsPatients)),
        "; ",
        interpolate_translation(
          cS$measurePerRow, measure = pe$measure_mean_days,
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsExposedPatients),
          counts = paste(paste0(
            c(sR$cvc, sR$pvc, sR$inv, sR$niv,
              sR$`tbl-risk-density-rates`$any_antibiotic,
              sR$human_milk_sc, sR$probiotics_sc, sR$kangaroo_care_sc),
            " ", c(1, 0, 0, 0, 0, 5, 0, 0)),
            collapse = ", ")))))
    assign("reference_data", list(
      patients_exposed_table = fixture_patients_exposed_reference_only(),
      table_contributors = data.frame(
        table = "patients_exposed_table",
        abr = NA_character_, row = NA_character_,
        n_departments = 18L, n_patients = 311L, stringsAsFactors = FALSE)),
      envir = globalenv())
    on.exit(if (exists("reference_data", envir = globalenv()))
      rm(list = "reference_data", envir = globalenv()))
    tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
      patients_exposed_table =
        fixture_patients_exposed_benchmark_with_reference()),
      label = "tbl-patients-exposed")
    expect_identical(notes_of(tbl), expected)
  })())
  # A benchmark rendered without any reference dataset prints none.
  assign("reference_data", NULL, envir = globalenv())
  on.exit(if (exists("reference_data", envir = globalenv()))
    rm(list = "reference_data", envir = globalenv()))
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    patients_exposed_table =
      fixture_patients_exposed_benchmark_with_reference()),
    label = "tbl-patients-exposed")
  expect_no_match(notes_of(tbl), "Pooled:", fixed = TRUE)
})

# Where a table's rows differ in their entering departments, the statement
# gives the rule and the name and count of every row that carries a count,
# at nought included.
test_that("the statement names each row where the rows enter differently", {
  contrib <- data.frame(
    table = "dev_ass_incidence_density_rate_table",
    abr = NA_character_, row = NA_character_,
    n_departments = 6L, n_patients = 210L, stringsAsFactors = FALSE)
  local((function() {
    install_render_setup("Reference-Report", "none")
    cS <- sR$contributors
    expect_identical(
      contributors_statement(
        contrib, "dev_ass_incidence_density_rate_table", FALSE, sR,
        inclusion = list(rule = "days", units = "device-days",
                         labels = c("CVC", "PVC", "INV"),
                         counts = c(12L, 15L, 0L))),
      interpolate_translation(
        cS$pooledPatientsQuartilesPerRow,
        departments = "6", patients = "210",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "device-days"),
        counts = "CVC 12, PVC 15, INV 0"))
    # A measure whose rows all enter on no department names its nought, so
    # the blank quartiles print their reason; a measure whose counts are all
    # missing speaks no clause, and the statement leaves the Quartiles half
    # out.
    expect_identical(
      contributors_statement(
        contrib, "dev_ass_incidence_density_rate_table", FALSE, sR,
        measures = list(list(
          measure = "the mean days", rule = "days", units = "device-days",
          labels = c("CVC", "PVC"), counts = c(0L, NA_integer_)))),
      interpolate_translation(
        cS$pooledPatientsQuartilesMeasures,
        departments = "6", patients = "210",
        clauses = interpolate_translation(
          cS$measureShared, measure = "the mean days",
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = "device-days"))))
    expect_identical(
      contributors_statement(
        contrib, "dev_ass_incidence_density_rate_table", FALSE, sR,
        measures = list(list(
          measure = "the mean days", rule = "days", units = "device-days",
          labels = c("CVC", "PVC"),
          counts = c(NA_integer_, NA_integer_)))),
      interpolate_translation(cS$pooledPatients,
                              departments = "6", patients = "210"))
  })())
})

# The density tables of a stored dataset, driven as the render drives them:
# `reference-dataset.json` is a stored reference dataset — a classed
# five-department pool from the engine's own exposure builder — so the
# getter hands the chunk the table as stored. Its incidence rows and its
# rows of infection rates with resistant infectious agents all enter on the
# same five departments, which gives the shared clause; its device-
# associated, resistance-test, detection, and secondary-BSI rows enter
# nowhere and name their nought, so the blank quartiles print their reason.
# Its exposure rows enter on five departments and its Access share on none,
# so the table of risk density gives one clause per rule. A table the stored
# dataset does not carry fails in the getter, which is what the render of a
# dataset saved without that table shows.
test_that("a stored dataset hands its density tables' contributors to the report", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    rd <- fixture_reference_dataset()
    zero_clause <- function(units, days) {
      as.character(interpolate_translation(
        cS$pooledPatientsQuartiles, departments = "5", patients = "30",
        quartile_departments = "0",
        inclusion_rule = interpolate_translation(
          if (days) cS$inclusionDays else cS$inclusionCount, units = units)))
    }
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-incidence-density-rates")
    expect_identical(notes_of(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartiles, departments = "5", patients = "30",
      quartile_departments = "5",
      inclusion_rule = interpolate_translation(cS$inclusionDays,
                                               units = cS$unitsPatientDays))))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-device-associated-incidence-density-rates")
    expect_identical(notes_of(gt_tbl), zero_clause(cS$unitsDeviceDays, TRUE))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-resistance-test-rate")
    expect_identical(notes_of(gt_tbl),
                     zero_clause(cS$unitsDenominatorInfections, FALSE))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-secondary-bsi-rates")
    expect_identical(notes_of(gt_tbl),
                     zero_clause(cS$unitsFollowedUpInfections, FALSE))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-infectious-agent-detection-rate")
    # The contributors note is the last source note the chunk adds.
    det_notes <- unlist(gt_tbl$`_source_notes`)
    expect_identical(det_notes[length(det_notes)],
                     zero_clause(cS$unitsDenominatorInfections, FALSE))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-abr-infection-rate")
    abr_notes <- unlist(gt_tbl$`_source_notes`)
    expect_identical(abr_notes[length(abr_notes)],
                     as.character(interpolate_translation(
                       cS$pooledPatientsQuartiles, departments = "5",
                       patients = "30", quartile_departments = "5",
                       inclusion_rule = interpolate_translation(
                         cS$inclusionDays,
                         units = cS$unitsPatientDays))))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-risk-density-rates")
    # The table carries an explanatory source note before the contributors,
    # so the contributors is the last source note added.
    risk_notes <- unlist(gt_tbl$`_source_notes`)
    expect_identical(risk_notes[length(risk_notes)],
                     as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "5", patients = "30",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "5",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureAccessShare,
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsDaysOfTherapy))),
        collapse = "; "))))
    rd_without <- rd
    rd_without$incidence_density_rate_table <- NULL
    expect_error(render_case("Reference-Report", "all", "reference_data",
                             rd_without,
                             label = "tbl-incidence-density-rates"),
                 class = "neoipcr_table_not_in_dataset")
  })())
})

# The second stored pool — neoipcr's complete calc import, its reference
# and one joined department alike computed from that one import — drives
# what the exposure builder's pool cannot: the antibiotic table, whose rows
# only the import's substance days fill, and the Partner Report's incidence
# table, which renders only where its department carries episodes of its
# own. Nothing enters either table's quartiles in this small pool, so the
# clauses all name their nought.
test_that("the calc-import pool carries the measures' clauses and the Partner's statement", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          fixture_calc_reference_dataset(),
                          label = "tbl-antibiotic-utilization")
    # As with the risk-density table, the contributors stand after the
    # table's own explanatory note.
    ab_notes <- unlist(gt_tbl$`_source_notes`)
    expect_identical(ab_notes[length(ab_notes)],
                     as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "2", patients = "3",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureReceiving,
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsPatientsGivenAntibiotic))),
        collapse = "; "))))
    # The table carries its group and substance note; the note on days with
    # any antibiotic belongs to the risk-density table alone, which prints
    # that row.
    expect_no_match(paste(ab_notes, collapse = " "),
                    "Days with any antibiotic", fixed = TRUE)
  })())
  # The Partner Report's statement is the reference's, read from the
  # reference dataset beside the join.
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    assign("reference_data", fixture_calc_reference_dataset(),
           envir = globalenv())
    on.exit(if (exists("reference_data", envir = globalenv()))
      rm(list = "reference_data", envir = globalenv()))
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data",
                          fixture_calc_benchmark_dataset(),
                          label = "tbl-incidence-density-rates")
    expect_identical(notes_of(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartiles, departments = "2", patients = "3",
      quartile_departments = "0",
      inclusion_rule = interpolate_translation(cS$inclusionDays,
                                               units = cS$unitsPatientDays))))
  })())
})

# The resistance table's rows are written in the order the dataset was
# built, while the table arranges them by its printed order. The per-row
# clause names each row's count under the label the table prints for it,
# so a stored order that differs from the printed one must not misname a
# single count.
test_that("the resistance table names the per-row counts under the printed labels", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    rd <- fixture_reference_dataset()
    # The dataset as the engine might have written it: rows in an order of
    # its own, not the printed one.
    stored <- rd$resistance_test_rate_table[c(6, 1, 3, 2, 4, 7, 5), ]
    rd$resistance_test_rate_table <- stored
    counts <- seq_len(nrow(stored)) + 2L
    rd$resistance_test_rate_table$quartile_departments <- counts
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-resistance-test-rate")
    # The labels as the table prints them, read off the rendered table, and
    # each stored count matched to the printed row it stands on, the counts
    # being distinct. The clause names them in the slot's stored order.
    labels_printed <- as.character(gt_tbl$`_data`$abr)
    counts_printed <- as.integer(as.character(
      gt_tbl$`_data`$quartile_departments))
    expected <- as.character(interpolate_translation(
      cS$pooledPatientsQuartilesPerRow, departments = "5", patients = "30",
      inclusion_rule = interpolate_translation(
        cS$inclusionCount, units = cS$unitsDenominatorInfections),
      counts = paste0(labels_printed[match(counts, counts_printed)], " ",
                      counts, collapse = ", ")))
    expect_identical(notes_of(gt_tbl), expected)
  })())
})

# The engine computes the infectious-agent tables' department counts row by
# row over each row's own set, so a stored table can carry counts that
# differ from row to row. Where they differ, the statement gives the rule
# and each row's count, naming the rows as the table prints them, as for the
# resistance table. The Reference Report renders the stored rows in their
# stored order, so its clause reads the printed labels off the built table
# in that order; the Partner Report prints the partner dataset's rows and
# must match each stored row to its label by the row's key. A stored row no
# printed row shows stands no name and enters no clause: the statement
# answers the rows the reader can see, and where those agree it gives the
# rule and the one count they share.
test_that("the infectious-agent tables name each row's count when the stored counts differ", {
  last_note <- function(gt_tbl) {
    notes <- unlist(gt_tbl$`_source_notes`)
    notes[length(notes)]
  }
  per_row <- function(labels, counts, rule, units) {
    cS <- sR$contributors
    as.character(interpolate_translation(
      cS$pooledPatientsQuartilesPerRow, departments = "2", patients = "3",
      inclusion_rule = interpolate_translation(
        if (identical(rule, "days")) cS$inclusionDays else cS$inclusionCount,
        units = units),
      counts = paste0(labels, " ", counts, collapse = ", ")))
  }
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    rd <- fixture_calc_reference_dataset()
    vary <- function(dataset, slot) {
      dataset[[slot]]$quartile_departments <-
        seq_len(nrow(dataset[[slot]])) + 2L
      dataset
    }
    printed <- function(label, dataset, column) {
      gt0 <- render_case("Reference-Report", "all", "reference_data", dataset,
                         label = label)
      as.character(gt0$`_data`[[column]])
    }
    counts_of <- function(slot) seq_len(nrow(rd[[slot]])) + 2L
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "abr_infection_rate_table"),
                          label = "tbl-abr-infection-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-abr-infection-rate", rd, "group"),
      counts_of("abr_infection_rate_table"), "days", cS$unitsPatientDays))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "infectious_agent_resistance_rate_table"),
                          label = "tbl-organism-resistance-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-organism-resistance-rate", rd, "group"),
      counts_of("infectious_agent_resistance_rate_table"), "count",
      cS$unitsTestedDetections))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "infectious_agent_detection_rate_per_agent_table"),
                          label = "tbl-agent-per-infection-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-agent-per-infection-rate", rd, "group"),
      counts_of("infectious_agent_detection_rate_per_agent_table"), "count",
      cS$unitsConfirmedInfections))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "infectious_agent_detection_rate_per_inf_type_table"),
                          label = "tbl-infectious-agent-detection-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-infectious-agent-detection-rate", rd, "inf"),
      counts_of("infectious_agent_detection_rate_per_inf_type_table"),
      "count", cS$unitsDenominatorInfections))
    # A stored order of the engine's own: the clause must still name every
    # count for the row the count stands on, with the rows reversed here and
    # the counts assigned in that reversed order.
    reversed <- vary(rd, "infectious_agent_resistance_rate_table")
    rows <- nrow(reversed$infectious_agent_resistance_rate_table)
    reversed$infectious_agent_resistance_rate_table <-
      reversed$infectious_agent_resistance_rate_table[rev(seq_len(rows)), ]
    reversed$infectious_agent_resistance_rate_table$quartile_departments <-
      seq_len(rows) + 2L
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          reversed, label = "tbl-organism-resistance-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-organism-resistance-rate", reversed, "group"),
      seq_len(rows) + 2L, "count", cS$unitsTestedDetections))
  })())
  # The Partner Report prints the partner dataset's rows; the reference's
  # stored rows reach the clause through their keys, here in a reversed
  # stored order, while the printed labels and their order stay the
  # partner table's own.
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    rd <- fixture_calc_reference_dataset()
    abr <- rd$abr_infection_rate_table
    rd$abr_infection_rate_table <- abr[rev(seq_len(nrow(abr))), ]
    rd$abr_infection_rate_table$quartile_departments <-
      seq_len(nrow(abr)) + 2L
    assign("reference_data", rd, envir = globalenv())
    on.exit(if (exists("reference_data", envir = globalenv()))
      rm(list = "reference_data", envir = globalenv()))
    bench <- fixture_calc_benchmark_dataset()
    # The partner pool of the calc import carries no resistance table of
    # its own; the reference's rows stand in as the partner's, suffixed as
    # a joined benchmark table keeps its own side and with the counts the
    # table's own guard asks for.
    bench_slot <- fixture_calc_reference_dataset()$abr_infection_rate_table
    bench_slot$quartile_departments <- NULL
    own_keys <- c("node_id", "parent_id", "rank", "group", "abr", "level")
    suffixed <- setdiff(names(bench_slot), own_keys)
    names(bench_slot)[names(bench_slot) %in% suffixed] <-
      paste0(suffixed, "_own")
    bench_slot$n_own <- seq_len(nrow(bench_slot)) %% 5L + 1L
    bench$abr_infection_rate_table <- bench_slot
    base <- render_case("Partner-Report", "all", "benchmark_data", bench,
                        label = "tbl-abr-infection-rate")
    # The stored rows are the partner's own rows in reverse, so each stored
    # row's label is the label its row carries in the printed table: the
    # printed labels in reverse, read off the table the base render prints.
    # The category totals carry no key and match no printed row; their
    # counts enter no clause, though the table prints totals of its own.
    labels <- as.character(base$`_data`$group)[rev(seq_len(nrow(abr)))]
    unkeyed <- which(is.na(rd$abr_infection_rate_table$node_id))
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-abr-infection-rate")
    expect_identical(last_note(gt_tbl), per_row(
      labels[-unkeyed], (seq_len(nrow(abr)) + 2L)[-unkeyed],
      "days", cS$unitsPatientDays))
    # Where the printed rows all enter alike and only a row the table does
    # not print differs, the statement gives the rule and the shared count.
    rd$abr_infection_rate_table$quartile_departments <-
      ifelse(is.na(rd$abr_infection_rate_table$node_id), 9L, 5L)
    assign("reference_data", rd, envir = globalenv())
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-abr-infection-rate")
    expect_identical(last_note(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartiles, departments = "2", patients = "3",
      quartile_departments = "5",
      inclusion_rule = interpolate_translation(cS$inclusionDays,
                                               units = cS$unitsPatientDays))))
  })())
})

# The clause answers the rows the table prints: a count the wiring could not
# name enters no clause, and where the named rows all enter alike the
# statement gives the rule and the one count they share, even where a row
# the table does not print differs.
test_that("the inclusion clause answers the rows the table prints", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    cS <- sR$contributors
    contrib <- data.frame(table = "some_table", abr = NA_character_,
                          row = NA_character_, n_departments = 6L,
                          n_patients = 210L, stringsAsFactors = FALSE)
    labels <- c("Alpha", "Beta", NA)
    agreed <- list(some_table = data.frame(
      quartile_departments = c(9L, 9L, 4L)))
    expect_identical(
      contributors_inclusion(agreed, "some_table", "days", "patient-days",
                             labels),
      list(rule = "days", units = "patient-days", departments = 9L))
    differing <- list(some_table = data.frame(
      quartile_departments = c(9L, 8L, 4L)))
    inc <- contributors_inclusion(differing, "some_table", "days",
                                  "patient-days", labels)
    expect_identical(
      as.character(contributors_statement(contrib, "some_table", FALSE, sR,
                                          inclusion = inc)),
      as.character(interpolate_translation(
        cS$pooledPatientsQuartilesPerRow, departments = "6", patients = "210",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "patient-days"),
        counts = "Alpha 9, Beta 8")))
    # A measure's clause takes the same account of its named rows.
    expect_identical(
      contributors_measure_clauses(list(list(
        measure = "the mean days", rule = "days", units = "device-days",
        labels = labels, counts = c(7L, 7L, 3L))), sR),
      as.character(interpolate_translation(
        cS$measureShared, measure = "the mean days",
        quartile_departments = "7",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "device-days"))))
  })())
})
