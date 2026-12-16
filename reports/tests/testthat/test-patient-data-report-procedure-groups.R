# Pins the surgical-procedure and infectious-agent sections of the Patient Data
# Report as they render, with one patient's procedures and findings standing in
# for the import a render would run: the body-site group each procedure joins
# from all three of its ICHI codes, the plain-language notices that stand where
# a code is no surgical procedure, joins no group, or was never recorded, and
# each infection's agent under its infectious-agent-list name.
#
#   Rscript reports/tests/run-report-tests.R

# neoipcr's procedure and infectious-agent getters are exactly what the two
# sections call. Where it is absent the sections cannot run at all, so its
# absence fails the suite instead of skipping green.
if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort("neoipcr is required to run the Patient Data Report sections these tests read")
}

report <- "Patient-Data-Report"

# The labelled chunk of _content.qmd, through knitr's own extraction and
# evaluated as the render evaluates it — in the global environment, where the
# setup and the data frames the case assigns already stand. The `#| eval:`
# options the render gates the chunk behind read the globals _setup.qmd binds,
# so the case binds them too before this runs.
pdr_eval_chunk <- function(label) {
  purled <- knitr::purl(report_path(report, "_content.qmd"), quiet = TRUE,
                        output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    paste0("^#\\|[[:space:]]*label:[[:space:]]*", label, "[[:space:]]*$"),
    lines[(sep[i] + 1L):(ends[i] - 1L)])), logical(1)))
  if (length(region) != 1L) {
    rlang::abort(paste0("_content.qmd holds no labelled chunk `", label,
                        "` to evaluate."))
  }
  suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[(sep[region] + 1L):(ends[region] - 1L)],
                            collapse = "\n")), envir = globalenv())))
}

# The render's string layer and the globals every gated chunk's `#| eval:`
# option reads, in the global environment as the render leaves them. It runs
# from the report directory for the string layer and restores the working
# directory on the way out, so the caller's report_path stays resolved. The data
# frames a case drives stand in for `_setup.qmd`'s import, so nothing here
# reaches DHIS2.
pdr_setup <- function() {
  old <- setwd(report_path(report))
  on.exit(setwd(old))
  logDebug <<- function(...) invisible(NULL)
  source("../common/helpers.R")
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  patient_found <<- TRUE
  empty <- tibble::tibble(event_key = character())
  bsi <<- empty
  nec <<- empty
  hap <<- empty
  ssi <<- empty
  surveillance_end <<- empty
  invisible(TRUE)
}

test_that("the Surgical Procedures section groups a procedure by all three of
           its codes and shows a notice where its codes place no group", {
  before <- ls(globalenv())
  pdr_setup()
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })

  events <<- tibble::tibble(
    event_key = paste0("s", 1:4),
    occurredAt = as.Date("2026-01-05"))
  surgery <<- tibble::tibble(
    event_key = paste0("s", 1:4),
    main_procedure_code = c("HIJ.LA.AF", "HIJ.LA.AF", "ZZZ.ZZ.ZZ", NA_character_),
    side_procedure_code_1 = c("KBF.LI.AA", NA_character_, NA_character_, NA_character_),
    side_procedure_code_2 = NA_character_)

  suppressMessages(capture.output(pdr_eval_chunk("Surgical Procedures")))

  # The header carries the body-site group, not the old single-code category.
  expect_true("Procedure group" %in% names(surgery_display))
  expect_false("Category" %in% names(surgery_display))
  cells <- as.character(surgery_display[["Procedure group"]])

  # Procedure 1: HIJ.LA.AF on its own is no surgical procedure, yet with its
  # side code KBF.LI.AA it joins the abdominal group. The group can only stand
  # if the section offers all three of the procedure's codes, not its main one
  # alone — which still reports no surgical procedure, as checked below.
  expect_equal(
    as.character(neoipcr::get_procedure_group("HIJ.LA.AF", NA_character_, NA_character_)),
    "not_surgery")
  expect_equal(cells[[1]], sR$procedure_groups[["abdominal_surgery"]])

  # Procedures 2 to 4: the codes that place the procedure in no body-site
  # group, in no group at all, or that were never recorded.
  expect_equal(cells[[2]], sR$procedure_group$not_surgery)
  expect_equal(cells[[3]], sR$procedure_group$no_group)
  expect_equal(cells[[4]], sR$procedure_group$no_code)
})

test_that("the infections section names each infectious agent by its list name", {
  before <- ls(globalenv())
  pdr_setup()
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })

  # A real entry, read from the same getter the section uses, so the test names
  # no agent that a list release could retire.
  agent <- neoipcr::get_infectious_agents() |>
    dplyr::filter(id != 0L, !is.na(concept_name)) |>
    head(1L)
  events <<- tibble::tibble(event_key = "e1", occurredAt = as.Date("2026-02-01"))
  bsi <<- tibble::tibble(event_key = "e1")
  pathogens <<- tibble::tibble(
    event_key = "e1", secondary_bsi = FALSE, pathogen_key = agent$id)

  printed <- capture.output({
    pdr_eval_chunk("Infections")
    pdr_eval_chunk("BSI")
  })

  # The infection's agent prints under its concept name from the infectious-
  # agent list, which is what the removed taxonomy getter used to supply.
  expect_true(any(grepl(agent$concept_name, printed, fixed = TRUE)))
})
