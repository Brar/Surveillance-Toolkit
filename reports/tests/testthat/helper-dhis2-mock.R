# Offline DHIS2 HTTP interception for the tests that drive a report's real
# import, and the synthetic instance they read. The Partner Report's data
# step reaches `neoipcr::import_dhis2()`; the fixtures directory
# `fixtures/dhis2-import` stands in the DHIS2 instance it reads. The
# interception works on httr2: the import performs its requests through
# httr2, and `httr2::local_mocked_responses()` answers them here, so no
# request leaves the process and no fixture is ever served by hand.
#
# Eight of the corpus's thirteen files are the engine's own testthat fixtures
# at the commit `neoipcr-commit` beside the corpus directory names, copied as
# line-feed text as they stand there; the generator builds the other five, the
# /me answer among them, whose account captures at a network root above every
# department. The script
# `reports/tests/tools/generate-dhis2-import-corpus.R` regenerates the whole
# family against a checkout at that commit. Its shape follows from that
# engine, and three properties of it are easy to break by editing the JSON in
# good faith:
#   1. A completed stay's enrolment reads `COMPLETED` on the wire. With the
#      validation pass running — the report's default — the import fetches
#      wide: the tracker carries the `status` column and no server-side
#      `programStatus` filter, so every status crosses the wire; after the
#      wide judgment `import_dhis2()` narrows the returned dataset from the
#      fetched status, and only `COMPLETED` rows come back under the report's
#      options. An ACTIVE or CANCELLED row is therefore fetched, judged, and
#      dropped there. The CANCELLED fourth stay keeps the corpus's wire in
#      that shape; the test's assertions reach the requests and the join,
#      not that filter, so a broken narrowing would move both join sides
#      alike and stay unseen here. An ACTIVE status on a stay that has its
#      surveillance-end event would additionally breach the engine's
#      enrolment lifecycle rule, which reports an ACTIVE enrolment whose
#      surveillance-end event is completed.
#   2. A surveillance-end event stands on the admission date plus the stored
#      patient days minus one, at the same clock time: the protocol counts
#      patient days inclusive of the day of admission and the day of
#      discharge (`doc/protocol/NeoIPC-Core-Protocol.adoc`, `dd-patient-days`),
#      and the engine's stored-value rule reads the same span back from the
#      two dates; a date one day later fails that rule for every stay.
#   3. Each country stands in exactly one World Bank class per fiscal year,
#      as an instance's group set holds it. Both fixture countries are high
#      income for FY 2025 and members of `WORLD_BANK_CLASS_H_FY_2025` only;
#      adding a country to a second class of the same set multiplies every
#      fact row through the country-to-class join the report's full metadata
#      read performs.
#
# The cohort: four stays over the three departments `OU_DEPT_1`, `OU_DEPT_2`,
# and `OU_DEPT_3` (codes `DEPT_01` to `DEPT_03`), their two hospitals
# `OU_HOSP_1` and `OU_HOSP_2`, and the two countries `TS5pOUJsdoa` and
# `P3M2xL6Gtbs` of the COUNTRY group. Every patient arrives with a birth
# weight of 1200 g and a gestational age of 30+0 (210 days), which satisfies
# either protocol criterion for NEOIPC-Core eligibility, so the eligibility
# filter keeps them without being bypassed. Three enrolments read COMPLETED;
# the fourth stay, in `OU_DEPT_3`, reads CANCELLED — the wide read fetches it
# and the narrowing drops it, so the report renders the three completed
# stays. The mock answers the import's seven requests — /me, /metadata, one
# organisation-unit list, one system-setting read, and one body per tracker
# collection — and the tracker reads carry no per-unit fan-out. The import
# follows up with an eighth request when the metadata answer defines precisely
# one attribute with the code `IsTestunit`; no metadata answer in the corpus
# defines attributes at all, which is what keeps the count at seven. The
# identifiers the built files
# carry — `TE_1`, `OU_DEPT_1`, the added end-stage reason id — are DHIS2-style
# strings, not an instance's eleven-character UIDs; the import treats an
# identifier as an opaque value.

# A synthetic JSON response, as the instance would have sent it. The URL must
# be the request URL: the reader dispatches the metadata response against the
# organisation-unit response by URL-path suffix.
mock_json_response <- function(url, body) {
  if (!is.character(body))
    body <- jsonlite::toJSON(body, auto_unbox = TRUE, null = "null")
  httr2::response(
    status_code = 200L,
    url = url,
    method = "GET",
    headers = list(`Content-Type` = "application/json"),
    body = charToRaw(paste(body, collapse = "\n")))
}

# A synthetic text response, for the system setting the import reads in
# `check_tracked_entity_limit` with an `Accept: text/plain` and parses as a whole
# number; it refuses an answer that is no number. A JSON body would carry the
# wrong content type and a quoted value, not the bare number that check wants.
mock_text_response <- function(url, body) {
  if (!is.character(body)) body <- paste(body, collapse = "\n")
  httr2::response(
    status_code = 200L,
    url = url,
    method = "GET",
    headers = list(`Content-Type` = "text/plain"),
    body = charToRaw(body))
}

# One corpus file's raw JSON text, served as stored, never parsed here.
dhis2_fixture_text <- function(name) {
  path <- report_path("tests", "fixtures", "dhis2-import", name)
  paste(readLines(path, warn = FALSE), collapse = "\n")
}

# The /api/metadata response: one metadata graph over the corpus's parts —
# the system and program, the organisation units the metadata read carries,
# the surveillance-end stage with its day fields, the eligibility attributes,
# the reconciliation and NEC/HAP stages, the antimicrobial option sets, and
# the World Bank group set. The option rows that reach the response are the
# antimicrobials part's: the stage parts' own `options` arrays stay out of the
# merge, and the import runs without those rows.
report_metadata_response <- function() {
  read_part <- function(name)
    jsonlite::fromJSON(
      report_path("tests", "fixtures", "dhis2-import", name),
      simplifyVector = FALSE)
  md <- utils::modifyList(read_part("metadata-system.json"),
                          read_part("metadata-program.json"))
  md <- utils::modifyList(md, read_part("metadata-org-units.json"))
  prog <- md$programs[[1]]
  end_stage <- read_part("metadata-stage-surveillance-end.json")
  mk_de <- function(id, code, display) {
    list(dataElement = list(
      id = id, code = code, valueType = "INTEGER_ZERO_OR_POSITIVE",
      displayName = paste("NeoIPC Surv. end", display),
      displayShortName = paste("NeoIPC SE", display),
      displayFormName = display))
  }
  # The copied surveillance-end stage carries its day fields under the engine's
  # own data elements. The reason is the one element this assembly adds: the
  # copied stage carries none, and `neoipcr`'s enrollment rule 48 reads the
  # surveillance-end form's reason (compared to code `2` in
  # `validation-rules-enrollment.R`), deriving the `reason` column only when the
  # metadata names the element — without it the rule skips, so this line is what
  # lets the tracker's reason value reach that column at all. The corpus serves
  # no option set for the reason, so its value is parsed by the element's integer
  # value type rather than checked against option codes; rule 48 compares the
  # value to code `2` alone, which that leaves enough for here.
  end_stage$programStageDataElements <- c(
    end_stage$programStageDataElements,
    list(mk_de("seReason0001", "NEOIPC_SURVEILLANCE_END_REASON", "Reason")))
  prog$programStages <- c(
    prog$programStages, list(end_stage),
    read_part("metadata-stages-reconciliation.json")$programStages,
    read_part("metadata-stages-nec-hap.json")$programStages)
  prog$programTrackedEntityAttributes <- c(
    prog$programTrackedEntityAttributes,
    read_part("metadata-patient-eligibility.json"))
  md$programs <- list(prog)
  am <- read_part("metadata-antimicrobials.json")
  md$options <- c(md$options, am$options)
  md$optionGroupSets <- c(md$optionGroupSets, am$optionGroupSets)
  mk_wb <- function(code, members) list(
    code = code, displayName = code,
    organisationUnits = lapply(members, function(id) list(id = id)))
  md$organisationUnitGroupSets <- list(list(
    code = "WORLD_BANK_CLASSES",
    organisationUnitGroups = list(
      mk_wb("WORLD_BANK_CLASS_L_FY_2025", character(0)),
      mk_wb("WORLD_BANK_CLASS_LM_FY_2025", character(0)),
      mk_wb("WORLD_BANK_CLASS_UM_FY_2025", character(0)),
      mk_wb("WORLD_BANK_CLASS_H_FY_2025", c("TS5pOUJsdoa", "P3M2xL6Gtbs")))))
  jsonlite::toJSON(md, auto_unbox = TRUE, null = "null")
}

# A URL-dispatching mock for the whole import. `fixtures` maps the endpoint
# keys me, metadata, organisationUnits, systemSettings, trackedEntities,
# enrollments, and events to raw JSON text, the raw text of a system setting,
# or a function of the request, so one endpoint
# can answer per-request bodies. It returns `mock`, for
# `httr2::local_mocked_responses()`, and `urls`, a zero-argument accessor for
# every request URL seen, in order, for the request-shape assertions. A
# request whose URL matches no fixture aborts: the one failure mode no-real-
# HTTP tests must forbid is a NULL that fell through to the network.
new_dhis2_mock <- function(fixtures) {
  seen <- character()
  endpoint_of <- function(url) {
    path <- url$path
    if (endsWith(path, "/me")) "me"
    else if (endsWith(path, "/metadata")) "metadata"
    else if (endsWith(path, "/organisationUnits")) "organisationUnits"
    else if (grepl("/tracker/trackedEntities", path, fixed = TRUE))
      "trackedEntities"
    else if (grepl("/tracker/enrollments", path, fixed = TRUE)) "enrollments"
    else if (grepl("/tracker/events", path, fixed = TRUE)) "events"
    else if (grepl("/systemSettings/", path, fixed = TRUE)) "systemSettings"
    else NA_character_
  }
  mock <- function(req) {
    seen[[length(seen) + 1L]] <<- req$url
    key <- endpoint_of(httr2::url_parse(req$url))
    if (is.na(key) || is.null(fixtures[[key]]))
      rlang::abort(paste0("unmocked DHIS2 request: ", req$url))
    body <- fixtures[[key]]
    if (is.function(body)) body <- body(req)
    if (identical(key, "systemSettings")) mock_text_response(req$url, body)
    else mock_json_response(req$url, body)
  }
  list(mock = mock, urls = function() seen)
}

# The mock that serves the corpus of `fixtures/dhis2-import` whole.
new_report_import_mock <- function() {
  new_dhis2_mock(list(
    me = dhis2_fixture_text("me.json"),
    metadata = report_metadata_response(),
    organisationUnits = dhis2_fixture_text("organisation-units.json"),
    # A ceiling above the corpus's tracked entities, so `check_tracked_entity_limit`
    # reads a whole number, finds it unequal to the rows read, and returns without
    # probing on a corpus never meant to reach a server's paging limit.
    systemSettings = "50000",
    trackedEntities = dhis2_fixture_text("tracker-tracked-entities.json"),
    enrollments = dhis2_fixture_text("tracker-enrollments.json"),
    events = dhis2_fixture_text("tracker-events.json")))
}
