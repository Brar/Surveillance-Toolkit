# Pins the Validation Report's findings surfaces on the validation-rule
# corpus: over one record per rule the report must find exactly that rule on
# exactly that record, skip no rule, list every finding as a rule sentence
# beside the patient it concerns, and carry each sentence's reference into
# the detailed information. The four healthy stays must stay out of the
# findings whole.
#
# The corpus's scenarios are the ones the generator's rule cohort builds, one
# stay per rule; the expected table below names each patient by the NeoIPC-ID
# the generator gives it in build order. Four rules stand beside their
# scenario's own rule because the invented record that reaches one rule
# unavoidably breaks the other: rule 3's stay carries its enrolment a day
# before the admission, which also miscounts the patient days rule 18 reads;
# rule 52's half-filled substance slot also leaves the summed substance days
# below the antibiotic days rule 21 compares; and rule 73's patient holds an
# enrolment with no events, which is itself the missing end and admission
# event rules 25 and 26 report.
#
#   Rscript reports/tests/run-report-tests.R

# One block per patient header of the rendered listing.
split_listing_blocks <- function(listing) {
  lines <- strsplit(listing, "\n", fixed = TRUE)[[1]]
  heads <- grep("^### Patient", lines)
  ends <- c(heads[-1] - 1L, length(lines))
  lapply(seq_along(heads), function(i) paste(lines[heads[i]:ends[i]],
                                             collapse = "\n"))
}

# The rule numbers of the listing bullets within one patient's block. The
# two severity words the English strings render are "none" and "(warning)"
# — see `bulleted_warning_rules` below, which pins which rules take which.
bulleted_rules <- function(block) {
  hits <- regmatches(block,
                     gregexpr("\\* Rule [0-9]+( \\(warning\\))?:", block))[[1]]
  as.integer(sub("^\\* Rule ([0-9]+).*$", "\\1", hits))
}

# The rule numbers whose bullets carry the severity word, over the whole
# listing: the strings offer exactly two shapes per bullet, `Rule N:` and
# `Rule N (warning):`, so the warning set is a property a change in either
# the corpus's severities or the report's rendering shows up in.
bulleted_warning_rules <- function(listing) {
  hits <- regmatches(listing,
                     gregexpr("\\* Rule [0-9]+ \\(warning\\):", listing))[[1]]
  sort(as.integer(sub("^\\* Rule ([0-9]+) \\(warning\\):$", "\\1", hits)))
}

# The listing prints the identifier with its underscore escaped for Markdown;
# the corpus's own names carry it bare.
listing_needle <- function(patient_id) {
  paste0("PAT\\_", sub("^PAT_", "", patient_id))
}

# The render of the whole report over the corpus costs an import; the file's
# assertions all read that one run, so it is memoized. The helper releases
# its mock and its working-directory change when the render returns, so the
# memoized values are plain rendered text and tables.
findings_render <- local({
  done <- FALSE
  out <- NULL
  function() {
    if (!done) {
      out <<- validation_findings_render()
      done <<- TRUE
    }
    out
  }
})

# The expected findings: every patient the report may name, with the rules
# that must fire on it — one row per finding, no more, no fewer. The four
# healthy stays hold no row, and the tests below name them separately so
# their silence is the assertion.
expected_patient_rules <- function() {
  data.frame(
    patient_id = c(
      "PAT_VR005",               # rule 1: the record without an enrolment
      "PAT_VR006", "PAT_VR006",  # rule 3, and rule 18 with its one-day shift
      "PAT_VR007",               # rule 5: the uncompleted admission form
      "PAT_VR008",               # rule 20: the agent no option set carries
      "PAT_VR009",               # rule 22: the surgery's unreadable ICHI code
      "PAT_VR010",               # rule 49: the repeat infection in fourteen days
      "PAT_VR011",               # rule 50: the device association without days
      "PAT_VR012", "PAT_VR012",  # rule 52, and rule 21 with its open slot
      "PAT_VR013",               # rule 64: the event in another department
      "PAT_VR014", "PAT_VR014", "PAT_VR014"),
      # rules 73, 25, 26: the enrolment with no events at all
    rule_id = c(1L, 3L, 18L, 5L, 20L, 22L, 49L, 50L, 52L, 21L, 64L, 73L,
                25L, 26L),
    stringsAsFactors = FALSE)
}

test_that("the corpus imports whole and leaves no validation rule skipped", {
  out <- findings_render()
  # The attribute's presence is the assertion too: its absence would mean
  # the run never recorded which rules took part, not that none were skipped.
  expect_false(is.null(out$rules_skipped))
  expect_length(out$rules_skipped, 0)
})

test_that("every corpus record raises its own rule and no other record joins it", {
  out <- findings_render()
  got <- sort(paste(as.character(out$findings$patient_id),
                    as.integer(out$findings$rule_id)))
  e <- expected_patient_rules()
  expect_equal(got, sort(paste(e$patient_id, e$rule_id)))
  healthy <- paste0("PAT_VR00", 1:4)
  expect_false(any(as.character(out$findings$patient_id) %in% healthy))
})

test_that("every finding cites its section of the detailed information", {
  out <- findings_render()
  texts <- as.character(out$findings$problem_text)
  expect_match(texts, "See @sec-problem-details-[0-9]+\\.")
  anchors <- sub(".*See @sec-problem-details-([0-9]+)\\..*", "\\1", texts)
  for (n in unique(anchors)) {
    expect_true(grepl(paste0("{#sec-problem-details-", n, "}"),
                      out$problem_details, fixed = TRUE),
                info = paste0("detailed section ", n, " is missing"))
  }
})

test_that("the listing carries each patient's findings as its rule sentences", {
  out <- findings_render()
  blocks <- split_listing_blocks(out$problems_listing)
  expected <- expected_patient_rules()
  # No patient beyond the expected ones gets a block: the set assertion on
  # the findings table above would also fail, but the listing is the surface
  # a department reads, so it holds its own line against an extra block.
  expect_length(blocks, length(unique(expected$patient_id)))
  for (row in split(expected, expected$patient_id)) {
    needle <- listing_needle(row$patient_id[1])
    block <- blocks[grepl(needle, blocks, fixed = TRUE)]
    expect_length(block, 1L)
    expect_equal(sort(bulleted_rules(block[[1]])), sort(row$rule_id))
  }
  # The corpus's two warning rules render as warnings and the error rules
  # carry no severity word: the warning kinds are part of the corpus's own
  # design, so their loss would be the corpus or the render drifting.
  expect_equal(bulleted_warning_rules(out$problems_listing), c(64L, 73L))
  for (patient_id in paste0("PAT_VR00", 1:4))
    expect_length(blocks[grepl(listing_needle(patient_id), blocks,
                               fixed = TRUE)], 0L)
})

test_that("the exceptions entry reports the missing exception list", {
  out <- findings_render()
  expect_match(out$exceptions_entry, "No exception list", fixed = TRUE)
})
