# The render guard every report installs in its first chunk stops a render on a chunk whose
# effective chunk `error` is a value no report uses. The static gate reads the forms it can; the
# knitr option hook reads the value knitr actually uses, after merging `opts_chunk`, an
# `opts_template`, and the chunk's own options. These two cases knit a real document, so the hook
# is proven on the path a render takes: a chunk that calls `opts_chunk$restore()` resets the store
# to knitr's default of `TRUE`, and an `opts_template` entry reached through `opts.label` sets a
# chunk's own `error` to `TRUE`. Either leaves the chunk an `error` that is neither `FALSE` nor
# `2`, which the guard refuses. The second case also carries `include: false`, where knitr would
# keep the halt on its own: the guard stops it too, because a report never wants an `error` set
# off the two values it uses. The guard is sourced by an absolute path so the knit's working
# directory cannot break the read. Each case clears the session-global knitr option stores before
# and after its knit, since registering the guard and `opts_chunk$restore()` leave state that would
# otherwise make the run depend on the order these tests happen to run in.

guard_file <- function() {
  gsub("\\\\", "/", normalizePath(report_path("common", "error-halt-guard.R")))
}

test_that("a render whose store was restored stops at the failing chunk", {
  knitr::opts_hooks$restore()
  knitr::opts_chunk$restore()
  doc <- tempfile(fileext = ".Rmd")
  out <- tempfile(fileext = ".md")
  writeLines(c(
    "```{r setup}",
    "#| include: false",
    "knitr::opts_chunk$set(error = FALSE)",
    paste0("source('", guard_file(), "')"),
    "register_render_halt_guard()",
    "```",
    "```{r reset}",
    "#| include: false",
    "knitr::opts_chunk$restore()",
    "```",
    "```{r boom}",
    "#| include: false",
    "stop('boom')",
    "```"), doc)
  msg <- tryCatch({
    suppressWarnings(suppressMessages(
      knitr::knit(doc, output = out, envir = new.env(), quiet = TRUE)))
    "the render completed without halting"
  }, error = function(e) conditionMessage(e))
  knitr::opts_hooks$restore()
  knitr::opts_chunk$restore()
  expect_match(msg, "render halt guard", fixed = TRUE)
  expect_match(msg, "chunk 'boom'", fixed = TRUE)
})

test_that("a render whose chunk opts in through an opts_template stops there", {
  knitr::opts_hooks$restore()
  knitr::opts_chunk$restore()
  knitr::opts_template$restore()
  doc <- tempfile(fileext = ".Rmd")
  out <- tempfile(fileext = ".md")
  writeLines(c(
    "```{r setup}",
    "#| include: false",
    "knitr::opts_chunk$set(error = FALSE)",
    paste0("source('", guard_file(), "')"),
    "register_render_halt_guard()",
    "knitr::opts_template$set(opt_out = list(error = TRUE))",
    "```",
    "```{r boom}",
    "#| include: false",
    "#| opts.label: opt_out",
    "stop('boom')",
    "```"), doc)
  msg <- tryCatch({
    suppressWarnings(suppressMessages(
      knitr::knit(doc, output = out, envir = new.env(), quiet = TRUE)))
    "the render completed without halting"
  }, error = function(e) conditionMessage(e))
  knitr::opts_hooks$restore()
  knitr::opts_chunk$restore()
  knitr::opts_template$restore()
  expect_match(msg, "neither `FALSE` nor `2`", fixed = TRUE)
  expect_match(msg, "chunk 'boom'", fixed = TRUE)
})

# The guard closes the option-store channels only if it is registered in the first chunk a report
# renders, before any later chunk can reach the store by another way. This reads the registration
# the way the render reads it: the first fenced code chunk of each report's _setup.qmd sources the
# guard and calls register_render_halt_guard(). It is red for any report that leaves the guard out
# of its first chunk.
first_chunk_registers_guard <- function(report) {
  lines <- readLines(report_path(report, "_setup.qmd"), warn = FALSE)
  open <- grep("^```\\{r", lines)
  if (length(open) == 0L) return(FALSE)
  closes <- grep("^```[[:space:]]*$", lines)
  closes <- closes[closes > open[[1]]]
  last <- if (length(closes)) closes[[1]] else length(lines)
  body <- lines[(open[[1]] + 1L):max(last - 1L, open[[1]] + 1L)]
  any(grepl("register_render_halt_guard()", body, fixed = TRUE))
}

test_that("every report registers the render halt guard in its first chunk", {
  reports <- c("Partner-Report", "Reference-Report", "Validation-Report",
               "Patient-Data-Report", "Partner-Certificate")
  for (report in reports) {
    expect_true(
      first_chunk_registers_guard(report),
      info = paste0(report, "/_setup.qmd must call register_render_halt_guard() in its first chunk")
    )
  }
})
