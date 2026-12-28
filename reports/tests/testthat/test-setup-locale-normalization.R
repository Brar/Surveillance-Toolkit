# Each report's setup normalizes the locale gt is given: English gives gt no
# locale at all, so the tables' own marks hold, while every other language
# gives it the language, or language and territory. The setups are render
# machinery and no test sources them whole, so the normalization block is
# read out of each setup file and evaluated against synthetic locales — which
# pins the block the render runs, not a restatement of it.
#
#   Rscript reports/tests/run-report-tests.R

# The block from the territory branch to the option, which the setups carry
# verbatim.
locale_block <- function(report) {
  lines <- readLines(report_path(report, "_setup.qmd"))
  start <- grep("^if\\(is\\.null\\(localeObj\\$territory\\)\\)\\{", lines)
  end <- grep("^options\\(`gt\\.locale` = locale_gt\\)$", lines)
  expect_identical(length(start), 1L)
  expect_identical(length(end), 1L)
  paste(lines[start:end], collapse = "\n")
}

# The locale the block hands gt, with the option restored afterwards.
normalized_locale <- function(block, localeObj) {
  old <- getOption("gt.locale")
  on.exit(options(`gt.locale` = old))
  e <- new.env(parent = baseenv())
  e$localeObj <- localeObj
  eval(parse(text = block), envir = e)
  e$locale_gt
}

for (report in c("Reference-Report", "Partner-Report")) {
  test_that("English gives gt no locale and other languages name theirs", {
    block <- locale_block(report)
    expect_null(normalized_locale(block,
                                  list(language = "en", territory = NULL)))
    expect_identical(normalized_locale(block,
                                       list(language = "de", territory = NULL)),
                     "de")
    expect_identical(normalized_locale(block,
                                       list(language = "de", territory = "DE")),
                     "de-DE")
  })
}
