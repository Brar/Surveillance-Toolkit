# Pins the SSI rate tables of both reports as they render from the shapes
# `helper-ssi-rate-fixtures.R` captures from neoipcr: the overall row and its
# three depths alone by default, the groups, strata, remainders, and pooled
# row on the parameter, a group that held no procedure at 0 procedures and no
# rate, the stored sparse flags choosing the footnotes and rows stored without
# an interval taking the no-interval note in their place, all four strata
# labelled by their §13.10.2 names, the department's figures beside the
# reference's in the Partner Report, its department-only and refused-join
# variants, and the no-data note where a dataset carries no SSI slot at all.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the columns and notes these tests pin would silently go
  # unprotected wherever gt is absent, so its absence fails the suite instead.
  rlang::abort("gt is required to build the SSI rate tables these tests read")
}

# The render harness — the setup, the chunk extraction, `render_case`, and
# the table readers — is `helper-report-render.R`, shared with the
# resistance, microbiological-testing, secondary-BSI, exposed-patients, and
# surgery table tests.
notes_text <- function(tbl) {
  paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
}

test_that("the Reference SSI table prints the overall row and its depths,
           the rate with its interval and the SSIs present at surgery", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    label = "tbl-ssi-rate-per-100-procedures")

  # The default view holds rows 1 and 2 of §13.10.2 alone — the overall row
  # and the three depths — in the order the engine stored them.
  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space"))

  expect_equal(shown_labels(tbl),
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery"))

  # The counts print whole; the rate prints with one decimal and its gamma
  # interval spliced beside it. The interval bounds stand closed: the SSI
  # table stores none of the open-side flags the interval engine carries.
  expect_equal(unname(body_cells(tbl, "SSIs")), c("8", "8", "0", "0"))
  expect_equal(unname(body_cells(tbl, "Procedures")), rep("30", 4L))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))
  expect_equal(unname(body_cells(tbl, "SSIs present at surgery")),
               rep("0", 4L))

  # The stored flags choose the footnotes: every flagged row here stands at
  # or above nothing — all four rows carry the flag — but the note names an
  # interval, so it stands only where one prints: on the SSIs column of the
  # overall row and the superficial depth. The two depths the engine stored
  # without an interval stand flagged with nothing to explain and take the
  # no-interval note instead, on their Rate cells.
  text <- notes_text(tbl)
  expect_match(text, "fewer than 16 independent events", fixed = TRUE)
  fn <- cell_footnotes(tbl, "SSIs")
  expect_true(all(c("1", "2") %in% names(fn)))
  expect_false(any(c("3", "4") %in% names(fn)))
  rate_fn <- cell_footnotes(tbl, "Rate")
  expect_true(all(c("3", "4") %in% names(rate_fn)))
  expect_false("1" %in% names(rate_fn))
  expect_match(as.character(unlist(rate_fn)),
               "it has no confidence interval", fixed = TRUE)

  # The formula footnote names the rate and its parts, the denominator
  # read from the shared surgical-procedures heading.
  expect_match(text,
               "\\frac{\\text{SSIs}}{\\text{Surgical Procedures}}",
               fixed = TRUE)
  expect_match(text, "text{Surgical Site Infection Rate", fixed = TRUE)

  # The declared widths fill the page.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # Neither the row keys nor the stored flag reaches the page.
  expect_equal(engine_workings_shown(tbl), character(0))
  expect_false(any(c("row_kind", "level", "parent_group", "sparse_data")
                   %in% names(tbl$`_data`)))
})

test_that("the Reference SSI parameter prints the groups and the stratum in
           the stored order under their shared labels", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # All thirteen stored rows, in the engine's order: groups in the fixed
  # order of §13.9.2, the stratum of §13.10.2 item 4 beneath its group. The
  # group labels are the shared §13.9.2 names, the stratum label the stored
  # key's answer from the shared strata map.
  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space", "Neurosurgery",
                 "Cardiac and great-vessel surgery",
                 "Non-cardiac thoracic surgery", "Abdominal surgery",
                 "Clean-contaminated", "Abdominal wall surgery",
                 "Inguinal and umbilical hernia repair",
                 "Head, neck, and upper airway surgery",
                 "Skin, soft tissue, perineal, and urogenital surgery"))

  # The sparse note stands on every row printing a rate with an interval —
  # the overall row, the superficial depth, the abdominal group, and its
  # stratum — and nowhere on the empty groups; the depths stored without an
  # interval take theirs on the Rate cells instead.
  fn <- cell_footnotes(tbl, "SSIs")
  expect_false(any(c("5", "6", "7", "10", "11", "12", "13") %in% names(fn)))
  expect_true(all(c("1", "2", "8", "9") %in% names(fn)))
  rate_fn <- cell_footnotes(tbl, "Rate")
  expect_true(all(c("3", "4") %in% names(rate_fn)))
})

test_that("the Reference SSI table of the pooled import prints the pooled
           row naming its members, under §13.10.2 item 3", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The stored order: every group of §13.9.2 stands, the pooled row ahead of
  # its earliest member, and the remainder rows label with their own shared
  # label.
  stubs <- as.character(tbl$`_data`$ssi_row)
  expect_equal(stubs[9L],
               "Pooled: Abdominal surgery, Inguinal and umbilical hernia repair")
  expect_equal(stubs[c(6L, 11L, 14L)], rep("Remaining procedures", 3L))

  # The pooled row carries the union's figures: sixteen procedures, five
  # SSIs, and their rate with the interval over the pooled counts. The
  # stored 31.25 prints "31.2": the one decimal rounds the exact halfway
  # value to the even digit.
  expect_equal(unname(body_cells(tbl, "SSIs")[9L]), "5")
  expect_equal(unname(body_cells(tbl, "Procedures")[9L]), "16")
  expect_equal(unname(body_cells(tbl, "Rate")[9L]), "31.2 (0.3–212.4)")

  # The remainder of a group — its procedures in none of the strata,
  # §13.10.2 item 4 — says what stands in the row, on its stub cell only.
  stub_notes <- tbl$`_footnotes`
  stub_notes <- stub_notes[stub_notes$locname == "stub", ]
  expect_equal(sort(unique(as.character(stub_notes$rownum))),
               c("11", "14", "6"))
  expect_match(as.character(unlist(stub_notes$footnotes)),
               "Procedures in its group that stand in none of its strata",
               fixed = TRUE)
})

test_that("an empty group row prints 0 procedures and no rate", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # Neurosurgery held no procedure: the counts print 0 and the rate cell
  # stands empty, per §13.10.4's "an empty cell needs no protection".
  expect_equal(unname(body_cells(tbl, "SSIs")[5L]), "0")
  expect_equal(unname(body_cells(tbl, "Procedures")[5L]), "0")
  expect_equal(unname(body_cells(tbl, "Rate")[5L]), "—")
  expect_equal(unname(body_cells(tbl, "SSIs present at surgery")[5L]), "0")

  # The stored flag on the empty rows follows no printed figure and
  # footnotes nothing — rows 5 to 7 print no rate to explain; the rows that
  # do print rates carry the sparse note or the no-interval note (gt's data
  # row numbers, one-based over the printed rows).
  fn <- cell_footnotes(tbl, "SSIs")
  expect_false(any(c("5", "6", "7") %in% names(fn)))
  expect_true(all(c("8", "9") %in% names(fn)))
})

test_that("the Partner SSI table labels all four strata of §13.10.2 item 4
           by their shared names", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The join's rows, in the stored order: the four stratum rows stand under
  # abdominal surgery, each keyed by the engine's stratum name — the labels
  # come from the shared strata map, whose keys answer every name the engine
  # stores.
  stubs <- as.character(tbl$`_data`$ssi_row)
  expect_equal(stubs[9L], "Clean")
  expect_equal(stubs[10L], "Clean with an implant")
  expect_equal(stubs[11L], "Clean-contaminated")
  expect_equal(stubs[12L], "Contaminated or dirty")

  # Every stratum's name answers its stored key: a key the map did not
  # answer reaches the stub as the text "NA", as.character's rendering of the
  # lookup's NA value.
  expect_false(any(stubs == "NA"))
})

test_that("the Partner SSI table footnotes no rate on the rows of empty
           groups, on the department's side as on the reference's", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The stored flags are TRUE down both sides, yet the empty groups —
  # printing no rate on either side — may carry no footnote explaining a
  # figure that is not there. The rows that do print rates carry theirs on
  # the SSIs cell, all of them and only they: the sparse note where an
  # interval prints beside the figure, the no-interval note on the depths the
  # engine stored bare.
  own_fn <- cell_footnotes(tbl, "SSIs")
  expect_setequal(names(own_fn), c("1", "2", "3", "4", "8", "9", "10",
                                   "11", "12", "14", "15"))
  ref_fn <- cell_footnotes(tbl, "pooled_ref")
  expect_false(any(c("5", "6", "7", "13", "16", "17") %in% names(ref_fn)))
  expect_true(all(c("8", "11") %in% names(ref_fn)))
  ref_texts <- as.character(unlist(ref_fn))
  expect_match(paste(ref_texts, collapse = "\n"),
               "fewer than 16 independent events", fixed = TRUE)
  expect_true(all(c("3", "4") %in% names(ref_fn)))
  expect_match(ref_texts[match(c("3", "4"), names(ref_fn))],
               "it has no confidence interval", fixed = TRUE)

  # The one remainder row carries §13.10.2 item 4's note on its stub, and
  # the five data columns' widths fill the page.
  stub_notes <- tbl$`_footnotes`
  stub_notes <- stub_notes[stub_notes$locname == "stub", ]
  expect_equal(sort(unique(as.character(stub_notes$rownum))), "15")
  expect_match(as.character(unlist(stub_notes$footnotes)),
               "Procedures in its group that stand in none of its strata",
               fixed = TRUE)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner SSI table of the pooled join prints the pooled row
           naming its members on the reference's side", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The dataset edition forms no pool row, so the pooled row stands with
  # the department's columns bare and names the pooled groups from the
  # reference's stored string.
  stubs <- as.character(tbl$`_data`$ssi_row)
  expect_equal(stubs[9L],
               "Pooled: Abdominal surgery, Inguinal and umbilical hernia repair")
  expect_equal(unname(body_cells(tbl, "Rate")[9L]), "—")
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)[9L]),
               "31.2 (0.3–212.4)")
})

test_that("the Partner SSI interval settings separate the department's
           interval from the reference's", {
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures")

  # The rate setting prints the department's own interval but no pooled
  # one: the department's rate keeps its interval and the reference's
  # figure stands bare, which is what tells a wrong-side setting apart
  # from one that prints both columns with an interval.
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("26.7", "26.7", "0.0", "0.0"))

  # Each side's sparse footnote names the interval only when its own
  # setting prints one, read side by side so a swap between the columns
  # cannot hide in one joined text: the department's note on its count
  # column carries the interval clause, the reference's on its rate
  # column keeps the bare wording. The reference's no-interval depths take
  # the short form of their note, which states no interval either.
  own_notes <- paste(unname(cell_footnotes(tbl, "SSIs")), collapse = "\n")
  ref_fn <- cell_footnotes(tbl, "pooled_ref")
  ref_notes <- paste(as.character(unlist(ref_fn)), collapse = "\n")
  ref_sparse <- as.character(unlist(
    ref_fn[setdiff(names(ref_fn), c("3", "4"))]))
  expect_match(own_notes, "the rate is uncertain, as its confidence interval",
               fixed = TRUE)
  expect_match(paste(ref_sparse, collapse = "\n"),
               "the rate is uncertain.", fixed = TRUE)
  expect_false(grepl("as its confidence interval", ref_notes, fixed = TRUE))
  expect_match(
    as.character(unlist(ref_fn[c("3", "4")]))
    , "cannot be estimated from the data.", fixed = TRUE)

  # The pooled setting is the mirror: the reference's rate keeps its
  # interval and the department's stands bare.
  tbl <- render_case("Partner-Report", "pooled", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("100.0", "0.0", "100.0", "0.0"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))
})

test_that("the Reference SSI table takes its interval from the pooled
           setting, whose name the table's own column answers to", {
  tbl <- render_case("Reference-Report", "pooled", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))

  # The footnote names the interval too, since this setting prints one.
  expect_match(notes_text(tbl), "as its confidence interval shows",
               fixed = TRUE)

  tbl <- render_case("Reference-Report", "rate", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("26.7", "26.7", "0.0", "0.0"))

  # Without the pooled interval printed, the footnote keeps the bare
  # wording: the setting names the table's own interval, and the table
  # stores only that one. The depths the engine stored bare keep the short
  # form of the no-interval note.
  notes <- notes_text(tbl)
  expect_match(notes, "the rate is uncertain.", fixed = TRUE)
  expect_false(grepl("as its confidence interval", notes, fixed = TRUE))
  expect_match(notes, "cannot be estimated from the data.", fixed = TRUE)
})

test_that("the Partner SSI table prints the department beside the reference", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures")

  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space"))

  # The department's block first, the reference's rate beside it — the
  # department's own counts and interval against the reference's, as the
  # Partner Report's other rate tables compare them. `spanner_members()`
  # names variables, not labels: the department's columns carry their header
  # text as their name, while the reference's keeps the engine's join name
  # and only takes the Rate heading through `cols_label()` — two columns
  # cannot share a variable name.
  expect_equal(names(spanner_members(tbl)), c("Your data", "Reference data"))
  expect_equal(spanner_members(tbl)[["Your data"]],
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery"))
  expect_equal(spanner_members(tbl)[["Reference data"]], "pooled_ref")
  expect_equal(shown_labels(tbl),
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery",
                 "Rate"))

  # The two sides' fixture figures differ, so a table reading the wrong
  # side of the join could not print both cells below.
  expect_equal(unname(body_cells(tbl, "SSIs")), c("6", "0", "6", "0"))
  expect_equal(unname(body_cells(tbl, "Procedures")), rep("6", 4L))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))
  expect_equal(unname(body_cells(tbl, "SSIs present at surgery")),
               rep("0", 4L))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))

  # Every row of both sides rests on fewer events than the threshold; the
  # notes name it once over all the flagged rows.
  expect_match(notes_text(tbl), "fewer than 16 independent events",
               fixed = TRUE)

  # The formula footnote names the rate and its parts on this side too,
  # and the widths over the five data columns fill the page.
  expect_match(notes_text(tbl),
               "\\frac{\\text{SSIs}}{\\text{Surgical Procedures}}",
               fixed = TRUE)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("the Partner SSI table of a benchmark without a reference prints
           the department's block alone", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_without_reference()),
    "tbl-ssi-rate-per-100-procedures")

  expect_equal(names(spanner_members(tbl)), "Your data")
  expect_equal(shown_labels(tbl),
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery"))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))

  # Four data columns now: the widths still fill the page.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner SSI table stands own-only and calls out a join the
           stamps refused", {
  # The join the reference dataset's missing stamp of this table produced:
  # the department's rows stand, every reference column is NA, and the
  # record names the table. The table prints the department without a
  # reference block — a column of bare dashes over every row would read as
  # a reference of nothing, where the truth is that this reference was
  # never compared.
  bm <- list(
    ssi_rate_table = fixture_ssi_rate_not_comparable(),
    not_comparable = fixture_ssi_rate_not_comparable_record())
  tbl <- render_case("Partner-Report", "all", "benchmark_data", bm,
                     label = "tbl-ssi-rate-per-100-procedures")
  expect_equal(names(spanner_members(tbl)), "Your data")
  expect_equal(shown_labels(tbl),
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery"))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # The callout chunk beneath the table names what happened, the same note
  # the other benchmarked tables print on their own refused joins.
  printed <- capture.output(
    render_case("Partner-Report", "all", "benchmark_data", bm,
                label = "not_comparable_ssi_rate",
                table = "tbl-ssi-rate-per-100-procedures",
                preceding = FALSE))
  joined <- paste(printed, collapse = "\n")
  expect_match(joined, "{.callout-warning}", fixed = TRUE)
  expect_match(joined, "calculated under other rate definitions",
               fixed = TRUE)
})

test_that("the Partner SSI table prints its no-data note for a join that
           carries the reference's table alone", {
  # The department's side of the slot missing, the reference's stored:
  # the name check is what turns this into the brief note — the figures
  # the table would print are not there to print.
  partial <- fixture_ssi_rate_benchmark()
  partial$pooled_own <- NULL
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Partner-Report", "all", "benchmark_data",
                       list(ssi_rate_table = partial),
                       label = "tbl-ssi-rate-per-100-procedures"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical site infection data available for these report settings.",
               fixed = TRUE)
})

test_that("the Partner SSI table prints its no-data note for a stored
           dataset without the slot", {
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Partner-Report", "all", "benchmark_data", list(),
                       label = "tbl-ssi-rate-per-100-procedures"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical site infection data available for these report settings.",
               fixed = TRUE)
})

test_that("the Reference SSI table prints its no-data note for a stored
           dataset without the slot", {
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data", list(),
                       label = "tbl-ssi-rate-per-100-procedures"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical site infection data available for these report settings.",
               fixed = TRUE)
})

test_that("the surgical section shows when either of its tables prints", {
  local((function() {
    leaked <- c("params", "show_section_surgical")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = TRUE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
    params <<- list(includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
    params <<- list(includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_false(show_section_surgical)
    install_render_setup("Partner-Report", "none")
    params <<- list(includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = TRUE)
    setup_definition("Partner-Report", "show_section_surgical")
    expect_true(show_section_surgical)
  })())
})
