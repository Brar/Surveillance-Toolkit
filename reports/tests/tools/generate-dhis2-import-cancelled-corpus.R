#!/usr/bin/env Rscript

# generate-dhis2-import-cancelled-corpus.R
#
# Regenerates the wire corpus the Validation Report's cancelled-enrolment
# tests drive: the seven files under `tests/fixtures/dhis2-import-cancelled`
# (the organisation-unit answer and two trios of the tracker bodies).
#
# The corpus answers one Validation Report import: two departments with a
# small clean cohort, one of them holding cancelled enrolments among
# completed ones and a patient whose only enrolment is cancelled, and a
# third department no record touches at all. The report always asks for the
# cancelled enrolments (`include_cancelled_enrollments = TRUE` in its
# dataset options), so the trio with them is what the report itself renders.
# Beside it stands a clean trio with the cancelled enrolments left out and
# the patients whose only enrolment was one of them gone with them: the same
# departments before the cancellations. The tests compare the two reports,
# which differ by the list of cancelled enrolments and its solution alone.
#
# The `/me` answer and every metadata part come from the findings corpus
# beside this one, under `tests/fixtures/dhis2-import-validation`, which
# generate-dhis2-import-validation-corpus.R regenerates: this generator reads
# the metadata it needs from those stored parts and serves nothing new of
# them, so running that generator first is a precondition this one checks.
# The new departments ride on this corpus's own `/organisationUnits` answer
# because the test mock answers every organisation-unit request from that one
# file; the departments of the findings corpus's answer stand in no record
# here, and the metadata organisation-unit part stays as that generator
# wrote it, so the two corpora share one metadata graph.
#
# The cohort, over the four new departments:
#
#   PAT_C001 tracked entity TEV_001, DEPT_C1: one completed clean stay and
#     one cancelled enrolment — a cancelled enrolment beside the completed
#     stay of the same patient;
#   PAT_C002 tracked entity TEV_002, DEPT_C1: one cancelled enrolment and no
#     other record — a patient whose every enrolment is cancelled;
#   PAT_C003 tracked entity TEV_003, DEPT_C1: one cancelled enrolment and no
#     other record — a second patient of the same case;
#   PAT_C004 tracked entity TEV_004, DEPT_C2: one completed clean stay;
#   PAT_C005 tracked entity TEV_005, DEPT_C2: one completed clean stay;
#   PAT_C006 tracked entity TEV_006, DEPT_C2: one stay enrolled a day before
#     its admission event — rule 3's finding, which both imports carry so the
#     report of the department without cancellations still lists findings;
#   PAT_C007 tracked entity TEV_007, DEPT_C1: one cancelled enrolment with no
#     admission event and no other record — the list line without a date;
#   PAT_C008 tracked entity TEV_008, DEPT_C4: one cancelled enrolment and no
#     other record — a second department in the list, so the separation
#     between the groups is a tested shape;
#   DEPT_C3: no tracked entity, no enrolment, no event — a department
#     without any patient record, in the other country.
#
# The cancelled enrolments carry a completed admission form and no
# surveillance-end form: the forms stand as a user who cancels an activation
# mid-stay leaves them, and no rule reads a cancelled record at all, so what
# the form holds reaches no surface either way.
#
# The stage and data-element ids the bodies name are resolved from the shared
# metadata parts by the `NEOIPC_*` codes they carry, never hard-coded, and
# the two countries stand under the ids the copied organisation-unit part
# gives their codes. So are the attribute ids of the tracked entities, read
# from the shared program part and the eligibility part beside it; the
# eligibility values match the findings corpus's healthy stays, 1200 g, 30+0,
# gestational day 210, so the import's patient filter admits these patients on
# the same grounds.
#
# Run from the repository root:
#
#     Rscript reports/tests/tools/generate-dhis2-import-cancelled-corpus.R
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
fix_dir <- file.path(test_dir, "fixtures", "dhis2-import-cancelled")
shared_dir <- file.path(test_dir, "fixtures", "dhis2-import-validation")

shared_parts <- c("metadata-program.json", "metadata-org-units.json",
                  "metadata-patient-eligibility.json",
                  "metadata-stage-surveillance-end.json")
missing_parts <- shared_parts[!file.exists(file.path(shared_dir, shared_parts))]
if (length(missing_parts) > 0L) {
  rlang::abort(paste0(
    "the findings corpus parts are missing under tests/fixtures/",
    "dhis2-import-validation: ", paste(missing_parts, collapse = ", "),
    ". Run reports/tests/tools/generate-dhis2-import-validation-corpus.R ",
    "first; this generator reads its stored metadata parts."),
    class = "reports_corpus_dependency")
}

if (!dir.exists(fix_dir)) dir.create(fix_dir, recursive = TRUE)

# generate-dhis2-import-validation-corpus.R's writer, kept byte-identical in
# behaviour: one LF-newline UTF-8 text with a final line feed, written over a
# binary connection so nothing translates newlines on Windows.
write_text_lf <- function(text, name) {
  con <- file(file.path(fix_dir, name), open = "wb")
  on.exit(close(con))
  writeBin(charToRaw(paste0(text, "\n")), con)
  cat(sprintf("wrote %s (%d bytes)\n", name, length(charToRaw(text)) + 1L))
}

read_part <- function(dir, name)
  jsonlite::fromJSON(file.path(dir, name), simplifyVector = FALSE)

prog <- read_part(shared_dir, "metadata-program.json")$programs[[1]]
# The surveillance-end part is one bare stage object, as the findings
# helper's merge reads it.
surv_end <- read_part(shared_dir, "metadata-stage-surveillance-end.json")
all_stages <- c(prog$programStages, list(surv_end))

stage_id_by_code <- function(code) {
  for (st in all_stages)
    if (identical(st$code, code)) return(st$id)
  rlang::abort(paste0("no stage has code ", code, "."),
               class = "reports_corpus_metadata")
}

de_id <- function(code) {
  for (st in all_stages)
    for (psde in st$programStageDataElements)
      if (identical(psde$dataElement$code, code)) return(psde$dataElement$id)
  rlang::abort(paste0("no stage carries ", code, "."),
               class = "reports_corpus_metadata")
}

de_codes <- c("NEOIPC_ADMISSION_DOL", "NEOIPC_ADMISSION_TYPE",
              "NEOIPC_SURVEILLANCE_END_REASON",
              "NEOIPC_SURVEILLANCE_END_PATIENT_DAYS",
              "NEOIPC_SURVEILLANCE_END_CVC_DAYS",
              "NEOIPC_SURVEILLANCE_END_PVC_DAYS",
              "NEOIPC_SURVEILLANCE_END_INV_DAYS",
              "NEOIPC_SURVEILLANCE_END_NIV_DAYS",
              "NEOIPC_SURVEILLANCE_END_AB_DAYS",
              "NEOIPC_SURVEILLANCE_END_HUMAN_MILK_DAYS",
              "NEOIPC_SURVEILLANCE_END_KANGAROO_CARE_DAYS",
              "NEOIPC_SURVEILLANCE_END_PROBIOTIC_DAYS")
DE <- stats::setNames(vapply(de_codes, de_id, character(1)), de_codes)

# Form values addressed by element code, named by the element id on the way
# into the event body.
vals <- function(values) {
  values <- values[!duplicated(names(values), fromLast = TRUE)]
  stats::setNames(as.list(values), DE[names(values)])
}

# The tracked entity attributes and the capture root, as the findings corpus
# names them. The attribute ids are resolved by code from the program part and
# the eligibility part — the total-gestation-days code is spelled as the
# metadata carries it. The account's capture root must match the `/me` answer
# the tests serve from the findings corpus, since the department filter reads
# the units under it; that root is a synthetic fixture id shared between the
# corpus and the mock, not a uid of a driven instance.
tea_id_by_code <- function(code) {
  for (tea in c(prog$programTrackedEntityAttributes,
                read_part(shared_dir, "metadata-patient-eligibility.json")))
    if (identical(tea$trackedEntityAttribute$code, code))
      return(tea$trackedEntityAttribute$id)
  rlang::abort(paste0("no tracked entity attribute has code ", code, "."),
               class = "reports_corpus_metadata")
}
TEA <- vapply(
  c(id = "NEOIPC_PATIENT_ID", sex = "NEOIPC_TEA_SEX",
    siblings = "NEOIPC_TEA_SIBLINGS", bw = "NEOIPC_TEA_BIRTH_WEIGHT",
    ga = "NEOIPC_TEA_GEST_AGE", gd = "NeoIPC_TEA_TOTAL_GESTATION_DAYS"),
  tea_id_by_code, character(1))
OU_NETWORK <- "OU_NETWORK"

ou_part <- read_part(shared_dir, "metadata-org-units.json")
group_units <- unlist(lapply(ou_part$organisationUnitGroups,
                             function(g) g$organisationUnits),
                      recursive = FALSE)
country_id_by_code <- stats::setNames(
  vapply(group_units, function(u) u$id, ""),
  vapply(group_units, function(u) if (is.null(u$code)) NA_character_ else u$code, ""))
OU_DE <- unname(country_id_by_code[["DE"]])
OU_CH <- unname(country_id_by_code[["CH"]])
if (is.na(OU_DE) || is.na(OU_CH))
  rlang::abort(
    "The shared organisation-unit parts name no DE or CH country unit.",
    class = "neoipc_corpus_country_unit_missing")

# The `/organisationUnits` answer: the two hospitals and the four
# departments the tracker bodies name, each department with its full path and
# parents, as generate-dhis2-import-validation-corpus.R builds its answer.
ou <- function(id, code, name, parent, path = NULL, opening_date = NULL) {
  unit <- list(
    id = id, code = code,
    displayName = name, displayShortName = name,
    displayDescription = paste("NeoIPC test unit", code))
  if (!is.null(opening_date)) unit$openingDate <- opening_date
  if (!is.null(path)) unit$path <- path
  c(unit, list(comment = "test unit", parent = parent))
}
hosp <- function(id, code, name, country) ou(id, code, name, list(id = country))
dept <- function(id, code, name, h, country)
  ou(id, code, name, h, opening_date = "2020-01-01T00:00:00.000",
     path = paste0("/", OU_NETWORK, "/", country, "/", h$id, "/", id))
hosp_1 <- hosp("OU_HOSP_1", "HOSP_01", "Hospital 1", OU_DE)
hosp_2 <- hosp("OU_HOSP_2", "HOSP_02", "Hospital 2", OU_CH)
write_text_lf(jsonlite::toJSON(list(organisationUnits = list(
  dept("OU_DEPT_C1", "DEPT_C1", "Department C1", hosp_1, OU_DE),
  dept("OU_DEPT_C2", "DEPT_C2", "Department C2", hosp_1, OU_DE),
  dept("OU_DEPT_C3", "DEPT_C3", "Department C3", hosp_2, OU_CH),
  dept("OU_DEPT_C4", "DEPT_C4", "Department C4", hosp_1, OU_DE))),
  auto_unbox = TRUE, null = "null", pretty = TRUE),
  "organisation-units.json")

# The tracker cohort.
STG_ADM <- stage_id_by_code("NEOIPC_STG_ADM")
STG_END <- stage_id_by_code("NEOIPC_STG_SURV_END")
iso <- function(d, hour = 12) format(
  as.POSIXct(paste(d, sprintf("%02d:00:00", hour)), tz = "UTC"),
  "%Y-%m-%dT%H:%M:%S.000")

tes <- list(); enrs <- list(); evs <- list()
n_te <- 0L; n_enr <- 0L; n_evt <- 0L

add_patient <- function(dept, sex = NULL) {
  n_te <<- n_te + 1L
  # The sex option set carries the codes `f`, `m`, and `u`; the import reads
  # a coded attribute's value against those codes, so an invented patient
  # must carry one of them to survive the conversion at all.
  if (is.null(sex)) sex <- if (n_te %% 2 == 0L) "m" else "f"
  te <- paste0("TEV_", sprintf("%03d", n_te))
  tes[[length(tes) + 1L]] <<- list(
    trackedEntity = te, orgUnit = dept, inactive = FALSE,
    potentialDuplicate = FALSE,
    attributes = list(
      list(attribute = TEA[["id"]], value = paste0("PAT_C", sprintf("%03d", n_te))),
      list(attribute = TEA[["sex"]], value = sex),
      list(attribute = TEA[["siblings"]], value = "1"),
      list(attribute = TEA[["bw"]], value = "1200"),
      list(attribute = TEA[["ga"]], value = "30+0"),
      list(attribute = TEA[["gd"]], value = "210")))
  te
}

add_enrollment <- function(te, dept, enrolled_at, status) {
  n_enr <<- n_enr + 1L
  enr <- paste0("ENV_", sprintf("%03d", n_enr))
  enrs[[length(enrs) + 1L]] <<- list(
    enrollment = enr, trackedEntity = te,
    enrolledAt = format(enrolled_at, "%Y-%m-%dT12:00:00.000"),
    followUp = FALSE, orgUnit = dept, status = status)
  enr
}

add_event <- function(enr, te, stage, dept, at, values) {
  n_evt <<- n_evt + 1L
  evs[[length(evs) + 1L]] <<- list(
    event = paste0("EVV_", sprintf("%03d", n_evt)), programStage = stage,
    enrollment = enr, trackedEntity = te, occurredAt = iso(at),
    followup = FALSE, orgUnit = dept, status = "COMPLETED",
    dataValues = lapply(names(values), function(de)
      list(dataElement = de, value = values[[de]])))
  invisible(NULL)
}

# A completed stay, clean on every rule the report's findings read: the
# findings corpus's construction, kept — admitted from the delivery room on
# day of life 1, an admission form of day and type, and a surveillance-end
# form whose stored days stand on the stay it describes, the end event
# falling on the admission date plus the patient days minus one as
# doc/protocol/NeoIPC-Core-Protocol.adoc counts patient days under
# [[dd-patient-days]].
add_stay <- function(dept, adm_date, stay_days, cvc = 0L, hm = 0L, kc = 0L) {
  te <- add_patient(dept)
  enr <- add_enrollment(te, dept, adm_date, status = "COMPLETED")
  add_event(enr, te, STG_ADM, dept, adm_date, vals(c(
    NEOIPC_ADMISSION_DOL = "1",
    NEOIPC_ADMISSION_TYPE = "1")))
  add_event(enr, te, STG_END, dept, adm_date + (stay_days - 1L), vals(c(
    NEOIPC_SURVEILLANCE_END_REASON = "1",
    NEOIPC_SURVEILLANCE_END_PATIENT_DAYS = as.character(stay_days),
    NEOIPC_SURVEILLANCE_END_CVC_DAYS = as.character(cvc),
    NEOIPC_SURVEILLANCE_END_PVC_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_INV_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_NIV_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_AB_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_HUMAN_MILK_DAYS = as.character(hm),
    NEOIPC_SURVEILLANCE_END_KANGAROO_CARE_DAYS = as.character(kc),
    NEOIPC_SURVEILLANCE_END_PROBIOTIC_DAYS = "0")))
  te
}

# A cancelled enrolment: the completed admission form of an activation its
# department stops mid-stay, and no surveillance-end form.
add_cancelled <- function(te, dept, adm_date) {
  enr <- add_enrollment(te, dept, adm_date, status = "CANCELLED")
  add_event(enr, te, STG_ADM, dept, adm_date, vals(c(
    NEOIPC_ADMISSION_DOL = "1",
    NEOIPC_ADMISSION_TYPE = "1")))
  invisible(NULL)
}

DEPT_C1 <- "OU_DEPT_C1"
DEPT_C2 <- "OU_DEPT_C2"
DEPT_C4 <- "OU_DEPT_C4"
# DEPT_C3 (OU_DEPT_C3) stands in the organisation-unit answer above and in no
# record: the department without any patient record.

# PAT_C001: one cancelled enrolment beside the completed stay of the same
# patient; PAT_C002 and PAT_C003: a patient whose every enrolment is
# cancelled, and a second such patient, so the list names its department more
# than one record.
invisible(add_stay(DEPT_C1, as.Date("2024-02-01"), 10L, cvc = 3L, hm = 8L))
invisible(add_cancelled("TEV_001", DEPT_C1, as.Date("2024-06-01")))
invisible(add_cancelled(add_patient(DEPT_C1), DEPT_C1, as.Date("2024-06-05")))
invisible(add_cancelled(add_patient(DEPT_C1), DEPT_C1, as.Date("2024-06-10")))
# The clean cohort of the second department, so its report is genuinely
# record-bearing, with one finding the tests can point at: rule 3 compares
# the enrolment date with the admission event's, so the stay of PAT_C006
# stands on its dates with the enrolment a day before them — the findings
# corpus's construction, kept. It is a completed stay, so the full and the
# clean import carry the same finding.
invisible(add_stay(DEPT_C2, as.Date("2024-02-05"), 8L, hm = 2L))
invisible(add_stay(DEPT_C2, as.Date("2024-02-08"), 12L, cvc = 2L, kc = 5L))
c6 <- add_stay(DEPT_C2, as.Date("2024-03-01"), 9L)
enr_6 <- which(vapply(enrs, function(e) identical(e$trackedEntity, c6),
                      logical(1)))
enrs[[enr_6]]$enrolledAt <- format(as.Date("2024-03-01") - 1L,
                                   "%Y-%m-%dT12:00:00.000")
# A cancelled enrolment without an admission event and without any other
# record: the list shows its line without a date. It has no event at all, and
# no rule reads a cancelled record, so it raises nothing.
invisible(add_enrollment(add_patient(DEPT_C1), DEPT_C1,
                         as.Date("2024-06-15"), status = "CANCELLED"))
# A cancelled enrolment in the second department: two department groups stand
# in the list, whose separation Pandoc only reads when the second name starts
# after a blank line.
invisible(add_cancelled(add_patient(DEPT_C4), DEPT_C4,
                        as.Date("2024-07-03")))

write_text_lf(jsonlite::toJSON(list(trackedEntities = tes),
                               auto_unbox = TRUE, null = "null", pretty = TRUE),
              "tracker-tracked-entities.json")
write_text_lf(jsonlite::toJSON(list(enrollments = enrs),
                               auto_unbox = TRUE, null = "null", pretty = TRUE),
              "tracker-enrollments.json")
write_text_lf(jsonlite::toJSON(list(events = evs),
                               auto_unbox = TRUE, null = "null", pretty = TRUE),
              "tracker-events.json")

# The clean trio: the same departments without the cancellations. A patient
# whose only enrolment was a cancelled one leaves with it, so the clean
# import finds no unenrolled patient the full import would not have found.
cancelled_enr <- vapply(enrs, function(e) identical(e$status, "CANCELLED"),
                        logical(1))
kept_enrs <- enrs[!cancelled_enr]
kept_enr_ids <- vapply(kept_enrs, function(e) e$enrollment, character(1))
kept_tes <- unique(vapply(kept_enrs, function(e) e$trackedEntity, character(1)))
write_text_lf(jsonlite::toJSON(list(
  trackedEntities = tes[vapply(tes, function(t)
    t$trackedEntity %in% kept_tes, logical(1))]),
  auto_unbox = TRUE, null = "null", pretty = TRUE),
  "tracker-tracked-entities.clean.json")
write_text_lf(jsonlite::toJSON(list(enrollments = kept_enrs),
                               auto_unbox = TRUE, null = "null", pretty = TRUE),
              "tracker-enrollments.clean.json")
write_text_lf(jsonlite::toJSON(list(
  events = evs[vapply(evs, function(e)
    e$enrollment %in% kept_enr_ids, logical(1))]),
  auto_unbox = TRUE, null = "null", pretty = TRUE),
  "tracker-events.clean.json")

cat(sprintf(
  "cohort: %d tracked entities, %d enrolments (%d cancelled), %d events\n",
  n_te, n_enr, sum(vapply(enrs, function(e) identical(e$status, "CANCELLED"),
                          logical(1))), n_evt))
