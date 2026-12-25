# The Partner Report's table of the infectious agents gives the department's
# share for each type of infection. A type's figure rests on the infections of
# that type alone, so the engine flags it on its own, and the table notes it
# where it prints.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort("neoipcr is required to read the datasets these tests render",
               class = "neoipc_test_package_missing")
}

type_columns <- c(bsi = "Primary sepsis/BSI", hap = "Pneumonia",
                  nec = "Necrotizing enterocolitis", ssi = "SSI")
own_flags <- c("sparse_data", "no_interval", "few_patients", "df_low")

# The benchmark whose own figures carry one flag, on every second row of one
# type, and no other.
benchmark_with_own_flag <- function(flag, type) {
  bench <- withheld_base()$benchmark
  slot <- "infectious_agent_detection_rate_per_agent_table"
  table <- bench[[slot]]
  for (name in own_flags) {
    for (suffix in c("_own", paste0("_", names(type_columns), "_own"))) {
      table[[paste0(name, suffix)]] <- FALSE
    }
  }
  flagged <- seq_len(nrow(table)) %% 2L == 1L
  table[[paste0("pooled_", type, "_own")]] <- 25
  table[[paste0("ci_lower_", type, "_own")]] <- 14
  table[[paste0("ci_upper_", type, "_own")]] <- 97
  table[[paste0(flag, "_", type, "_own")]] <- flagged
  bench[[slot]] <- table
  list(benchmark = bench, total = table$level == 0, flagged = which(flagged))
}

# The notes in the table's cells that no part of it but the flagged figures
# would carry.
own_figure_notes <- function(ci, benchmark) {
  install_render_setup("Partner-Report", ci)
  tbl <- render_case("Partner-Report", ci, "benchmark_data", benchmark,
                     label = "tbl-agent-per-infection-rate")
  notes <- tbl$`_footnotes`[tbl$`_footnotes`$locname == "data", ]
  notes <- data.frame(row = as.integer(notes$rownum),
                      column = as.character(notes$colname),
                      text = as.character(notes$footnotes))
  notes[notes$column %in% type_columns, ]
}

for (type in names(type_columns)) {
  test_that(paste("a department's share for a type carries its own notes:",
                  type), {
    long <- c(sparse_data = "uncertain, as its confidence interval shows",
              no_interval = "so it has no confidence interval",
              few_patients = "Fewer than 9 infants",
              df_low = "Fewer than 9 infants")
    for (flag in own_flags) {
      case <- benchmark_with_own_flag(flag, type)
      notes <- local(own_figure_notes("rate", case$benchmark))
      expect_identical(sort(notes$row), case$flagged, info = flag)
      expect_identical(unique(notes$column), type_columns[[type]],
                       info = flag)
      expect_match(notes$text, long[[flag]], fixed = TRUE, info = flag)
      if (flag == "sparse_data") {
        # The Total is a rate and every other row a share of its type.
        expect_identical(
          sort(notes$row[grepl("in the denominator", notes$text,
                               fixed = TRUE)]),
          setdiff(case$flagged, which(case$total)))
        expect_true(any(case$total[case$flagged]))
      }
      # Without an interval in the table, no note speaks of its width.
      notes <- local(own_figure_notes("pooled", case$benchmark))
      expect_identical(sort(notes$row),
                       if (flag %in% c("sparse_data", "no_interval"))
                         case$flagged else integer(0),
                       info = flag)
      expect_no_match(paste(notes$text, collapse = " "),
                      "confidence interval", fixed = TRUE, info = flag)
    }
  })
}
