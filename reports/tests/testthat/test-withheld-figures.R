# Where the reference dataset withholds a case-mix figure, the Partner
# Report's figure prints the department's own without the reference curve and
# marks and says that the reference dataset withholds it. The verdict and its
# note are setup assignments the figure files read, tested here as the render
# computes them; the fixtures mark the index in the shape the engine records
# (`helper-withheld-fixtures.R`). The figure's coordinate is the whole figure:
# a withheld case-mix figure is stored withheld as the unit its report
# withheld it as.

test_that("a withheld reference birth-weight figure gets its verdict and note", {
  local((function() {
    leaked <- c("benchmark_data", "sR", "birth_weight_figure_ref_withheld",
                "bw_reference_withheld_note", "gestational_age_figure_ref_withheld",
                "ga_reference_withheld_note")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                 "birth_weight_figure")
    benchmark_data <<- list(dataset_names = c("own", "ref"),
                            withheld = list(ref = index))
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_true(birth_weight_figure_ref_withheld)
    setup_definition("Partner-Report", "bw_reference_withheld_note")
    expect_identical(bw_reference_withheld_note,
                     paste0(sR$figure_reference_withheld_birth_weight, "."))
    # The other figure of the same benchmark stands untouched: a withheld
    # birth-weight figure says nothing about the gestational-age one.
    setup_definition("Partner-Report", "gestational_age_figure_ref_withheld")
    expect_false(gestational_age_figure_ref_withheld)
    setup_definition("Partner-Report", "ga_reference_withheld_note")
    expect_identical(ga_reference_withheld_note, "")
    # No withheld index: no verdict, no note — the figure renders as before.
    benchmark_data <<- list(dataset_names = c("own", "ref"))
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_false(birth_weight_figure_ref_withheld)
    setup_definition("Partner-Report", "bw_reference_withheld_note")
    expect_identical(bw_reference_withheld_note, "")
    # A reference-less benchmark never reads the verdict.
    benchmark_data <<- list(dataset_names = "own",
                            withheld = list(ref = index))
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_false(birth_weight_figure_ref_withheld)
    # The note names the reference dataset and the withholding, and is
    # report prose the code never closes beyond its own sentence.
    benchmark_data <<- list(dataset_names = c("own", "ref"),
                            withheld = list(ref = index))
    expect_match(sR$figure_reference_withheld_birth_weight, "withholds",
                 fixed = TRUE)
    expect_match(sR$figure_reference_withheld_birth_weight, "reference",
                 fixed = TRUE)
  })())
})

test_that("a withheld reference gestational-age figure gets its verdict and note", {
  local((function() {
    leaked <- c("benchmark_data", "sR", "birth_weight_figure_ref_withheld",
                "bw_reference_withheld_note", "gestational_age_figure_ref_withheld",
                "ga_reference_withheld_note")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                 "gestational_age_figure")
    benchmark_data <<- list(dataset_names = c("own", "ref"),
                            withheld = list(ref = index))
    setup_definition("Partner-Report", "gestational_age_figure_ref_withheld")
    expect_true(gestational_age_figure_ref_withheld)
    setup_definition("Partner-Report", "ga_reference_withheld_note")
    expect_identical(ga_reference_withheld_note,
                     paste0(sR$figure_reference_withheld_gestational_age, "."))
    expect_match(sR$figure_reference_withheld_gestational_age, "withholds",
                 fixed = TRUE)
    expect_match(sR$figure_reference_withheld_gestational_age, "reference",
                 fixed = TRUE)
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_false(birth_weight_figure_ref_withheld)
    setup_definition("Partner-Report", "bw_reference_withheld_note")
    expect_identical(bw_reference_withheld_note, "")
  })())
})

test_that("the withheld reference figure chunk prints the department's own without the reference", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    suppressMessages(library(ggplot2))
    suppressMessages(library(dplyr))
    install_render_setup("Partner-Report", "none")
    # The chunk ends by composing its two panels with `/`, whose method
    # patchwork registers; where patchwork is not installed the composition
    # fails after every name the chunk assigns has been assigned. That one
    # environment gap is tolerated — every other error stands, and the
    # assertions below read the assignments, which is what the fix moves.
    run_fig_bw <- function() {
      tryCatch(build_figure_chunk("Partner-Report", "fig-bw"),
               error = function(e) {
                 if (!grepl("Can't find method for generic",
                            conditionMessage(e), fixed = TRUE)) {
                   stop(e)
                 }
                 invisible(NULL)
               })
    }
    # The render defines the palette in its own later setup chunk; the figure
    # chunk reads it as data.
    pal <<- c("#E0D3DE", "#0083C1", "#1F271B")
    bw_figure_benchmark <- function(reference_withheld) {
      blank <- function(x) if (reference_withheld) rep(NA_real_, length(x)) else x
      list(
        dataset_names = c("own", "ref"),
        birth_weight_figure = list(
          frequency = tibble::tibble(
            dataset = c("own", "ref"),
            birth_weight_cat = c("750", "750"),
            n = c(5L, 50L)),
          density = tibble::tibble(
            dataset = rep(c("own", "ref"), each = 2L),
            birth_weight = c(750, 800, 750, 800),
            density = c(0.010, 0.012, blank(c(0.009, 0.011)))),
          location_parameters = tibble::tibble(
            dataset = c("own", "ref"),
            q1 = c(700, blank(720)),
            q2 = c(780, blank(800)),
            q3 = c(850, blank(880)),
            mean = c(780, blank(800))),
          scale = tibble::tibble(
            dataset = c("own", "ref"),
            min = c(500, blank(600)),
            max = c(1500, blank(2000)))),
        withheld = if (reference_withheld) {
          list(ref = withheld_mark_cells(withheld_mark_cells_empty_index(),
                                         "birth_weight_figure"))
        } else {
          list()
        })
    }
    benchmark_data <<- bw_figure_benchmark(TRUE)
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    run_fig_bw()
    expect_true(birth_weight_figure_ref_withheld)
    # The marks of panel B are the department's own: the withheld reference
    # leaves even though its blanked row still stands in the join.
    expect_false(any(B_plot$data$dataset == sR$reference_data))
    expect_true(any(B_plot$data$dataset == sR$own_unit))
    # The axis range is the department's own scale: the blanked reference
    # ends must not turn it into NA.
    expect_identical(bw_scale_min, 500)
    expect_identical(bw_scale_max, 1500)
    # Nothing withheld: the same chunk keeps the reference curve and marks,
    # and the scale spans both datasets as before.
    benchmark_data <<- bw_figure_benchmark(FALSE)
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    run_fig_bw()
    expect_false(birth_weight_figure_ref_withheld)
    expect_true(any(B_plot$data$dataset == sR$reference_data))
    expect_identical(bw_scale_min, 500)
    expect_identical(bw_scale_max, 2000)
  })())
})
