# The edition set of one whole-range import: splitting the repeated --edition
# specifications out of the raw arguments, the bounds table that turns a slug
# into the engine's edition list, and the refusals an edition set must not be
# combined with. These exercise the same file Generate-ReferenceData.R sources.

# The file lives in the reports' common layer, report_path() of
# helper-report-render.R resolves it from either working directory the suite
# runs in, and the sibling integration file loads it the same way. Sourced
# inside each test, as the other common-layer tests do, so the definitions
# land in the test block's own frame.
edition_helper_load <- function() {
  source(report_path("common", "reference-editions.R"), local = parent.frame())
}

test_that("split_edition_args lifts every repeated --edition spec and keeps the rest", {
  edition_helper_load()
  split <- split_edition_args(c(
    "--file", "out.json",
    "--edition", "overall=a.json",
    "--quiet",
    "--edition", "500-999-g=b.json",
    "--host", "example.org"
  ))
  expect_equal(split$specs, c("overall=a.json", "500-999-g=b.json"))
  expect_equal(split$kept, c("--file", "out.json", "--quiet", "--host", "example.org"))
})

test_that("split_edition_args lifts the --edition=spec form too", {
  edition_helper_load()
  split <- split_edition_args(c("--edition=24-27-weeks=g.json", "--verbose"))
  expect_equal(split$specs, "24-27-weeks=g.json")
  expect_equal(split$kept, "--verbose")
})

test_that("an --edition without a specification is refused", {
  edition_helper_load()
  expect_error(split_edition_args(c("--quiet", "--edition")), "--edition")
})

test_that("an --edition followed by an option is refused, not swallowed", {
  edition_helper_load()
  expect_error(
    split_edition_args(c("--edition", "--quiet", "overall=x.json")),
    "not the option"
  )
  expect_error(
    split_edition_args(c("--edition", "-q", "overall=x.json")),
    "not the option"
  )
})

test_that("the edition table bounds each published class and range, overall unbounded", {
  edition_helper_load()
  expect_null(reference_edition_bounds("overall"))
  expect_equal(
    reference_edition_bounds("500-999-g"),
    list(birth_weight_from = 500L, birth_weight_to = 999L)
  )
  expect_equal(
    reference_edition_bounds("1000-1499-g"),
    list(birth_weight_from = 1000L, birth_weight_to = 1499L)
  )
  expect_equal(
    reference_edition_bounds("24-27-weeks"),
    list(gestational_age_from = 24L, gestational_age_to = 27L)
  )
  expect_equal(
    reference_edition_bounds("28-31-weeks"),
    list(gestational_age_from = 28L, gestational_age_to = 31L)
  )
})

test_that("an unknown edition slug is refused and names the published editions", {
  edition_helper_load()
  msg <- conditionMessage(expect_error(reference_edition_bounds("32-35-weeks")))
  for (slug in reference_edition_slugs()) {
    expect_match(msg, slug, fixed = TRUE,
                 label = paste0("the refusal names the published edition '", slug, "'"))
  }
})

test_that("parse_edition_specs turns each spec into a slug, a path, and the engine's edition", {
  edition_helper_load()
  editions <- parse_edition_specs(c("overall=a.json", "28-31-weeks=b.json"))
  expect_length(editions, 2L)
  expect_equal(editions[[1]]$slug, "overall")
  expect_equal(editions[[1]]$path, "a.json")
  expect_null(editions[[1]]$edition)
  expect_equal(editions[[2]]$slug, "28-31-weeks")
  expect_equal(
    editions[[2]]$edition,
    list(gestational_age_from = 28L, gestational_age_to = 31L)
  )
})

test_that("the same edition named twice is refused", {
  edition_helper_load()
  expect_error(
    parse_edition_specs(c("overall=a.json", "overall=b.json")),
    "overall"
  )
})

test_that("a spec without a path is refused", {
  edition_helper_load()
  expect_error(parse_edition_specs("overall="), "names no output path")
  expect_error(parse_edition_specs("overall"), "form slug=path")
})

test_that("a spec without a slug is refused", {
  edition_helper_load()
  expect_error(parse_edition_specs("=out.json"), "form slug=path")
})

test_that("an edition set refuses an import bound at its edges", {
  edition_helper_load()
  editions <- parse_edition_specs("overall=a.json")
  expect_error(
    validate_edition_set(editions, birth_weight_from = 500),
    "whole-range import"
  )
  expect_error(
    validate_edition_set(editions, gestational_age_to = 31),
    "whole-range import"
  )
})

test_that("an edition set refuses the single --file output it would not write", {
  edition_helper_load()
  editions <- parse_edition_specs("overall=a.json")
  expect_error(
    validate_edition_set(editions, output_file = "out.json"),
    "not combined with --edition"
  )
  # The caller hands this the raw value, before as_null() spells: any value
  # given at all is one the set would not write.
  expect_error(
    validate_edition_set(editions, output_file = "none"),
    "not combined with --edition"
  )
})

test_that("an unbounded edition set without --file passes validation", {
  edition_helper_load()
  editions <- parse_edition_specs(c("overall=a.json",
                                     "500-999-g=b.json"))
  expect_null(validate_edition_set(editions))
})

test_that("an empty edition set always passes validation, the single-dataset build aside", {
  edition_helper_load()
  expect_null(validate_edition_set(list(), birth_weight_from = 500, output_file = "out.json"))
})

test_that("a misspelling of the --edition flag is refused, not absorbed", {
  edition_helper_load()
  expect_error(split_edition_args(c("--editionxyz=1", "--quiet")),
               "no such option")
  expect_error(split_edition_args(c("--editionFoo")), "no such option")
  # The accepted names are exact, but a capitalised near-miss is absorbed by
  # parse_args() as an unknown option and drops its edition just the same.
  expect_error(split_edition_args(c("--Edition", "overall=a.json")),
               "no such option")
  expect_error(split_edition_args(c("--EDITION=overall=a.json")),
               "no such option")
})

test_that("two editions naming one output path are refused, not written over", {
  edition_helper_load()
  expect_error(
    parse_edition_specs(c("overall=out.json", "24-27-weeks=out.json")),
    "one output path"
  )
})

test_that("split_edition_args lifts the twins apart from the editions", {
  edition_helper_load()
  args <- c("--edition", "overall=a.json", "--unwithheld-twin", "overall=b.json",
            "--unwithheld-twin=24-27-weeks=c.json", "--quiet")
  editions <- split_edition_args(args)
  expect_identical(editions$specs, "overall=a.json")
  twins <- split_edition_args(editions$kept, option = "--unwithheld-twin")
  expect_identical(twins$specs, c("overall=b.json", "24-27-weeks=c.json"))
  expect_identical(twins$kept, "--quiet")
  expect_error(
    split_edition_args(c("--unwithheld-twins", "overall=b.json"),
                       option = "--unwithheld-twin"),
    "no such option")
})

test_that("a twin needs its edition, and a path that no published dataset has", {
  edition_helper_load()
  editions <- parse_edition_specs(c("overall=out/a.json", "24-27-weeks=out/b.json"))
  twins <- function(...) parse_edition_specs(c(...))
  expect_null(validate_edition_twins(twins("overall=audit/a.json"), editions))
  expect_null(validate_edition_twins(list(), editions))
  expect_error(validate_edition_twins(twins("28-31-weeks=audit/c.json"), editions),
               "without its edition")
  # Whichever published dataset the path belongs to, and however it is written.
  expect_error(validate_edition_twins(twins("overall=out/b.json"), editions),
               "path of a published dataset")
  expect_error(validate_edition_twins(twins("overall=out/../out/b.json"),
                                      parse_edition_specs(paste0(
                                        "overall=", normalizePath("."),
                                        "/out/b.json"))),
               "path of a published dataset")
})

test_that("the bounds of a single report become the engine's edition, as they were given", {
  edition_helper_load()
  expect_null(reference_edition_from_bounds())
  expect_identical(reference_edition_from_bounds(gestational_age_from = 24),
                   list(gestational_age_from = 24))
  # Bounds of no published report are taken as well.
  expect_identical(reference_edition_from_bounds(0, 499),
                   list(birth_weight_from = 0, birth_weight_to = 499))
  for (bad in list(-1, 500.5, "many", NA, c(1, 2))) {
    expect_error(reference_edition_from_bounds(birth_weight_from = bad),
                 "is no bound of")
  }
  expect_error(reference_edition_from_bounds(birth_weight_from = 999,
                                             birth_weight_to = 500),
               "lies above the upper bound")
  expect_error(reference_edition_from_bounds(gestational_age_from = 31,
                                             gestational_age_to = 28),
               "lies above the upper bound")
})

test_that("a dataset is recognized as its report's by the bounds it stores", {
  edition_helper_load()
  slug_of <- function(...) {
    reference_edition_slug_of(
      list(metadata = list(dataset_options = list(...))))
  }
  for (slug in reference_edition_slugs()) {
    bounds <- lapply(reference_edition_bounds(slug), as.numeric)
    expect_identical(do.call(slug_of, c(rev(bounds), include_test_data = FALSE)),
                     slug)
  }
  expect_identical(slug_of(birth_weight_from = 500L), "other")
  expect_identical(slug_of(birth_weight_from = 500L, birth_weight_to = 998L),
                   "other")
  expect_identical(slug_of(birth_weight_from = 500L, birth_weight_to = 999L,
                           gestational_age_from = 24L), "other")
})

test_that("neoipcr calculates the same dataset from a report's bounds as from its published edition", {
  edition_helper_load()
  import <- fixture_import_exposure_patients()
  calculated <- function(edition) {
    dataset <- neoipcr::calculate_reference_data(import, edition = edition,
                                                 use_cache = FALSE)
    dataset$metadata$calculated <- NULL
    dataset
  }
  withheld <- 0L
  # One of each division: each calculation takes its time.
  for (slug in c("500-999-g", "28-31-weeks")) {
    bounds <- reference_edition_bounds(slug)
    # As the command line and Quarto hand them over.
    given <- lapply(bounds, as.numeric)
    single <- calculated(do.call(reference_edition_from_bounds, given))
    expect_equal(single, calculated(bounds), info = slug)
    withheld <- withheld + nrow(single$withheld)
  }
  expect_gt(withheld, 0L)
})

test_that("reference_edition_slugs lists the five slugs, overall first", {
  edition_helper_load()
  expect_equal(reference_edition_slugs(),
               c("overall", "500-999-g", "1000-1499-g", "24-27-weeks",
                 "28-31-weeks"))
})
