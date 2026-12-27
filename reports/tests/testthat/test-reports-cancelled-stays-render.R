# The cancelled-stay companion render tests. They drive the Patient Data
# Report's own chunks over the dataset captured by
# `generate-cancelled-stays-import.R` and read what the rendered document body
# says about a cancelled stay. The Patient Data Report answers access requests
# under GDPR Article 15, so every stay of the person must appear — cancelled
# ones included — each with its own admission form, and a reader must be able
# to tell a cancelled stay from an ended one without knowing DHIS2's
# statuses. Two stays of one person can share an admission date: the copy
# then numbers their headings by the moment each stay was recorded, in one
# order every section of the report keeps, so a value never stands under the
# wrong stay's heading — in the surveillance-end section too, where a
# cancelled stay is again named in words. A substance stored without a day
# count is still named on the copy, as are the substances of a form whose
# total of antibiotic days is blank, each under the stay of the form that
# records it; a day count stored without a substance is named as such. Every
# infection form and every operation names the stay it was made on, so an
# infection on a cancelled stay cannot drift to another stay, and a form that
# holds no value at all still shows its stay, its date and that nothing
# further is recorded. The internal notes of stays and forms are the
# person's data as much as any stored value: their text and their moment of
# storage reach the copy, never their author. The expected dates, labels, and
# wordings are computed from the fixture and the report's own string
# resources, never written out as literals.
#
# The reports read their data through `neoipcr::import_dhis2()`, the
# repository's sanctioned boundary: these tests stand that call in for with
# the captured dataset, as the fixture doctrine allows, and read everything
# else from the reports' own files. The import call is never asserted on.

suppressPackageStartupMessages(library(neoipcr))

# The import never runs in these tests, but the setup chunks build their
# connection options as every render's does, and the engine reads a personal
# access token of its checked shape there; this synthetic value stands in for
# the test process alone and reaches no network.
TEST_DHIS2_TOKEN <- paste0("d2pat_", "abcdefghij0123456789ABCDEFGHIJKL",
  "0123456789")

# Evaluate a chunk as the render evaluates it and return its body: a chunk
# writes prose with `cat()` and can end with a visible table value, which the
# render prints; here the value is printed the same way so both reach one
# text. `build_labelled_chunk` evaluates in the global environment, where the
# driven report chunks read their data. The asymmetry to keep in mind: an
# `eval` reached through a function prints only the value it returns, while a
# render prints every visible top-level value of the chunk — a bare table
# placed mid-chunk would render yet not reach this harness, so the reports
# print what they build inside loops and end their chunks with the table.
render_body <- function(path, label) {
  out <- utils::capture.output({
    value <- build_labelled_chunk(path, label, preceding = FALSE)
    if (!is.null(value)) print(value)
  })
  paste(out, collapse = "\n")
}

# Evaluate one setup chunk, swallowing the visible value an assignment at
# its end would otherwise print.
run_setup <- function(path, label) {
  invisible(utils::capture.output(
    build_labelled_chunk(path, label, preceding = FALSE)))
}

# The global-environment cleanup the render tests share: the driven chunks
# assign as the render assigns, and everything a run adds is removed again.
local_globals <- function() {
  before <- ls(globalenv(), all.names = TRUE)
  withr::defer({
    added <- setdiff(ls(globalenv(), all.names = TRUE), before)
    if (length(added)) rm(list = added, envir = globalenv())
  }, envir = parent.frame())
}

# The document parts under the headings of one level: a run of text between
# one heading line at that level and the next, so an assertion can take a
# stay's whole section, sub-headings inside it included.
listing_parts <- function(text, level) {
  strsplit(paste0("\n", text, "\n"), paste0("(?m)^", level, " "),
    perl = TRUE)[[1]]
}

# The headings at one level, in the order the body carries them.
heading_lines <- function(text, level) {
  lines <- trimws(strsplit(text, "\n", fixed = TRUE)[[1]])
  sub(paste0("^", level, " "), "", lines[startsWith(lines, paste0(level, " "))],
    fixed = FALSE)
}

# The body of one section: the text from its heading line to just before the
# next heading at that level or higher. An exact heading match, so a
# numbered heading and its unnumbered sibling never share one section.
section_of <- function(text, heading, level = "###") {
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  start <- which(trimws(lines) == paste0(level, " ", heading))
  if (length(start) != 1L)
    return(NULL)
  later <- grep(paste0("^#{2,", nchar(level), "} "),
    lines[-seq_len(start[[1]])])
  end <- if (length(later)) start[[1]] + min(later) - 1L else length(lines) + 1L
  paste(lines[seq(start[[1]], end - 1L)], collapse = "\n")
}

# The parts of a section in the order they stand, split at the bold stay
# lines: each part runs from one line reading "**Stay:** <heading>" to just
# before the next such line, and carries the heading that line names. The
# label comes from the report's own string resources, never from a literal.
stay_blocks <- function(text, label) {
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  starts <- grep(paste0("^\\*\\*", label, ":\\*\\* "), lines)
  if (length(starts) == 0) return(NULL)
  ends <- c(starts[-1] - 1L, length(lines))
  lapply(seq_along(starts), function(i) {
    block_lines <- lines[starts[[i]]:ends[[i]]]
    list(
      heading = sub(paste0("^\\*\\*", label, ":\\*\\* "), "",
        block_lines[[1]]),
      text = paste(block_lines, collapse = "\n"))
  })
}

# The stays of one patient in the one order every section keeps: by admission
# date, then by the moment the stay was recorded, then by the stay's key; two
# stays sharing an admission date take numbered headings. Computed here
# independently of the report's own `stay_headings`, so the agreement is the
# contract.
expected_stay_headings <- function(enrollment, sR) {
  # The creation stamp is read when present and the order falls back to the
  # remaining keys when the record was read without timestamps, as the
  # report's rule does.
  order_on <- intersect(c("enrolledAt", "createdAt", "enrollment_key"), names(enrollment))
  stays <- dplyr::arrange(enrollment, dplyr::pick(dplyr::all_of(order_on)))
  labels <- named_dates(stays$enrolledAt, sR)
  # Numbered by the admission date itself, as the report numbers: a printed
  # label that leaves the year out must not merge two years into one group.
  dates <- as.character(stays$enrolledAt)
  shared <- duplicated(dates) | duplicated(dates, fromLast = TRUE)
  number <- ave(seq_along(dates), dates, FUN = seq_along)
  stays$heading <- ifelse(shared, paste0(labels, " (", number, ")"), labels)
  stays
}

# The English month-name formatter, read from a render harness's string
# resources before the harness is taken down again.
named_dates <- function(dates, sR) {
  vapply(as.Date(dates), function(d) format_date_named(d, sR), character(1))
}

# A day count as the report writes it.
day_label_of <- function(n, sR) paste0(n, sR$unit_separator, sR$days)

# The Patient Data Report's sections for one patient, rendered over the
# captured dataset. The chunk order is the render's: the setup's Data Import
# and Filter to patient first — knitr evaluates the content file's guard
# options at extraction, so the guard names must exist before any content
# chunk is read. The English string resources are read as the render reads
# them, from the report directory.
pdr_page <- function(patient_id, ds) {
  # The report directory first: `report_path` resolves against the test
  # directory, as everywhere else in the suite.
  setup <- report_path("Patient-Data-Report", "_setup.qmd")
  content <- report_path("Patient-Data-Report", "_content.qmd")
  local_globals()
  old <- setwd(report_path("Patient-Data-Report"))
  # Registered before the string layer can throw, so the working directory
  # is restored on the failure path too — the harness guards this hazard by
  # name.
  on.exit(setwd(old))
  source("../common/helpers.R")
  source("../common/logging.R")
  locale <<- "en"
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  setwd(old)
  params <<- list(patientId = patient_id, departmentCode = "DEP_1",
    dhis2Scheme = "https", dhis2Hostname = "dhis2.example.org",
    dhis2Port = NULL, dhis2Path = NULL)
  testthat::local_mocked_bindings(
    import_dhis2 = function(connection_options, dataset_options) ds,
    .package = "neoipcr")
  withr::local_envvar(NEOIPC_DHIS2_TOKEN = TEST_DHIS2_TOKEN)
  run_setup(setup, "Data Import")
  run_setup(setup, "Filter to patient")
  # The render reaches this chunk before every section; a standalone chunk
  # evaluation needs the printers it defines, and its end — a function
  # definition — prints nothing of the copy, so it goes through the
  # value-swallowing helper.
  run_setup(content, "Form Printers")

  # What the record holds for each stay, in the order the render must show
  # them: the stay's own admission form joined by way of its event, so a
  # value never stands at the wrong stay's heading. The headings are
  # numbered here by the rule of the shared order, independently of any
  # heading the report computes.
  stays <- expected_stay_headings(enrollment, sR)
  stay_details <- stays |>
    dplyr::left_join(
      admission |>
        dplyr::inner_join(
          events |> dplyr::select("event_key", "enrollment_key"),
          dplyr::join_by("event_key")) |>
        dplyr::select("enrollment_key", "event_key",
          dplyr::any_of(c("type", "dol"))),
      dplyr::join_by("enrollment_key")) |>
    dplyr::transmute(
      stay_key = .data$enrollment_key,
      heading = .data$heading,
      enrolled_at = .data$enrolledAt,
      created = if ("createdAt" %in% names(stays)) .data$createdAt else NA,
      cancelled = .data$status == "CANCELLED",
      has_form = !is.na(.data$event_key),
      form_type = .data$type,
      form_dol = .data$dol)

  # The surveillance-end forms in that same order, each carrying its stay's
  # status for the cancellation wordings.
  end_details <- stays |>
    dplyr::inner_join(
      surveillance_end |>
        dplyr::inner_join(
          events |> dplyr::select("event_key", "enrollment_key",
            "occurredAt"),
          dplyr::join_by("event_key")),
      dplyr::join_by("enrollment_key")) |>
    dplyr::transmute(
      heading = .data$heading,
      cancelled = .data$status == "CANCELLED",
      day_label = purrr::map_chr(.data$patient_days,
        \(n) day_label_of(n, sR)))

  # The substances each surveillance-end form stores, under the heading of
  # the stay that form ends: a name stands on the copy even where its day
  # count does not.
  substance_by_stay <- substance_days |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "enrollment_key"),
      dplyr::join_by("event_key")) |>
    dplyr::inner_join(
      ds$metadata$options |>
        dplyr::filter(.data$optionSet_code ==
          "NEOIPC_ANTIMICROBIAL_SUBSTANCES") |>
        dplyr::select(substance_code = "code", display_name = "displayName"),
      dplyr::join_by("substance_code"))

  # The day counts stored without a substance, under the heading of the stay
  # whose end form stores them — the copy has to name them as substance-free
  # rather than drop them.
  days_only <- substance_days |>
    dplyr::filter(is.na(.data$substance_code), !is.na(.data$days)) |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "enrollment_key"),
      dplyr::join_by("event_key")) |>
    dplyr::inner_join(
      stays |> dplyr::select("enrollment_key", "heading"),
      dplyr::join_by("enrollment_key"))

  # The infection forms in the order the copy must show them — every form of
  # an infection stage, including one that holds no value at all, under the
  # heading of the stay it was made on — with the infectious agents each
  # form found, named by the catalogue the report names them from.
  agents <- neoipcr::get_infectious_agents() |>
    dplyr::mutate(.keep = "none", pathogen_key = as.character(id),
      name = concept_name)
  infection_forms <- events |>
    dplyr::filter(.data$event_type_key %in% c("bsi", "nec", "hap", "ssi")) |>
    dplyr::inner_join(
      stays |> dplyr::select("enrollment_key", "heading",
        stay_status = "status"),
      dplyr::join_by("enrollment_key")) |>
    dplyr::arrange(match(.data$enrollment_key, stays$enrollment_key),
      .data$occurredAt) |>
    dplyr::transmute(
      event_key = .data$event_key,
      enrollment_key = .data$enrollment_key,
      stage = .data$event_type_key,
      heading = .data$heading,
      cancelled = .data$stay_status == "CANCELLED",
      date_label = purrr::map_chr(.data$occurredAt,
        \(d) format_date_named(d, sR)))
  valueless_forms <- infection_forms |>
    dplyr::filter(!(
      .data$event_key %in% c(pathogens$event_key, bsi$event_key,
        nec$event_key, hap$event_key, ssi$event_key)))
  infection_form_agents <- pathogens |>
    dplyr::mutate(pathogen_key = as.character(.data$pathogen_key)) |>
    dplyr::inner_join(agents, dplyr::join_by("pathogen_key"))

  # The operations under the heading of the stay they were made on.
  surgery_by_stay <- surgery |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "enrollment_key", "occurredAt"),
      dplyr::join_by("event_key")) |>
    dplyr::inner_join(
      stays |> dplyr::select("enrollment_key", "heading",
        stay_status = "status"),
      dplyr::join_by("enrollment_key")) |>
    dplyr::arrange(match(.data$enrollment_key, stays$enrollment_key),
      .data$occurredAt) |>
    dplyr::transmute(
      event_key = .data$event_key,
      enrollment_key = .data$enrollment_key,
      heading = .data$heading,
      cancelled = .data$stay_status == "CANCELLED",
      main_code = .data$main_procedure_code)

  # The internal notes of the patient's stays and forms, each under the
  # heading of its stay and with the moment of storage as the report's own
  # formatter writes it. The author columns are left out here because the
  # copy must never carry an author; what the fixture holds in them is
  # asserted against elsewhere.
  # The presence rule of the report's own setup: the notes tables stand in
  # the dataset only when the import asked for those note kinds.
  stay_notes <- if ("enrollment_notes" %in% names(ds)) {
    ds$enrollment_notes |>
      dplyr::inner_join(
        stays |> dplyr::select("enrollment_key", "heading"),
        dplyr::join_by("enrollment_key")) |>
      dplyr::transmute(
        enrollment_key = .data$enrollment_key,
        heading = .data$heading,
        value = .data$value,
        stamp = purrr::map_chr(.data$storedAt,
          \(t) format_timestamp_named(t, sR)))
  } else {
    dplyr::tibble(enrollment_key = integer(), heading = character(),
      value = character(), stamp = character())
  }
  form_notes <- if ("eventNotes" %in% names(ds)) {
    ds$eventNotes |>
      dplyr::inner_join(
        events |> dplyr::select("event_key", "enrollment_key",
          "event_type_key"),
        dplyr::join_by("event_key")) |>
      dplyr::inner_join(
        stays |> dplyr::select("enrollment_key", "heading"),
        dplyr::join_by("enrollment_key")) |>
      dplyr::transmute(
        event_key = .data$event_key,
        stage = .data$event_type_key,
        heading = .data$heading,
        value = .data$value,
        stamp = purrr::map_chr(.data$storedAt,
          \(t) format_timestamp_named(t, sR)))
  } else {
    dplyr::tibble(event_key = integer(), stage = character(),
      heading = character(), value = character(), stamp = character())
  }

  page <- list(
    stays = render_body(content, "Enrollment and Admission"),
    # Rendered for every patient the harness shows, so a patient without
    # end forms has a section of its own to assert on, not an empty string.
    surveillance_end = render_body(content, "Surveillance End"),
    audit = render_body(content, "Audit Trail"),
    demographics = render_body(content, "Demographics"),
    infections = render_body(content, "Infections"),
    bsi = render_body(content, "BSI"),
    ssi = render_body(content, "SSI"),
    nec = render_body(content, "NEC"),
    hap = render_body(content, "HAP"),
    surgical = render_body(content, "Surgical Procedures"),
    stay_details = stay_details,
    end_details = end_details,
    substance_by_stay = substance_by_stay,
    days_only = days_only,
    infection_forms = infection_forms,
    valueless_forms = valueless_forms,
    infection_form_agents = infection_form_agents,
    surgery_by_stay = surgery_by_stay,
    stay_notes = stay_notes,
    form_notes = form_notes,
    audit_dates = named_dates(sort(unique(events$occurredAt)), sR),
    # The events every audit trail row stands for, counted per stay: the
    # trail has to name each stay under exactly as many rows as its events.
    audit_event_counts = tapply(seq_len(nrow(events)),
                                as.character(events$enrollment_key), length),
    admission_type_labels = sR$admission_type,
    day_of_life_field = sR$field$day_of_life,
    cancel_note = sR$stay_cancelled_notice,
    stay_field = sR$field$stay,
    note_label = sR$notes,
    no_form_values = sR$no_form_values,
    substance_not_recorded = sR$substance_not_recorded,
    sR = sR)
  page
}

# The admission type's label as the report's own mapping names it.
pdr_admission_label <- function(labels, code) {
  key <- switch(as.character(code),
    "1" = "delivery_room", "2" = "day_of_birth",
    "3" = "after_day_of_birth", as.character(code))
  labels[[key]] %||% as.character(code)
}

test_that("the Patient Data Report renders every stay of the patient, cancelled ones named", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The record under Article 15 is the whole record: five stays, each under
  # its own heading, in the one order every section keeps — by date, then by
  # the moment the stay was recorded, then by the stay's key — with the two
  # stays sharing an admission date numbered so the copy cannot let them
  # change places.
  details <- page$stay_details
  expect_equal(nrow(details), 5L)
  expect_equal(heading_lines(page$stays, "###"), details$heading)

  # The two lines below pin the fixture's shape, not the rendered order: of
  # the two stays sharing a date, the one recorded first carries the later
  # stay key. The rendered order is pinned by the heading equality above —
  # were the report to number stays by their keys, that equality could not
  # hold, since the keys here run opposite the creation order.
  dates <- as.character(details$enrolled_at)
  pair <- details[duplicated(dates) | duplicated(dates, fromLast = TRUE), ]
  expect_equal(nrow(pair), 2L)
  expect_true(pair$created[[1]] < pair$created[[2]])
  expect_true(pair$stay_key[[1]] > pair$stay_key[[2]])

  # The cancellation is said in words a reader of the copy understands, at
  # each cancelled stay and only at them.
  expect_true(is.character(page$cancel_note))
  for (i in seq_len(nrow(details))) {
    section <- section_of(page$stays, details$heading[i])
    expect_false(is.null(section),
      label = paste("stay", details$heading[i], "renders once"))
    if (details$cancelled[i]) {
      expect_match(section, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(section, page$cancel_note, fixed = TRUE)
    }

    # Each stay shows its own admission form: the completed stays their
    # types, and the cancelled stays whose forms stayed open keep those
    # forms' values; the stay with no form shows none.
    if (details$has_form[i]) {
      expect_match(section, page$day_of_life_field, fixed = TRUE)
      if (!is.na(details$form_type[i])) {
        expect_match(section,
          pdr_admission_label(page$admission_type_labels, details$form_type[i]),
          fixed = TRUE)
      }
    } else {
      expect_no_match(section, page$day_of_life_field, fixed = TRUE)
    }
  }
})

test_that("each admission form shows its own stay's day of life", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The two stays sharing an admission date were admitted on different days
  # of life, so each admission section shows its own form's value and not
  # the other's: a value read off the wrong form would otherwise stand
  # unseen in a copy that only asked whether a day of life was shown.
  dates <- as.character(page$stay_details$enrolled_at)
  pair <- page$stay_details |>
    dplyr::filter(duplicated(dates) | duplicated(dates, fromLast = TRUE))
  expect_equal(nrow(pair), 2L)
  expect_false(pair$form_dol[[1]] == pair$form_dol[[2]])
  for (i in seq_len(nrow(pair))) {
    section <- section_of(page$stays, pair$heading[[i]])
    expect_false(is.null(section))
    expect_match(section, as.character(pair$form_dol[[i]]), fixed = TRUE)
    expect_no_match(section, as.character(pair$form_dol[[3 - i]]),
      fixed = TRUE)
  }
})

test_that("the surveillance-end section keeps the shared stay order and names each stay's substances under its own heading", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The surveillance-end headings stand in the same order, with the same
  # numbering, as the stay headings of the admission section.
  expect_equal(heading_lines(page$surveillance_end, "###"),
    page$end_details$heading)

  # Each end form shows its own patient days, and its stay's cancellation
  # stands under its heading.
  for (i in seq_len(nrow(page$end_details))) {
    ed <- page$end_details[i, ]
    section <- section_of(page$surveillance_end, ed$heading)
    expect_false(is.null(section))
    expect_match(section, ed$day_label, fixed = TRUE)
    if (ed$cancelled) {
      expect_match(section, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(section, page$cancel_note, fixed = TRUE)
    }
  }

  # The substances of the birth stay's form: the one with a day count shows
  # name and days, and the one stored without days shows its name without a
  # day count — the copy keeps what the form holds. The stay is found by
  # that stored substance, never by a date written here.
  substances <- page$substance_by_stay |>
    dplyr::inner_join(
      page$stay_details |>
        dplyr::transmute(enrollment_key = .data$stay_key,
          heading = .data$heading),
      dplyr::join_by("enrollment_key"))
  without_days <- substances |> dplyr::filter(is.na(.data$days))
  expect_equal(nrow(without_days), 1L)
  birth_heading <- without_days$heading[[1]]
  birth <- substances |> dplyr::filter(.data$heading == birth_heading)
  expect_equal(nrow(birth), 2L)
  with_days <- birth |> dplyr::filter(!is.na(.data$days))
  expect_equal(nrow(with_days), 1L)
  birth_section <- section_of(page$surveillance_end, birth_heading)
  # The day count is asserted on the substance's own line, not anywhere in
  # the section: the form's total of antibiotic days stands in the same
  # section and could otherwise carry a wrong day count's assertion.
  with_days_line <- grep(with_days$display_name[[1]],
    strsplit(birth_section, "\n", fixed = TRUE)[[1]], fixed = TRUE,
    value = TRUE)
  expect_equal(length(with_days_line), 1L)
  expect_match(with_days_line, day_label_of(with_days$days[[1]], page$sR),
    fixed = TRUE)
  # The birth form's own total of antibiotic days stands as its own line;
  # its value differs from the one substance's days, so the two lines hold
  # each other out.
  expect_match(birth_section,
    paste0("**", page$sR$field$antibiotic_days), fixed = TRUE)
  stored_name <- without_days$display_name[[1]]
  name_lines <- grep(stored_name, strsplit(birth_section, "\n",
    fixed = TRUE)[[1]], fixed = TRUE, value = TRUE)
  expect_gte(length(name_lines), 1L)
  for (line in name_lines) {
    expect_no_match(line, page$sR$days, fixed = TRUE)
  }

  # Each substance stands under the stay of the form that records it: the
  # birth stay's names appear nowhere in the sections of the later stays,
  # and the later completed stay's own substance stands under its own
  # heading.
  later_completed <- page$end_details |>
    dplyr::filter(!.data$cancelled, .data$heading != birth_heading)
  expect_equal(nrow(later_completed), 1L)
  later_heading <- later_completed$heading[[1]]
  later_section <- section_of(page$surveillance_end, later_heading)
  later_substances <- substances |>
    dplyr::filter(.data$heading == later_heading)
  expect_equal(nrow(later_substances), 1L)
  # This form's total of antibiotic days is blank, and the substance stands
  # on the copy with its own stored days: the name's line carries the days,
  # and the form's total line is absent.
  later_line <- grep(later_substances$display_name[[1]],
    strsplit(later_section, "\n", fixed = TRUE)[[1]], fixed = TRUE,
    value = TRUE)
  expect_equal(length(later_line), 1L)
  expect_match(later_line, day_label_of(later_substances$days[[1]],
    page$sR), fixed = TRUE)
  expect_no_match(later_section,
    paste0("**", page$sR$field$antibiotic_days), fixed = TRUE)
  for (other in page$end_details$heading[
      page$end_details$heading != later_heading]) {
    other_section <- section_of(page$surveillance_end, other)
    expect_no_match(other_section, later_substances$display_name[[1]],
      fixed = TRUE)
  }
  for (other in page$end_details$heading[page$end_details$heading !=
      birth_heading]) {
    other_section <- section_of(page$surveillance_end, other)
    for (nm in birth$display_name) {
      expect_no_match(other_section, nm, fixed = TRUE)
    }
  }

  # The audit trail holds the cancelled stays' stored events too.
  for (d in page$audit_dates) {
    expect_match(page$audit, d, fixed = TRUE)
  }
})

test_that("a stored substance code no served option names and a zero total of antibiotic days still reach the copy", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The entry form allowed a substance to be stored on a slot; the option
  # behind one stored code was retired since, so no served name answers it
  # any more — and that same form totals zero antibiotic days. Dropping the
  # row would hide what the form holds, so the code stands in the copy as
  # stored, and the zero stands as a number.
  served_codes <- ds$metadata$options |>
    dplyr::filter(.data$optionSet_code ==
      "NEOIPC_ANTIMICROBIAL_SUBSTANCES") |>
    dplyr::pull(.data$code)
  unserved <- ds$substanceDays |>
    dplyr::filter(!is.na(.data$substance_code),
      !(.data$substance_code %in% served_codes))
  expect_equal(nrow(unserved), 1L)
  ev <- ds$events |>
    dplyr::filter(.data$event_key == unserved$event_key[[1]])
  expect_equal(nrow(ev), 1L)
  section <- section_of(page$surveillance_end,
    page$stay_details$heading[[match(ev$enrollment_key[[1]],
      page$stay_details$stay_key)]])
  expect_false(is.null(section))
  code_line <- grep(paste0(unserved$substance_code[[1]]),
    strsplit(section, "\n", fixed = TRUE)[[1]], fixed = TRUE, value = TRUE)
  expect_equal(length(code_line), 1L)
  # No day count stands beside it: the slot stores the code alone, and the
  # zero of the form's total is the form's own figure, not this row's.
  expect_no_match(code_line, page$sR$days, fixed = TRUE)
  # That form's total of antibiotic days is stored as zero, and the copy
  # says so: a total left out over being zero would read as no answer.
  expect_equal(ds$surveillanceEndData$ab_days[
    match(unserved$event_key[[1]], ds$surveillanceEndData$event_key)], 0)
  expect_match(section, paste0("**", page$sR$field$antibiotic_days),
    fixed = TRUE)
  zero_line <- grep(paste0("**", page$sR$field$antibiotic_days),
    strsplit(section, "\n", fixed = TRUE)[[1]], fixed = TRUE, value = TRUE)
  expect_equal(length(zero_line), 1L)
  expect_match(zero_line, day_label_of(0L, page$sR), fixed = TRUE)
})

test_that("the Patient Data Report renders a patient held by a cancelled stay alone", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_2", ds)

  expect_match(page$demographics, "PAT_2", fixed = TRUE)
  expect_equal(nrow(page$stay_details), 1L)
  expect_true(page$stay_details$cancelled)
  # A lone stay shares no date and takes no number.
  expect_equal(heading_lines(page$stays, "###"), page$stay_details$heading)
  section <- section_of(page$stays, page$stay_details$heading)
  expect_match(section, page$cancel_note, fixed = TRUE)
  expect_match(section, page$day_of_life_field, fixed = TRUE)
  # The body is empty because the report's own chunk guard skips the section
  # for a patient without end forms — the harness renders every chunk
  # unconditionally and never substitutes the empty string itself.
  expect_equal(page$surveillance_end, "")
})

test_that("each infection form names the stay it was made on, and its infectious agents stand under it", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # A copy of the whole record shows every sepsis form, each under the
  # heading of the stay it was made on — including the forms that hold only
  # an infectious agent, which no stage value carries and which the stage
  # tables alone would leave out.
  expect_true(is.character(page$stay_field))
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  expect_gte(nrow(forms), 1L)
  blocks <- stay_blocks(page$bsi, page$stay_field)
  expect_false(is.null(blocks))
  expect_equal(length(blocks), nrow(forms))
  for (i in seq_along(blocks)) {
    expect_equal(blocks[[i]]$heading, forms$heading[[i]])
    expect_match(blocks[[i]]$text, forms$date_label[[i]], fixed = TRUE)
    if (forms$cancelled[[i]]) {
      expect_match(blocks[[i]]$text, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(blocks[[i]]$text, page$cancel_note, fixed = TRUE)
    }
  }

  # Each infectious agent stands in the block of the form that found it and
  # in no other block.
  agents <- page$infection_form_agents |>
    dplyr::inner_join(forms, dplyr::join_by("event_key"))
  expect_gte(nrow(agents), 1L)
  for (i in seq_along(blocks)) {
    own <- agents |>
      dplyr::filter(.data$event_key == forms$event_key[[i]])
    for (nm in unique(own$name)) {
      expect_match(blocks[[i]]$text, nm, fixed = TRUE)
    }
    for (nm in unique(agents$name[!(agents$name %in% own$name)])) {
      expect_no_match(blocks[[i]]$text, nm, fixed = TRUE)
    }
  }

  # The record holds infection forms, so the copy does not say that no
  # infection was recorded.
  expect_true(is.character(page$sR$no_infections))
  expect_no_match(page$infections, page$sR$no_infections, fixed = TRUE)
})

test_that("surgical-site infection forms stand under their stays, with their agents in their own block", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The record holds one surgical-site infection form on each stay of the
  # shared date, the cancelled and the completed one: both stand in the copy
  # under the heading of their stay, each cancelled stay named cancelled,
  # and the infectious agent stands only in the block of the form that
  # found it.
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "ssi")
  expect_equal(nrow(forms), 2L)
  blocks <- stay_blocks(page$ssi, page$stay_field)
  expect_false(is.null(blocks))
  expect_equal(length(blocks), nrow(forms))
  agents <- page$infection_form_agents |>
    dplyr::inner_join(forms, dplyr::join_by("event_key"))
  expect_equal(nrow(agents), 1L)
  for (i in seq_len(nrow(forms))) {
    at <- which(vapply(blocks,
      \(b) identical(b$heading, forms$heading[[i]]), logical(1)))
    expect_equal(length(at), 1L)
    text <- blocks[[at]]$text
    expect_match(text, forms$date_label[[i]], fixed = TRUE)
    if (forms$cancelled[[i]]) {
      expect_match(text, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(text, page$cancel_note, fixed = TRUE)
    }
    own <- agents |>
      dplyr::filter(.data$event_key == forms$event_key[[i]])
    if (nrow(own) > 0) {
      expect_match(text, own$name[[1]], fixed = TRUE)
    } else {
      expect_no_match(text, agents$name[[1]], fixed = TRUE)
    }
  }
})

test_that("an infection form that holds no value still names its stay, its date, and that nothing further is recorded", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # A form that exists and holds nothing is still a form the reader has to
  # see, at its stay and on its date, with the copy saying in words that the
  # form holds nothing further.
  expect_true(is.character(page$no_form_values))
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  valueless <- forms |>
    dplyr::filter(.data$event_key %in% page$valueless_forms$event_key)
  expect_gte(nrow(valueless), 1L)
  blocks <- stay_blocks(page$bsi, page$stay_field)
  expect_false(is.null(blocks))
  for (i in seq_along(blocks)) {
    if (forms$event_key[[i]] %in% valueless$event_key) {
      expect_match(blocks[[i]]$text, page$no_form_values, fixed = TRUE)
      expect_match(blocks[[i]]$text, forms$date_label[[i]], fixed = TRUE)
    } else {
      expect_no_match(blocks[[i]]$text, page$no_form_values, fixed = TRUE)
    }
  }
})

test_that("each operation stands under the stay it was made on", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # Every operation of the record shows under the heading of its stay, with
  # that stay's cancellation where it stands cancelled — an operation of a
  # stay cancelled by mistake must not read as one of the completed stay.
  ops <- page$surgery_by_stay
  expect_gte(nrow(ops), 2L)
  for (h in unique(ops$heading)) {
    section <- section_of(page$surgical, h)
    expect_false(is.null(section),
      label = paste("operations of stay", h, "render under their heading"))
    own <- ops |> dplyr::filter(.data$heading == h)
    for (code in unique(own$main_code)) {
      expect_match(section, code, fixed = TRUE)
    }
    if (any(own$cancelled)) {
      expect_match(section, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(section, page$cancel_note, fixed = TRUE)
    }
    for (code in unique(ops$main_code[!(ops$main_code %in% own$main_code)])) {
      expect_no_match(section, code, fixed = TRUE)
    }
  }

  # The patient without operations is told so, in words.
  page2 <- pdr_page("PAT_2", ds)
  expect_true(is.character(page2$sR$no_procedures))
  expect_match(page2$surgical, page2$sR$no_procedures, fixed = TRUE)
})

test_that("the internal notes reach the copy with their text and their moment, and no author with them", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # Every note of a stay stands in that stay's section of the admission
  # section, with the moment it was stored.
  expect_true(is.character(page$note_label))
  expect_gte(nrow(page$stay_notes), 1L)
  for (i in seq_len(nrow(page$stay_notes))) {
    n <- page$stay_notes[i, ]
    section <- section_of(page$stays, n$heading)
    expect_false(is.null(section))
    expect_match(section, n$value, fixed = TRUE)
    expect_match(section, n$stamp, fixed = TRUE)
    expect_match(section, page$note_label, fixed = TRUE)
  }
  # A stay without a note shows none — no notes label over an empty list.
  noteless <- page$stay_details |>
    dplyr::filter(!(
      .data$stay_key %in% page$stay_notes$enrollment_key))
  expect_gte(nrow(noteless), 1L)
  for (h in noteless$heading) {
    expect_no_match(section_of(page$stays, h), page$note_label,
      fixed = TRUE)
  }

  # Every note of a form stands in the copy at its form: a sepsis form's
  # note in that form's block of the sepsis section, an admission form's
  # note in its stay's section of the admission section, and a
  # surveillance-end form's note in its stay's section of the
  # surveillance-end section — on an end form that records no antibiotic
  # substance too.
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  blocks <- stay_blocks(page$bsi, page$stay_field)
  expect_false(is.null(blocks))
  expect_gte(nrow(page$form_notes), 1L)
  for (i in seq_len(nrow(page$form_notes))) {
    n <- page$form_notes[i, ]
    # `event_type_key` comes from the import as a factor; a factor `switch`
    # expression would index the branches by position, so it is named here.
    container <- switch(as.character(n$stage),
      bsi = {
        at <- which(forms$event_key == n$event_key)
        expect_equal(length(at), 1L)
        blocks[[at]]$text
      },
      adm = section_of(page$stays, n$heading),
      end = section_of(page$surveillance_end, n$heading))
    expect_false(is.null(container))
    expect_match(container, n$value, fixed = TRUE)
    expect_match(container, n$stamp, fixed = TRUE)
    expect_match(container, page$note_label, fixed = TRUE)
  }

  # No author reaches the copy. The import resolves the notes tables'
  # author fields to user keys, so no user name stands in the data to be
  # searched for; the expectation instead writes a sentinel into every
  # author column of a copy and asks to find it nowhere — a copy that ever
  # printed an author column would show it.
  rendered <- paste(page$stays, page$surveillance_end, page$audit,
    page$demographics, page$infections, page$bsi, page$ssi, page$nec,
    page$hap, page$surgical, sep = "\n")
  ds_sent <- ds
  for (tb in c("enrollment_notes", "eventNotes")) {
    ds_sent[[tb]]$storedBy <- 991111L
    ds_sent[[tb]]$createdBy <- 991111L
  }
  page_sent <- pdr_page("PAT_1", ds_sent)
  rendered_sent <- paste(page_sent$stays, page_sent$surveillance_end,
    page_sent$audit, page_sent$demographics, page_sent$infections,
    page_sent$bsi, page_sent$ssi, page_sent$nec, page_sent$hap,
    page_sent$surgical, sep = "\n")
  expect_no_match(rendered_sent, "991111", fixed = TRUE)

  # And a note of another patient's stay appears nowhere in this copy.
  foreign_notes <- ds$enrollment_notes |>
    dplyr::filter(!(
      .data$enrollment_key %in% page$stay_details$stay_key))
  expect_gte(nrow(foreign_notes), 1L)
  for (v in foreign_notes$value) {
    expect_no_match(rendered, v, fixed = TRUE)
  }

  # A lone cancelled stay shows its own note too.
  page2 <- pdr_page("PAT_2", ds)
  expect_equal(nrow(page2$stay_notes), 1L)
  section <- section_of(page2$stays, page2$stay_notes$heading[[1]])
  expect_match(section, page2$stay_notes$value[[1]], fixed = TRUE)
  expect_match(section, page2$stay_notes$stamp[[1]], fixed = TRUE)
})

test_that("day counts stored without a substance are named as such", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The entry form allows a number of days without a substance; the JSON
  # copy holds it, so the report may not drop it either. It stands under the
  # heading of the stay whose end form stores it, named as a substance no
  # one recorded, with its days.
  expect_true(is.character(page$substance_not_recorded))
  expect_equal(nrow(page$days_only), 1L)
  stored <- page$days_only[1, ]
  section <- section_of(page$surveillance_end, stored$heading)
  expect_false(is.null(section))
  lines <- strsplit(section, "\n", fixed = TRUE)[[1]]
  named <- grep(page$substance_not_recorded, lines, fixed = TRUE,
    value = TRUE)
  expect_equal(length(named), 1L)
  expect_match(named, day_label_of(stored$days, page$sR), fixed = TRUE)

  # No other stay's section carries the wording.
  for (h in page$end_details$heading[
      page$end_details$heading != stored$heading]) {
    expect_no_match(section_of(page$surveillance_end, h),
      page$substance_not_recorded, fixed = TRUE)
  }
})

test_that("the audit trail names the stay of every event", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # Two stays sharing an admission date leave "Admission | <that date>"
  # standing twice word for word; the trail tells them apart by naming each
  # event's stay. A trail row is an event, so every stay that holds an event
  # has to stand in the trail under its heading; the stay that holds no event
  # at all — cancelled before anything was entered — has no row that could
  # carry its heading and rightly shows none.
  expect_true(is.character(page$stay_field))
  expect_equal(length(unique(page$stay_details$heading)), 5L)
  event_stays <- page$stay_details |>
    dplyr::filter(.data$stay_key %in% names(page$audit_event_counts))
  expect_equal(nrow(event_stays), 4L)
  # Each stay is named in as many trail rows as it holds events — naming a
  # stay somewhere is not enough when the events could stand under it wrong.
  audit_lines <- strsplit(page$audit, "\n", fixed = TRUE)[[1]]
  for (i in seq_len(nrow(event_stays))) {
    expect_equal(
      sum(grepl(event_stays$heading[[i]], audit_lines, fixed = TRUE)),
      page$audit_event_counts[[as.character(event_stays$stay_key[[i]])]])
  }
})

test_that("a stay taken out of the record stops the build, its forms and notes counted", {
  ds <- fixture_import_pdr_cancelled_stays()
  # The stop's message is no string resource: the literals below are the
  # subject these expectations test.

  # Deliberate fault: the cancelled stay of 15 December is dropped from the
  # dataset while its forms stay. Nothing of them can print now — not the
  # admission form, not the end form, not the note standing on that form,
  # not the cancellation comment on the stay itself — and a copy that left
  # them out would read as complete, so the build has to stop and count
  # what it refused to hide.
  target <- ds$enrollments |>
    dplyr::filter(.data$enrolledAt == as.Date("2023-12-15"))
  expect_equal(nrow(target), 1L)
  ds_copy <- ds
  ds_copy$enrollments <- ds$enrollments |>
    dplyr::filter(.data$enrollment_key != target$enrollment_key[[1]])
  err <- tryCatch({
    pdr_page("PAT_1", ds_copy)
    NA_character_
  }, error = function(e) conditionMessage(e))
  expect_false(isTRUE(is.na(err)))

  # The stay of 15 December holds one admission form and one surveillance-
  # end form; one note stands on that end form, and the stay's cancellation
  # comment is a note on the stay.
  for (wanted in c("1 admission form", "1 surveillance-end form",
                   "1 note on a form that prints nowhere",
                   "1 note on a stay that prints nowhere")) {
    expect_match(err, wanted, fixed = TRUE)
  }
})

test_that("a dataset without the notes tables renders the record without notes", {
  ds <- fixture_import_pdr_cancelled_stays()

  # The copy this fault removes tables from really carries both, with notes
  # in each: without the rows the drop would prove nothing.
  expect_true(all(c("enrollment_notes", "eventNotes") %in% names(ds)))
  expect_gte(nrow(ds$enrollment_notes), 1L)
  expect_gte(nrow(ds$eventNotes), 1L)

  # Deliberate fault: a dataset carrying neither notes table — a notes table
  # stands in the dataset only for the note kinds the import asked for. The
  # copy then shows the record as it is, not an error, and the stays stay
  # whole around the missing tables.
  ds_copy <- ds
  ds_copy$enrollment_notes <- NULL
  ds_copy$eventNotes <- NULL
  page <- pdr_page("PAT_1", ds_copy)

  expect_equal(nrow(page$stay_notes), 0L)
  expect_no_match(page$stays, paste0("**", page$sR$notes, "**"), fixed = TRUE)
  expect_equal(nrow(page$stay_details), 5L)
})

test_that("a dataset without the stay creation stamp still orders by date and key", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The copy this fault drops the stamp from really carries it: without the
  # column the drop would prove nothing.
  expect_true("createdAt" %in% names(ds$enrollments))

  # Deliberate fault: enrolments without createdAt, which the ordering reads
  # between the admission date and the stay key. Without that stamp the copy
  # still lists every stay once; the remaining two columns decide the order.
  ds_copy <- ds
  ds_copy$enrollments$createdAt <- NULL
  page_f <- pdr_page("PAT_1", ds_copy)

  expect_equal(nrow(page_f$stay_details), nrow(page$stay_details))
  expect_equal(sort(page_f$stay_details$heading), sort(page$stay_details$heading))
  expect_equal(nrow(page_f$stay_notes), nrow(page$stay_notes))
})

test_that("a BSI form whose infectious agent carries no secondary flag still shows the agent", {
  ds <- fixture_import_pdr_cancelled_stays()
  page_base <- pdr_page("PAT_1", ds)

  # Deliberate fault: the secondary-infection flag of the sole infectious
  # agent row on the 5 January form is left unset. The two tables split the
  # rows by that flag, and a row whose flag stands unset belongs to neither
  # of them: the copy then hides the agent it found and says the form holds
  # nothing further. An unset flag is no secondary infection, so the row
  # belongs to the first table.
  form <- ds$events |>
    dplyr::filter(.data$occurredAt == as.Date("2024-01-05"))
  expect_equal(nrow(form), 1L)
  rows <- which(ds$infectiousAgentFindings$event_key == form$event_key[[1]])
  expect_equal(length(rows), 1L)
  agent_names <- unique(page_base$infection_form_agents$name[
    page_base$infection_form_agents$event_key == form$event_key[[1]]])
  expect_gte(length(agent_names), 1L)

  ds_copy <- ds
  ds_copy$infectiousAgentFindings$secondary_bsi[rows] <- NA
  page <- pdr_page("PAT_1", ds_copy)

  own_stay <- page$stay_details |>
    dplyr::filter(.data$stay_key == form$enrollment_key[[1]])
  blocks <- stay_blocks(page$bsi, page$stay_field)
  expect_false(is.null(blocks))
  # Blocks align with the forms, and one stay can hold two forms: the block
  # of this form is the one standing at its index among the bsi forms.
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  own_index <- which(forms$event_key == form$event_key[[1]])
  expect_equal(length(own_index), 1L)
  expect_equal(blocks[[own_index]]$heading, own_stay$heading[[1]])
  for (nm in agent_names) {
    expect_match(blocks[[own_index]]$text, nm, fixed = TRUE)
  }
  expect_no_match(blocks[[own_index]]$text, page$no_form_values, fixed = TRUE)
})

test_that("notes entered on both admission forms of a stay reach the copy", {
  ds <- fixture_import_pdr_cancelled_stays()

  # A second admission form on the birth stay: the same stay answered twice
  # at the admission stage, which the Tracker data model permits and the
  # import hands over in full. A note stands on each of the two forms; the
  # copy carries the stay once, so both notes have to print under it.
  birth_admission <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "adm",
      .data$occurredAt == as.Date("2024-01-01"),
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_equal(nrow(birth_admission), 1L)
  form <- ds$admissionData |>
    dplyr::filter(.data$event_key == birth_admission$event_key[[1]])
  expect_equal(nrow(form), 1L)

  second_key <- max(ds$events$event_key) + 3L
  ds_copy <- ds
  ds_copy$events <- dplyr::bind_rows(
    ds_copy$events,
    birth_admission |> dplyr::mutate(event_key = second_key))
  ds_copy$admissionData <- dplyr::bind_rows(
    ds_copy$admissionData,
    form |> dplyr::mutate(event_key = second_key))
  first_text <- "Entered on the first admission form."
  second_text <- "Entered on the second admission form."
  note_row <- ds$eventNotes[1L, ]
  ds_copy$eventNotes <- dplyr::bind_rows(
    ds_copy$eventNotes,
    note_row |> dplyr::mutate(
      event_key = birth_admission$event_key[[1]], value = first_text),
    note_row |> dplyr::mutate(event_key = second_key, value = second_text))

  page <- pdr_page("PAT_1", ds_copy)
  # Both notes print whatever order the section reads the two forms in:
  # one form's note alone would leave the copy silently incomplete.
  expect_match(page$stays, first_text, fixed = TRUE)
  expect_match(page$stays, second_text, fixed = TRUE)
})

test_that("a form no stay answers stops the copy instead of printing nowhere", {
  ds <- fixture_import_pdr_cancelled_stays()
  # The stop's message is no string resource: the literals below are the
  # subject these expectations test.

  # Deliberate fault 1: an admission form moved to a stay the record does
  # not hold. Its line in the audit trail could stand while its content —
  # admission type, day of life — printed nowhere, so the stop has to
  # count this kind too.
  admission <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "adm",
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_gte(nrow(admission), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == admission$event_key[[1]])
  ds_copy$events$enrollment_key[row] <-
    max(ds$enrollments$enrollment_key) + 9L
  expect_error(pdr_page("PAT_1", ds_copy), "1 admission form",
    fixed = TRUE)

  # Deliberate fault 2: an operation on a stay the record does not hold.
  # The form prints nowhere — no stay section ever reaches it — and the
  # copy would read as complete while hiding a stored form, so the build
  # has to stop and say how many forms of which kind stand without a stay.
  operation <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "pro",
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_gte(nrow(operation), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == operation$event_key[[1]])
  ds_copy$events$enrollment_key[row] <-
    max(ds$enrollments$enrollment_key) + 7L
  expect_error(pdr_page("PAT_1", ds_copy), "1 operation", fixed = TRUE)

  # Deliberate fault 3: an infection form with no stay named on it at all.
  # A blank stay reference is the same hole: the form finds no section.
  infection <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "ssi",
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_gte(nrow(infection), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == infection$event_key[[1]])
  ds_copy$events$enrollment_key[row] <- NA
  expect_error(pdr_page("PAT_1", ds_copy), "1 infection form", fixed = TRUE)

  # Deliberate fault 4: a note stored on an end form whose stay is gone —
  # the note rides out with its form, so the stop names it too.
  noted_end <- ds$events |>
    dplyr::filter(.data$event_type_key == "end") |>
    dplyr::semi_join(ds$eventNotes, dplyr::join_by(event_key))
  expect_equal(nrow(noted_end), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == noted_end$event_key[[1]])
  ds_copy$events$enrollment_key[row] <-
    max(ds$enrollments$enrollment_key) + 7L
  expect_error(pdr_page("PAT_1", ds_copy), "1 surveillance-end form",
    fixed = TRUE)
  expect_error(pdr_page("PAT_1", ds_copy), "note", fixed = TRUE)

  # Deliberate fault 5: the cancelled stay of 20 December 2023 dropped from
  # the record while its cancellation comment stays. The stay holds no form,
  # so no form-side count can see it; without a note-side stop the comment
  # prints nowhere and the copy reads complete.
  no_form_stay <- ds$enrollments |>
    dplyr::filter(.data$enrolledAt == as.Date("2023-12-20"))
  expect_equal(nrow(no_form_stay), 1L)
  expect_equal(sum(ds$events$enrollment_key == no_form_stay$enrollment_key[[1]]), 0L)
  expect_equal(sum(ds$enrollment_notes$enrollment_key ==
                     no_form_stay$enrollment_key[[1]]), 1L)
  ds_copy <- ds
  stay_row <- which(ds_copy$enrollments$enrollment_key ==
                      no_form_stay$enrollment_key[[1]])
  ds_copy$enrollments <- ds_copy$enrollments[-stay_row, ]
  expect_error(pdr_page("PAT_1", ds_copy),
    "1 note on a stay that prints nowhere", fixed = TRUE)

  # Deliberate fault 6: the event of a noted infection form dropped from
  # the record while its note row stays. The form is gone from every read,
  # so the note reaches no copy at all — and no stay-side count sees it,
  # since the stay itself stands and prints. The import never hands over a
  # note without its form, so such a note is a broken record.
  noted_infection <- ds$events |>
    dplyr::filter(.data$event_type_key == "bsi") |>
    dplyr::semi_join(ds$eventNotes, dplyr::join_by(event_key))
  expect_equal(nrow(noted_infection), 1L)
  ds_copy <- ds
  ev_row <- which(ds_copy$events$event_key == noted_infection$event_key[[1]])
  ds_copy$events <- ds_copy$events[-ev_row, ]
  expect_error(pdr_page("PAT_1", ds_copy),
    "1 note on a form that prints nowhere", fixed = TRUE)

  # The record as stored stops nothing: every form of it finds its stay.
  expect_no_error(pdr_page("PAT_1", ds))
})

test_that("a note standing on a form the sections cannot print stops the copy", {
  ds <- fixture_import_pdr_cancelled_stays()

  # The infection form of 8 January holds no value at all, so the stage's
  # own table holds no row for it and only the sepsis section, which follows
  # the events, can print it. Moved to another infection stage, the form
  # finds no row and no section prints it — and a note stored on it would
  # print nowhere all the same. The stop's promise that no note prints
  # nowhere has to reach a form whose stay stands while the form itself
  # cannot print.
  valueless <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "bsi",
      .data$occurredAt == as.Date("2024-01-08"))
  expect_equal(nrow(valueless), 1L)
  expect_equal(nrow(ds$sepsisData |>
    dplyr::filter(.data$event_key == valueless$event_key[[1]])), 0L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == valueless$event_key[[1]])
  ds_copy$events$event_type_key[row] <-
    factor("ssi", levels = levels(ds$events$event_type_key))
  ds_copy$eventNotes <- dplyr::bind_rows(ds_copy$eventNotes,
    ds$eventNotes[1L, ] |> dplyr::mutate(
      event_key = valueless$event_key[[1]],
      value = "Entered on a form no section prints."))
  expect_error(pdr_page("PAT_1", ds_copy),
    "1 note on a form that prints nowhere", fixed = TRUE)
})

test_that("the Infections intro follows the forms, not the stage's own tables", {
  ds <- fixture_import_pdr_cancelled_stays()

  # Deliberate fault of the record: every infection stage's own table
  # stands empty while the forms of those stages stand in the event list —
  # which is what an import yields wherever a form answered nothing. The
  # intro guard reads the forms: were it to ask the stage's tables instead,
  # the copy would claim no infection was recorded while sections below
  # still print the forms' agents.
  ds_copy <- ds
  ds_copy$sepsisData <- dplyr::filter(ds$sepsisData, FALSE)
  ds_copy$necData <- dplyr::filter(ds$necData, FALSE)
  ds_copy$pneumoniaData <- dplyr::filter(ds$pneumoniaData, FALSE)
  ds_copy$ssiData <- dplyr::filter(ds$ssiData, FALSE)
  page <- pdr_page("PAT_1", ds_copy)

  expect_gte(nrow(ds$events |>
    dplyr::filter(.data$event_type_key == "bsi")), 2L)
  expect_equal(nrow(ds_copy$ssiData), 0L)
  expect_match(page$bsi, page$sR$primary_sepsis_bsi_sc, fixed = TRUE)
  expect_no_match(page$infections, page$sR$no_infections, fixed = TRUE)
})

test_that("a form with stage answers but no agent does not claim to hold nothing", {
  ds <- fixture_import_pdr_cancelled_stays()

  # A form that answered the stage's questions records answers even where
  # this section prints none of their values, so the line stands only for a
  # form that holds nothing at all — no agent and no row in the stage's
  # table. No form of the record answers a stage question without naming an
  # agent, so the copy answers one on the sepsis form of 4 March and drops
  # its agent: the form now stands in the stage's table with no agent, and
  # must print its date without claiming to hold nothing.
  form <- ds$events |>
    dplyr::filter(.data$event_type_key == "bsi",
      .data$occurredAt == as.Date("2024-03-04"))
  expect_equal(nrow(form), 1L)
  event_key <- form$event_key[[1]]
  expect_equal(nrow(ds$sepsisData |>
    dplyr::filter(.data$event_key == !!event_key)), 0L)
  expect_gte(nrow(ds$infectiousAgentFindings |>
    dplyr::filter(.data$event_key == !!event_key)), 1L)
  ds_copy <- ds
  ds_copy$infectiousAgentFindings <- ds$infectiousAgentFindings |>
    dplyr::filter(.data$event_key != !!event_key)
  ds_copy$sepsisData <- dplyr::bind_rows(ds$sepsisData,
    dplyr::tibble(event_key = !!event_key))
  page <- pdr_page("PAT_1", ds_copy)

  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  own_index <- which(forms$event_key == event_key)
  expect_equal(length(own_index), 1L)
  blocks <- stay_blocks(page$bsi, page$stay_field)
  expect_match(blocks[[own_index]]$text, forms$date_label[[own_index]],
    fixed = TRUE)
  expect_no_match(blocks[[own_index]]$text, page$no_form_values, fixed = TRUE)
})
