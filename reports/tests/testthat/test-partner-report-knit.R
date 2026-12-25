# The Partner Report as a whole, over a department's data joined with its
# reference.

section_openings <- c(
  "### Diagnostics" = "Reliable interpretation of infectious agent",
  "## Risk and Protective Factors" = "Exposure to invasive devices",
  "### Surgical Procedures" = "Surgical interventions in neonates")

test_that("a section whose tables are switched off prints no opening without its heading", {
  report <- knit_partner_report(
    fixture_calc_benchmark_dataset(),
    list(includeInfectiousAgentDetectionRateTable = FALSE,
         includeAntibioticResistanceTestRateTable = FALSE,
         includeRiskDensityRateTable = FALSE,
         includeAntibioticUtilisationTable = FALSE,
         includeSurgicalProcedureRateTable = FALSE,
         includeSsiRateTable = FALSE))
  expect_null(report$message)
  lines <- visible_lines(report)
  for (heading in names(section_openings)) {
    expect_false(heading %in% lines, info = heading)
    expect_false(any(startsWith(lines, section_openings[[heading]])),
                 info = heading)
  }
})

test_that("each section opens beneath its heading", {
  report <- knit_partner_report(fixture_calc_benchmark_dataset())
  expect_null(report$message)
  lines <- Filter(nzchar, visible_lines(report))
  lines <- lines[!grepl("^:::", lines)]
  for (heading in names(section_openings)) {
    expect_true(startsWith(lines[match(heading, lines) + 1L],
                           section_openings[[heading]]), info = heading)
  }
})
