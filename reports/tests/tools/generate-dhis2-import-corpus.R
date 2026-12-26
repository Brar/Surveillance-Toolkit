#!/usr/bin/env Rscript
# generate-dhis2-import-corpus.R
#
# Regenerates the DHIS2 wire corpus under reports/tests/fixtures/dhis2-import,
# which reports/tests/testthat/helper-dhis2-mock.R serves over mocked HTTP to
# the Partner Report's real import. Two sources make the thirteen files:
#   1. Eight are the engine's own testthat fixtures at the pinned commit,
#      renamed and written with line feeds and one final line feed: the eight
#      parts the report's metadata read assembles into one document (the
#      system info, the program, the metadata organisation units, the
#      surveillance-end stage, the patient eligibility attributes, the
#      reconciliation and NEC/HAP stages, and the antimicrobial option sets).
#      The import reads these bytes as an instance would answer.
#   2. Five are built here: the /me answer, from the engine's me-nested.json
#      with its three organisation-unit lists replaced by one capture root
#      above every department; the /organisationUnits answer for the three
#      departments, and the three tracker bodies — four stays over those
#      departments, three enrolments COMPLETED and the fourth CANCELLED, every
#      patient 1200 g at 30+0 (210 days) so the eligibility filter keeps them
#      without being bypassed, each surveillance-end event standing on the
#      admission date plus the stored patient days minus one, as
#      doc/protocol/NeoIPC-Core-Protocol.adoc counts patient days under
#      [[dd-patient-days]]. The helper's header documents the cohort and the
#      wire properties these bodies hold.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-dhis2-import-corpus.R
#
# It needs a checkout of neoipcr sitting exactly at the commit
# reports/tests/fixtures/neoipcr-commit names, with a clean tree, which the
# guard below requires: the eight copies must be the bytes the commit carries,
# and a checkout at another commit could copy a fixture whose shape the
# report's import test fails on. There is no default for NEOIPC_SRC: it would
# name a path that does not exist outside one machine. The generator reads the
# checkout's fixture files only, installs nothing and changes nothing.
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
fix_dir <- file.path(test_dir, "fixtures", "dhis2-import")

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  rlang::abort(paste0("set NEOIPC_SRC to a neoipcr checkout with an R/ ",
                      "directory, checked out at the commit ",
                      "reports/tests/fixtures/neoipcr-commit names."),
               class = "reports_fixture_commit")
}
source(file.path(tool_dir, "fixture-commit-check.R"))
require_fixture_commit(neoipcr_src,
                       file.path(test_dir, "fixtures", "neoipcr-commit"),
                       "reports/tests/fixtures")

if (!dir.exists(fix_dir)) dir.create(fix_dir, recursive = TRUE)

# A file written as one LF-newline UTF-8 text with a final line feed: the text
# goes to a binary connection, which translates nothing (writeLines would
# translate the newlines to CRLF on Windows).
write_text_lf <- function(text, name) {
  con <- file(file.path(fix_dir, name), open = "wb")
  on.exit(close(con))
  writeBin(charToRaw(paste0(text, "\n")), con)
  cat(sprintf("wrote %s (%d bytes)\n", name, length(charToRaw(text)) + 1L))
}

# One of the eight copies: the engine fixture's bytes, carriage returns dropped
# (raw CR is a line terminator in these files and only that), one final LF.
copy_engine_fixture <- function(from, to) {
  path <- file.path(neoipcr_src, "tests", "testthat", "fixtures", from)
  if (!file.exists(path)) {
    rlang::abort(paste0("the checkout at the pinned commit carries no ",
                        path, "."), class = "reports_fixture_commit")
  }
  txt <- paste(readLines(path, warn = FALSE, encoding = "UTF-8"),
               collapse = "\n")
  write_text_lf(gsub("\r", "", txt, fixed = TRUE), to)
}

copy_engine_fixture("system.json", "metadata-system.json")
copy_engine_fixture("program.json", "metadata-program.json")
copy_engine_fixture("org-units.json", "metadata-org-units.json")
copy_engine_fixture("program-stage-surveillance-end.json",
                    "metadata-stage-surveillance-end.json")
copy_engine_fixture("patient-eligibility-attributes.json",
                    "metadata-patient-eligibility.json")
copy_engine_fixture("program-stages-reconciliation.json",
                    "metadata-stages-reconciliation.json")
copy_engine_fixture("program-stages-nec-hap.json",
                    "metadata-stages-nec-hap.json")
copy_engine_fixture("antimicrobials.json", "metadata-antimicrobials.json")

# The capture root every department's path hangs under, and the single unit the
# corpus's reading account captures. The built /me answer and the built
# organisation-unit paths both name it, so the two agree on one scope.
OU_NETWORK <- "OU_NETWORK"

# The /me answer the import reads as its own user: the engine's me-nested.json
# with every organisation-unit list the account carries set to one capture root
# above all three departments. `neoipcr`'s `.assert_org_units_within_capture_unit`
# refuses a returned unit with no non-empty `path` or with a `path` whose segments
# hold no capture unit, the capture unit being the reader's `/me` `organisationUnits`
# id — so an account capturing a single leaf department cannot be the account of
# a corpus spanning three departments in two countries: the corpus's reader must
# capture at the network that holds them all, and the departments' paths hang from
# that root.
me <- jsonlite::fromJSON(
  file.path(neoipcr_src, "tests", "testthat", "fixtures", "me-nested.json"),
  simplifyVector = FALSE)
capture_root <- list(id = OU_NETWORK, name = "NeoIPC",
                     path = paste0("/", OU_NETWORK))
for (unit_list in c("organisationUnits", "dataViewOrganisationUnits",
                    "teiSearchOrganisationUnits"))
  me[[unit_list]] <- list(capture_root)
write_text_lf(as.character(
  jsonlite::toJSON(me, auto_unbox = TRUE, null = "null")), "me.json")

# The /organisationUnits answer the tracker reads' ACCESSIBLE scope resolves
# through: the three departments, each carrying its full path from the capture
# root through its country and hospital, and each parented to its hospital and
# country. The import reads these objects for the department attribution of
# every stay; the report's dataset options keep only the NEO_DEPARTMENT level,
# so the hospitals and countries stand as path segments and parents only, never
# as answer rows, and need no path of their own. The engine's hospitals schema
# declares no openingDate, so the opening date stands on the departments only.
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
hosp_1 <- hosp("OU_HOSP_1", "HOSP_01", "Hospital 1", "TS5pOUJsdoa")
hosp_2 <- hosp("OU_HOSP_2", "HOSP_02", "Hospital 2", "P3M2xL6Gtbs")
write_text_lf(jsonlite::toJSON(list(organisationUnits = list(
  dept("OU_DEPT_1", "DEPT_01", "Department 1", hosp_1, "TS5pOUJsdoa"),
  dept("OU_DEPT_2", "DEPT_02", "Department 2", hosp_1, "TS5pOUJsdoa"),
  dept("OU_DEPT_3", "DEPT_03", "Department 3", hosp_2, "P3M2xL6Gtbs"))),
  auto_unbox = TRUE, null = "null", pretty = TRUE),
  "organisation-units.json")

# The tracker cohort: the UIDs below are the engine fixture copies' — the
# program, its admission and surveillance-end stages, the day fields and the
# tracked entity attributes — so the bodies join onto the metadata the report
# reads without naming an object the copies do not carry. The day-field data
# elements are the copied surveillance-end stage's own; the helper's metadata
# assembly adds only the reason, which the copied stage carries none of.
STG_ADM <- "YGowWPumDia"; STG_END <- "DDLi3OGC5Yh"
DE_ADM_DOL <- "rvq4L9wWbwW"; DE_ADM_TYPE <- "AgBqfnnsUzd"
TEA <- c(id = "yQwpowV0o08", sex = "E5OMg8BC8be", siblings = "RWgBBhSiu5U",
         bw = "ZbL9VmLRB6D", ga = "qLGOhTzMVyY", gd = "Qyu9KOWyazL")
END_D <- list(reason = "seReason0001", patient = "Xn8q3giOGcB",
              cvc = "Z3GQcwMosHH", pvc = "ZrBvuqbXY0I",
              inv = "mRAdPplmm5a", niv = "nHIk8qJetwF",
              ab = "huoQuMzJwgw", hm = "vlFLj6rwVgf",
              kc = "gCZe3wijCy4", prob = "U4ys5n9dSRR")
stays <- data.frame(
  dept = c("OU_DEPT_1", "OU_DEPT_1", "OU_DEPT_2", "OU_DEPT_3"),
  adm_date = as.Date(c("2024-01-01", "2024-01-03", "2024-01-05", "2024-01-08")),
  # Day of life on the admission day. Every stay is admitted from the
  # delivery room, admission type 1 below, so its day is day of life 1:
  # the day of birth is day 1 (`doc/protocol/NeoIPC-Core-Protocol.adoc`,
  # `dd-admission-type`, `dd-admission-on-day-of-life`).
  dol = rep(1L, 4),
  stay_days = c(10L, 8L, 12L, 6L),
  cvc = c(3L, 0L, 2L, 1L), hm = c(8L, 2L, 0L, 3L), kc = c(0L, 0L, 5L, 0L),
  enr_status = c("COMPLETED", "COMPLETED", "COMPLETED", "CANCELLED"),
  stringsAsFactors = FALSE)
n <- nrow(stays)
tes <- lapply(seq_len(n), function(i) list(
  trackedEntity = paste0("TE_", i), orgUnit = stays$dept[i],
  inactive = FALSE, potentialDuplicate = FALSE,
  attributes = list(
    list(attribute = TEA[["id"]], value = paste0("PAT_", i)),
    list(attribute = TEA[["sex"]], value = "M"),
    list(attribute = TEA[["siblings"]], value = "1"),
    list(attribute = TEA[["bw"]], value = "1200"),
    list(attribute = TEA[["ga"]], value = "30+0"),
    list(attribute = TEA[["gd"]], value = "210"))))
enrs <- lapply(seq_len(n), function(i) list(
  enrollment = paste0("ENR_", i), trackedEntity = paste0("TE_", i),
  enrolledAt = format(stays$adm_date[i], "%Y-%m-%dT12:00:00.000"),
  followUp = FALSE, orgUnit = stays$dept[i], status = stays$enr_status[i]))
iso <- function(d, hour = 12) format(
  as.POSIXct(paste(d, sprintf("%02d:00:00", hour)), tz = "UTC"),
  "%Y-%m-%dT%H:%M:%S.000")
evs <- list()
for (i in seq_len(n)) {
  evs[[length(evs) + 1L]] <- list(
    event = paste0("EVT_", 2 * i - 1), programStage = STG_ADM,
    enrollment = paste0("ENR_", i), trackedEntity = paste0("TE_", i),
    occurredAt = iso(stays$adm_date[i]), followup = FALSE,
    orgUnit = stays$dept[i], status = "COMPLETED",
    dataValues = list(
      list(dataElement = DE_ADM_DOL, value = as.character(stays$dol[i])),
      list(dataElement = DE_ADM_TYPE, value = "1")))
  end_date <- stays$adm_date[i] + (stays$stay_days[i] - 1L)
  evs[[length(evs) + 1L]] <- list(
    event = paste0("EVT_", 2 * i), programStage = STG_END,
    enrollment = paste0("ENR_", i), trackedEntity = paste0("TE_", i),
    occurredAt = iso(end_date), followup = FALSE,
    orgUnit = stays$dept[i], status = "COMPLETED",
    dataValues = list(
      list(dataElement = END_D[["reason"]],  value = "1"),
      list(dataElement = END_D[["patient"]], value = as.character(stays$stay_days[i])),
      list(dataElement = END_D[["cvc"]],     value = as.character(stays$cvc[i])),
      list(dataElement = END_D[["pvc"]],     value = "0"),
      list(dataElement = END_D[["inv"]],     value = "0"),
      list(dataElement = END_D[["niv"]],     value = "0"),
      list(dataElement = END_D[["ab"]],      value = "0"),
      list(dataElement = END_D[["hm"]],      value = as.character(stays$hm[i])),
      list(dataElement = END_D[["kc"]],      value = as.character(stays$kc[i])),
      list(dataElement = END_D[["prob"]],    value = "0")))
}
write_lf_json <- function(body, name) {
  write_text_lf(as.character(
    jsonlite::toJSON(body, auto_unbox = TRUE, null = "null")), name)
}
write_lf_json(list(trackedEntities = tes), "tracker-tracked-entities.json")
write_lf_json(list(enrollments = enrs), "tracker-enrollments.json")
write_lf_json(list(events = evs), "tracker-events.json")
