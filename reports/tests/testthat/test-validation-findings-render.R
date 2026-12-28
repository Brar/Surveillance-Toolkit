# Pins the Validation Report's findings surfaces on the validation-rule
# corpus: over one record per rule the report must find exactly that rule on
# exactly that record, skip no rule, list every finding as a rule sentence
# beside the patient it concerns, print each sentence with that record's own
# values, and carry each sentence's reference into the detailed information.
# The four healthy stays must stay out of the findings whole.
# The expected table below holds each finding's printed sentence, so a change
# to a rule's wording in the report's strings has to change this table as
# well: it is the one place where the sentence is seen filled in.
#
# The corpus's scenarios are the ones the generator's rule cohort builds, one
# stay per rule; the expected table below names each patient by the NeoIPC-ID
# the generator gives it in build order. Five rules stand beside their
# scenario's own rule because the invented record that reaches one rule
# unavoidably breaks the other: rule 3's stay carries its enrolment a day
# before the admission, which also miscounts the patient days rule 18 reads;
# rule 52's half-filled substance slot also leaves the summed substance days
# below the antibiotic days rule 21 compares; rule 73's patient holds an
# enrolment with no events, which is itself the missing end and admission
# event rules 25 and 26 report; and the substance days that exceed the
# patient days rule 63 reads must stay within the antibiotic days, whose
# owner rule 62 would otherwise take the pair, so that count exceeds the
# patient days too and rule 51 reports it.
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
# that must fire on it and the sentence each finding must print — one row per
# finding, no more, no fewer. The sentence is the rule's own string filled
# with this record's values, as the report prints it: a wording change in the
# strings, or a value filled from the wrong field, lands here too. The four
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
      "PAT_VR014", "PAT_VR014", "PAT_VR014",
      # rules 73, 25, 26: the enrolment with no events at all
      "PAT_VR015",               # rule 45: the admission past day of life 120
      "PAT_VR016",               # rule 46: the type-3 admission on day of life 1
      "PAT_VR017",               # rule 47: the second stay booked as day-of-birth
      "PAT_VR018",               # rule 51: the device days past the patient days
      "PAT_VR019",               # rule 53: the substance days past the antibiotic days
      "PAT_VR020",               # rule 54: the substance in two entries
      "PAT_VR021",               # rule 62: the two entries past the antibiotic days
      "PAT_VR022", "PAT_VR022",
      # rules 63 and 51: the two entries past the patient days, the
      # antibiotic days that hold them back past the patient days too
      "PAT_VR023",               # rule 74: the completed end form with a blank count
      "PAT_VR024"),              # rule 75: the sepsis form with a blank answer
    rule_id = c(1L, 3L, 18L, 5L, 20L, 22L, 49L, 50L, 52L, 21L, 64L, 73L,
                25L, 26L, 45L, 46L, 47L, 51L, 53L, 54L, 62L, 51L, 63L, 74L,
                75L),
    # The finding text as the report prints it, up to the reference to the
    # detailed information (which the test above holds separately). The
    # renderer escapes every punctuation character of a value it interpolates,
    # so the hyphens of the invented ICHI code print backslashed: they stand
    # escaped in the printed text, so they stand here.
    sentence = c(
      "* Rule 1: The patient record does not have an enrolment.",
      "* Rule 3: The admission date in the admission form (1 February 2024) differs from the admission date in the enrolment (31 January 2024).",
      "* Rule 18: The number of patient days (9) does not match the calculated value (10).",
      "* Rule 5: The patient record's admission form is not completed (status is 'ACTIVE').",
      "* Rule 20: The infectious agent manually entered as infectious agent 1 ('Aspergillus impossibilis') cannot be assigned.",
      "* Rule 22: The surgical procedure ('Invented procedure') has an invalid ICHI code ('NOT\\-AN\\-ICHI\\-CODE') as the main procedure code.",
      "* Rule 49: Between the infection dated 2 March 2024 and the patient's last infection of the same type that stands as a new infection, dated 24 February 2024, lie fewer than the 14 days the NeoIPC Surveillance Protocol requires between two such infections (days between them: 7).",
      "* Rule 50: The infection is recorded as CVC-associated, but the CVC days on the enrolment's surveillance end form are 0.",
      "* Rule 52: Antibiotic substance entry 1 is incomplete: the substance is ZZZ999 and its days are not available.",
      "* Rule 21: The sum of all antibiotic substance days (0) is less than the total number of antibiotic days (3).",
      "* Rule 64 (warning): The event is recorded under a department other than the one its stay stands under. The analyses count an infection and its days for the department of the stay wherever the record was recorded, so what the message reports is a record the team wants to look at, not one the analyses misread, and it asks which side of the pair carries the wrong department.",
      "* Rule 73 (warning): The patient record holds no birth weight although a gestational age is recorded. Without a birth weight the patient falls outside the reports that group by birth weight.",
      "* Rule 25: The patient record has a completed enrolment but no surveillance end form.",
      "* Rule 26: The patient record has a completed enrolment but no admission form.",
      "* Rule 45: The infant was admitted on day of life 150, after day of life 120, the last day on which an infant is eligible for the surveillance.",
      "* Rule 46: The admission form records a transfer or readmission after the day of birth, but the day of life at admission is 1; the day of birth is day of life 1, so an infant admitted after it is on day of life 2 or later.",
      "* Rule 47: The admission form of the enrolment dated 3 June 2024 records the infant as transferred or readmitted on the day of birth, but the patient has an earlier enrolment dated 2 May 2024, so this admission is a transfer or readmission after the day of birth.",
      "* Rule 51: The number of CVC days (12) exceeds the number of patient days (8).",
      "* Rule 53: Antibiotic substance entry 1 (Amoxicillin) records more days (8) than the total antibiotic days (5) or the patient days (10).",
      "* Rule 54 (warning): The antibiotic substance Amoxicillin is recorded in entry 1 and in entry 2, with different numbers of days (3 and 4), probably one for each treatment course, which the analyses add up correctly; the protocol, however, asks for one entry holding the days of all its courses.",
      "* Rule 62: The antibiotic substance Talampicillin is recorded in more than one entry, and its entries together record more days (7) than the total antibiotic days (5). Separate treatment courses cannot add up to more than the antibiotic days, so either a course was entered twice, an entry records too many days, or the total antibiotic days are too few.",
      "* Rule 51: The number of antibiotic days (8) exceeds the number of patient days (6).",
      "* Rule 63: The antibiotic substance Amoxicillin is recorded in more than one entry, and its entries together record more days (8) than the patient days (6). Separate treatment courses cannot add up to more than the patient days either, since a substance day is an antibiotic day and an antibiotic day is a patient day, so either a course was entered twice, an entry records too many days, or the patient days are too few.",
      "* Rule 74 (warning): The completed surveillance end form does not state the number of probiotic days.",
      "* Rule 75 (warning): The completed form leaves the field 'Vascular catheter association' blank."),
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

test_that("every finding prints its rule's sentence with its own record's values", {
  out <- findings_render()
  texts <- as.character(out$findings$problem_text)
  names(texts) <- paste(as.character(out$findings$patient_id),
                        as.integer(out$findings$rule_id))
  e <- expected_patient_rules()
  for (i in seq_len(nrow(e))) {
    text <- texts[[paste(e$patient_id[i], e$rule_id[i])]]
    # The sentence and its reference are the whole text; the anchor number
    # belongs to the render's section order, held by the test above, so the
    # two parts are compared apart.
    parts <- strsplit(text, " See @sec-problem-details-", fixed = TRUE)[[1]]
    expect_length(parts, 2L)
    expect_equal(parts[[1]], e$sentence[i])
    expect_match(parts[[2]], "^[0-9]+\\.$")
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
    # The listing surface carries the sentence itself, not only its rule
    # number: the department reads this page and the sentence is the claim.
    for (sentence in row$sentence)
      expect_true(grepl(sentence, block[[1]], fixed = TRUE),
                  info = sentence)
  }
  # The corpus's warning rules render as warnings and the error rules carry no
  # severity word: the warning kinds are part of the corpus's own design, so
  # their loss would be the corpus or the render drifting.
  expect_equal(bulleted_warning_rules(out$problems_listing),
               c(54L, 64L, 73L, 74L, 75L))
  for (patient_id in paste0("PAT_VR00", 1:4))
    expect_length(blocks[grepl(listing_needle(patient_id), blocks,
                               fixed = TRUE)], 0L)
})

test_that("the exceptions entry reports the missing exception list", {
  out <- findings_render()
  expect_match(out$exceptions_entry, "No exception list", fixed = TRUE)
})
